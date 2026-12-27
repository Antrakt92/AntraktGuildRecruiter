local addonName, addon = ...
local Locale = addon.Localization
local L = Locale.Text
local Model = addon.RecruitmentModel
local Draft = addon.ChatDraft
local WhoSearch = addon.WhoSearch
local Scan, Session, Window = addon.RecruitmentScan, addon.RecruitmentSession, addon.RecruitmentWindow
local isSecret = issecretvalue or function() return false end
local detailRowsPerPage, candidateColumns = 6, 2
local candidatePageSize = detailRowsPerPage * candidateColumns
local maxLevel = 60
local sampleName = "Арсений"
local sampleGuild = "Название гильдии"
local panelWidth, panelHeight = 420, 396
local navigationHeight = 34
local detailListTop, detailRowHeight, detailRowStep = 132, 22, 23
local detailListWidth, candidateColumnGap = 384, 8

local function detailCapacity(frame, candidateView)
    local height = frame.workspace and frame.workspace.contentHeight
    local reservedBelow = candidateView and 117 or 80
    return height and math.max(detailRowsPerPage, math.floor((height - detailListTop - reservedBelow) / (detailRowStep + 2)))
        or detailRowsPerPage
end
local whisperHeight, announcementHeight = 316, 410
local statisticsHeight = 380
local compactWidth, compactHeight = 328, 106
local iconSize = 34
local locationSettleSeconds = 2
local chatConfirmationSeconds = 10
local chatEchoLifetime = 300
local inviteReceiptLimit, inviteReceiptSettle = 128, 5
local automaticInviteLifetime = 30 * 60
local forever = WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18)
local compactInput = {
    search = "Клик в мире или клавиша · поиск",
    whisper = "Клик в мире или клавиша · личка",
    invite = "Клик в мире или клавиша · приглашение",
    announce = "Клик в мире или клавиша · объявление",
}
local compactStatus = {
    waiting = "Идёт поиск", confirming = "Ждём подтверждение лички…",
    combat = "Поиск после боя", pvp = "Пауза в PvP", chat = "Ждём завершения ввода текста",
    chatLocked = "Чат ограничен", whoWindow = "Закрой окно поиска группы", locationChanging = "Смена локации",
}
local candidateLifetime = 300
local pendingDraftLimit = 16
local state = { tab = "candidates", page = 1 }
local recentInviteLines, inviteLineRing, nextInviteLine = {}, {}, 1
local panel, compact, mini, showCompact
local paintSession, loadSettings, setInputActive, runNext, ensurePanel, resizePanel
local tintButton
local sessionMetricFormats = { "Очередь %d", "Отправлено %d", "Поисков %d" }
local closeCompactCommand
local inviteAPI
local lastError

local function cleanString(value)
    return not isSecret(value) and type(value) == "string" and value or nil
end

local function currentZone()
    if not GetRealZoneText then return end
    local ok, zone = pcall(GetRealZoneText)
    if ok then return cleanString(zone) end
end

local function now()
    return GetServerTime and GetServerTime() or time()
end

local function runtimeClock()
    return GetTime and GetTime() or now()
end

local function formatSavedTime(value, pattern)
    local formatter = date or (os and os.date)
    if not formatter or isSecret(value) or type(value) ~= "number" then return end
    local ok, formatted = pcall(formatter, pattern or "%d.%m %H:%M", value)
    if ok then return cleanString(formatted) end
end

local combatLocked = Window.InCombat

local function hasInvitePermission()
    local check = (C_GuildInfo and C_GuildInfo.CanGuildInvite) or CanGuildInvite
    if not check then return nil end
    local ok, allowed = pcall(check)
    return ok and not isSecret(allowed) and allowed == true
end

local function readGuild()
    if IsInGuild then
        local ok, membership = pcall(IsInGuild)
        if not ok or isSecret(membership) or type(membership) ~= "boolean" then return end
        if not membership then return nil, false end
    end
    local readable, guildName = pcall(GetGuildInfo, "player")
    local guild = readable and cleanString(guildName)
    if not guild or guild == "" or guild:find("%c") then return end
    local getClubID = C_Club and C_Club.GetGuildClubId
    if not getClubID then return guild, true, "name:" .. guild end
    local ok, clubID = pcall(getClubID)
    local id = ok and addon.GuildIdentity.ClubKey(clubID)
    if id then return guild, true, "club:" .. id, id end
end

local function ownsGuild(key)
    local _, _, current = readGuild()
    return key ~= nil and current == key
end

local function matchesManualTarget(record)
    if not record.target then return true end
    local target = Model.NameKey(cleanString(record.edit:GetTellTarget()))
    if target then return target == record.target end
end

local function forgetManualDraft(record)
    if not record.pending then return end
    for index, pending in ipairs(state.pendingDrafts) do
        if pending == record.pending then
            table.remove(state.pendingDrafts, index)
            return true
        end
    end
end

local clearingManualEdits = {}
local manualPreSend
if ChatFrameUtil and type(ChatFrameUtil.DeactivateChat) == "function" and type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, ChatFrameUtil, "DeactivateChat", function(edit)
        if isSecret(edit) then return end
        local draft, deferred = state.manualEdit, state.deferredManualClear
        if draft and draft.edit == edit then
            -- When the stock pre-send event is available, closing an unsubmitted draft cannot produce an echo.
            if manualPreSend and not draft.detached then
                state.manualEdit = nil
                if forgetManualDraft(draft) then state.manualDraftReleased = true end
            end
            draft.detached = true
        end
        if deferred and deferred.edit == edit then deferred.detached = true end
        for clearing in pairs(clearingManualEdits) do
            if clearing.edit == edit then clearing.detached = true end
        end
    end)
end

local function clearManualEdit(record, retry)
    local getActive = Draft.GetActiveReader()
    if not getActive then return end
    clearingManualEdits[record] = true
    local ok, readable, cleared = pcall(Draft.Clear, record, record.text, getActive, matchesManualTarget)
    clearingManualEdits[record] = nil
    if ok and cleared then forgetManualDraft(record) end
    if (not ok or not readable) and retry and C_Timer and C_Timer.After then
        state.deferredManualClear = record
        C_Timer.After(0, function()
            if state.deferredManualClear ~= record then return end
            state.deferredManualClear = nil
            clearManualEdit(record, false)
        end)
    end
end

local function cancelManualEdit()
    local record = state.manualEdit
    state.manualEdit = nil
    if record then clearManualEdit(record, true) end
end

local function stageManualEdit(record, getActive, selectionIsCurrent)
    local previous = state.manualEdit
    local ok, written = pcall(function()
        if not Draft.CanStage(record, getActive, matchesManualTarget)
            or not selectionIsCurrent() or state.manualEdit ~= previous then return false end
        state.deferredManualClear = nil
        state.manualEdit = record
        Draft.Write(record, record.text)
        local actual = cleanString(record.edit:GetText())
        local owned = Draft.Owns(record, getActive, matchesManualTarget)
        if not owned or Draft.WasEdited(record) or state.manualEdit ~= record then return false end
        if actual == record.text then return true end
        -- A client can truncate the inserted text synchronously.
        if actual and actual ~= "" and record.text:sub(1, #actual) == actual then
            record.text = actual
        end
        return false
    end)
    if ok and written then return true end
    if state.manualEdit == record then cancelManualEdit() end
    return false
end

local function rememberRetiredChat(key, text, expires)
    local retired = state.retiredChat
    if not retired then retired = {} state.retiredChat = retired end
    local texts = retired[key]
    if not texts then texts = {} retired[key] = texts end
    texts[text] = math.max(expires, texts[text] or 0)
end

local function retiredChatTexts(key, timestamp)
    local retired = state.retiredChat
    local texts = retired and retired[key]
    if not texts then return end
    for text, expires in pairs(texts) do
        if timestamp >= expires then texts[text] = nil end
    end
    if next(texts) then return texts end
    retired[key] = nil
end

local function pruneRetiredChat(timestamp)
    if not state.retiredChat then return end
    for key in pairs(state.retiredChat) do retiredChatTexts(key, timestamp) end
end

local function validLevels(low, high)
    return low and high and low % 1 == 0 and high % 1 == 0 and low >= 1 and high <= maxLevel and low <= high
end

-- Keep missing legacy settings distinct from malformed values. Only missing
-- fields may use defaults when resuming automatically.
local function savedNumber(value, digits)
    if isSecret(value) then return false end
    if value == nil or type(value) == "number" then return value end
    return Window.Decimal(value, digits) or false
end

local function savedLevels(settings)
    local low, high = savedNumber(settings.minimum, 2), savedNumber(settings.maximum, 2)
    if validLevels(low, high) then return low, high, true end
    return 1, 30, low == nil and high == nil
end

local function savedOptions(settings)
    local count, seconds = savedNumber(settings.perRound, 1), savedNumber(settings.delay, 2)
    local perRound, delay = Session.Pacing(count, seconds)
    local zone = settings.localZone
    if isSecret(zone) or (zone ~= nil and type(zone) ~= "boolean") then return perRound, delay, false, false end
    local valid = (count == nil or count == perRound) and (seconds == nil or seconds == delay)
    return perRound, delay, zone == true, valid
end

local function sessionFromSettings(settings, guild)
    local session = Session.New()
    if not guild or settings.recruitmentActive ~= true then return session end
    local low, high, valid = savedLevels(settings)
    local perRound, delay, localZone, validOptions = savedOptions(settings)
    if not valid or not validOptions then
        settings.recruitmentActive = false
        return session
    end
    session.options = {
        minimum = low, maximum = high, localZone = localZone,
        perRound = perRound, delay = delay, inviteOnReply = settings.inviteOnReply == true,
    }
    session:SetRunning(true)
    return session
end

local function syncGuild()
    local previousModel = state.model
    local guild, membership, guildKey, clubID = readGuild()
    if state.model ~= previousModel then return nil end
    if not guildKey and state.guildKey and membership ~= false then
        cancelManualEdit()
        if state.model == previousModel then closeCompactCommand() end
        return nil
    end
    if guildKey == state.guildKey and state.model then
        if guild ~= state.guild and state.announcementInvalid then
            state.announcementInvalid, state.announcementNotice = nil, nil
        end
        state.guild = guild
        return guild
    end

    local db = GuildWelcomeForeverDB
    if not db then return nil end
    local timestamp = runtimeClock()
    if state.model ~= previousModel then return nil end
    cancelManualEdit()
    if state.model ~= previousModel then return nil end
    closeCompactCommand()
    if state.model ~= previousModel then return nil end
    if setInputActive then setInputActive(false) end
    if state.model ~= previousModel then return nil end

    db.recruitment = type(db.recruitment) == "table" and db.recruitment or {}
    local profiles, key = db.recruitment, guild or ""
    if clubID then
        db.recruitmentByClub = type(db.recruitmentByClub) == "table" and db.recruitmentByClub or {}
        profiles, key = db.recruitmentByClub, clubID
    end
    local settings = profiles[key]
    if clubID and type(settings) ~= "table" and type(db.recruitment[guild]) == "table" then
        settings = db.recruitment[guild]
        profiles[key], db.recruitment[guild] = settings, nil
    end
    if type(settings) ~= "table" then
        settings = {}
        profiles[key] = settings
    end
    -- Chat echoes carry no request identity. Keep unresolved payloads out of another profile.
    pruneRetiredChat(timestamp)
    for _, draft in ipairs(state.pendingDrafts or {}) do
        if timestamp < draft.expires then rememberRetiredChat("w" .. draft.key, draft.message, draft.expires) end
    end
    local previousPost = state.lastUnconfirmedPost
    if previousPost and timestamp < previousPost.expires then
        rememberRetiredChat("p" .. previousPost.channel, previousPost.message, previousPost.expires)
    end
    if guildKey then
        if state.lastKnownGuildKey and guildKey ~= state.lastKnownGuildKey then
            state.inviteReceiptReadyAt = timestamp + inviteReceiptSettle
        end
        state.lastKnownGuildKey = guildKey
    end
    local model = Model.New(settings)
    if state.model ~= previousModel then return nil end
    state.guild, state.guildKey, state.model = guild, guildKey, model
    state.session = sessionFromSettings(settings, guild)
    state.settings, state.pendingDrafts, state.selection = settings, {}, nil
    state.blockedPage = 1
    state.search, state.status, state.candidatesAt, state.scan, state.page = nil, nil, nil, nil, 1
    state.candidateScope = nil
    state.outbound, state.inviteAt = nil, nil
    state.inviteRetryAt = nil
    state.publicSend, state.announcementNotice = nil, nil
    state.lastUnconfirmedPost = nil
    state.announcementInvalid = nil
    if panel then loadSettings() end
    if state.welcomedIntoWorld and state.session.running then setInputActive(true) end
    if state.model == model then return guild end
end

local function manualScope()
    local low, high = Window.ReadDecimal(panel.minimum, 2), Window.ReadDecimal(panel.maximum, 2)
    local localZone = panel.zone:GetChecked() == true
    if validLevels(low, high) then
        return low, high, localZone
    end
end

local function ownsSettings(model, guildKey)
    return state.model == model and ownsGuild(guildKey) and state.model == model
end

local function saveManualPreferences()
    if not panel or state.loadingSettings or not state.guild or state.session.running then return end
    local model, guildKey = state.model, state.guildKey
    local low, high, localZone = manualScope()
    local perRound, delay = Window.ReadDecimal(panel.perRound, 1), Window.ReadDecimal(panel.delay, 2)
    local validRound, validDelay = Session.Pacing(perRound, delay)
    if not ownsSettings(model, guildKey) or state.loadingSettings or state.session.running then return end
    local settings = state.settings
    if low then settings.minimum, settings.maximum, settings.localZone = low, high, localZone end
    if perRound == validRound and delay == validDelay then
        settings.perRound, settings.delay = perRound, delay
    end
end

local function candidateScopeMatches()
    local scope = state.candidateScope
    if not scope or (scope.zone and currentZone() ~= scope.zone) then return false end
    if state.session.running then return true end
    local low, high, localZone = manualScope()
    return low == scope.low and high == scope.high and localZone == (scope.zone ~= nil)
end

local function freshInScope(scope, key, timestamp)
    local observedAt = scope.observedAt
    if observedAt then
        local age = timestamp - observedAt
        return age >= 0 and age < candidateLifetime
    end
    if key and state.scan then return state.scan:IsFreshKey(key, timestamp) end
    return state.candidatesAt and timestamp >= state.candidatesAt and timestamp - state.candidatesAt < candidateLifetime
end

local function hasFreshCandidates(key)
    local scope = state.candidateScope
    if not candidateScopeMatches() or state.candidateScope ~= scope then return false end
    return freshInScope(scope, key, runtimeClock())
end

local function display(text, alert)
    state.status = text
    if panel then
        panel.status:SetText(text or "")
        panel.whisperNotice:SetText(text or "")
    end
    if alert and text and UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, 1, 0.82, 0.59)
    end
end

local function announcementNotice(text)
    state.announcementNotice = text
    if panel then panel.generalNotice:SetText(text or "") end
end

local function pendingFor(key, message, timestamp)
    if not key then return nil end
    for index = #state.pendingDrafts, 1, -1 do
        local draft = state.pendingDrafts[index]
        if timestamp < draft.expires and draft.key == key
            and (message == nil or draft.message == message) then
            return draft, index
        end
    end
end

local function rememberDraft(name, key, message, timestamp, session)
    local _, repeated = pendingFor(key, message, timestamp)
    if repeated then table.remove(state.pendingDrafts, repeated) end
    if #state.pendingDrafts >= pendingDraftLimit then
        local evicted = table.remove(state.pendingDrafts, 1)
        pruneRetiredChat(timestamp)
        if timestamp < evicted.expires then rememberRetiredChat("w" .. evicted.key, evicted.message, evicted.expires) end
    end
    local draft = {
        name = name, key = key, message = message,
        expires = timestamp + chatEchoLifetime,
        session = session,
    }
    state.pendingDrafts[#state.pendingDrafts + 1] = draft
    return draft
end

if EventRegistry and type(EventRegistry.RegisterCallback) == "function" then
    manualPreSend = pcall(EventRegistry.RegisterCallback, EventRegistry, "ChatFrame.OnEditBoxPreSendText", function(_, edit)
        if addon.TrackQuickGreetingEcho then addon.TrackQuickGreetingEcho(edit) end
        local record = state.manualEdit
        if not record or not record.pending or record.detached or isSecret(edit) or record.edit ~= edit then return end
        local getActive = Draft.GetActiveReader()
        if not getActive then return end
        local ok, message = pcall(function()
            if not Draft.Owns(record, getActive, matchesManualTarget) then return end
            local text = cleanString(edit:GetText())
            if not text or not text:find("%S") then return end
            local substitute = ChatFrameUtil and ChatFrameUtil.SubstituteChatMessageBeforeSend
            if substitute then return cleanString(substitute(text)) end
            return text
        end)
        if state.manualEdit ~= record then return end
        record.detached = true
        local timestamp = runtimeClock()
        local pending = record.pending
        local current = pendingFor(record.target, nil, timestamp)
        if current and current ~= pending then
            forgetManualDraft(record)
            return
        end
        local retired = retiredChatTexts("w" .. record.target, timestamp)
        if not ok or not message or not ownsGuild(record.guildKey)
            or (record.zone and currentZone() ~= record.zone) or (retired and retired[message]) then
            forgetManualDraft(record)
            return
        end
        -- The client can close or reuse this edit box before the outgoing echo.
        for _, draft in ipairs(state.pendingDrafts) do
            if draft == pending then
                pending.message, pending.expires = message, timestamp + chatEchoLifetime
                break
            end
        end
    end, state)
end

local function availableInScope(candidate, timestamp, scope)
    local key = candidate.key
    local pending = pendingFor(key, nil, timestamp)
    local retired = key and retiredChatTexts("w" .. key, timestamp)
    if retired and retired[state.model:Render(candidate.name, state.guild)] then return false end
    return not pending and state.candidateScope == scope and freshInScope(scope, key, timestamp)
        and not state.session:IsSkipped(key, timestamp)
end

local function isAvailable(candidate)
    local scope = state.candidateScope
    if not candidateScopeMatches() or state.candidateScope ~= scope then return false end
    return availableInScope(candidate, runtimeClock(), scope)
end

local function candidateRowStatus(candidate, elapsed, scope)
    if not scope or state.candidateScope ~= scope or not freshInScope(scope, candidate.key, elapsed) then
        return L("Нужен свежий поиск")
    end
    if state.session:IsSkipped(candidate.key, elapsed) then return L("Пропущен") end
    return ""
end

local function playerKeys()
    local fullName, realm
    if UnitFullName then fullName, realm = UnitFullName("player") end
    fullName, realm = cleanString(fullName), cleanString(realm)
    if not fullName then return end
    return Model.NameKey(fullName), realm and realm ~= "" and Model.NameKey(fullName .. "-" .. realm)
end

local function paintPreview(control, message, reason, revision)
    if state.refreshRevision ~= revision then return false end
    local locale = message and panel.announcementLocale or nil
    if control.previewLocale ~= locale then
        control.previewLocale = locale
        Locale.Font(control, panel.workspace and 16 or 14, locale)
        if state.refreshRevision ~= revision then return false end
    end
    control:SetText(message or reason or "")
    if state.refreshRevision ~= revision then return false end
    control:SetTextColor(message and 0.92 or 1, message and 0.87 or 0.37, message and 0.73 or 0.37)
    return state.refreshRevision == revision
end

local function paintBlockedContacts()
    if not panel.blockedView:IsShown() then return end
    local model = state.model
    local names = model:GetBlockedContacts()
    if state.model ~= model then return end
    local rows = panel.blockedRows
    local pages = math.max(1, math.ceil(#names / #rows))
    state.blockedPage = math.min(state.blockedPage or 1, pages)
    local first = (state.blockedPage - 1) * #rows
    panel.blockedEmpty:SetShown(#names == 0)
    panel.blockedPages:SetText(state.blockedPage .. " / " .. pages)
    panel.blockedPrevious:SetEnabled(state.blockedPage > 1)
    panel.blockedNext:SetEnabled(state.blockedPage < pages)
    for index, row in ipairs(rows) do
        local name = names[first + index]
        row.remove.target = name
        row.name:SetText(name or "")
        row:SetShown(name ~= nil)
    end
end

local function refresh()
    if not panel or not state.model then return end
    local revision = (state.refreshRevision or 0) + 1
    state.refreshRevision = revision
    local isCandidate = state.tab == "candidates"
    if isCandidate then state.manualDraftReleased = nil end
    local timestamp, elapsed = now(), runtimeClock()
    local list = isCandidate and state.model:GetCandidates(timestamp, elapsed) or state.model:GetReplies(timestamp, elapsed)
    if state.refreshRevision ~= revision then return end
    if not isCandidate then state.displayedReplyCount = #list end
    local columns = isCandidate and candidateColumns or 1
    local pageSize = detailCapacity(panel, isCandidate) * columns
    if panel.displayedDetailTab == state.tab
        and (panel.displayedPageSize ~= pageSize or (not isCandidate and state.selection ~= nil)) then
        local anchor = (state.page - 1) * panel.displayedPageSize + 1
        for index, entry in ipairs(list) do
            if entry.name == state.selection then anchor = index break end
        end
        state.page = math.floor((anchor - 1) / pageSize) + 1
    end
    panel.displayedDetailTab, panel.displayedPageSize = state.tab, pageSize
    if panel.detailsView:IsShown() then
        for index = #panel.rows + 1, math.min(pageSize, #list) do panel.addDetailRow(index) end
    end
    local pages = math.max(1, math.ceil(#list / pageSize))
    state.page = math.min(state.page, pages)
    local first = (state.page - 1) * pageSize + 1
    local last = math.min(first + pageSize - 1, #list)
    resizePanel(math.ceil((last - first + 1) / columns), isCandidate)
    if state.refreshRevision ~= revision then return end
    local selected
    for index = first, last do
        local entry = list[index]
        if entry.name == state.selection then selected = entry break end
    end
    if not selected then
        selected = list[first]
        state.selection = selected and selected.name
    end

    panel.pages:SetText(("%d / %d"):format(state.page, pages))
    panel.previous:SetEnabled(state.page > 1)
    panel.next:SetEnabled(state.page < pages)
    local manualSearch = state.guild ~= nil and not state.session.running and state.search == nil
    panel.search:SetEnabled(manualSearch)
    panel.nativeWho:SetEnabled(manualSearch)
    panel.import:SetEnabled(manualSearch)
    panel.search:SetShown(isCandidate)
    panel.nativeWho:SetShown(isCandidate)
    panel.import:SetShown(isCandidate)
    local nextRange = state.scan and candidateScopeMatches() and state.scan:Next()
    panel.search:SetText(nextRange and (L("Далее %d–%d")):format(nextRange.low, nextRange.high) or L("Поиск /who"))
    panel.empty:SetShown(#list == 0)
    if isCandidate then
        panel.empty:SetText(state.candidateScope and L("Нет кандидатов, которым можно написать.")
            or L("Нажми «Поиск /who», чтобы найти игроков без гильдии."))
    else
        panel.empty:SetText(L("Согласия от тех, кому ты написал, появятся здесь."))
    end
    panel.status:SetText(state.status or "")
    panel.whisperNotice:SetText(state.status or "")

    local iconAppearance = {}
    local listWidth = panel.workspace and panel.workspace.contentWidth - 36 or detailListWidth
    local cellWidth = (listWidth - candidateColumnGap) / candidateColumns
    local rowHeight = detailRowHeight + (panel.workspace and 2 or 0)
    local rowStep = detailRowStep + (panel.workspace and 2 or 0)
    local scope = isCandidate and candidateScopeMatches() and state.candidateScope
    for index, row in ipairs(panel.rows) do
        local entry = index <= pageSize and list[first + index - 1] or nil
        local character = entry and (isCandidate and entry or entry.character)
        local layout = isCandidate and "candidate" or (character and "replyCharacter" or "reply")
        local status = entry and isCandidate and candidateRowStatus(entry, elapsed, scope) or ""
        local previous = row.entry
        local previousCharacter = previous and (row.layout == "candidate" and previous or previous.character)
        if previous and (not entry or previous.name ~= entry.name or row.layout ~= layout
            or row.candidateStatus ~= status or previous.message ~= entry.message or previous.source ~= entry.source
            or (previousCharacter and previousCharacter.level) ~= (character and character.level)
            or (previousCharacter and previousCharacter.class) ~= (character and character.class)) then
            row.hideTooltip(row)
        end
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            local line = math.ceil(index / columns)
            if row.layout ~= layout or row.listWidth ~= listWidth then
                row.layout, row.listWidth = layout, listWidth
                local column = (index - 1) % columns
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 18 + column * (cellWidth + candidateColumnGap),
                    -detailListTop - (line - 1) * rowStep)
                row:SetSize(isCandidate and cellWidth or listWidth, rowHeight)
                row.replyClass:SetShown(layout == "replyCharacter")
                row.replyLevel:SetShown(character ~= nil)
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", character and 51 or 10, 0)
                local nameWidth = panel.workspace and (character and 220 or 261) or (character and 145 or 177)
                row.label:SetWidth(isCandidate and cellWidth - 57 or nameWidth)
                row.detail:SetShown(not isCandidate)
                if not isCandidate then
                    local responseX = panel.workspace and (character and 401 or 283) or (character and 292 or 199)
                    row.replyClass:ClearAllPoints()
                    row.replyClass:SetPoint("LEFT", panel.workspace and 288 or 202, 0)
                    row.replyClass:SetWidth(panel.workspace and 104 or 86)
                    row.detail:ClearAllPoints()
                    row.detail:SetPoint("LEFT", responseX, 0)
                    row.detail:SetWidth(listWidth - responseX - 10)
                    row.detail:SetJustifyH(panel.workspace and "LEFT" or "RIGHT")
                end
            end
            local token = character and character.classFile
            if token and not iconAppearance[token] then
                local atlas, coords = Window.ClassIconAppearance(token)
                if state.refreshRevision ~= revision then return end
                iconAppearance[token] = { atlas, coords }
            end
            local icon = token and iconAppearance[token]
            Window.PaintClassIcon(row.classIcon, icon and icon[1], icon and icon[2])
            Window.RowTint(row.background, line, entry == selected)
            row.label:SetText(entry.name)
            row.candidateStatus = status
            if character then
                row.replyLevel:SetText(character.level and tostring(character.level) or "")
            end
            if not isCandidate then
                if character then row.replyClass:SetText(character.class or "") end
                local answer = entry.message or "ginv"
                row.detail:SetText(entry.source == "announcement" and (L("Общий · ") .. answer) or answer)
            end
            if row.candidateStatus ~= "" then
                row.label:SetTextColor(0.65, 0.62, 0.57)
            else
                row.label:SetTextColor(0.96, 0.93, 0.86)
            end
        else
            row.classIcon:Hide()
        end
    end

    local template = panel.template:GetText()
    local preview, err
    if isCandidate and selected then
        preview, err = state.model:Render(selected.name, state.guild or L(sampleGuild), template)
    end
    local changed = template ~= state.model:GetTemplate()
    local sampleMessage, sampleError = state.model:Render(L(sampleName), state.guild or L(sampleGuild), template)
    Locale.PaintTemplateSet(panel.whisperSet)
    if state.refreshRevision ~= revision then return end
    Locale.PaintTemplateSet(panel.announcementSet)
    if not paintPreview(panel.example, sampleMessage, sampleError, revision) then return end
    panel.length:SetText(sampleMessage and (L("%d / 255 байт")):format(#sampleMessage) or "")
    panel.saveWhisper:SetEnabled(not state.session.running and changed and sampleMessage ~= nil)
    panel.resetWhisper:SetEnabled(not state.session.running
        and (template ~= state.model:GetDefaultTemplate() or state.model:GetTemplate() ~= state.model:GetDefaultTemplate()))
    local publicText = panel.announcementTemplate:GetText()
    local publicSample, publicError = state.model:RenderAnnouncement(state.guild, publicText)
    if not paintPreview(panel.announcementPreview, publicSample, publicError, revision) then return end
    local publicSaved, publicDefault = state.model:GetAnnouncementTemplate(), state.model:GetDefaultAnnouncement()
    local replyChoice = state.model:GetAnnouncementReplyChoice()
    panel.announcementReplies:SetChecked(replyChoice == true
        or (replyChoice == nil and publicSample ~= nil and Model.AnnouncementRequestsPlus(publicSample)))
    panel.announcementRepliesAuto:SetEnabled(replyChoice ~= nil)
    panel.saveAnnouncement:SetEnabled(publicSample ~= nil and publicText ~= publicSaved)
    panel.resetAnnouncement:SetEnabled(publicText ~= publicDefault or publicSaved ~= publicDefault)
    panel.generalNotice:SetText(state.announcementNotice or "")
    panel.announcementLength:SetText(publicSample and L("%d / 255 байт"):format(#publicSample) or "")
    if isCandidate then
        if not paintPreview(panel.preview, selected and preview, selected and err, revision) then return end
    end
    panel.preview:SetShown(isCandidate and selected ~= nil)
    local directInvite = type(inviteAPI()) == "function"
    local inviteText = L("Пригласить")
    if selected and selected.inviteAttempted then
        inviteText = selected.inviteAttemptUncertain and L("Инвайт не подтверждён") or L("Запрос отправлен")
    end
    panel.primary:SetText(isCandidate and L("Подготовить личку")
        or (forever and L("Выделить команду") or (directInvite and inviteText or L("Подготовить инвайт"))))
    panel.primary:SetEnabled(state.guild ~= nil and selected ~= nil and
        ((not isCandidate and (forever or not selected.inviteAttempted))
            or (isCandidate and not state.session.running and isAvailable(selected) and preview ~= nil and not changed)))
    panel.finish:SetText(isCandidate and L("Пропустить") or L("Закрыть отклик"))
    panel.finish:SetEnabled(selected ~= nil and (not isCandidate or isAvailable(selected)))
    panel.primary:SetShown(selected ~= nil)
    panel.finish:SetShown(selected ~= nil)
    panel.blockContact.target = selected and selected.name
    panel.blockContact:SetShown(selected ~= nil and state.guild ~= nil)
    local command = not isCandidate and selected and not directInvite and ("/ginvite " .. selected.name) or ""
    if panel.command:GetText() ~= command then panel.command:SetText(command) end
    panel.command:SetShown(command ~= "")
    panel.status:SetWidth(panel.workspace and panel:GetWidth() - (command ~= "" and 175 or 36)
        or (command ~= "" and 257 or detailListWidth))
    paintBlockedContacts()
    if paintSession then paintSession() end
end

local function setTab(tab)
    state.tab, state.page, state.selection = tab, 1, nil
    refresh()
end

local function acceptResults(rows, total, additional, returned, scope)
    local model, session, guildKey = state.model, state.session, state.guildKey
    local elapsed, timestamp = runtimeClock(), now()
    if not ownsGuild(guildKey) or state.model ~= model or state.session ~= session then return end
    model:SetCandidates(rows, scope.low, scope.high)
    if not ownsGuild(guildKey) or state.model ~= model or state.session ~= session then return end
    state.candidatesAt = elapsed
    state.candidateScope = scope
    if state.tab == "candidates" then state.selection, state.page = nil, 1 end
    local candidates = model:GetCandidates(timestamp, elapsed)
    if state.model ~= model or state.session ~= session or state.candidateScope ~= scope then return end
    local draft = state.manualEdit
    if draft and draft.target then
        local eligible
        for _, candidate in ipairs(candidates) do
            if candidate.key == draft.target then eligible = true break end
        end
        -- A fresh result can revoke an already staged recruiting target.
        if not eligible and state.manualEdit == draft and state.candidateScope == scope then
            local getActive = Draft.GetActiveReader()
            local read, active
            if getActive and draft.pending and not draft.detached then read, active = pcall(getActive) end
            if state.manualEdit == draft and state.candidateScope == scope then
                -- A live unsent draft cannot authenticate a later manual send, even if its text is restored.
                if read and not isSecret(active) and active == draft.edit and not draft.detached then
                    forgetManualDraft(draft)
                end
                cancelManualEdit()
            end
        end
    end
    if state.model ~= model or state.session ~= session or state.candidateScope ~= scope then return end
    local note = additional or ((total and total > #rows)
        and L(" Доступна часть выдачи WoW. Для остальных сузь поиск.") or ""
    )
    display((L("Без гильдии в списке: %d. В ответе WoW: %d.%s")):format(#candidates, returned or #rows, note))
    refresh()
end

local function importWho()
    if not syncGuild() then display(L("Для рекрутинга нужно состоять в гильдии.")) return end
    local model, session, guildKey = state.model, state.session, state.guildKey
    local request = state.navigation
    local function ownsImport()
        return ownsGuild(guildKey) and state.model == model and state.session == session
            and state.navigation == request and not session.running and not state.search
    end
    if session.running or state.search then return end
    local rows, failure, total, zone, observedAt, observedLow, observedHigh = WhoSearch:ImportLatest()
    if state.model ~= model or state.session ~= session or session.running or state.search then return end
    if rows then
        if isSecret(observedAt) or type(observedAt) ~= "number" or observedAt < 0
            or observedAt ~= observedAt or observedAt == math.huge then
            display(L("Не удалось проверить время штатного поиска Who."))
            return
        end
        local low, high, localZone = manualScope()
        if not low then display(L("Укажи диапазон уровней от 1 до 60.")) return end
        if localZone ~= (zone ~= nil) or (zone and zone ~= currentZone()) then
            display(L("Для этой зоны нужен свежий поиск через «Открыть Who»."))
            return
        end
        if isSecret(observedLow) or isSecret(observedHigh) or observedLow ~= low or observedHigh ~= high then
            display(L("Для этого диапазона уровней нужен свежий поиск через «Открыть Who»."))
            return
        end
        local timestamp, elapsed = now(), runtimeClock()
        if not ownsImport() then return end
        if state.countedNativeRows ~= rows then
            if not model:RecordScan(rows, timestamp, elapsed, ownsImport) then return end
            state.countedNativeRows = rows
        end
        state.scan = nil
        state.tab, state.page, state.selection = "candidates", 1, nil
        acceptResults(rows, total, nil, #rows, { low = low, high = high, zone = zone, observedAt = observedAt })
    else
        display(failure)
    end
end

local function actionSelection()
    local model, selected = state.model, state.selection
    local guild = syncGuild()
    if not guild then return end
    if state.model ~= model or state.selection ~= selected then
        display(L("Гильдия или выбранный игрок изменились. Выбери отклик заново."))
        refresh()
        return
    end
    return guild, selected
end

local function advanceCandidate()
    local pageSize = detailCapacity(panel, true) * candidateColumns
    local first = (state.page - 1) * pageSize + 1
    local candidates = state.model:GetCandidates(now(), runtimeClock())
    for offset = 0, #candidates - 1 do
        local index = (first + offset - 1) % #candidates + 1
        local candidate = candidates[index]
        if isAvailable(candidate) then
            state.selection = candidate.name
            state.page = math.ceil(index / pageSize)
            return
        end
    end
end

local function zoneSuffix()
    local zone = currentZone()
    if zone and zone ~= "" and not zone:find('[%c"]') and WHO_TAG_ZONE then
        return " " .. WHO_TAG_ZONE .. '"' .. zone .. '"', zone
    end
end

local function clearCandidates()
    state.scan, state.candidatesAt, state.selection, state.page = nil, nil, nil, 1
    state.candidateScope = nil
    state.model:SetCandidates({})
end

local function changeLocation()
    if not state.session then return end
    if state.manualEdit and state.manualEdit.zone then cancelManualEdit() end
    if state.session.running then state.locationReadyAt = runtimeClock() + locationSettleSeconds end
    if state.search and state.search.zone then state.search.cancelled = true end
    if state.candidateScope and state.candidateScope.zone then
        clearCandidates()
    end
    refresh()
end

local function levelFilter(low, high, suffix)
    return ("%d-%d"):format(low, high) .. suffix
end

local function searchCriteria(automated, alert)
    local guild = syncGuild()
    if not guild then display(L("Для рекрутинга нужно состоять в гильдии."), alert) refresh() return end
    local model, session, guildKey = state.model, state.session, state.guildKey
    local options = automated and session.options
    local low, high, localZone
    if options then low, high, localZone = options.minimum, options.maximum, options.localZone
    else low, high, localZone = manualScope() end
    local suffix, zone = "", nil
    if localZone then suffix, zone = zoneSuffix() end
    if not ownsGuild(guildKey) or state.model ~= model or state.session ~= session then return end
    if not low then
        display(L("Укажи диапазон уровней от 1 до 60."), alert)
        return
    end
    if not suffix then
        display(L("Текущая зона недоступна. Попробуй поиск по всему миру."), alert)
        return
    end
    return levelFilter(low, high, suffix), guild, low, high, localZone, suffix, zone
end

local function stopSession(message)
    local session, model, settings, search = state.session, state.model, state.settings, state.search
    if session.running then model:RecordSessionStop(now()) end
    settings.recruitmentActive = false
    session:SetRunning(false)
    if search and search.automatic and search.owner == session then search.cancelled = true end
    if state.session ~= session then return end
    setInputActive(false)
    if state.session ~= session then return end
    display(message)
    refresh()
end

local function searchFailure(message, automated)
    if automated then
        local session = state.session
        session.searchFailures = (session.searchFailures or 0) + 1
        local wait = session.searchFailures < 3 and 12 or math.min(60, session.searchFailures * 12)
        session.retryAt = runtimeClock() + wait
        message = (L("Поиск повторится через %d сек. %s")):format(wait, message)
    end
    display(message)
end

local function openNativeWho()
    local request = state.navigation
    local filter, _, _, _, _, _, zone = searchCriteria()
    if not filter or state.navigation ~= request or state.session.running or state.search then return end
    local session, guildKey = state.session, state.guildKey
    local ok, err = WhoSearch:OpenNative(filter, zone)
    if not ownsGuild(guildKey) or state.navigation ~= request
        or state.session ~= session or session.running or state.search then return end
    if not ok then display(err) return end
    clearCandidates()
    refresh()
    if state.navigation ~= request or state.session ~= session or session.running or state.search then return end
    display(L("Нажми Search или Enter в штатном Who. Затем вернись сюда и нажми «Импорт Who»."))
    if state.navigation == request and not panel.workspace then panel:Hide() end
end

local function search(automated)
    if state.search then return end
    automated = automated == true
    local session = state.session
    if automated ~= session.running then return end
    local filter, _, low, high, localZone, suffix, zone = searchCriteria(automated)
    if state.session ~= session or automated ~= session.running or state.search then return end
    if not filter then
        if automated then searchFailure(state.status or L("Фильтр /who недоступен."), true) end
        return
    end
    local scan = state.scan
    if not scan or not scan:Matches(filter) then scan = Scan.New(filter, low, high, suffix) end
    if not scan then searchFailure(L("Фильтр /who недоступен."), automated) return end
    state.scan = scan
    if not scan:Next() then scan:Restart() end
    local range = scan:Next()
    local model, guildKey = state.model, state.guildKey
    local ticket = { automatic = automated, owner = state.session, zone = zone }
    state.search = ticket
    local started, err = WhoSearch:Search(range.query, function(rows, failure, total, observedAt)
        local current = syncGuild()
        if state.search ~= ticket then return end
        if ticket.cancelled or state.session ~= ticket.owner then state.search = nil refresh() return end
        if not current then
            state.search = nil
            if automated then searchFailure(L("Гильдия временно недоступна."), true)
            else display(L("Не удалось проверить гильдию. Запусти поиск ещё раз.")) end
            refresh()
            return
        end
        local elapsed, timestamp = runtimeClock(), now()
        local location = zone and currentZone()
        local sameGuild = ownsGuild(guildKey)
        if state.search ~= ticket then return end
        if ticket.cancelled or state.session ~= ticket.owner or not sameGuild then state.search = nil refresh() return end
        if zone and location ~= zone then
            state.search = nil
            clearCandidates()
            refresh()
            return
        end
        if rows then
            if isSecret(observedAt) or (observedAt ~= nil and (type(observedAt) ~= "number"
                or not (observedAt >= 0 and observedAt <= elapsed and elapsed - observedAt < candidateLifetime))) then
                state.search = nil
                searchFailure(L("Список кандидатов устарел. Обнови поиск /who."), automated)
                refresh()
                return
            end
            local function ownsResult()
                return (not zone or currentZone() == zone) and ownsGuild(guildKey) and state.search == ticket
                    and not ticket.cancelled and state.model == model and state.session == ticket.owner and state.scan == scan
                    and scan:Next() == range
            end
            local current
            local candidates, note = scan:Accept(range, rows, total, observedAt or elapsed, function(_, key)
                return not ticket.owner:IsSkipped(key, elapsed) and model:CanContactKey(key, timestamp, elapsed)
            end, function(keys)
                -- Count the already validated rows before the scanner commits the next partition.
                if keys then current = model:RecordScanKeys(keys, timestamp, elapsed, ownsResult) == true
                else current = ownsResult() end
                return current
            end)
            if state.search ~= ticket then return end
            if current == nil then current = ownsResult() end
            if state.search ~= ticket then return end
            state.search = nil
            if not current then refresh() return end
            if candidates then
                ticket.owner.searchFailures, ticket.owner.retryAt = nil, nil
                ticket.owner:RecordSearch()
                if state.model == model and state.session == ticket.owner and state.scan == scan then
                    acceptResults(candidates, nil, note, #rows, { low = low, high = high, zone = zone })
                end
            else
                searchFailure(note, automated)
            end
        else
            state.search = nil
            searchFailure((failure or L("Поиск не завершился.")) .. L(" Штатный Who доступен в «Подробностях»."), automated)
        end
        refresh()
    end, automated, zone)
    if state.model ~= model or state.session ~= ticket.owner then return end
    if started then
        if not automated then
            state.settings.minimum, state.settings.maximum, state.settings.localZone = low, high, localZone
            panel.minimum:ClearFocus()
            panel.maximum:ClearFocus()
            setTab("candidates")
        end
        if state.search == ticket then display(L("Ждём ответ /who…")) end
    elseif state.search == ticket then
        state.search = nil
        searchFailure((err or L("Поиск недоступен.")) .. L(" Штатный Who доступен в «Подробностях»."), automated)
    end
    refresh()
end

local function prepare()
    local guild, name = actionSelection()
    if not guild or not name then refresh() return end
    local guildKey = state.guildKey
    local model, session, tab, scope = state.model, state.session, state.tab, state.candidateScope
    local key = Model.NameKey(name)
    local function selectionIsCurrent()
        return state.model == model and state.session == session
            and state.selection == name and state.tab == tab and state.candidateScope == scope
            and not model:IsContactKeyBlocked(key)
    end
    local function stillSelected()
        return ownsGuild(guildKey) and selectionIsCurrent()
    end
    local open, active, chatReason = Draft.GetIdleChat()
    if not open then
        display(chatReason == "busy" and L("Сначала закрой текущий ввод в чате.")
            or L("Игровое поле чата недоступно."))
        return
    end

    if tab == "replies" then
        if hasInvitePermission() == false then
            display(L("У твоего ранга нет права приглашать в гильдию."))
            return
        end
        local text = "/ginvite " .. name
        if Draft.IsChatLocked() then return end
        if not stillSelected() then return end
        local ok, edit = pcall(open, nil, DEFAULT_CHAT_FRAME)
        local verified, kind = pcall(function()
            if not ok or isSecret(edit) or not edit then return end
            return cleanString(edit:GetChatType())
        end)
        if not stillSelected() then return end
        local record = { edit = edit, kind = kind, text = text, recipient = key, guildKey = guildKey }
        if not verified or not kind or not stageManualEdit(record, active, selectionIsCurrent) then
            if selectionIsCurrent() then display(L("Введи команду в игровом чате: /ginvite ") .. name) end
            return
        end
        if state.manualEdit ~= record or not stillSelected() then
            if state.manualEdit == record then cancelManualEdit() end
            return
        end
        display(L("Проверь имя и нажми Enter. После инвайта закрой отклик."))
        return
    end
    if session.running then return end
    if not key or not scope or not hasFreshCandidates(key) then
        display(L("Список кандидатов устарел. Обнови поиск /who."))
        refresh()
        return
    end
    if Draft.IsChatLocked() then
        display(L("Чат сейчас ограничен. Подготовь личку, когда ограничение снимется."))
        return
    end
    if panel.template:GetText() ~= model:GetTemplate() then
        display(L("Сначала сохрани изменённый шаблон."))
        return
    end
    local allowed, reason = model:CanContactKey(key, now(), runtimeClock())
    if not stillSelected() then return end
    if not allowed then display(reason) return end
    local expectedKey = key
    local pending = pendingFor(expectedKey, nil, runtimeClock())
    if pending then
        display(L("Подожди подтверждения предыдущей лички этому игроку."))
        return
    end
    local message, err = model:Render(name, guild)
    if not message then display(err) return end
    local retired = expectedKey and retiredChatTexts("w" .. expectedKey, runtimeClock())
    if retired and retired[message] then
        display(L("Ждём подтверждение такой же лички из предыдущей сессии."))
        return
    end

    -- The native whisper edit box carries the recipient separately from the text.
    -- A space in a Forever character name must never become part of the draft.
    if not stillSelected() then return end
    local ok, edit = pcall(open, nil, DEFAULT_CHAT_FRAME)
    local configured, recipientReady = pcall(function()
        if not ok or isSecret(edit) or not edit or not stillSelected() or active() ~= edit
            or not expectedKey or cleanString(edit:GetText()) ~= ""
            or Draft.IsChatLocked() or not selectionIsCurrent() then return false end
        edit:SetTellTarget(name)
        if Draft.IsChatLocked() or not selectionIsCurrent() then return false end
        edit:SetChatType("WHISPER")
        return true
    end)
    if not configured or not recipientReady then
        if selectionIsCurrent() then display(L("Игровой чат не подтвердил адресата.")) end
        return
    end
    local record = {
        edit = edit, kind = "WHISPER", text = message, target = expectedKey, guildKey = guildKey, zone = scope.zone,
    }
    if not stillSelected() then return end
    if not stageManualEdit(record, active, selectionIsCurrent) then
        if selectionIsCurrent() then display(L("Игровой чат не подтвердил адресата или текст.")) end
        return
    end
    if edit.UpdateHeader then pcall(edit.UpdateHeader, edit) end
    if state.manualEdit ~= record or not stillSelected() or (scope.zone and currentZone() ~= scope.zone) then
        if state.manualEdit == record then cancelManualEdit() end
        return
    end
    record.pending = rememberDraft(name, expectedKey, message, runtimeClock())
    record.pending.character = model:CandidateCharacter(name)
    display(manualPreSend and L("Проверь адресата и нажми Enter.")
        or L("Проверь адресата и нажми Enter. Чтобы отклик попал в очередь, отправь подготовленный текст."))
end

local function finish()
    local guild, name = actionSelection()
    if not guild or not name then return end
    if state.tab == "replies" then
        state.model:Dismiss(name, now(), runtimeClock())
        state.selection = nil
        display(L("Отклик закрыт."))
    else
        state.session:Skip(Model.NameKey(name), runtimeClock())
        display(L("Кандидат пропущен в этом проходе."))
        advanceCandidate()
    end
    refresh()
end

local function blockSelected(control)
    local target, tab = control.target, state.tab
    if not target or not panel.detailsView:IsShown() then return end
    local guild, name = actionSelection()
    if not guild or name ~= target then return end
    local model, guildKey = state.model, state.guildKey
    local timestamp, elapsed = now(), runtimeClock()
    local key = Model.NameKey(name)
    local function ownsTarget()
        return ownsSettings(model, guildKey) and control.target == target and state.selection == target
            and state.tab == tab and panel.detailsView:IsShown()
    end
    if not model:BlockContact(name, timestamp, elapsed, ownsTarget) then return end
    local draft = state.manualEdit
    if draft and (draft.recipient or draft.target) == key and draft.guildKey == guildKey then cancelManualEdit() end
    if state.model ~= model then return end
    if tab == "replies" and state.selection == target then panel.command:ClearFocus() end
    if state.model ~= model then return end
    if state.selection == target and state.tab == tab then state.selection = nil end
    display(L("%s добавлен в исключения."):format(name))
    refresh()
end

local function chatIsActive()
    local active = Draft.GetActiveReader()
    return active and not Draft.IsIdle(active)
end

local function whisperAPI()
    return (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
end

local function generalChannel()
    local read = C_ChatInfo and C_ChatInfo.GetGeneralChannelLocalID
    if type(read) ~= "function" then return end
    local ok, id = pcall(read)
    if ok and not isSecret(id) and type(id) == "number" and id >= 1 and id < math.huge and id % 1 == 0 then
        return id
    end
end

local function readyAnnouncementChannel(timestamp, elapsed)
    if state.publicSend or state.announcementInvalid or not state.session.running
        or type(whisperAPI()) ~= "function"
        or state.model:AnnouncementRemaining(timestamp, elapsed) ~= 0 then return end
    local channel = generalChannel()
    local retired = channel and retiredChatTexts("p" .. channel, elapsed)
    if retired and retired[state.model:RenderAnnouncement(state.guild)] then return end
    return channel
end

local function ownsRunningSession(session, guildKey)
    return ownsGuild(guildKey) and state.session == session and session.running
end

local function ownsChatSession(session, guildKey, model, elapsed)
    return state.guildKey == guildKey and state.session == session and state.model == model and session.running
        and (not state.locationReadyAt or elapsed >= state.locationReadyAt)
end

local function canSendRecruitmentChat(session, guildKey, model, elapsed)
    if Draft.IsChatLocked() or not ownsGuild(guildKey) or Draft.IsChatLocked() then return false end
    return ownsChatSession(session, guildKey, model, elapsed)
end

local function invokeChat(send, request, message, kind, target)
    local previous = state.chatInvocation
    state.chatInvocation = request
    local ok = pcall(send, message, kind, nil, target)
    state.chatInvocation = previous
    return ok
end

local function sendAnnouncement(channel)
    local session, guildKey, model = state.session, state.guildKey, state.model
    local timestamp, elapsed = now(), runtimeClock()
    if Draft.IsChatLocked() or readyAnnouncementChannel(timestamp, elapsed) ~= channel then return end
    if not ownsRunningSession(session, guildKey) then return end
    local send = whisperAPI()
    if type(send) ~= "function" then return end
    local template, choice = model:GetAnnouncementTemplate(), model:GetAnnouncementReplyChoice()
    local message, err = model:RenderAnnouncement(state.guild, template)
    if not message then
        state.announcementInvalid = true
        announcementNotice(err)
        return
    end
    -- Check General again after the guild and lock reads. The lookup can trigger
    -- guild or zone changes, so verify ownership before reserving the interval.
    if Draft.IsChatLocked() or generalChannel() ~= channel
        or not canSendRecruitmentChat(session, guildKey, model, elapsed)
        or generalChannel() ~= channel or not ownsGuild(guildKey)
        or not ownsChatSession(session, guildKey, model, elapsed) then return end
    if model:GetAnnouncementTemplate() ~= template or model:GetAnnouncementReplyChoice() ~= choice then return end
    if not model:ReserveAnnouncement(timestamp, elapsed) then return end

    local receipt = {
        message = message, channel = channel, model = model, guildKey = guildKey,
        expires = elapsed + chatEchoLifetime,
        acceptsShortReplies = choice == true or (choice == nil and Model.AnnouncementRequestsPlus(message)),
    }
    state.publicSend, state.lastUnconfirmedPost = receipt, receipt
    local ok = invokeChat(send, receipt, message, "CHANNEL", tostring(channel))
    if state.publicSend ~= receipt then return end
    if not ok then
        state.publicSend, state.lastUnconfirmedPost = nil, nil
        if state.model == receipt.model then
            announcementNotice(L("Клиент отклонил объявление."))
        end
        return
    end
    if state.model == receipt.model then announcementNotice(L("Ждём подтверждение общего чата…")) end
    C_Timer.After(chatConfirmationSeconds, function()
        if state.publicSend ~= receipt then return end
        state.publicSend = nil
        if state.model == receipt.model then
            announcementNotice(L("Чат не подтвердил объявление."))
        end
    end)
end

inviteAPI = function()
    if forever then return nil end
    return (C_GuildInfo and C_GuildInfo.Invite) or GuildInvite
end

local function pauseWhispers(session, message, elapsed)
    elapsed = elapsed or runtimeClock()
    if state.session ~= session or not session.running then return end
    session.whisperRetryAt = elapsed + 15
    display(message)
end

local function sendWhisper(name)
    local session, guildKey = state.session, state.guildKey
    local model, guild, scope = state.model, state.guild, state.candidateScope
    local timestamp, elapsed, key = now(), runtimeClock(), Model.NameKey(name)
    if not key or Draft.IsChatLocked() or not hasFreshCandidates(key) or not ownsRunningSession(session, guildKey)
        or state.candidateScope ~= scope then return end
    local send = whisperAPI()
    if type(send) ~= "function" then pauseWhispers(session, L("Отправка личек временно недоступна.")) return end
    local message, err = model:Render(name, guild)
    if not message then
        session:Skip(key, elapsed)
        display(err)
        return
    end
    local function ownsWhisper()
        return ownsChatSession(session, guildKey, model, elapsed) and state.candidateScope == scope
    end
    local attempt, reason = model:BeginWhisper(name, timestamp, elapsed, nil, ownsWhisper)
    if (scope.zone and currentZone() ~= scope.zone) or not canSendRecruitmentChat(session, guildKey, model, elapsed)
        or state.candidateScope ~= scope or (attempt and (attempt.key ~= key or model:IsContactKeyBlocked(key))) then
        if attempt then model:ResolveWhisper(attempt, false) end
        return
    end
    if not attempt then display(reason) return end
    local draft = rememberDraft(name, attempt.key, message, elapsed, session)
    draft.attempt, draft.model = attempt, model
    state.outbound = draft
    state.lastWhisperAt = elapsed
    session:RecordContactAttempt()
    local ok = invokeChat(send, draft, message, "WHISPER", name)
    if state.outbound ~= draft then return end -- The acknowledgement can be synchronous.
    if not ok then
        state.outbound = nil
        pauseWhispers(draft.session, L("Клиент отклонил личку. Рекрутинг продолжится после паузы."))
        return
    end
    C_Timer.After(chatConfirmationSeconds, function()
        if state.outbound ~= draft then return end
        state.outbound = nil
        pauseWhispers(draft.session, L("Клиент не подтвердил личку. Этому игроку повторно не пишем."))
    end)
    if state.session == draft.session and state.session.running then display(L("Ждём подтверждение лички…")) end
end

local function sendInvite(name)
    local token = { model = state.model, session = state.session }
    local guildKey, key = state.guildKey, Model.NameKey(name)
    local invite = inviteAPI()
    if not ownsGuild(guildKey) or state.model ~= token.model or state.session ~= token.session
        or token.model:IsContactKeyBlocked(key) then return end
    local previous = state.invokingInvite
    state.invokingInvite = token
    local ok = pcall(invite, name)
    state.invokingInvite = previous
    if token.blocked then return end
    local elapsed = runtimeClock()
    token.model:RecordInviteAttempt(name, not ok)
    if state.model ~= token.model or state.session ~= token.session then return end
    if not ok then
        state.inviteRetryAt = elapsed + 30
        display(L("Клиент не подтвердил приглашение. Отклик остался в «Ответах»."))
        return
    end
    state.inviteAt = elapsed
    display(L("Запрос приглашения для ") .. name .. ".")
end

local function primaryAction()
    if forever and state.tab == "replies" then
        local guild, name = actionSelection()
        if not guild or not name then return end
        local model, guildKey = state.model, state.guildKey
        local key = Model.NameKey(name)
        if hasInvitePermission() == false then
            display(L("У твоего ранга нет права приглашать в гильдию."))
            return
        end
        local replies = model:GetReplies(now(), runtimeClock())
        if not ownsGuild(guildKey) or state.model ~= model or state.selection ~= name or state.tab ~= "replies"
            or model:IsContactKeyBlocked(key) then return end
        for _, entry in ipairs(replies) do
            if entry.name == name then
                panel.command:SetText("/ginvite " .. name)
                if state.model ~= model or state.selection ~= name or model:IsContactKeyBlocked(key) then return end
                panel.command:SetFocus()
                panel.command:HighlightText()
                display(L("Скопируй Ctrl+C. Нажми Esc, открой чат, вставь Ctrl+V и отправь Enter."))
                return
            end
        end
        refresh()
        return
    end
    if state.tab ~= "replies" or type(inviteAPI()) ~= "function" then prepare() return end
    local guild, name = actionSelection()
    if not guild or not name then return end
    local model, guildKey = state.model, state.guildKey
    local key = Model.NameKey(name)
    if hasInvitePermission() ~= true then
        display(L("У твоего ранга нет права приглашать в гильдию."))
        return
    end
    if combatLocked() then display(L("Приглашение доступно после боя.")) return end
    local replies = model:GetReplies(now(), runtimeClock())
    if not ownsGuild(guildKey) or state.model ~= model or state.selection ~= name or state.tab ~= "replies"
        or model:IsContactKeyBlocked(key) then return end
    for _, reply in ipairs(replies) do
        if reply.name == name and not reply.inviteAttempted then
            sendInvite(reply.name)
            refresh()
            return
        end
    end
end

local function focusedInput()
    for _, editor in ipairs(panel.settingsEditors) do
        if editor.HasFocus and editor:HasFocus() then return true end
    end
    if panel.command:HasFocus() then return true end
    if forever and compact and compact.command:HasFocus() then return true end
    local focused = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    return isSecret(focused) or focused ~= nil
end

closeCompactCommand = function()
    if not compact or type(compact.commandReply) ~= "string" then return end
    local generation = compact.commandGeneration
    compact.commandReply, compact.commandModel = nil, nil
    compact.command:ClearFocus()
    if compact.commandGeneration ~= generation then return end
    compact.command:SetText("")
    if compact.commandGeneration ~= generation then return end
    compact.command:Hide()
    if compact.commandGeneration ~= generation then return end
    compact.summary:Show()
    if compact.commandGeneration == generation then compact.summaryButton:Show() end
end

local function sessionView(firstSearch)
    local timestamp = now()
    local elapsed = runtimeClock()
    local session = state.session
    local options = session.options or {}
    local scope = state.candidateScope
    local scopeMatches
    if session.running then
        local suffix, zone = "", nil
        if options.localZone then suffix, zone = zoneSuffix() end
        scopeMatches = scope and scope.zone == zone and suffix and state.scan
            and state.scan:Matches(levelFilter(options.minimum, options.maximum, suffix))
    else
        scopeMatches = candidateScopeMatches()
    end
    local candidates = scopeMatches and state.candidateScope == scope and state.model:GetCandidates(timestamp, elapsed) or {}
    local playerKey, playerRealmKey = playerKeys()
    local picked, availableCount
    availableCount = 0
    for _, candidate in ipairs(candidates) do
        if candidate.key ~= playerKey and candidate.key ~= playerRealmKey and availableInScope(candidate, elapsed, scope) then
            availableCount = availableCount + 1
            if not picked then picked = candidate.name end
        end
    end

    local instanceKind = IsInInstance and cleanString(select(2, IsInInstance()))
    local cooldown = WhoSearch.CooldownRemaining and WhoSearch:CooldownRemaining() or 0
    local invite
    if not firstSearch and options.inviteOnReply and hasInvitePermission() == true
        and type(inviteAPI()) == "function"
        and (not state.inviteRetryAt or elapsed >= state.inviteRetryAt)
        and (not state.inviteAt or elapsed - state.inviteAt >= 5) then
        invite = state.model:NextInviteName(timestamp, automaticInviteLifetime, elapsed)
    end
    local action, data = state.session:Next({
        candidate = picked,
        now = timestamp,
        searchCooldown = math.max(cooldown, math.ceil((session.retryAt or elapsed) - elapsed)),
        whoWindowOpen = WhoSearch.IsWindowOpen and WhoSearch:IsWindowOpen(),
        searchPending = state.search ~= nil,
        contactPending = state.outbound ~= nil,
        invite = invite,
        announcementChannel = readyAnnouncementChannel(timestamp, elapsed),
        perRound = options.perRound,
        delay = options.delay,
        lastContactAt = state.lastWhisperAt,
        pacingNow = elapsed,
        contactBackoff = session.whisperRetryAt and math.ceil(session.whisperRetryAt - elapsed),
        chatActive = chatIsActive() or focusedInput(),
        chatLocked = Draft.IsChatLocked(),
        locationChanging = state.locationReadyAt and elapsed < state.locationReadyAt,
        inCombat = combatLocked(),
        inPvP = instanceKind == "pvp" or instanceKind == "arena",
    })
    return action, data, availableCount
end

local function actionLabel(action, data, L)
    if action == "search" then
        local range = state.scan and state.scan:Next()
        return range and (L("Поиск %d–%d")):format(range.low, range.high) or L("Поиск игроков")
    end
    if action == "whisper" then return L("Личка: ") .. (Model.DisplayName(data) or data) end
    if action == "invite" then return L("Приглашение: ") .. (Model.DisplayName(data) or data) end
    if action == "announce" then return L("Готово объявление в общий чат") end
    if action == "waiting" then return L("Ждём ответ /who…") end
    if action == "confirming" then return L("Ждём подтверждение лички…") end
    if action == "whoWindow" then return L("Закрой окно поиска группы") end
    if action == "searchCooldown" then
        return (state.session.searchFailures and L("Повтор поиска через %d сек.") or L("Следующий поиск через %d сек.")):format(data)
    end
    if action == "contactCooldown" then return (L("Следующая личка через %d сек.")):format(data) end
    if action == "chat" then return L("Ждём завершения ввода текста") end
    if action == "chatLocked" then return L("Клиент временно ограничил отправку сообщений") end
    if action == "combat" then return L("Следующий поиск /who доступен после боя") end
    if action == "pvp" then return L("Сессия на паузе на арене или поле боя") end
    if action == "locationChanging" then return L("Ждём загрузки новой локации") end
    return L("Рекрутинг остановлен")
end

local function paintSessionToggle(control, running, available)
    local changed = control.stopping ~= running
    control.stopping = running
    control:SetText(Locale.PreviewText(running and "Стоп" or "Старт"))
    control:SetEnabled(available)
    if changed then tintButton(control, false) end
end

paintSession = function(compactOnly, replyCount)
    local L = Locale.PreviewText
    if not panel or not state.session then return end
    local action, data, available = sessionView()
    local session = state.session
    local timestamp, elapsed = now(), runtimeClock()
    local stats = state.model:GetStatistics(timestamp, elapsed)
    local inviteFloor = addon.GetPersonalGuildInviteFloor and addon.GetPersonalGuildInviteFloor(state.guildKey)
    local inviteTargets = addon.GetPersonalGuildInviteTargets and addon.GetPersonalGuildInviteTargets(state.guildKey)
    local inviteTotal = stats and tostring(state.model:GetGuildInviteTotal(stats, inviteFloor, inviteTargets)) or "—"
    local whisperTotal = stats and stats.whispers + stats.recoveredWhispers or 0
    replyCount = replyCount or state.model:GetReplyCount(timestamp, elapsed)
    local labelText = state.guild and actionLabel(action, data, L) or L("Ты пока не состоишь в гильдии")
    panel.sessionStatus:SetText(labelText)
    panel.sessionDot:SetColorTexture(0.40, session.running and 0.85 or 0.49,
        session.running and 0.68 or 0.55, 1)
    panel.sessionMetrics[1]:SetText(L(sessionMetricFormats[1]):format(available))
    panel.sessionMetrics[2]:SetText(L(sessionMetricFormats[2]):format(session.sent))
    panel.sessionMetrics[3]:SetText(L(sessionMetricFormats[3]):format(session.searched))
    paintSessionToggle(panel.sessionToggle, session.running, state.guild ~= nil)
    panel.navigation.replies:SetText((L("Ответы (%d)")):format(replyCount))
    if not compactOnly and panel:IsShown() and panel.statisticsView:IsShown() then
        local journal, held, uncertain, confirmed = state.model:GetJournalCounts(timestamp, elapsed)
        local unique, scanned = stats and stats.uniqueScanned or 0, stats and stats.scanned or 0
        local docked = panel.workspace
        local values = {
            docked and whisperTotal or ("%d / %d"):format(session.sent, whisperTotal),
            docked and inviteTotal or ("%d / %s"):format(session.invited, inviteTotal),
            stats and stats.searches or "—", docked and unique or ("%d / %d"):format(unique, scanned),
            journal, confirmed, held, uncertain,
        }
        for index, value in ipairs(values) do panel.statValues[index]:SetText(tostring(value)) end
        if docked then
            panel.statSession[1]:SetText(tostring(session.sent))
            panel.statSession[2]:SetText(tostring(session.invited))
            panel.statScanned:SetText(tostring(scanned))
            local share = journal > 0 and math.min(1, held / journal) or 0
            panel.cooldownTrack:SetShown(journal > 0)
            panel.cooldownFill:SetShown(share > 0)
            if share > 0 then panel.cooldownFill:SetWidth(math.max(1, panel.cooldownWidth * share)) end
        end
        local since = stats and formatSavedTime(stats.startedAt, "%d.%m.%Y")
        panel.statFootnote:SetText(since and (L("Личный учёт с %s.")):format(since) or "")
        panel.statRecovery:SetText(stats and stats.recoveredWhispers > 0
            and (L("Из прежней базы восстановлено: %d личек минимум.")):format(stats.recoveredWhispers)
            or (not docked and L("История до начала учёта может быть неполной.")) or "")
    end
    local remaining = state.model:AnnouncementRemaining(timestamp, elapsed)
    if not state.model:IsAnnouncementEnabled() then
        panel.announcementCountdown:SetText(L("Объявления выключены"))
    elseif state.announcementInvalid then
        panel.announcementCountdown:SetText(L("Текст объявления требует правки"))
    elseif not session.running then
        if remaining and remaining > 0 then
            panel.announcementCountdown:SetText((L("До следующего объявления %02d:%02d")):format(math.floor(remaining / 60), remaining % 60))
        else
            panel.announcementCountdown:SetText(L("Объявление готово к отправке по «Старту»"))
        end
    elseif not remaining or type(whisperAPI()) ~= "function" then
        panel.announcementCountdown:SetText(L("Клиент ещё загружает API рекрутинга."))
    elseif remaining > 0 then
        panel.announcementCountdown:SetText((L("Следующее объявление через %02d:%02d")):format(math.floor(remaining / 60), remaining % 60))
    elseif state.publicSend then
        panel.announcementCountdown:SetText(L("Ждём завершения предыдущей публикации"))
    elseif not generalChannel() then
        panel.announcementCountdown:SetText(L("Ждём доступный канал «Общий»"))
    elseif not readyAnnouncementChannel(timestamp, elapsed) then
        panel.announcementCountdown:SetText(L("Ждём подтверждения прежнего объявления"))
    else
        panel.announcementCountdown:SetText(L("Объявление ждёт игрового ввода"))
    end
    local minutes = state.model:GetAnnouncementInterval()
    panel.openGeneral:SetText(state.model:IsAnnouncementEnabled() and L("Общий чат · %d мин"):format(minutes) or L("Общий чат · выкл."))
    if panel.generalView:IsShown() then
        local lastAttempt, lastConfirmed = state.settings.lastAnnouncementAt, state.settings.lastConfirmedAnnouncementAt
        local confirmed = type(lastConfirmed) == "number" and type(lastAttempt) == "number" and lastConfirmed >= lastAttempt
        local stamp = formatSavedTime(confirmed and lastConfirmed or lastAttempt)
        panel.announcementHistory:SetText(stamp and ((confirmed and L("Последняя публикация ") or L("Последняя попытка ")) .. stamp) or "")
        for value, control in pairs(panel.announcementIntervals) do
            control.selected = value == minutes
            control:SetText(L("%d мин"):format(value))
            control:SetEnabled(state.model:IsAnnouncementEnabled())
            tintButton(control, false)
        end
    end
    if panel.editorsLocked ~= session.running then
        panel.editorsLocked = session.running
        for _, editor in ipairs(panel.settingsEditors) do
            if editor ~= panel.announcementTemplate then
                editor:EnableMouse(not session.running)
                if session.running then editor:ClearFocus() end
                local shade = session.running and 0.64 or 1
                editor:SetTextColor(shade, shade, shade)
            end
        end
        panel.zone:SetEnabled(not session.running)
        panel.autoInvite:SetEnabled(forever or not session.running)
    end
    if compact then
        local input = state.guild and session.running and compactInput[action]
        local activity
        if not state.guild then
            activity = L("Нет гильдии")
        elseif not session.running then
            activity = L("Остановлен")
        elseif action == "searchCooldown" then
            activity = (session.searchFailures and L("Повтор через %d с") or L("Поиск через %d с")):format(data)
        elseif action == "contactCooldown" then
            activity = (L("Личка через %d с")):format(data)
        else
            activity = L(input or compactStatus[action] or "Работает")
        end
        compact.detail:SetText(activity)
        compact.detail:SetTextColor(input and 0.99 or 0.74, input and 0.83 or 0.84, input and 0.54 or 0.87)
        compact.summary:SetText((L("Очередь %d · ЛС %d/%d")):format(available, session.sent, whisperTotal))
        compact.invites:SetText((L("Инвайты %d/%s")):format(session.invited, inviteTotal))
        compact.greet:SetEnabled(state.guild ~= nil)
        local replies, attention = compact.quickReplies, replyCount > 0
        replies:SetText((L("Ответы · %d")):format(replyCount))
        if replies.attention ~= attention then
            replies.attention = attention
            tintButton(replies, false)
        end
        compact.replyGlow:SetShown(attention and math.floor(elapsed * 2) % 2 == 0)
        if type(compact.commandReply) == "string" then
            local generation, name = compact.commandGeneration, compact.commandReply
            local stillPending
            if compact.commandModel == state.model and ownsGuild(state.guildKey) and hasInvitePermission() ~= false then
                for _, reply in ipairs(state.model:GetReplies(timestamp, elapsed)) do
                    if reply.name == name then stillPending = true break end
                end
            end
            if not stillPending and compact.commandGeneration == generation then closeCompactCommand() end
        end
        compact.dot:SetColorTexture(session.running and 0.31 or 0.44, session.running and 0.78 or 0.51,
            session.running and 0.60 or 0.56, 1)
        paintSessionToggle(compact.toggle, session.running, state.guild ~= nil)
        if mini and mini:IsShown() then
            if attention then mini:SetBackdropBorderColor(0.90, 0.66, 0.34, 1)
            elseif session.running then mini:SetBackdropBorderColor(0.37, 0.73, 0.60, 1)
            else mini:SetBackdropBorderColor(0.42, 0.40, 0.36, 1) end
        end
    end
end

local function toggleSession()
    if state.session and state.session.running then stopSession(L("Отправка и поиск остановлены.")) return end
    local model, previous = state.model, state.session
    if not syncGuild() then display(L("Рекрутинг доступен участникам гильдии."), true) return end
    if state.model ~= model then display(L("Гильдия изменилась. Проверь настройки и нажми «Старт» снова."), true) return end
    local filter, guild, low, high, localZone = searchCriteria(false, true)
    if not filter then return end
    local publicLocale = Locale.MessageLocale()
    local template = panel.template:GetText()
    local preview, err = state.model:Render(L(sampleName), guild, template)
    if not preview then display(err, true) return end
    local publicTemplate = panel.announcementTemplate:GetText()
    local announcementEnabled = state.model:IsAnnouncementEnabled()
    if announcementEnabled then
        local message, publicError = state.model:RenderAnnouncement(guild, publicTemplate)
        if not message then
            announcementNotice(publicError)
            display(L("Проверь текст объявления в настройках общего чата."), true)
            return
        end
    end
    local perRound, delay = Window.ReadDecimal(panel.perRound, 1), Window.ReadDecimal(panel.delay, 2)
    local validRound, validDelay = Session.Pacing(perRound, delay)
    if perRound ~= validRound or delay ~= validDelay then
        display(L("Укажи 1–5 личек за раунд и паузу 5–60 секунд."), true)
        return
    end
    local wantsInvites = panel.autoInvite:GetChecked() == true
    if not C_Timer or not C_Timer.After then
        display(L("Клиент ещё загружает API рекрутинга."), true)
        return
    end
    local timestamp, elapsed = now(), runtimeClock()
    if state.model ~= model or state.session ~= previous or Locale.MessageLocale() ~= publicLocale then return end
    if announcementEnabled then model:SetAnnouncementTemplate(publicTemplate) end
    state.announcementInvalid = nil
    model:SetTemplate(template)
    local settings = state.settings
    settings.minimum, settings.maximum, settings.localZone = low, high, localZone
    settings.perRound, settings.delay = perRound, delay
    settings.inviteOnReply = wantsInvites
    settings.recruitmentActive = true
    if state.search then state.search.cancelled = true end
    clearCandidates()
    local session = sessionFromSettings(settings, guild)
    state.session = session
    model:RecordSessionStart(timestamp)
    -- Disabled announcements are not committed when starting recruitment.
    loadSettings(not announcementEnabled and publicTemplate or nil, publicLocale)
    if state.session ~= session then return end
    local missingChannel = model:AnnouncementRemaining(timestamp, elapsed) == 0 and not generalChannel()
    if state.session ~= session then return end
    if missingChannel then
        announcementNotice(L("Канал «Общий» недоступен. Объявление ждёт подключения к каналу."))
        print(L("|cffffd100Рекрутер:|r канал «Общий» сейчас недоступен. Поиск игроков продолжится."))
    end
    setInputActive(true)
    if state.session ~= session then return end
    display(L("Рекрутинг запущен. Продолжай играть."))
    runNext(true)
    refresh()
end

local lastActionAt
runNext = function(firstSearch)
    local owner = state.session
    if not panel or not owner.running or not syncGuild() then return end
    if state.session ~= owner then changeLocation() return end
    local guildKey = state.guildKey
    if GameMenuFrame and GameMenuFrame:IsShown() then return end
    local timeNow = runtimeClock()
    if lastActionAt and timeNow - lastActionAt < 0.25 then return end
    local action, data = sessionView(firstSearch == true)
    if action ~= "search" and action ~= "whisper" and action ~= "invite" and action ~= "announce" then return end
    if not ownsRunningSession(owner, guildKey) then return end
    lastActionAt = timeNow
    if action == "search" then
        search(true)
    elseif action == "whisper" then
        sendWhisper(data)
    elseif action == "invite" then
        sendInvite(data)
    elseif action == "announce" then
        sendAnnouncement(data)
    end
    paintSession()
end

local keyboard
local heldKeys = {}
local fallbackBinding = "GUILDRECRUITFOREVER_NEXT"
local worldButtonKeys = { LeftButton = "BUTTON1", RightButton = "BUTTON2" }
local ignoredKeys = {
    ESCAPE = true, ENTER = true, NUMPADENTER = true,
    LCTRL = true, RCTRL = true, LSHIFT = true, RSHIFT = true, LALT = true, RALT = true,
}

local function hasFallbackBinding(key)
    if not GetBindingAction then return false end
    local chord = key
    if IsShiftKeyDown and IsShiftKeyDown() then chord = "SHIFT-" .. chord end
    if IsControlKeyDown and IsControlKeyDown() then chord = "CTRL-" .. chord end
    if IsAltKeyDown and IsAltKeyDown() then chord = "ALT-" .. chord end
    return cleanString(GetBindingAction(chord, true)) == fallbackBinding
end

setInputActive = function(active)
    if not keyboard and active then
        if combatLocked() then return end
        local keys = CreateFrame("Frame", "GuildRecruiterForeverInput", UIParent)
        keys:Hide()
        local ok, propagating = pcall(function()
            keys:SetPropagateKeyboardInput(true)
            return not keys.GetPropagateKeyboardInput or keys:GetPropagateKeyboardInput()
        end)
        if ok and not isSecret(propagating) and propagating == true then
            keys:EnableKeyboard(true)
            keys:SetFrameStrata("TOOLTIP")
            keys:SetScript("OnKeyDown", function(_, key)
                key = cleanString(key)
                if not key or heldKeys[key] or ignoredKeys[key] then return end
                heldKeys[key] = true
                if hasFallbackBinding(key) then return end
                runNext()
            end)
            keys:SetScript("OnKeyUp", function(_, key)
                key = cleanString(key)
                if key then heldKeys[key] = nil end
            end)
            if IsKeyDown then
                keys:SetScript("OnUpdate", function()
                    for key in pairs(heldKeys) do
                        local down = IsKeyDown(key)
                        if not isSecret(down) and down == false then heldKeys[key] = nil end
                    end
                end)
            end
        end
        if WorldFrame and WorldFrame.HookScript then
            WorldFrame:HookScript("OnMouseDown", function(_, mouseButton)
                local key = worldButtonKeys[cleanString(mouseButton)]
                if key and not hasFallbackBinding(key) then runNext() end
            end)
        end
        keyboard = keys
    end
    if keyboard then keyboard:SetShown(active) end
    if not active then heldKeys = {} end
end

local function label(parent, text, size, point, x, y)
    local item = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Locale.Font(item, size)
    item:SetJustifyH("LEFT")
    item:SetPoint(point or "TOPLEFT", x or 0, y or 0)
    Locale.Bind(item, text)
    return item
end

local surface = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

tintButton = function(item, hover)
    local style = "plain"
    if item:IsEnabled() == false then style = "disabled" hover = false
    elseif item.stopping then style = "danger"
    elseif item.accent then style = "primary"
    elseif item.attention then style = "active"
    elseif item.navigation then style = item.selected and "current" or "tab"
    elseif item.selected then style = "active" end
    Window.PaintControl(item, item:GetFontString(), style, hover)
end

local function button(parent, text, width, x, y, callback, accent)
    local item = CreateFrame("Button", nil, parent, "BackdropTemplate")
    item:SetSize(width, 26)
    item:SetPoint("TOPLEFT", x, y)
    item:SetBackdrop(surface)
    item.accent = accent == true
    local caption = item:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    caption:SetPoint("LEFT", 5, 0)
    caption:SetPoint("RIGHT", -5, 0)
    caption:SetJustifyH("CENTER")
    caption:SetMaxLines(1)
    item:SetFontString(caption)
    item:SetNormalFontObject(GameFontHighlight)
    item:SetDisabledFontObject(GameFontDisable)
    item:SetPushedTextOffset(0, -1)
    Locale.Font(item:GetFontString(), 14)
    if text == "«" or text == "»" or text == "‹" or text == "›" then Locale.KeepReadable(caption) end
    Locale.Bind(item, text)
    item:SetScript("OnClick", callback)
    item:SetScript("OnEnter", function(self) tintButton(self, true) end)
    item:SetScript("OnLeave", function(self) tintButton(self, false) end)
    item:SetScript("OnEnable", function(self) tintButton(self, false) end)
    item:SetScript("OnDisable", function(self) tintButton(self, false) end)
    tintButton(item, false)
    return item
end

local function input(parent, width, x, y, maximum)
    local item = CreateFrame("EditBox", nil, parent)
    Window.StyleInput(item)
    item:SetSize(width, 26)
    item:SetPoint("TOPLEFT", x, y)
    Locale.Font(item, 14)
    item:SetMaxLetters(maximum)
    item:SetAutoFocus(false)
    item:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return item
end

local function checkOption(parent, text, x, y, width)
    local control = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    control:SetPoint("TOPLEFT", x, y)
    control:SetSize(26, 26)
    control:SetHitRectInsets(0, 26 - width, 0, 0)
    local caption = label(parent, text, 14, "TOPLEFT", x + 30, y - 7)
    caption:SetWidth(width - 30)
    caption:SetMaxLines(1)
    return control, caption
end

local function titleBar(frame, title, width)
    local handle = CreateFrame("Frame", nil, frame)
    handle:SetPoint("TOPLEFT", 0, 0)
    handle:SetSize(width, 43)
    local mark = handle:CreateTexture(nil, "ARTWORK")
    mark:SetTexture("Interface\\AddOns\\GuildWelcomeForever\\Media\\Icon")
    mark:SetPoint("TOPLEFT", 18, -10)
    mark:SetSize(24, 24)
    local heading = label(handle, title, 20, "TOPLEFT", 51, -12)
    heading:SetWidth(width - 60)
    heading:SetMaxLines(1)
    heading:SetTextColor(0.96, 0.93, 0.86)
    return handle
end

local function divider(frame, y)
    return Window.Rule(frame, 18, 18, y)
end

local function fitRecruiter(frame)
    Window.Fit(frame, panelWidth, frame.fitHeight)
end

resizePanel = function(rowCount, candidateView)
    local listBottom, statusTop, buttonsTop
    local previousMinimum = panel.minimumWorkspaceHeight
    local height = panelHeight
    if panel.settingsView:IsShown() then
        height = panel.workspace and 369
            or panel.settingsHeight + (panel.advancedView:IsShown() and panel.advancedHeight or 0)
    elseif panel.generalView:IsShown() then height = panel.workspace and 394 or announcementHeight
    elseif panel.blockedView:IsShown() then height = 362
    elseif panel.statisticsView:IsShown() then height = panel.workspace and 400 or statisticsHeight
    elseif panel.whisperView:IsShown() then height = panel.workspace and 301 or whisperHeight
    elseif panel.detailsView:IsShown() then
        local rows = panel.workspace and detailCapacity(panel, candidateView) or math.max(1, rowCount)
        listBottom = detailListTop + detailRowHeight + (rows - 1) * detailRowStep + (panel.workspace and 2 * rows or 0)
        local hasPreview = candidateView and rowCount > 0
        statusTop = listBottom + (rowCount == 0 and 24 or hasPreview and 45 or 8)
        buttonsTop = statusTop + 34
        height = rowCount > 0 and buttonsTop + 38 or statusTop + 40
    end
    if panel.workspace then
        panel.minimumWorkspaceHeight = panel.detailsView:IsShown()
            and (detailListTop + detailRowsPerPage * (detailRowStep + 2) + (candidateView and 117 or 80)) or height
        height = math.max(panel.minimumWorkspaceHeight, panel.workspace.contentHeight or 0)
        if listBottom then
            buttonsTop = height - 38
            statusTop = buttonsTop - 34
        end
    else
        panel.minimumWorkspaceHeight = nil
        height = height + navigationHeight
    end
    local width = panel.workspace and panel.workspace.contentWidth or panelWidth
    if panel.currentHeight ~= height or panel:GetWidth() ~= width then
        panel.currentHeight = height
        panel:SetSize(width, height)
    end
    if panel.workspace and previousMinimum ~= panel.minimumWorkspaceHeight then
        addon.ResizeGuildWorkspace(panel.workspace, "recruitment", panel)
    end
    if not listBottom or panel.currentHeight ~= height then return end
    for _, item in ipairs({ panel.preview, panel.status, panel.primary, panel.finish, panel.blockContact, panel.command }) do
        item:ClearAllPoints()
    end
    panel.preview:SetPoint("TOPLEFT", 18, -listBottom - 8)
    panel.status:SetPoint("TOPLEFT", 18, -statusTop)
    panel.primary:SetPoint("TOPLEFT", 18, -buttonsTop)
    panel.finish:SetPoint("TOPLEFT", 158, -buttonsTop)
    panel.blockContact:SetPoint("TOPLEFT", 281, -buttonsTop)
    panel.command:SetPoint("TOPRIGHT", -18, -statusTop)
end

local function updateVisibleStatus(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed < 0.5 then return end
    self.elapsed = 0
    local replyCount
    if self == panel and panel.detailsView:IsShown() and state.session then
        if state.tab == "replies" then
            replyCount = state.model:GetReplyCount(now(), runtimeClock())
            if replyCount ~= state.displayedReplyCount then return refresh() end
        elseif state.tab == "candidates" then
            if state.manualDraftReleased then return refresh() end
            local timestamp = runtimeClock()
            local scope = candidateScopeMatches() and state.candidateScope
            for _, row in ipairs(panel.rows) do
                if row.entry and row.candidateStatus ~= candidateRowStatus(row.entry, timestamp, scope) then
                    return refresh()
                end
            end
        end
    end
    paintSession(nil, replyCount)
end

local recruiterTooltip
local function tooltip(control, heading, detail)
    control:HookScript("OnEnter", function(self)
        local title
        if type(heading) == "function" then title = heading() else title = L(heading) end
        if not title then return end
        if not recruiterTooltip then
            recruiterTooltip = CreateFrame("GameTooltip", "GuildRecruiterForeverTooltip", UIParent, "GameTooltipTemplate")
        end
        recruiterTooltip:SetOwner(self, "ANCHOR_RIGHT")
        recruiterTooltip:SetText(title)
        local text = detail and detail()
        if text and text ~= "" then recruiterTooltip:AddLine(text, 0.83, 0.87, 0.90, true) end
        for index = 1, recruiterTooltip:NumLines() do
            local line = _G["GuildRecruiterForeverTooltipTextLeft" .. index]
            if line then Locale.Font(line, index == 1 and 14 or 13, nil, "auto") end
        end
        recruiterTooltip:Show()
    end)
    local function hide(self)
        if recruiterTooltip and recruiterTooltip:IsOwned(self) then recruiterTooltip:Hide() end
    end
    control:HookScript("OnLeave", hide)
    control:HookScript("OnHide", hide)
    return hide
end

local repeatChoices = {
    { "day", "1 день", 70 }, { "threeDays", "3 дня", 70 },
    { "week", "7 дней", 70 }, { "month", "30 дней", 76 }, { "never", "Никогда", 82 },
}

local function paintRepeat()
    local current = state.model:GetContactInterval()
    for key, control in pairs(panel.repeatButtons) do
        local selected = key == current
        control.selected = selected
        tintButton(control, false)
        local caption = L(control.caption)
        control:SetText(selected and ("• " .. caption) or caption)
    end
end

local function loadMessageEditors(model, locale)
    local load = {}
    panel.messageLoad = load
    local function ownsEditors()
        return state.model == model and panel.messageLoad == load
            and panel.announcementLocale == locale and Locale.MessageLocale() == locale
    end
    for _, control in ipairs({ panel.template, panel.announcementTemplate }) do
        Locale.Font(control, panel.workspace and 16 or 14, locale)
        if not ownsEditors() then return false end
    end
    panel.template.messageLocale = locale
    panel.template:SetText(panel.whisperDrafts[locale] or model:GetTemplate())
    if not ownsEditors() then return false end
    panel.announcementTemplate.messageLocale = locale
    panel.announcementTemplate:SetText(panel.announcementDrafts[locale] or model:GetAnnouncementTemplate())
    return ownsEditors()
end

loadSettings = function(publicDraft, draftLocale)
    local settings, model = state.settings, state.model
    local perRound, delay, localZone = savedOptions(settings)
    state.loadingSettings = true
    local function update(control, setter, value)
        setter(control, value)
        return state.model == model
    end
    local low, high = savedLevels(settings)
    if not update(panel.minimum, panel.minimum.SetText, tostring(low))
        or not update(panel.maximum, panel.maximum.SetText, tostring(high))
        or not update(panel.zone, panel.zone.SetChecked, localZone)
        or not update(panel.perRound, panel.perRound.SetText, tostring(perRound))
        or not update(panel.delay, panel.delay.SetText, tostring(delay))
        or not update(panel.autoInvite, panel.autoInvite.SetChecked, settings.inviteOnReply == true)
        or not update(panel.announcementEnabled, panel.announcementEnabled.SetChecked, model:IsAnnouncementEnabled()) then return end
    for _, editor in ipairs(panel.settingsEditors) do
        editor:ClearFocus()
        if state.model ~= model then return end
    end
    paintRepeat()
    if state.model ~= model then return end
    if panel.announcementDraftOwner ~= model then
        panel.announcementDraftOwner, panel.announcementDrafts = model, {}
        panel.whisperDrafts = {}
        panel.template.messageLocale, panel.announcementTemplate.messageLocale = false, false
    end
    local locale = Locale.MessageLocale()
    panel.announcementLocale = locale
    panel.whisperDrafts[locale], panel.announcementDrafts[locale] = nil, locale == draftLocale and publicDraft or nil
    loadMessageEditors(model, locale)
    if state.model == model then state.loadingSettings = nil end
end

local function beginNavigation()
    local request = {}
    state.navigation = request
    return request
end

local function clearViewFocus(request, clearCommand)
    panel.languageMenu:Hide()
    if state.navigation ~= request then return false end
    panel.messageLanguageMenu:Hide()
    panel.fontMenu:Hide()
    if state.navigation ~= request then return false end
    for _, editor in ipairs(panel.settingsEditors) do
        editor:ClearFocus()
        if state.navigation ~= request then return false end
    end
    if clearCommand then panel.command:ClearFocus() end
    return state.navigation == request
end

local function hidePanelWithoutBadge()
    local previous = panel.suppressBadgeOnHide
    panel.suppressBadgeOnHide = true
    local ok, reason = pcall(panel.Hide, panel)
    panel.suppressBadgeOnHide = previous
    return ok, reason
end

local function showView(tab, request)
    request = request or beginNavigation()
    if state.navigation ~= request then return false end
    if tab == "settings" then tab = nil end
    panel.currentView = tab or "settings"
    local isDetails = tab == "candidates" or tab == "replies"
    if not clearViewFocus(request, not isDetails) then return false end
    for _, view in ipairs({
        { panel.settingsView, tab == nil }, { panel.detailsView, isDetails },
        { panel.generalView, tab == "general" }, { panel.statisticsView, tab == "statistics" },
        { panel.whisperView, tab == "whisper" },
        { panel.blockedView, tab == "blocked" },
    }) do
        view[1]:SetShown(view[2])
        if state.navigation ~= request then return false end
    end
    local active = tab == "blocked" and "settings" or (isDetails or tab == "statistics" or panel.workspace) and tab or "settings"
    for name, control in pairs(panel.navigation) do
        control.selected = name == active
        tintButton(control, false)
        if state.navigation ~= request then return false end
    end
    if isDetails then
        setTab(tab)
    else
        resizePanel()
        if state.navigation == request and tab == "blocked" then paintBlockedContacts() end
        if state.navigation == request and (tab == "general" or tab == "statistics") then paintSession() end
    end
    if tab == "statistics" and state.navigation == request and addon.RequestPersonalGuildInvites then
        addon.RequestPersonalGuildInvites()
    end
    return state.navigation == request
end

local function activateCompact(request)
    if not ensurePanel(request) then return end
    if not compact then
        local bar = CreateFrame("Frame", "GuildRecruiterForeverCompact", UIParent, "BackdropTemplate")
        bar:Hide()
        bar.elapsed = 0
        bar:SetSize(compactWidth, compactHeight)
        bar:SetFrameStrata("LOW")
        Window.Style(bar, 35)
        local handle = CreateFrame("Frame", nil, bar)
        handle:SetPoint("TOPLEFT", 0, 0)
        handle:SetSize(compactWidth - 136, 39)
        bar.handle = handle
        bar.dot = handle:CreateTexture(nil, "ARTWORK")
        bar.dot:SetPoint("TOPLEFT", 12, -14)
        bar.dot:SetSize(7, 7)
        local title = label(handle, "Рекрутер гильдии", 15, "TOPLEFT", 25, -10)
        title:SetWidth(compactWidth - 161)
        title:SetMaxLines(1)
        title:SetTextColor(0.96, 0.93, 0.86)
        local divider = bar:CreateTexture(nil, "BORDER")
        divider:SetPoint("TOPLEFT", 12, -38)
        divider:SetPoint("TOPRIGHT", -12, -38)
        divider:SetHeight(1)
        divider:SetColorTexture(0.35, 0.31, 0.25, 0.65)
        bar.detail = label(bar, "", 13, "TOPLEFT", 12, -43)
        Locale.KeepReadable(bar.detail)
        bar.detail:SetWidth(compactWidth - 24)
        bar.detail:SetMaxLines(1)
        bar.summaryButton = CreateFrame("Button", nil, bar)
        bar.summaryButton:SetSize(compactWidth - 24, 19)
        bar.summaryButton:SetPoint("TOPLEFT", 12, -61)
        bar.summary = label(bar.summaryButton, "", 13, "LEFT", 0, 0)
        Locale.KeepReadable(bar.summary)
        bar.summary:SetWidth(compactWidth - 24)
        bar.summary:SetMaxLines(1)
        bar.summary:SetJustifyH("LEFT")
        local function openStatistics()
            addon.OpenRecruitment("statistics")
        end
        bar.summaryButton:SetScript("OnClick", openStatistics)
        tooltip(bar.summaryButton, "Статистика рекрутинга", function()
            return L("ЛС — отправлено за сессию / всего. Нажми для подробностей.")
        end)
        local inviteButton = CreateFrame("Button", nil, bar)
        inviteButton:SetSize(151, 20)
        inviteButton:SetPoint("TOPLEFT", 12, -81)
        bar.invites = label(inviteButton, "", 13, "LEFT", 0, 0)
        bar.invites:SetWidth(151)
        bar.invites:SetMaxLines(1)
        inviteButton:SetScript("OnClick", openStatistics)
        tooltip(inviteButton, "Подтверждённые приглашения", function()
            return L("За сессию / известный итог. Старые записи доступны в /gmanage → Журнал гильдии.")
        end)
        bar.toggle = button(bar, "Старт", 65, compactWidth - 134, -9, toggleSession, true)
        local collapse = button(bar, "-", 22, compactWidth - 65, -9, function()
            showCompact(true)
        end)
        bar.minimize = collapse
        tooltip(collapse, "Свернуть до значка")
        bar.expand = button(bar, "»", 28, compactWidth - 39, -9, function()
            addon.OpenRecruitment("settings")
        end)
        Locale.Font(bar.expand:GetFontString(), 18)
        bar.greet = button(bar, "Привет", 56, compactWidth - 159, -81, function()
            addon.DraftQuickGuildGreeting()
        end)
        bar.greet:SetHeight(20)
        Locale.Font(bar.greet:GetFontString(), 13)
        tooltip(bar.greet, "Вставить в чат")
        bar.quickReplies = button(bar, "", 85, compactWidth - 97, -81)
        bar.quickReplies:SetHeight(20)
        Locale.Font(bar.quickReplies:GetFontString(), 13, nil, "auto")
        bar.replyGlow = bar.quickReplies:CreateTexture(nil, "ARTWORK")
        bar.replyGlow:SetPoint("LEFT", 2, 0)
        bar.replyGlow:SetSize(2, 10)
        bar.replyGlow:SetColorTexture(0.99, 0.77, 0.47, 1)
        bar.replyGlow:Hide()
        if forever then
            bar.commandGeneration = 0
            bar.command = input(bar, compactWidth - 24, 12, -61, 145)
            Locale.KeepReadable(bar.command)
            bar.command:SetHeight(19)
            bar.command:EnableKeyboard(true)
            bar.command:Hide()
            bar.command:SetScript("OnEditFocusLost", closeCompactCommand)
            bar.command:SetScript("OnKeyDown", function(edit, key)
                local generation, model, reply = bar.commandGeneration, bar.commandModel, bar.commandReply
                if key ~= "C" or not edit:HasFocus() or not IsControlKeyDown or not IsControlKeyDown()
                    or (IsShiftKeyDown and IsShiftKeyDown()) or (IsAltKeyDown and IsAltKeyDown())
                    or type(reply) ~= "string" or edit:GetText() ~= "/ginvite " .. reply
                    or bar.commandGeneration ~= generation then return end
                local allowed = syncGuild() and model == state.model and hasInvitePermission() ~= false
                if bar.commandGeneration ~= generation then return end
                if not allowed or model ~= state.model or bar.commandReply ~= reply then
                    closeCompactCommand()
                    return
                end
                -- Let the client's copy shortcut finish before hiding its edit box.
                C_Timer.After(0, function()
                    if bar.commandGeneration == generation and edit:HasFocus() then closeCompactCommand() end
                end)
            end)
            bar:HookScript("OnHide", closeCompactCommand)
            bar.quickReplies:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
        bar.quickReplies:SetScript("OnClick", function(_, mouseButton)
            if forever and mouseButton ~= "RightButton" then
                local model = state.model
                if not syncGuild() or model ~= state.model then closeCompactCommand() return end
                local guildKey = state.guildKey
                local allowed = hasInvitePermission()
                if model ~= state.model then return end
                if allowed == false then
                    closeCompactCommand()
                    display(L("У твоего ранга нет права приглашать в гильдию."), true)
                    return
                end
                local reply = model:GetReplies(now(), runtimeClock())[1]
                local key = reply and Model.NameKey(reply.name)
                if not ownsGuild(guildKey) or model ~= state.model or not bar:IsShown() then return end
                if reply and not model:IsContactKeyBlocked(key) then
                    local generation = bar.commandGeneration + 1
                    bar.commandGeneration = generation
                    bar.commandReply, bar.commandModel = reply.name, model
                    local function ownsCommand()
                        return bar.commandGeneration == generation and bar.commandModel == model
                            and state.model == model and bar:IsShown() and not model:IsContactKeyBlocked(key)
                    end
                    bar.summary:Hide()
                    bar.summaryButton:Hide()
                    bar.command:SetText("/ginvite " .. reply.name)
                    if not ownsCommand() then return end
                    bar.command:Show()
                    if not ownsCommand() then return end
                    bar.command:SetFocus()
                    if ownsCommand() then
                        bar.command:HighlightText()
                    elseif bar.commandGeneration == generation and type(bar.commandReply) ~= "string"
                        and not bar.command:IsShown() then
                        bar.command:ClearFocus()
                    end
                    return
                end
            end
            addon.OpenRecruitment("replies")
        end)
        tooltip(bar.expand, "Развернуть настройки")
        tooltip(bar.quickReplies, forever and "Ответы рекрутера" or "Открыть ответы", function()
            if forever then return L("ЛКМ — выделить команду. Ctrl+C, Enter, Ctrl+V, Enter. ПКМ — весь список.") end
        end)
        tooltip(handle, "Перетащи, чтобы переместить", function()
            local status = bar.detail:GetText()
            if state.status and state.status ~= status then
                status = status ~= "" and status .. "\n" .. state.status or state.status
            end
            if state.announcementNotice then
                status = status ~= "" and status .. "\n" .. state.announcementNotice or state.announcementNotice
            end
            local started = formatSavedTime(state.settings.lastStartedAt)
            if started then status = status .. (status ~= "" and "\n" or "") .. L("Последний запуск ") .. started end
            local stopped = formatSavedTime(state.settings.lastStoppedAt)
            if stopped then status = status .. (status ~= "" and "\n" or "") .. L("Последняя остановка ") .. stopped end
            return status
        end)
        bar:SetScript("OnUpdate", updateVisibleStatus)
        Window.Fit(bar, compactWidth, compactHeight)
        Window.Attach(bar, handle, GuildWelcomeForeverDB, "recruitmentCompactPosition", { x = -0.34, y = -0.08 })
        compact = bar
    end
    if state.navigation ~= request then return end
    if GuildWelcomeForeverDB.recruitmentIconOnly == true and not mini then
        local icon = CreateFrame("Frame", "GuildRecruiterForeverIcon", UIParent, "BackdropTemplate")
        icon:Hide()
        icon:SetSize(iconSize, iconSize)
        icon:SetFrameStrata("LOW")
        Window.Style(icon)
        local hit = CreateFrame("Button", nil, icon)
        hit:SetAllPoints()
        hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local art = hit:CreateTexture(nil, "ARTWORK")
        art:SetPoint("TOPLEFT", 3, -3)
        art:SetPoint("BOTTOMRIGHT", -3, 3)
        art:SetTexture("Interface\\AddOns\\GuildWelcomeForever\\Media\\Icon")
        hit:SetScript("OnClick", function(_, mouseButton)
            if mouseButton == "RightButton" then addon.OpenRecruitment("settings")
            else showCompact(false) end
        end)
        icon.hit = hit
        tooltip(hit, "Рекрутер гильдии", function()
            return table.concat({ compact.detail:GetText(), compact.summary:GetText(), compact.invites:GetText(),
                compact.quickReplies:GetText(), L("ЛКМ — плашка. ПКМ — настройки.") }, "\n")
        end)
        icon:SetScript("OnUpdate", updateVisibleStatus)
        Window.Attach(icon, hit, GuildWelcomeForeverDB, "recruitmentIconPosition", { x = -0.34, y = -0.08 })
        if not GuildWelcomeForeverDB.recruitmentIconPosition then Window.MatchPosition(icon, compact) end
        mini = icon
    end
    local iconOnly = GuildWelcomeForeverDB.recruitmentIconOnly == true
    local target, previous = iconOnly and mini or compact, iconOnly and compact or mini
    Window.Fit(target, iconOnly and iconSize or compactWidth, iconOnly and iconSize or compactHeight)
    if state.navigation ~= request then return end
    target:Show()
    if not target:IsShown() or state.navigation ~= request then return end
    if previous then previous:Hide() end
    if state.navigation ~= request then return end
    if addon.RequestPersonalGuildInvites then addon.RequestPersonalGuildInvites() end
    if state.navigation ~= request then return end
    paintSession(true)
    if not target:IsShown() or state.navigation ~= request then return end
    if panel:IsShown() then
        local ok, reason
        if panel.workspace then ok = addon.HideGuildManagement()
        else ok, reason = hidePanelWithoutBadge() end
        if state.navigation ~= request then return end
        if panel:IsShown() then
            if not ok then error(reason, 0) end
            return
        end
    end
    if state.navigation ~= request then return end
    return true
end

showCompact = function(iconOnly)
    local request = beginNavigation()
    local db = GuildWelcomeForeverDB
    local previousMode = db and db.recruitmentIconOnly
    if db and iconOnly ~= nil then db.recruitmentIconOnly = iconOnly and true or nil end
    local wasShown, iconWasShown = compact and compact:IsShown(), mini and mini:IsShown()
    local ok, result = pcall(activateCompact, request)
    if state.navigation ~= request then return false end
    if not ok or not result then
        if db then db.recruitmentIconOnly = previousMode end
        if not wasShown and compact and compact:IsShown() then pcall(compact.Hide, compact) end
        if not iconWasShown and mini and mini:IsShown() then pcall(mini.Hide, mini) end
        if wasShown and not compact:IsShown() then pcall(compact.Show, compact) end
        if iconWasShown and not mini:IsShown() then pcall(mini.Show, mini) end
    end
    if state.navigation ~= request then return false end
    if not ok then
        lastError = tostring(result)
        print(L("Рекрутинг: окно не открылось. Подробности — /grecruit status"))
        return false
    end
    if result then lastError = nil end
    return result == true
end

local function build()
    local panel = CreateFrame("Frame", "GuildRecruiterForeverPanel", UIParent, "BackdropTemplate")
    local createLabel, createButton, createInput, createCheckOption = label, button, input, checkOption
    panel.layoutFonts = {}
    local function label(parent, text, size, ...)
        local item = createLabel(parent, text, size, ...)
        panel.layoutFonts[item] = size
        return item
    end
    local function button(...)
        local item = createButton(...)
        panel.layoutFonts[item:GetFontString()] = 14
        return item
    end
    local function input(...)
        local item = createInput(...)
        panel.layoutFonts[item] = 14
        return item
    end
    local function checkOption(...)
        local item, caption = createCheckOption(...)
        panel.layoutFonts[caption] = 14
        return item, caption
    end
    panel.workspace, panel.layoutWorkspace, panel.layoutWidth = false, false, panelWidth
    panel:Hide()
    panel.elapsed = 0
    panel:SetSize(panelWidth, panelHeight + navigationHeight)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel.headerFill = Window.Style(panel, 93 + navigationHeight)
    local handle = titleBar(panel, "Рекрутер гильдии", 362)
    panel.dragHeader = handle
    panel.collapse = button(panel, "«", 32, 370, -9, function() showCompact() end)
    Locale.Font(panel.collapse:GetFontString(), 18)
    panel.layoutFonts[panel.collapse:GetFontString()] = 18
    tooltip(panel.collapse, "Свернуть до плашки")
    panel.navigation, panel.navigationOrder = {}, {}
    local x = 18
    for _, tab in ipairs({
        { "settings", "Настройки", 94 }, { "candidates", "Кандидаты", 97 },
        { "replies", "Ответы (0)", 90 }, { "statistics", "Мои итоги", 85 },
    }) do
        local name, text, width = unpack(tab)
        local control = button(panel, text, width, x, -42, function() showView(name) end)
        control.navigation = true
        control.tabX = x
        control.tabWidth = width
        Window.MarkTab(control)
        panel.navigation[name] = control
        panel.navigationOrder[#panel.navigationOrder + 1] = control
        x = x + width + 6
    end
    for _, tab in ipairs({ { "whisper", "Текст лички" }, { "general", "Общий чат" } }) do
        local name, text = unpack(tab)
        local control = button(panel, text, 124, x, -42, function() showView(name) end)
        control.navigation = true
        control.tabX = x
        control.tabWidth = 124
        Window.MarkTab(control)
        control:Hide()
        panel.navigation[name] = control
        panel.navigationOrder[#panel.navigationOrder + 1] = control
        x = x + 130
    end
    local function view()
        local content = CreateFrame("Frame", nil, panel)
        content:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -navigationHeight)
        content:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
        return content
    end
    local settingsView = view()
    panel.settingsView = settingsView
    local details = view()
    details:Hide()
    panel.detailsView = details
    local general = view()
    general:Hide()
    panel.generalView = general
    local blocked = view()
    blocked:Hide()
    panel.blockedView = blocked
    label(blocked, "Список «Не писать»", 16, "TOPLEFT", 18, -109)
    button(blocked, "Настройки", 120, 282, -101, function() showView("settings") end)
    panel.blockedEmpty = label(blocked, "Список исключений пуст.", 14, "TOPLEFT", 18, -153)
    panel.blockedRows = {}
    for index = 1, 6 do
        local row = CreateFrame("Frame", nil, blocked)
        row:SetPoint("TOPLEFT", 18, -140 - (index - 1) * 29)
        row:SetSize(384, 27)
        row.name = label(row, "", 14, "LEFT", 0, 0)
        Locale.KeepReadable(row.name)
        row.name:SetWidth(221)
        row.name:SetMaxLines(1)
        row.remove = button(row, "Снова разрешить", 154, 230, 0, function(control)
            local target, model, guildKey = control.target, state.model, state.guildKey
            if not target or not panel.blockedView:IsShown() then return end
            local function ownsTarget()
                return ownsSettings(model, guildKey) and control.target == target and panel.blockedView:IsShown()
            end
            if model:UnblockContact(target, ownsTarget) and state.model == model then refresh() end
        end)
        row:Hide()
        panel.blockedRows[index] = row
    end
    local function changeBlockedPage(step)
        local arrow = step < 0 and panel.blockedPrevious or panel.blockedNext
        if not arrow:IsEnabled() then return end
        state.blockedPage = state.blockedPage + step
        paintBlockedContacts()
    end
    blocked:EnableMouseWheel(true)
    blocked:SetScript("OnMouseWheel", function(_, delta)
        if delta ~= 0 then changeBlockedPage(delta < 0 and 1 or -1) end
    end)
    panel.blockedPrevious = button(blocked, "‹", 26, 18, -323, function() changeBlockedPage(-1) end)
    panel.blockedPages = label(blocked, "", 13, "TOPLEFT", 52, -330)
    panel.blockedNext = button(blocked, "›", 26, 108, -323, function() changeBlockedPage(1) end)
    local statistics = view()
    statistics:Hide()
    panel.statisticsView = statistics
    panel.statisticsTitle = label(statistics, "Статистика рекрутинга", 15, "TOPLEFT", 20, -105)
    panel.contactsTitle = label(statistics, "Журнал контактов", 15, "TOPLEFT", 494, -105)
    panel.statSearchTitle = label(statistics, "Результаты /who", 15, "TOPLEFT", 18, -245)
    panel.statSessionTitle = label(statistics, "За сессию", 13, "TOPLEFT", 18, -141)
    panel.statTotalTitle = label(statistics, "Известный итог", 13, "TOPLEFT", 18, -141)
    for _, title in ipairs({ panel.statisticsTitle, panel.contactsTitle, panel.statSearchTitle }) do
        title:SetTextColor(0.94, 0.91, 0.85)
        title:SetMaxLines(1)
    end
    for _, title in ipairs({ panel.statSessionTitle, panel.statTotalTitle }) do
        title:SetJustifyH("RIGHT")
        title:SetWidth(97)
        title:SetMaxLines(1)
        title:SetTextColor(0.75, 0.70, 0.61)
    end
    panel.statisticsTitle:SetWidth(233)
    if addon.OpenGuildManagement then
        panel.openJournal = button(statistics, "Журнал гильдии", 144, 258, -109, function()
            addon.OpenGuildManagement(panel, "journal")
        end)
    end
    panel.statRows, panel.statValues, panel.statSession = {}, {}, {}
    local function statNumber(row, x)
        local value = label(row, "", 15, "TOPRIGHT", x, -5)
        value:SetWidth(88)
        value:SetMaxLines(1)
        value:SetJustifyH("RIGHT")
        value:SetTextColor(0.95, 0.81, 0.57)
        return value
    end
    for index, title in ipairs({
        "Лички · за сессию / всего", "Инвайты · за сессию / всего", "Ответы на поиск /who",
        "Игроки в /who · уникальные / все строки", "Игроков в журнале контактов", "Из них с подтверждённой личкой",
        "На паузе по сроку повтора", "Из записей без подтверждения лички", "Строки в результатах",
    }) do
        local y = -136 - (index - 1) * 23
        local row = CreateFrame("Frame", nil, statistics)
        row:SetPoint("TOPLEFT", 12, y)
        row:SetSize(396, 23)
        local background = row:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        Window.RowTint(background, index)
        local caption = label(row, title, 14, "TOPLEFT", 8, -5)
        if title:find("·", 1, true) then Locale.KeepReadable(caption) end
        caption:SetWidth(286)
        caption:SetMaxLines(1)
        row.caption = caption
        row.originalCaption = title
        local value = statNumber(row, -8)
        if index <= 2 then
            panel.statSession[index] = statNumber(row, -115)
            panel.statSession[index]:SetTextColor(0.88, 0.86, 0.81)
        end
        if index == 9 then panel.statScanned = value
        else panel.statValues[index] = value end
        panel.statRows[index] = row
    end
    panel.statDockCaptions = { "Личные сообщения", "Подтверждённые приглашения", "Ответов получено", "Уникальные игроки" }
    panel.cooldownTrack = statistics:CreateTexture(nil, "BACKGROUND")
    panel.cooldownTrack:SetHeight(4)
    panel.cooldownTrack:SetColorTexture(0.24, 0.21, 0.17, 1)
    panel.cooldownFill = statistics:CreateTexture(nil, "ARTWORK")
    panel.cooldownFill:SetPoint("LEFT", panel.cooldownTrack, "LEFT")
    panel.cooldownFill:SetHeight(4)
    panel.cooldownFill:SetColorTexture(0.76, 0.62, 0.39, 1)
    panel.cooldownFill:Hide()
    for _, item in ipairs({ panel.contactsTitle, panel.statSearchTitle, panel.statSessionTitle, panel.statTotalTitle,
        panel.statRows[9], panel.statSession[1], panel.statSession[2], panel.cooldownTrack }) do item:Hide() end
    panel.statRule = divider(statistics, -327)
    panel.statFootnote = label(statistics, "", 13, "TOPLEFT", 18, -338)
    panel.statRecovery = label(statistics, "", 13, "TOPLEFT", 18, -363)
    panel.statRecovery:SetTextColor(0.68, 0.76, 0.80)
    local whisper = view()
    whisper:Hide()
    panel.whisperView = whisper

    panel.sessionDot = panel:CreateTexture(nil, "ARTWORK")
    panel.sessionDot:SetSize(6, 6)
    panel.sessionDot:SetPoint("TOPLEFT", 18, -53 - navigationHeight)
    panel.sessionStatus = label(panel, "", 16, "TOPLEFT", 32, -48 - navigationHeight)
    Locale.KeepReadable(panel.sessionStatus)
    panel.sessionStatus:SetWidth(259)
    panel.sessionStatus:SetMaxLines(1)
    panel.sessionStatus:SetTextColor(0.94, 0.91, 0.85)
    panel.sessionToggle = button(panel, "Старт", 103, 299, -42 - navigationHeight, toggleSession, true)
    panel.sessionMetrics = {}
    for index = 1, #sessionMetricFormats do
        local x = 18 + (index - 1) * 130
        local metric = label(panel, "", 13, "TOPLEFT", x, -74 - navigationHeight)
        metric:SetWidth(110)
        metric:SetMaxLines(1)
        metric:SetTextColor(0.78, 0.75, 0.68)
        panel.sessionMetrics[index] = metric
    end
    panel.sessionRule = divider(panel, -94 - navigationHeight)

    local function settingsHeading(text, y)
        local heading = label(settingsView, text, 14, "TOPLEFT", 18, y)
        heading:SetTextColor(0.78, 0.73, 0.63)
        return heading
    end
    local advanced = CreateFrame("Frame", nil, settingsView)
    panel.advancedView, panel.advancedHeight = advanced, 198
    advanced:SetSize(panelWidth, panel.advancedHeight)
    advanced:Hide()
    panel.searchHeading = settingsHeading("Поиск кандидатов", -108)
    panel.notificationHeading = settingsHeading("Оповещения", -108)
    panel.pacingHeading = settingsHeading("Темп отправки", -230)
    panel.languageHeading = settingsHeading("Язык и шаблоны", -230)
    panel.notificationHeading:Hide()
    panel.pacingHeading:Hide()
    panel.languageHeading:Hide()
    panel.settingsRules = {}
    for index = 1, 4 do
        local group = settingsView:CreateTexture(nil, "BACKGROUND")
        group:SetPoint("TOPLEFT", settingsView, "TOPLEFT", index == 1 and 18 or 468, -126)
        group:SetSize(420, 1)
        group:SetColorTexture(0.25, 0.23, 0.20, 1)
        group:Hide()
        panel.settingsRules[index] = group
    end
    panel.levelsLabel = label(settingsView, "Уровни", 14, "TOPLEFT", 18, -135)
    panel.minimum = input(settingsView, 45, 75, -127, 2)
    panel.levelsDash = label(settingsView, "–", 14, "TOPLEFT", 126, -134)
    panel.maximum = input(settingsView, 45, 141, -127, 2)
    panel.minimum:SetNumeric(true)
    panel.maximum:SetNumeric(true)
    panel.zone, panel.zoneCaption = checkOption(settingsView, "Только текущая зона", 225, -127, 177)
    panel.zone:SetScript("OnClick", saveManualPreferences)
    panel.advancedRule = divider(advanced, 0)
    panel.perRoundLabel = label(advanced, "Личек за раунд", 14, "TOPLEFT", 18, -14)
    panel.perRound = input(advanced, 44, 170, -6, 1)
    panel.perRound:SetNumeric(true)
    panel.delayLabel = label(advanced, "Пауза, сек.", 14, "TOPLEFT", 225, -14)
    panel.delay = input(advanced, 47, 307, -6, 2)
    panel.delay:SetNumeric(true)
    for _, editor in ipairs({ panel.minimum, panel.maximum, panel.perRound, panel.delay }) do
        editor:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        editor:SetScript("OnEditFocusLost", saveManualPreferences)
    end

    panel.whisperLabel = label(whisper, "Шаблон лички · {first}, {name}, {guild}", 14, "TOPLEFT", 18, -110)
    Locale.KeepReadable(panel.whisperLabel)
    panel.length = label(whisper, "", 13, "TOPRIGHT", -18, -110)
    panel.template = input(whisper, 379, 22, -134, 255)
    Locale.KeepReadable(panel.template)
    panel.template:SetScript("OnTextChanged", refresh)
    local function saveWhisper(_, useDefault)
        local editor, model, guildKey = panel.template, state.model, state.guildKey
        if state.session.running then editor:ClearFocus() return end
        local locale = Locale.MessageLocale()
        local text = useDefault == true and model:GetDefaultTemplate() or editor:GetText()
        if not ownsSettings(model, guildKey) or state.session.running or Locale.MessageLocale() ~= locale then return end
        local valid, err = model:Render(L(sampleName), state.guild, text)
        local saved = valid and model:SetTemplate(text)
        if saved then
            panel.whisperDrafts[locale] = nil
            editor:SetText(model:GetTemplate())
            if state.model ~= model then return end
            editor:ClearFocus()
        end
        if state.model ~= model then return end
        display(saved and L("Шаблон сохранён.") or err)
        refresh()
    end
    panel.template:SetScript("OnEnterPressed", saveWhisper)
    panel.whisperSet = label(whisper, "", 13, "TOPLEFT", 18, -165)
    panel.whisperSet:SetTextColor(0.73, 0.69, 0.61)
    panel.example = label(whisper, "", 14, "TOPLEFT", 18, -186)
    Locale.KeepReadable(panel.example)
    panel.example:SetWidth(384)
    panel.example:SetMaxLines(3)
    local function previewSurface(view, y)
        local background = view:CreateTexture(nil, "BACKGROUND")
        background:SetPoint("TOPLEFT", 18, y)
        background:SetPoint("TOPRIGHT", -18, y)
        background:SetHeight(66)
        background:SetColorTexture(0.105, 0.100, 0.089, 1)
        background:Hide()
        return background
    end
    panel.whisperPreviewSurface = previewSurface(whisper, -175)
    panel.whisperPreviewHeading = label(whisper, "Предпросмотр", 15, "TOPLEFT", 18, -175)
    panel.whisperPreviewHeading:Hide()
    panel.saveWhisper = button(whisper, "Сохранить", 96, 306, -240, saveWhisper, true)
    panel.resetWhisper = button(whisper, "По умолчанию", 124, 176, -240, function() saveWhisper(nil, true) end)
    panel.whisperNotice = label(whisper, "", 13, "TOPLEFT", 18, -275)
    Locale.KeepReadable(panel.whisperNotice)
    panel.whisperNotice:SetWidth(384)
    panel.whisperNotice:SetMaxLines(2)
    panel.repeatHeading = label(settingsView, "Не писать повторно", 14, "TOPLEFT", 18, -155)
    panel.repeatButtons = {}
    local x = 18
    for _, choice in ipairs(repeatChoices) do
        local key, caption, width = choice[1], choice[2], choice[3]
        local control = button(settingsView, caption, width, x, -173, function()
            local model, guildKey = state.model, state.guildKey
            if not ownsSettings(model, guildKey) then return end
            model:SetContactInterval(key)
            paintRepeat()
            refresh()
        end)
        control.caption = caption
        control.settingX = x
        panel.repeatButtons[key] = control
        x = x + width + 4
    end
    panel.autoInvite, panel.autoInviteCaption = checkOption(
        advanced, forever and "Оповещать об отклике" or "Автоинвайт", 18, -36, 195)
    panel.autoInvite:SetScript("OnClick", function(self)
        local model, guildKey = state.model, state.guildKey
        local checked = self:GetChecked() == true
        if ownsSettings(model, guildKey) then
            state.settings.inviteOnReply = checked
        elseif state.model == model then
            self:SetChecked(state.settings.inviteOnReply == true)
        end
    end)
    tooltip(panel.autoInvite, forever and "Оповещать об отклике" or "Приглашать после согласия", function()
        return forever and L("При новом отклике прозвучит сигнал. Команда /ginvite доступна в «Ответах».")
            or L("Срабатывает на +, го, go, погнали и кидай.")
    end)
    panel.showOnLogin, panel.showOnLoginCaption = checkOption(advanced, "Плашка при входе", 225, -36, 177)
    panel.showOnLogin:SetChecked(GuildWelcomeForeverDB.showRecruitmentBadge ~= false)
    panel.showOnLogin:SetScript("OnClick", function(self)
        GuildWelcomeForeverDB.showRecruitmentBadge = self:GetChecked() == true
    end)
    panel.messageRule = Window.Rule(settingsView, 18, 18, -209)
    panel.messageHeading = settingsHeading("Сообщения", -223)
    panel.openWhisper = button(settingsView, "Текст лички", 134, 116, -217, function() showView("whisper") end)
    panel.openGeneral = button(settingsView, "", 143, 259, -217, function() showView("general") end)
    Locale.KeepReadable(panel.openGeneral:GetFontString())

    local menuEnd = 251
    if addon.OpenGuildManagement or addon.OpenWelcome then
        panel.guildRule = Window.Rule(settingsView, 18, 18, -257)
        panel.guildHeading = settingsHeading("Гильдия", -271)
        if addon.OpenGuildManagement then
            panel.openManagement = button(settingsView, "Состав гильдии", 134, 116, -265, function() addon.OpenGuildManagement(panel) end)
        end
        if addon.OpenWelcome then
            panel.openWelcome = button(settingsView, "Приветствия", 143, 259, -265, function() addon.OpenWelcome() end)
        end
        menuEnd = 299
    end
    panel.settingsHeight = menuEnd + 46
    panel.advancedOffset = -menuEnd - 40
    local detailHeight = detailListTop + detailRowHeight + (detailRowsPerPage - 1) * detailRowStep + 45 + 34 + 38
    panel.fitHeight = math.max(panel.settingsHeight + panel.advancedHeight, detailHeight, statisticsHeight,
        whisperHeight, announcementHeight) + navigationHeight
    advanced:SetPoint("TOPLEFT", settingsView, "TOPLEFT", 0, -menuEnd - 40)
    panel.advancedToggle = button(settingsView, "Дополнительно", 170, 18, -menuEnd - 8, function(control)
        local expanded = not advanced:IsShown()
        if not expanded then
            panel.languageMenu:Hide()
            panel.messageLanguageMenu:Hide()
            panel.fontMenu:Hide()
            panel.perRound:ClearFocus()
            panel.delay:ClearFocus()
        end
        advanced:SetShown(expanded)
        control.selected = expanded
        control.indicator:SetText(expanded and "-" or "+")
        tintButton(control, false)
        resizePanel()
    end)
    panel.advancedToggle.indicator = label(panel.advancedToggle, "+", 14, "RIGHT", -8, 0)
    panel.openBlocked = button(settingsView, "Список «Не писать»", 200, 202, -menuEnd - 8, function()
        state.blockedPage = 1
        showView("blocked")
    end)
    panel.openBlocked.standaloneY = -menuEnd - 8
    Locale.KeepReadable(panel.openBlocked:GetFontString())
    local activeMenu
    local catcher = CreateFrame("Frame", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:EnableMouse(true)
    catcher:Hide()
    panel.settingsMenuCatcher = catcher
    local function dismissMenu()
        if activeMenu then activeMenu:Hide() end
    end
    catcher:SetScript("OnMouseDown", dismissMenu)
    catcher:SetScript("OnKeyDown", function(self, key)
        if combatLocked() then return end
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then dismissMenu() end
    end)

    local pickerAccent = {0.86, 0.66, 0.37, 1}
    local function styleField(control, isRow, hovered)
        local active = control.selected == true
        local style = active and "active" or (isRow and "menuRow" or "plain")
        Window.PaintControl(control, control:GetFontString(), style, hovered)
        if isRow then control.rail:SetShown(active) end
    end

    local function stylePickerButton(control, isRow, inset)
        local caption = control:GetFontString()
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", control, "LEFT", 12, 0)
        caption:SetPoint("RIGHT", control, "RIGHT", -inset, 0)
        caption:SetJustifyH("LEFT")
        caption:SetWordWrap(false)
        if isRow then
            control.rail = control:CreateTexture(nil, "ARTWORK")
            control.rail:SetPoint("TOPLEFT", 3, -4)
            control.rail:SetPoint("BOTTOMLEFT", 3, 4)
            control.rail:SetWidth(2)
            control.rail:SetColorTexture(unpack(pickerAccent))
        end
        control:SetScript("OnEnter", function(self) styleField(self, isRow, true) end)
        control:SetScript("OnLeave", function(self) styleField(self, isRow, false) end)
        styleField(control, isRow, false)
    end

    local function settingsMenu(height)
        local menu = CreateFrame("Frame", nil, advanced, "BackdropTemplate")
        menu:SetHeight(height)
        menu:SetFrameStrata("DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        Window.Style(menu)
        menu:Hide()
        menu:SetScript("OnHide", function(self)
            if activeMenu ~= self then return end
            activeMenu = nil
            catcher:EnableKeyboard(false)
            catcher:Hide()
            self.trigger.selected = false
            styleField(self.trigger, false, false)
        end)
        return menu
    end

    local function settingsSelector(caption, y, menu, open)
        local selector
        selector = button(advanced, "", 247, 155, y, function()
            local opening = activeMenu ~= menu
            dismissMenu()
            if not opening then return end
            if open and open(selector) then return end
            local level = math.max(panel:GetFrameLevel(), advanced:GetFrameLevel()) + 20
            local strata = panel:GetFrameStrata() or "DIALOG"
            menu:SetFrameStrata(strata)
            catcher:SetFrameStrata(strata)
            menu:SetFrameLevel(level)
            catcher:SetFrameLevel(level - 1)
            activeMenu = menu
            selector.selected = true
            styleField(selector, false, false)
            if not combatLocked() then
                catcher:SetPropagateKeyboardInput(true)
                catcher:EnableKeyboard(true)
            end
            catcher:Show()
            menu:Show()
        end)
        stylePickerButton(selector, false, 27)
        local arrow = selector:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        arrow:SetDesaturated(true)
        arrow:SetVertexColor(0.78, 0.72, 0.61)
        arrow:SetSize(17, 17)
        arrow:SetPoint("RIGHT", -6, 0)
        selector.settingLabel = label(advanced, caption, 14, "TOPLEFT", 18, y - 6)
        selector.standaloneY, selector.menu = y, menu
        menu.trigger = selector
        menu:SetWidth(caption == "Шрифт" and 384 or 247)
        menu:SetPoint("BOTTOMRIGHT", selector, "TOPRIGHT", 0, 4)
        return selector
    end
    local function languagePicker(caption, y, getLanguage, setLanguage, messagePicker)
        local menu = settingsMenu(#Locale.Options * 24 + 12)
        local selector = settingsSelector(caption, y, menu)
        local function previewLanguage(option)
            Locale.PreviewLanguage(option)
            paintSession()
        end
        if not messagePicker then
            menu:HookScript("OnHide", function() previewLanguage(nil) end)
        end
        local choices = {}
        for index, value in ipairs(Locale.Options) do
            local option = value
            local choice = button(menu, "", 1, 6, -6 - (index - 1) * 24, function()
                menu:Hide()
                setLanguage(option)
            end)
            choice:SetHeight(24)
            choice:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6 - (index - 1) * 24)
            stylePickerButton(choice, true, 8)
            choices[option] = choice
            if not messagePicker then
                choices[option]:HookScript("OnEnter", function() previewLanguage(option) end)
                choices[option]:HookScript("OnLeave", function() previewLanguage(nil) end)
            end
        end
        local function paintLanguage(control, value)
            local messageAuto = messagePicker and value == "auto"
            local caption = control:GetFontString()
            caption.recruitmentLocale = messageAuto and Locale.Resolve() or Locale.Resolve(value)
            local font = Locale.Font(caption, panel.workspace and 16 or 14, caption.recruitmentLocale, "auto")
            control:SetText(messageAuto and L("Авто (%s)"):format(Locale.Name(Locale.Resolve(), font)) or Locale.Name(value, font))
        end
        local function refreshLanguage()
            local current = getLanguage()
            paintLanguage(selector, current)
            for option, choice in pairs(choices) do
                choice.selected = current == option
                paintLanguage(choice, option)
                styleField(choice, true, false)
            end
        end
        refreshLanguage()
        Locale.Observe(refreshLanguage, true)
        if messagePicker then Locale.ObserveMessages(refreshLanguage) end
        return selector, menu
    end
    panel.language, panel.languageMenu = languagePicker("Язык интерфейса", -62, Locale.Get, Locale.Set)
    panel.messageLanguage, panel.messageLanguageMenu = languagePicker(
        "Набор шаблонов", -94, Locale.GetMessageLanguage, Locale.SetMessageLanguage, true)
    do
        local y, columns, visibleRows, pitch = -126, 2, 6, 28
        local menu = settingsMenu(visibleRows * pitch + 12)
        menu:EnableMouseWheel(true)
        panel.fontMenu = menu

        local rows, choices, offset = {}, {}, 0
        local paintRows, populate, paintSelection, hideHint
        local selector = settingsSelector("Шрифт", y, menu, function(owner)
            hideHint(owner)
            Locale.RefreshFonts()
            if IsShiftKeyDown and IsShiftKeyDown() and not combatLocked() and addon.Fonts
                and addon.Fonts.Compare(owner, paintSelection) then return true end
            populate(true)
        end)
        hideHint = tooltip(selector, function()
            if addon.Fonts then return addon.Fonts.PickerHint(Locale.Resolve()) end
        end)
        panel.fontChoice = selector
        paintSelection = function()
            selector:SetText(Locale.FontChoiceName(Locale.GetFontChoice()))
        end
        local track = menu:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6)
        track:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -6, 6)
        track:SetWidth(3)
        track:SetColorTexture(0.25, 0.23, 0.20, 1)
        local thumb = menu:CreateTexture(nil, "ARTWORK")
        thumb:SetColorTexture(unpack(pickerAccent))
        thumb:SetWidth(3)
        paintRows = function()
            local current, locale = Locale.EffectiveFontChoice(), Locale.Resolve()
            local totalRows = math.ceil(#choices / columns)
            local scrollable = totalRows > visibleRows
            local trackHeight = visibleRows * pitch
            local thumbHeight = trackHeight * visibleRows / totalRows
            track:SetShown(scrollable)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6 - offset * thumbHeight / visibleRows)
            thumb:SetHeight(math.min(trackHeight, thumbHeight))
            thumb:SetShown(scrollable)
            for index, row in ipairs(rows) do
                local choice = choices[index + offset * columns]
                row.fontID = choice and choice.id
                if choice then
                    row.selected = current == choice.id
                    row:SetWidth(#choices == 1 and 372 or 180)
                    Locale.Font(row:GetFontString(), 14, locale, choice.id)
                    row:SetText(choice.name or Locale.FontChoiceName("auto"))
                    local favorite = Locale.IsFontFavorite(choice.id)
                    row.star.icon:SetTexture("Interface\\AddOns\\GuildWelcomeForever\\Media\\font-star-"
                        .. (favorite and "filled" or "outline") .. ".tga")
                    if favorite then row.star.icon:SetVertexColor(unpack(pickerAccent))
                    else row.star.icon:SetVertexColor(0.65, 0.59, 0.49) end
                    row.star:SetShown(choice.id ~= "auto")
                    styleField(row, true, false)
                end
                row:SetShown(choice ~= nil)
            end
        end
        local function maxOffset()
            return math.max(0, math.ceil(#choices / columns) - visibleRows)
        end
        populate = function(center)
            local fonts = Locale.ListFonts()
            choices = { { id = "auto" } }
            for _, face in ipairs(fonts) do
                if Locale.IsFontFavorite(face.id) then choices[#choices + 1] = face end
            end
            for _, face in ipairs(fonts) do
                if not Locale.IsFontFavorite(face.id) then choices[#choices + 1] = face end
            end
            if center then
                offset = 0
                local current = Locale.EffectiveFontChoice()
                for index, choice in ipairs(choices) do
                    if choice.id == current then
                        offset = math.max(0, math.floor((index - 1) / columns) - math.floor(visibleRows / 2))
                        break
                    end
                end
            end
            offset = math.min(offset, maxOffset())
            menu:SetHeight(math.min(math.ceil(#choices / columns), visibleRows) * pitch + 12)
            paintSelection()
            paintRows()
        end
        local function scroll(_, delta)
            if delta == 0 then return end
            local nextOffset = math.max(0, math.min(maxOffset(), offset - (delta > 0 and 1 or -1)))
            if nextOffset == offset then return end
            Locale.PreviewFont(nil)
            offset = nextOffset
            paintRows()
        end
        local function bindFontAction(control, row, action)
            control:EnableMouseWheel(true)
            control:SetScript("OnMouseWheel", scroll)
            control:HookScript("OnMouseDown", function(self, key)
                if key == "LeftButton" then self.pressedFont = row.fontID end
            end)
            control:SetScript("OnClick", function(self)
                local id, pressed = row.fontID, self.pressedFont
                self.pressedFont = nil
                if not id or not self:IsVisible() or (type(pressed) == "string" and pressed ~= id) then return end
                action(id)
            end)
            control:HookScript("OnEnter", function()
                styleField(row, true, true)
                Locale.PreviewFont(row.fontID)
            end)
            control:HookScript("OnLeave", function()
                styleField(row, true, false)
                Locale.PreviewFont(nil)
            end)
        end
        menu:SetScript("OnMouseWheel", scroll)
        menu:HookScript("OnHide", function() Locale.PreviewFont(nil) end)
        for index = 1, visibleRows * columns do
            local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
            local row = button(menu, "", 180, 6 + column * 185, -6 - line * pitch, nil)
            row:SetHeight(pitch)
            stylePickerButton(row, true, 26)
            row.star = CreateFrame("Button", nil, row)
            row.star:SetPoint("RIGHT", -2, 0)
            row.star:SetSize(20, 24)
            row.star.icon = row.star:CreateTexture(nil, "ARTWORK")
            row.star.icon:SetPoint("CENTER")
            row.star.icon:SetSize(14, 14)
            bindFontAction(row, row, function(id)
                menu:Hide()
                if Locale.SetFontChoice(id) then paintSelection() end
            end)
            tooltip(row.star, function()
                return Locale.IsFontFavorite(row.fontID) and L("Убрать из избранного") or L("В избранное")
            end)
            bindFontAction(row.star, row, function(id)
                if Locale.ToggleFontFavorite(id) then
                    Locale.PreviewFont(nil)
                    populate(false)
                end
            end)
            rows[index] = row
        end
        paintSelection()
        Locale.Observe(function() menu:Hide() paintSelection() end, true)
    end
    local templateHint = label(advanced, "Если своего текста нет, берётся стандартный.", 13, "TOPLEFT", 18, -156)
    panel.templateHint = templateHint
    templateHint:SetWidth(384)
    templateHint:SetMaxLines(2)
    templateHint:SetTextColor(0.73, 0.69, 0.61)

    panel.announcementEnabled, panel.announcementEnabledCaption = checkOption(general, "Публиковать в «Общем»", 18, -104, 384)
    panel.announcementEnabled:SetScript("OnClick", function(self)
        local model, guildKey = state.model, state.guildKey
        local checked = self:GetChecked() == true
        if ownsSettings(model, guildKey) then
            state.settings.announcementEnabled = checked
            refresh()
        elseif state.model == model then
            self:SetChecked(model:IsAnnouncementEnabled())
        end
    end)
    panel.intervalLabel = label(general, "Интервал", 14, "TOPLEFT", 18, -144)
    panel.announcementIntervals = {}
    for index, value in ipairs(Model.AnnouncementIntervals) do
        local minutes = value
        panel.announcementIntervals[minutes] = button(general, "", 66, 118 + (index - 1) * 72, -134, function()
            local model, guildKey = state.model, state.guildKey
            if ownsSettings(model, guildKey) and model:IsAnnouncementEnabled() then
                model:SetAnnouncementInterval(minutes)
                refresh()
            end
        end)
    end
    panel.announcementCountdown = label(general, "", 15, "TOPLEFT", 18, -178)
    panel.announcementCountdown:SetTextColor(0.98, 0.84, 0.56)
    panel.announcementRule = divider(general, -203)
    panel.announcementLabel = label(general, "Текст объявления · {guild}", 14, "TOPLEFT", 18, -215)
    Locale.KeepReadable(panel.announcementLabel)
    panel.announcementSet = label(general, "", 13, "TOPLEFT", 18, -232)
    panel.announcementSet:SetTextColor(0.73, 0.69, 0.61)
    panel.announcementTemplate = input(general, 379, 22, -249, 255)
    Locale.KeepReadable(panel.announcementTemplate)
    panel.announcementTemplate:EnableMouse(true)
    panel.announcementTemplate:SetScript("OnTextChanged", refresh)
    local function saveAnnouncement(_, useDefault)
        local editor, model, guildKey = panel.announcementTemplate, state.model, state.guildKey
        local locale = Locale.MessageLocale()
        local text = useDefault == true and model:GetDefaultAnnouncement() or editor:GetText()
        if not ownsSettings(model, guildKey) or Locale.MessageLocale() ~= locale then return end
        local message, err = model:RenderAnnouncement(state.guild, text)
        if message then
            model:SetAnnouncementTemplate(text)
            panel.announcementDrafts[locale] = nil
            state.announcementInvalid = nil
            editor:SetText(model:GetAnnouncementTemplate())
            if state.model ~= model then return end
            editor:ClearFocus()
        end
        if state.model ~= model then return end
        announcementNotice(message and L("Объявление сохранено.") or err)
    end
    panel.announcementTemplate:SetScript("OnEnterPressed", saveAnnouncement)
    panel.resetAnnouncement = button(general, "По умолчанию", 124, 278, -211, function() saveAnnouncement(nil, true) end)
    panel.announcementPreview = label(general, "", 14, "TOPLEFT", 18, -280)
    Locale.KeepReadable(panel.announcementPreview)
    panel.announcementPreview:SetWidth(384)
    panel.announcementPreview:SetMaxLines(3)
    panel.announcementReplies, panel.announcementRepliesCaption = checkOption(general, "Принимать «+» из Общего", 18, -321, 275)
    local function setAnnouncementReplyChoice(choice)
        local model, guildKey, locale = state.model, state.guildKey, panel.announcementLocale
        if ownsSettings(model, guildKey) and panel.generalView:IsShown() and Locale.MessageLocale() == locale then
            model:SetAnnouncementReplyChoice(choice)
        end
        if state.model == model then refresh() end
    end
    panel.announcementReplies:SetScript("OnClick", function(self) setAnnouncementReplyChoice(self:GetChecked() == true) end)
    panel.announcementRepliesAuto = button(general, "Авто", 96, 306, -321, function() setAnnouncementReplyChoice(nil) end)
    tooltip(panel.announcementReplies, "Принимать «+» из Общего", function()
        return L("Разрешает «+» и короткие ответы вроде «го». В авто нужна стандартная подсказка. Учитывается только подтверждённое объявление.")
    end)
    panel.generalPreviewSurface = previewSurface(general, -220)
    panel.generalPreviewHeading = label(general, "Предпросмотр", 15, "TOPLEFT", 18, -220)
    panel.generalPreviewHeading:Hide()
    panel.announcementLength = label(general, "", 13, "TOPLEFT", 18, -275)
    panel.announcementLength:Hide()
    panel.announcementHistory = label(general, "", 13, "TOPLEFT", 18, -362)
    panel.announcementHistory:SetWidth(282)
    panel.announcementHistory:SetMaxLines(1)
    panel.announcementHistory:SetTextColor(0.68, 0.76, 0.80)
    panel.saveAnnouncement = button(general, "Сохранить", 96, 306, -356, saveAnnouncement, true)
    panel.generalNotice = label(general, "", 13, "TOPLEFT", 18, -380)
    panel.generalNotice:SetWidth(280)
    panel.generalNotice:SetMaxLines(2)
    panel.settingsEditors = {
        panel.minimum, panel.maximum, panel.perRound, panel.delay, panel.template, panel.announcementTemplate,
    }

    panel.search = button(details, "Поиск /who", 96, 306, -101, search, true)
    panel.nativeWho = button(details, "Открыть Who", 86, 122, -101, openNativeWho)
    panel.import = button(details, "Импорт Who", 86, 214, -101, importWho)
    local function changePage(step)
        local arrow = step < 0 and panel.previous or panel.next
        if not arrow:IsEnabled() then return end
        state.page, state.selection = state.page + step, nil
        refresh()
    end
    local function scrollDetails(_, delta)
        if delta ~= 0 then changePage(delta < 0 and 1 or -1) end
    end
    details:EnableMouseWheel(true)
    details:SetScript("OnMouseWheel", scrollDetails)
    panel.previous = button(details, "‹", 26, 18, -101, function() changePage(-1) end)
    panel.pages = label(details, "", 13, "TOPLEFT", 48, -109)
    panel.next = button(details, "›", 26, 90, -101, function() changePage(1) end)
    panel.empty = label(details, "", 14, "TOPLEFT", 18, -139)
    panel.empty:SetWidth(384)
    panel.empty:SetMaxLines(2)
    panel.rows = {}
    panel.addDetailRow = function(index)
        local row = CreateFrame("Button", nil, details)
        row:Hide()
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints()
        row.label = label(row, "", 15, "LEFT", 10, 0)
        Locale.KeepReadable(row.label)
        row.label:SetWidth(177)
        row.label:SetMaxLines(1)
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.74, 0.57, 0.34, 0.15)
        row.detail = label(row, "", 13, "LEFT", 199, 0)
        Locale.KeepReadable(row.detail)
        row.detail:SetWidth(175)
        row.detail:SetMaxLines(1)
        row.detail:SetJustifyH("RIGHT")
        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetPoint("LEFT", 7, 0)
        row.classIcon:SetSize(16, 16)
        row.replyLevel = label(row, "", 13, "LEFT", 28, 0)
        row.replyClass = label(row, "", 13, "LEFT", 202, 0)
        Locale.KeepReadable(row.replyClass)
        for _, spec in ipairs({ { row.replyLevel, 18 }, { row.replyClass, 86 } }) do
            spec[1]:SetWidth(spec[2])
            spec[1]:SetMaxLines(1)
        end
        row.replyLevel:SetTextColor(0.95, 0.81, 0.57)
        row.replyClass:SetTextColor(0.73, 0.69, 0.61)
        row.hideTooltip = tooltip(row, function()
            if row.entry then return row.label:GetText() end
        end, function()
            local entry = row.entry
            local character = row.layout == "candidate" and entry or entry.character
            local level = character and character.level and tostring(character.level) or ""
            local class = character and character.class or ""
            local identity = level ~= "" and class ~= "" and (level .. " · " .. class) or level .. class
            local detail = row.layout == "candidate" and row.candidateStatus or row.detail:GetText()
            local text = identity ~= "" and detail ~= "" and (identity .. "\n" .. detail) or identity .. detail
            return (text:gsub("|", "||"))
        end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", scrollDetails)
        row:SetScript("OnClick", function(self)
            if self.entry then state.selection = self.entry.name refresh() end
        end)
        panel.rows[index] = row
    end

    for index = 1, candidatePageSize do panel.addDetailRow(index) end

    panel.preview = label(details, "", 14, "TOPLEFT", 18, -308)
    Locale.KeepReadable(panel.preview)
    panel.preview:SetWidth(384)
    panel.preview:SetMaxLines(2)
    panel.status = label(details, "", 13, "TOPLEFT", 18, -345)
    Locale.KeepReadable(panel.status)
    panel.status:SetWidth(384)
    panel.status:SetMaxLines(2)
    panel.primary = button(details, "Пригласить", 134, 18, -382, primaryAction, true)
    panel.finish = button(details, "Закрыть отклик", 117, 158, -382, finish)
    panel.blockContact = button(details, "Не писать", 121, 281, -382, blockSelected)
    tooltip(panel.blockContact, "Не писать", function()
        return L("Исключить из рассылки и убрать из очереди откликов. Отменить можно в списке «Не писать».")
    end)
    panel.command = input(details, 121, 281, -382, 145)
    Locale.KeepReadable(panel.command)
    panel.command:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    panel.command:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    panel:SetScript("OnHide", function(self)
        local request = state.navigation
        if not clearViewFocus(request, true) then return end
        if not self.workspace and self.suppressBadgeOnHide ~= true and not state.hideBadge
            and GuildWelcomeForeverDB.showRecruitmentBadge ~= false then
            showCompact()
        end
    end)
    panel:SetScript("OnUpdate", updateVisibleStatus)
    fitRecruiter(panel)
    Window.Attach(panel, handle, GuildWelcomeForeverDB, "recruitmentWindowPosition", nil, panel.fitHeight)
    tinsert(UISpecialFrames, panel:GetName())
    return panel
end

ensurePanel = function(request)
    syncGuild()
    if not state.model or (request and state.navigation ~= request) then
        return false
    end
    if not panel then
        panel = build()
        request = request or beginNavigation()
        if not showView(nil, request) then return false end
        loadSettings()
    end
    return not request or state.navigation == request
end

local function arrangeRecruitment(workspace, request)
    if state.navigation ~= request then return end
    workspace = workspace or false
    local width = workspace and workspace.contentWidth or panelWidth
    local changedMode = panel.layoutWorkspace ~= workspace
    if not changedMode and panel.layoutWidth == width then return end
    local advanced = panel.advancedView
    if changedMode and not panel.workspace then panel.standaloneAdvanced = advanced:IsShown() end
    Window.Dock(panel, workspace)
    if state.navigation ~= request or panel.workspace ~= workspace then return end
    if workspace then workspace.recruitment = panel end
    if changedMode then
        local increase = workspace and 2 or 0
        for control, size in pairs(panel.layoutFonts) do
            local locale = cleanString(control.messageLocale) or cleanString(control.previewLocale)
                or cleanString(control.recruitmentLocale)
            Locale.Font(control, size + increase, locale)
            if state.navigation ~= request or panel.workspace ~= workspace then return end
        end
    end
    local inset = workspace and 0 or navigationHeight
    local function topLeft(control, x, y)
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
    end
    local tabWidth = (width - 36 - 5 * 6) / 6
    for index, control in ipairs(panel.navigationOrder) do
        control:SetSize(workspace and tabWidth or control.tabWidth, workspace and 28 or 26)
        topLeft(control, workspace and 18 + (index - 1) * (tabWidth + 6) or control.tabX, -8 - inset)
    end
    for _, view in ipairs({ panel.settingsView, panel.detailsView, panel.whisperView,
        panel.generalView, panel.statisticsView, panel.blockedView }) do
        view:ClearAllPoints()
        view:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -inset)
        view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT")
    end
    topLeft(panel.sessionDot, 18, -53 - inset)
    topLeft(panel.sessionStatus, 32, -48 - inset)
    panel.sessionToggle:SetWidth(workspace and 120 or 103)
    topLeft(panel.sessionToggle, workspace and width - 138 or 299, -42 - inset)
    local metricsX = width * 0.34
    local metricWidth = (width - 158 - metricsX) / #panel.sessionMetrics
    panel.sessionStatus:SetWidth(workspace and metricsX - 56 or 259)
    for index, metric in ipairs(panel.sessionMetrics) do
        metric:SetWidth(workspace and metricWidth - 8 or 110)
        topLeft(metric, workspace and metricsX + (index - 1) * metricWidth or 18 + (index - 1) * 130,
            workspace and -50 or -74 - inset)
    end
    panel.sessionRule:ClearAllPoints()
    panel.sessionRule:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -94 - inset)
    panel.sessionRule:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -94 - inset)
    local general, whisper = panel.generalView, panel.whisperView
    local function position(control, view, x, y, dockX, dockY)
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", view, "TOPLEFT", workspace and dockX or x, workspace and dockY or y)
    end
    local stats = panel.statisticsView
    local statColumnWidth = (width - 56) / 2
    local contactsX = 38 + statColumnWidth
    position(panel.statisticsTitle, stats, 20, -105, 18, -109)
    position(panel.contactsTitle, stats, 494, -105, contactsX, -109)
    position(panel.statSessionTitle, stats, 18, -141, 18 + statColumnWidth - 212, -139)
    position(panel.statTotalTitle, stats, 18, -141, 18 + statColumnWidth - 105, -139)
    position(panel.statSearchTitle, stats, 18, -245, 18, -232)
    local dockedY = { -162, -192, -255, -285, -162, -192, -252, -222, -315 }
    for index, row in ipairs(panel.statRows) do
        local right = index >= 5 and index <= 8
        position(row, stats, 12, -136 - (index - 1) * 23, right and contactsX or 18, dockedY[index])
        row:SetSize(workspace and statColumnWidth or 396, workspace and 28 or 23)
        row.caption:SetWidth(workspace and statColumnWidth - (index <= 2 and 221 or 110) or 286)
        Locale.Bind(row.caption, workspace and panel.statDockCaptions[index] or row.originalCaption)
    end
    for _, item in ipairs({ panel.contactsTitle, panel.statSearchTitle, panel.statSessionTitle, panel.statTotalTitle,
        panel.statRows[9], panel.statSession[1], panel.statSession[2], panel.cooldownTrack }) do item:SetShown(not not workspace) end
    if not workspace then panel.cooldownFill:Hide() end
    panel.cooldownWidth = statColumnWidth - 16
    panel.cooldownTrack:SetWidth(workspace and panel.cooldownWidth or 1)
    position(panel.cooldownTrack, stats, 18, -270, contactsX + 8, -288)
    if panel.openJournal then panel.openJournal:SetShown(not workspace) end
    panel.statRule:SetShown(not workspace)
    position(panel.statFootnote, stats, 18, -338, 18, -353)
    position(panel.statRecovery, stats, 18, -363, 18, -374)
    panel.statRecovery:SetWidth(workspace and width - 36 or 384)
    local details = panel.detailsView
    position(panel.search, details, 306, -101, width - 130, -101)
    position(panel.import, details, 214, -101, width - 264, -101)
    position(panel.nativeWho, details, 122, -101, width - 398, -101)
    panel.search:SetWidth(workspace and 112 or 96)
    panel.import:SetWidth(workspace and 128 or 86)
    panel.nativeWho:SetWidth(workspace and 128 or 86)
    for _, label in ipairs({ panel.preview, panel.status, panel.empty }) do
        label:SetWidth(workspace and width - 36 or detailListWidth)
    end
    local leftWidth = math.floor((width - 56) * 0.53)
    local rightX, rightWidth = 38 + leftWidth, width - 56 - leftWidth
    local function layoutEditor(view, editor, caption, set, preview, surface, heading, bytes, reset, save, notice, public)
        local y = public and -202 or -112
        local originalY = public and -249 or -134
        position(editor, view, 22, originalY, 18, y - 60)
        position(caption, view, 18, public and -215 or -110, 18, y)
        position(set, view, 18, public and -232 or -165, 18, y - 25)
        position(reset, view, public and 278 or 176, public and -211 or -240, 18, y - 101)
        position(save, view, 306, public and -356 or -240, 149, y - 101)
        position(notice, view, 18, public and -380 or -275, 18, y - (public and 163 or 132))
        position(preview, view, 18, public and -280 or -186, rightX + 14, y - 44)
        position(heading, view, 18, y, rightX + 14, y - 14)
        editor:SetWidth(workspace and leftWidth or 379)
        notice:SetWidth(workspace and leftWidth or (public and 280 or 384))
        preview:SetWidth(workspace and rightWidth - 28 or 384)
        preview:SetMaxLines(workspace and 5 or 3)
        heading:SetShown(not not workspace)
        surface:SetShown(not not workspace)
        if workspace then
            surface:ClearAllPoints()
            surface:SetPoint("TOPLEFT", view, "TOPLEFT", rightX, y)
            surface:SetSize(rightWidth, 142)
            position(bytes, view, 18, -110, rightX + 14, y - 113)
        elseif not public then
            bytes:ClearAllPoints()
            bytes:SetPoint("TOPRIGHT", view, "TOPRIGHT", -18, -110)
        end
    end
    layoutEditor(whisper, panel.template, panel.whisperLabel, panel.whisperSet, panel.example,
        panel.whisperPreviewSurface, panel.whisperPreviewHeading, panel.length, panel.resetWhisper,
        panel.saveWhisper, panel.whisperNotice, false)
    layoutEditor(general, panel.announcementTemplate, panel.announcementLabel, panel.announcementSet, panel.announcementPreview,
        panel.generalPreviewSurface, panel.generalPreviewHeading, panel.announcementLength, panel.resetAnnouncement,
        panel.saveAnnouncement, panel.generalNotice, true)
    panel.announcementLength:SetShown(not not workspace)
    panel.announcementEnabled:SetHitRectInsets(0, 26 - (workspace and leftWidth or 384), 0, 0)
    panel.announcementEnabledCaption:SetWidth((workspace and leftWidth or 384) - 30)
    position(panel.intervalLabel, general, 18, -144, rightX, -112)
    local intervalWidth = math.min(100, (rightWidth - 18) / #Model.AnnouncementIntervals)
    for index, minutes in ipairs(Model.AnnouncementIntervals) do
        local interval = panel.announcementIntervals[minutes]
        interval:SetWidth(workspace and intervalWidth or 66)
        position(interval, general, 118 + (index - 1) * 72, -134, rightX + (index - 1) * (intervalWidth + 6), -139)
    end
    position(panel.announcementCountdown, general, 18, -178, 18, -141)
    position(panel.announcementHistory, general, 18, -362, 18, -169)
    position(panel.announcementReplies, general, 18, -321, 18, -333)
    position(panel.announcementRepliesCaption, general, 48, -328, 48, -340)
    position(panel.announcementRepliesAuto, general, 306, -321, leftWidth - 78, -333)
    panel.announcementCountdown:SetWidth(workspace and leftWidth or 384)
    panel.announcementHistory:SetWidth(workspace and leftWidth or 282)
    panel.announcementRule:ClearAllPoints()
    panel.announcementRule:SetPoint("TOPLEFT", general, "TOPLEFT", 18, workspace and -190 or -203)
    panel.announcementRule:SetPoint("TOPRIGHT", general, "TOPRIGHT", -18, workspace and -190 or -203)
    panel.headerFill:SetHeight(93 + inset)
    if workspace then panel:SetBackdropBorderColor(0, 0, 0, 0)
    else panel:SetBackdropBorderColor(0.30, 0.28, 0.24, 1) end
    panel.dragHeader:SetShown(not workspace)
    panel.dragHeader:EnableMouse(not workspace)
    panel.collapse:SetShown(not workspace)
    panel.advancedToggle:SetShown(not workspace)
    panel.notificationHeading:SetShown(not not workspace)
    panel.pacingHeading:SetShown(not not workspace)
    panel.languageHeading:SetShown(not not workspace)
    panel.advancedRule:SetShown(not workspace)
    local settings = panel.settingsView
    local columnWidth = (width - 66) / 2
    local advancedX = 30 + columnWidth
    for index, heading in ipairs({ panel.searchHeading, panel.notificationHeading, panel.pacingHeading, panel.languageHeading }) do
        local x = index % 2 == 1 and 18 or advancedX + 18
        local y = index <= 2 and -109 or -236
        local rule = panel.settingsRules[index]
        position(heading, settings, 18, -108, x, y)
        heading:SetTextColor(workspace and 0.92 or 0.78, workspace and 0.86 or 0.73, workspace and 0.72 or 0.63)
        rule:SetShown(not not workspace)
        if workspace then
            rule:ClearAllPoints()
            rule:SetPoint("TOPLEFT", settings, "TOPLEFT", x, y - 21)
            rule:SetWidth(columnWidth)
        end
    end
    position(panel.levelsLabel, settings, 18, -135, 18, -145)
    position(panel.levelsDash, settings, 126, -134, 126, -144)
    position(panel.minimum, settings, 75, -127, 75, -137)
    position(panel.maximum, settings, 141, -127, 141, -137)
    position(panel.zone, settings, 225, -127, 225, -137)
    position(panel.zoneCaption, settings, 255, -134, 255, -144)
    position(panel.repeatHeading, settings, 18, -155, 18, -175)
    local blockedButtonWidth = workspace and 226 or 200
    panel.openBlocked:SetWidth(blockedButtonWidth)
    position(panel.openBlocked, settings, 402 - blockedButtonWidth, panel.openBlocked.standaloneY,
        18 + columnWidth - blockedButtonWidth, -229)
    local repeatWidth = (columnWidth - 4 * (#repeatChoices - 1)) / #repeatChoices
    for index, choice in ipairs(repeatChoices) do
        local control = panel.repeatButtons[choice[1]]
        control:SetWidth(workspace and repeatWidth or choice[3])
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", settings, "TOPLEFT",
            workspace and 18 + (index - 1) * (repeatWidth + 4) or control.settingX, workspace and -191 or -173)
    end
    panel.navigation.whisper:SetShown(not not workspace)
    panel.navigation.general:SetShown(not not workspace)
    for _, key in ipairs({ "messageRule", "messageHeading", "openWhisper", "openGeneral",
        "guildRule", "guildHeading", "openManagement", "openWelcome" }) do
        if panel[key] then panel[key]:SetShown(not workspace) end
    end
    advanced:ClearAllPoints()
    advanced:SetPoint("TOPLEFT", settings, "TOPLEFT", workspace and advancedX or 0,
        workspace and -101 or panel.advancedOffset)
    local selectorX = 184
    local selectorWidth = workspace and columnWidth - selectorX + 18 or 247
    for index, selector in ipairs({ panel.language, panel.messageLanguage, panel.fontChoice }) do
        local y = -162 - (index - 1) * 31
        selector:SetWidth(selectorWidth)
        position(selector, advanced, 155, selector.standaloneY, selectorX, y)
        position(selector.settingLabel, advanced, 18, selector.standaloneY - 6, 18, y - 6)
        selector.settingLabel:SetWidth(workspace and selectorX - 29 or 135)
        local menu = selector.menu
        menu:ClearAllPoints()
        local fontPicker = selector == panel.fontChoice
        menu:SetWidth(fontPicker and 384 or math.max(selectorWidth, 218))
        menu:SetPoint("BOTTOMRIGHT", selector, "TOPRIGHT", 0, 4)
    end
    position(panel.templateHint, advanced, 18, -156, 18, -256)
    panel.templateHint:SetWidth(workspace and columnWidth or 384)
    for index, option in ipairs({
        { panel.autoInvite, panel.autoInviteCaption, 18, 195 },
        { panel.showOnLogin, panel.showOnLoginCaption, 225, 177 },
    }) do
        local control, caption, x, hitWidth = unpack(option)
        local y = -36 - (index - 1) * 35
        position(control, advanced, x, -36, 18, y)
        position(caption, advanced, x + 30, -43, 48, y - 7)
        hitWidth = workspace and columnWidth or hitWidth
        caption:SetWidth(hitWidth - 30)
        control:SetHitRectInsets(0, 26 - hitWidth, 0, 0)
    end
    for _, row in ipairs({
        { panel.perRoundLabel, 18, -14, 18, -275 }, { panel.perRound, 170, -6, 184, -267 },
        { panel.delayLabel, 225, -14, 18, -309 }, { panel.delay, 307, -6, 184, -301 },
    }) do
        local control, x, standaloneY, dockX, dockY = unpack(row)
        local parent = workspace and settings or advanced
        control:SetParent(parent)
        position(control, parent, x, standaloneY, dockX, dockY)
    end
    advanced:SetShown(not not workspace or panel.standaloneAdvanced == true)
    if state.navigation ~= request or panel.workspace ~= workspace then return end
    panel.layoutWorkspace, panel.layoutWidth = workspace, width
    return true
end

function addon.ReflowDockedRecruitment(workspace)
    if panel and panel.workspace == workspace and panel:IsVisible() then
        local request = state.navigation
        arrangeRecruitment(workspace, request)
        if state.navigation == request and panel.workspace == workspace then refresh() end
    end
end

local function showRecruitment(view, request, fromFrame, workspace)
    if not ensurePanel(request) then
        if state.navigation == request then
            print(L("Рекрутинг: настройки ещё не загрузились. Попробуй после входа персонажем."))
        end
        return false
    end
    if not state.guild then
        display(L("Для рекрутинга нужно состоять в гильдии."))
    elseif state.tab == "candidates" and state.candidatesAt and not hasFreshCandidates() then
        display(L("Список кандидатов устарел. Обнови поиск /who."))
    end
    if arrangeRecruitment(workspace, request) and not view then view = panel.currentView end
    if state.navigation ~= request or (view and not showView(view, request)) then return false end
    if not panel:IsShown() and not workspace then
        fitRecruiter(panel)
        Window.MatchPosition(panel, fromFrame)
    end
    if state.navigation ~= request then return false end
    panel:Show()
    if not panel:IsShown() or state.navigation ~= request then return false end
    refresh()
    if not panel:IsShown() or state.navigation ~= request then return false end
    if not view and panel.statisticsView:IsShown() and addon.RequestPersonalGuildInvites then
        addon.RequestPersonalGuildInvites()
        if state.navigation ~= request then return false end
    end
    if not workspace and addon.HideGuildManagement and addon.HideGuildManagement() == false then return false end
    if state.navigation ~= request then return false end
    if not workspace and addon.HideWelcome then addon.HideWelcome() end
    if state.navigation ~= request then return false end
    if not workspace then
        if compact then compact:Hide() end
        if mini then mini:Hide() end
    end
    if state.navigation ~= request then return false end
    state.hideBadge = nil
    return true
end

function addon.OpenRecruitment(view, fromFrame, workspace)
    if not workspace and addon.OpenGuildWorkspace then
        local embedded = addon.OpenGuildWorkspace("recruitment", view)
        if embedded ~= nil then return embedded end
    end
    local request = beginNavigation()
    local wasShown = panel and panel:IsShown()
    local ok, result = pcall(showRecruitment, view, request, fromFrame, workspace)
    if state.navigation ~= request then return false end
    if (not ok or not result) and not wasShown and panel and panel:IsShown() then
        pcall(hidePanelWithoutBadge)
    end
    if state.navigation ~= request then return false end
    if ok then
        lastError = nil
        return result
    else
        lastError = tostring(result)
        print(L("Рекрутинг: окно не открылось. Подробности — /grecruit status"))
    end
    return false
end

function addon.HideRecruitment()
    beginNavigation()
    if panel and panel:IsShown() then
        if panel.workspace then return addon.HideGuildManagement() end
        panel:Hide()
    end
end

function addon.HideEmbeddedRecruitment(workspace)
    if panel and panel.workspace == workspace then panel:Hide() end
end

function addon.OnGuildJoin(name, clubID, guildName, resolvedKey)
    if isSecret(clubID) or isSecret(guildName) or isSecret(resolvedKey) or not syncGuild() then return false end
    local model, guildKey = state.model, state.guildKey
    if clubID ~= nil then
        local expectedClub = addon.GuildIdentity.ClubKey(clubID)
        if not expectedClub or guildKey ~= "club:" .. expectedClub then return false end
    elseif guildName ~= nil then
        local expectedGuild = cleanString(guildName)
        if not expectedGuild or guildKey ~= "name:" .. expectedGuild then return false end
    end
    local key = resolvedKey == nil and Model.NameKey(name) or cleanString(resolvedKey)
    if not key then return false end
    local timestamp, elapsed = now(), runtimeClock()
    local function ownsOutcome()
        return ownsGuild(guildKey) and state.model == model
    end
    if not ownsOutcome() then return false end
    if model:MarkInvitedKey(key, timestamp, elapsed, ownsOutcome) then refresh() end
    return ownsOutcome()
end

function addon.OnGuildInviteConfirmed(name, lineId)
    local guild = syncGuild()
    local model, session, guildKey = state.model, state.session, state.guildKey
    local key = Model.NameKey(name)
    if not key then return end
    local hasReceiptID = not isSecret(lineId) and type(lineId) == "number"
        and lineId >= 1 and lineId <= 9007199254740991 and lineId % 1 == 0
    if hasReceiptID then
        if recentInviteLines[lineId] then return end
        local previous = inviteLineRing[nextInviteLine]
        if previous then recentInviteLines[previous] = nil end
        inviteLineRing[nextInviteLine], recentInviteLines[lineId] = lineId, true
        nextInviteLine = nextInviteLine % inviteReceiptLimit + 1
    end
    if not guild or (state.inviteReceiptReadyAt and runtimeClock() < state.inviteReceiptReadyAt) then return end
    local timestamp, elapsed = now(), runtimeClock()
    local function ownsOutcome()
        return ownsGuild(guildKey) and state.model == model and state.session == session
    end
    if not ownsOutcome() then return end
    -- The named success closes the reply. Count only receipts that can be deduplicated.
    local counted = hasReceiptID and model:RecordGuildInviteKey(timestamp, key, elapsed, ownsOutcome)
    if state.model ~= model or state.session ~= session then return end
    if counted then session:RecordInvite() end
    if model:MarkInvitedKey(key, timestamp, elapsed, ownsOutcome) then
        display(L("Запрос приглашения для ") .. name .. ".")
        refresh()
    elseif counted and ownsOutcome() then
        paintSession()
    end
end

local function dismissGuildInviteReply(name, message, checkPermission)
    if not syncGuild() then return end
    local model, guildKey = state.model, state.guildKey
    if checkPermission and hasInvitePermission() == false then return end
    local key = Model.NameKey(name)
    if not key then return end
    local timestamp, elapsed = now(), runtimeClock()
    local function ownsOutcome()
        return ownsGuild(guildKey) and state.model == model
    end
    if not ownsOutcome() then return end
    if model:DismissKey(key, timestamp, elapsed, ownsOutcome) then
        if message then display(message) end
        refresh()
    end
end

function addon.OnGuildInviteFailed(name, message)
    dismissGuildInviteReply(name, message)
end

if forever and C_GuildInfo and type(C_GuildInfo.Invite) == "function" and type(hooksecurefunc) == "function" then
    -- Observe Blizzard's invite call after it runs. The chat draft never reaches this hook.
    pcall(hooksecurefunc, C_GuildInfo, "Invite", function(target)
        local blocked = state.blockedNativeInvite
        state.blockedNativeInvite = nil
        if blocked and blocked.at == runtimeClock() then
            if blocked.own then display(L("WoW заблокировал приглашение. Отклик остался в «Ответах».")) end
            return
        end
        local name = cleanString(target)
        if name then dismissGuildInviteReply(name, nil, true) end
    end)
end

local function reflowVisibleWindows()
    if panel and panel:IsShown() then
        Window.Reflow(panel, fitRecruiter)
    end
    if compact and compact:IsShown() then
        Window.Reflow(compact, function(frame) Window.Fit(frame, compactWidth, compactHeight) end)
    end
    if mini and mini:IsShown() then
        Window.Reflow(mini, function(frame) Window.Fit(frame, iconSize, iconSize) end)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:RegisterEvent("INITIAL_CLUBS_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
events:RegisterEvent("CHAT_MSG_WHISPER")
events:RegisterEvent("CHAT_MSG_CHANNEL")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, rawMessage, rawName, ...)
    if event == "ADDON_LOADED" then
        if rawMessage == "AntraktFonts" then
            Locale.RefreshFonts()
        end
        if rawMessage == addonName then
            BINDING_NAME_GUILDRECRUITFOREVER_NEXT = L("Действие рекрутера (доп. клавиша)")
        end
        return
    end
    if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        reflowVisibleWindows()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if not state.welcomedIntoWorld and GuildWelcomeForeverDB then
            state.welcomedIntoWorld = true
            syncGuild()
            if GuildWelcomeForeverDB.showRecruitmentBadge ~= false and not (panel and panel:IsShown()) then
                showCompact()
            elseif state.session and state.session.running then
                ensurePanel()
            end
            if state.session and state.session.running then
                changeLocation()
                setInputActive(true)
            end
        else
            changeLocation()
        end
        return
    end
    if event == "ZONE_CHANGED_NEW_AREA" then changeLocation() return end
    if event == "PLAYER_LOGOUT" then
        saveManualPreferences()
        if state.session and state.session.running then
            state.model:RecordSessionDisconnect(now())
            state.session:SetRunning(false)
            setInputActive(false)
        end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if state.session and state.session.running then setInputActive(true) end
        return
    end
    if event == "PLAYER_GUILD_UPDATE" or event == "INITIAL_CLUBS_LOADED" then
        if state.model then
            local previous = state.session
            syncGuild()
            if state.session ~= previous and state.session.running and ensurePanel() then
                changeLocation()
            else
                refresh()
            end
        end
        return
    end
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local source, api = cleanString(rawMessage), cleanString(rawName)
        if not api then return end
        if forever and (api == "C_GuildInfo.Invite" or api == "C_GuildInfo.Invite()") then
            state.blockedNativeInvite = { at = runtimeClock(), own = source == addonName }
            return
        end
        if source ~= addonName then return end
        local chatCall = api:find("SendChatMessage", 1, true)
        if chatCall and state.chatInvocation then
            local request = state.chatInvocation
            if state.publicSend == request and state.model == request.model then
                state.publicSend = nil
                if state.lastUnconfirmedPost == request then state.lastUnconfirmedPost = nil end
                announcementNotice(L("WoW заблокировал объявление."))
            elseif request.attempt then
                request.model:ResolveWhisper(request.attempt, false)
                local elapsed = runtimeClock()
                if state.outbound ~= request or state.model ~= request.model then return end
                request.session:Skip(request.key, elapsed)
                for index, draft in ipairs(state.pendingDrafts) do
                    if draft == request then table.remove(state.pendingDrafts, index) break end
                end
                state.outbound = nil
                pauseWhispers(request.session, L("WoW заблокировал личку. Рекрутинг продолжится после паузы."), elapsed)
            end
        elseif state.invokingInvite and api:find("Invite", 1, true) then
            local token = state.invokingInvite
            token.blocked = true
            local elapsed = runtimeClock()
            if state.model ~= token.model or state.session ~= token.session then return end
            state.inviteRetryAt = elapsed + 30
            display(L("WoW заблокировал приглашение. Отклик остался в «Ответах»."))
        end
        return
    end
    if event == "CHAT_MSG_CHANNEL" then
        local receipt, timestamp = state.lastUnconfirmedPost, runtimeClock()
        if state.lastUnconfirmedPost ~= receipt then return end
        if receipt and timestamp >= receipt.expires then
            state.lastUnconfirmedPost = nil
            return
        end
        if not receipt or cleanString(rawMessage) ~= receipt.message then return end
        local channel, guid = select(6, ...), cleanString(select(10, ...))
        local ok, rawPlayerGUID = pcall(UnitGUID, "player")
        local playerGUID = ok and cleanString(rawPlayerGUID)
        if not isSecret(channel) and channel == receipt.channel and playerGUID and guid == playerGUID then
            local confirmedAt = now()
            if not ownsGuild(receipt.guildKey) or state.model ~= receipt.model
                or state.lastUnconfirmedPost ~= receipt then return end
            if state.publicSend == receipt then state.publicSend = nil end
            state.lastUnconfirmedPost = nil
            receipt.model:ConfirmAnnouncement(confirmedAt, receipt.acceptsShortReplies, timestamp)
            announcementNotice(L("Объявление опубликовано в канале «Общий»."))
            paintSession()
        end
        return
    end
    local message, name = cleanString(rawMessage), cleanString(rawName)
    if not message or not name then return end
    if event == "CHAT_MSG_WHISPER_INFORM" then
        if not state.pendingDrafts or not syncGuild() then return end
        local model, guildKey, drafts = state.model, state.guildKey, state.pendingDrafts
        local elapsed = runtimeClock()
        local timestamp = now()
        local key = Model.NameKey(name)
        local function ownsDrafts()
            return ownsGuild(guildKey) and state.model == model and state.pendingDrafts == drafts
        end
        if not ownsDrafts() then return end
        local pending = pendingFor(key, message, elapsed)
        if pending and not pending.confirming then
            local function ownsReceipt()
                return ownsDrafts() and pendingFor(key, message, elapsed) == pending
            end
            pending.confirming = true
            if state.manualEdit and state.manualEdit.pending == pending then state.manualEdit = nil end
            local recorded, reason
            if pending.attempt then
                recorded = model:ResolveWhisper(pending.attempt, true, elapsed)
            else
                recorded, reason = model:RecordWhisperKey(pending.key, pending.name, timestamp, elapsed, pending.character, ownsReceipt)
            end
            pending.confirming = nil
            if not ownsDrafts() then return end
            local receipt, index = pendingFor(key, message, elapsed)
            if receipt ~= pending then return end
            if state.outbound == pending then state.outbound = nil end
            table.remove(drafts, index)
            if recorded then
                state.lastWhisperAt = elapsed
                local session = pending.session or state.session
                session:RecordContact(elapsed, pending.session ~= nil)
            end
            display(recorded and L("Личка отправлена. Ждём ginv.") or reason)
            if recorded and state.tab == "candidates" and state.selection == pending.name then
                advanceCandidate()
            end
            refresh()
        end
    elseif syncGuild() then
        local model, session, guildKey = state.model, state.session, state.guildKey
        local key, realmKey = playerKeys()
        local sender = Model.NameKey(name)
        if sender and (sender == key or sender == realmKey) then return end
        local elapsed = runtimeClock()
        local timestamp = now()
        local function ownsReply(fromAnnouncement)
            return ownsGuild(guildKey) and state.model == model and state.session == session
                and (not fromAnnouncement or session.running)
        end
        if not ownsReply() then return end
        local reply, result, entry = model:RecordReply(name, message, timestamp, session.running, elapsed, ownsReply)
        if (reply or result) and not ownsReply() then return end
        if reply then
            local guid = cleanString(select(10, ...))
            if guid and guid:match("^Player%-%d+%-%x+$") and type(GetPlayerInfoByGUID) == "function" then
                local ok, class, classFile, _, _, _, _, _, level = pcall(GetPlayerInfoByGUID, guid)
                if not ownsReply() then return end
                if ok then model:UpdateReplyCharacter(entry, { level = level, class = class, classFile = classFile }) end
                if state.model ~= model or state.session ~= session then return end
            end
            display(L("Новый отклик от ") .. reply.name .. ".")
            if not forever or state.settings.inviteOnReply == true then
                print(L("|cffffd100Рекрутер:|r ") .. reply.name .. L(" хочет вступить. Открой «Ответы»."))
                local sound = SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE
                if forever and type(PlaySound) == "function" and not isSecret(sound) and type(sound) == "number" then
                    pcall(PlaySound, sound)
                end
            end
            refresh()
        elseif result == "withdrawn" then
            display(forever and L("Отклик отозван.") or L("Отклик отозван. Автоинвайт пропущен."))
            refresh()
        end
    end
end)

SLASH_GUILDRECRUITERFOREVER1 = "/grecruit"
BINDING_HEADER_GUILDRECRUITFOREVER = "Antrakt Guild Recruiter"
BINDING_NAME_GUILDRECRUITFOREVER_NEXT = L("Действие рекрутера (доп. клавиша)")
Locale.ObserveMessages(function()
    if not panel or not state.model then return end
    local locale, previous, model = Locale.MessageLocale(), panel.announcementLocale, state.model
    if previous and previous ~= locale then
        local load = panel.messageLoad
        local announcementLocale, whisperLocale = panel.announcementTemplate.messageLocale, panel.template.messageLocale
        local announcement = announcementLocale and panel.announcementTemplate:GetText()
        local whisper = whisperLocale and panel.template:GetText()
        if state.model ~= model or panel.messageLoad ~= load or panel.announcementLocale ~= previous
            or Locale.MessageLocale() ~= locale then return end
        if announcementLocale then panel.announcementDrafts[announcementLocale] = announcement end
        if whisperLocale then panel.whisperDrafts[whisperLocale] = whisper end
        panel.announcementLocale = locale
        state.announcementInvalid = nil
        if not loadMessageEditors(model, locale) then return end
        announcementNotice(nil)
        refresh()
    end
end)
Locale.Observe(function()
    BINDING_NAME_GUILDRECRUITFOREVER_NEXT = L("Действие рекрутера (доп. клавиша)")
    if not panel or not state.model then return end
    display(nil)
    announcementNotice(nil)
    paintRepeat()
    refresh()
end)
GuildRecruiterForeverNext = function() runNext() end
SlashCmdList.GUILDRECRUITERFOREVER = function(input)
    local command = (input or ""):match("^%s*(.-)%s*$")
    if command == "stats" then
        addon.OpenRecruitment("statistics")
        return
    end
    if command == "status" then
        local report = (L("Guild Recruiter | настройки: %s | окно: %s | гильдия: %s | поиск: %s")):format(
            GuildWelcomeForeverDB and L("да") or L("нет"), panel and L("создано") or L("не создано"),
            state.guild and L("да") or L("нет"), state.search and L("идёт") or L("готов"))
        print(report)
        if lastError then print(lastError) end
        if state.status then print(state.status) end
        if WhoSearch.GetStatus then print(WhoSearch:GetStatus()) end
        return
    end
    if command == "compact" then
        state.hideBadge = nil
        showCompact(false)
        return
    end
    if command == "hide" then
        state.hideBadge = true
        addon.HideRecruitment()
        if compact then compact:Hide() end
        if mini then mini:Hide() end
        return
    end
    if command == "stop" then
        if state.session and state.session.running then stopSession(L("Отправка и поиск остановлены.")) end
        return
    end
    if command == "resetpos" then
        local db = GuildWelcomeForeverDB
        if db then
            if panel then Window.Reset(panel, db, "recruitmentWindowPosition") end
            if compact then Window.Reset(compact, db, "recruitmentCompactPosition") end
            if mini then Window.Reset(mini, db, "recruitmentIconPosition") end
            db.recruitmentWindowPosition, db.recruitmentCompactPosition, db.recruitmentIconPosition = nil, nil, nil
        end
        return
    end
    if panel and panel:IsShown() then addon.HideRecruitment() else addon.OpenRecruitment() end
end
