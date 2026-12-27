local addonName, addon = ...
local Locale = addon.Localization
local L = Locale.Text
local Draft = addon.ChatDraft
local model = addon and addon.RecruitmentModel
local limit = 255
local echoWait = 10
local quickEchoLimit = 32
local panelWidth, panelHeight = 460, 225
local joinRetryDelays = { 1, 2, 4 }
local quickGreetings = {
    ruRU = { "Привет!", "Приветик!", "Ку-ку!" },
    enUS = { "Hi!", "Hey!", "Hello!" },
    deDE = { "Hallo!", "Hey!", "Hi!" },
    esES = { "¡Hola!", "¡Buenas!", "¡Ey!" },
    frFR = { "Salut !", "Coucou !", "Bonjour !" },
    itIT = { "Ciao!", "Ehi!", "Salve!" },
    ptBR = { "Oi!", "Olá!", "E aí!" },
    koKR = { "안녕하세요!", "안녕!", "반가워요!" },
    zhCN = { "你好！", "嗨！", "哈喽！" },
    zhTW = { "你好！", "嗨！", "哈囉！" },
}
local queue, recent = {}, {}
local retiredGreetings = {}
local quickGreetingEchoUntil = {}
local pendingClubEvents, systemJoins = {}, {}
local clearingDrafts = {}
local guild, draft, deferredClear, db, panel
local quickDraft
local guildClub, guildAvailable
local guildRevision = 0
local isSecret = issecretvalue or function() return false end

local function cleanString(value)
    return not isSecret(value) and type(value) == "string" and value or nil
end

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function characterName(value)
    local name = cleanString(value)
    if not name then return nil end
    return trim(name:match("|Hplayer:([^:|]+)") or name:match("|h%[([^%]]+)%]|h") or name)
end

local function joinPattern(format)
    format = cleanString(format)
    if not format then return nil end
    local startAt, endAt = format:find("%%1%$s")
    if not startAt then startAt, endAt = format:find("%s", 1, true) end
    if not startAt then return nil end
    local function escape(text)
        return (text:gsub("([^%w])", "%%%1"))
    end
    return "^" .. escape(format:sub(1, startAt - 1)) .. "(.+)" .. escape(format:sub(endAt + 1)) .. "$"
end

local guildJoin = joinPattern(ERR_GUILD_JOIN_S)
local guildLeave = joinPattern(ERR_GUILD_LEAVE_S)
local guildInvite = joinPattern(ERR_GUILD_INVITE_S)
local guildPlayerNotFound = joinPattern(ERR_GUILD_PLAYER_NOT_FOUND_S)
local guildInviteFailures, guildInviteFailureByType = {}, {}
for _, name in ipairs({
    "ERR_ALREADY_IN_GUILD_S",
    "ERR_ALREADY_INVITED_TO_GUILD_S",
    "ERR_GUILD_DECLINE_S",
    "ERR_GUILD_DECLINE_AUTO_S",
}) do
    local pattern = joinPattern(_G[name])
    local errorType = _G["LE_GAME_" .. name]
    if pattern then
        guildInviteFailures[#guildInviteFailures + 1] = pattern
        if type(errorType) == "number" then guildInviteFailureByType[errorType] = pattern end
    end
end

local function reportInviteFailure(message, errorType)
    if not addon.OnGuildInviteFailed then return end
    local name
    if errorType == nil then
        -- A generic "player not found" chat line has no guild context.
        for _, pattern in ipairs(guildInviteFailures) do
            name = characterName(message:match(pattern))
            if name then break end
        end
    else
        local pattern = errorType == LE_GAME_ERR_GUILD_PLAYER_NOT_FOUND_S and guildPlayerNotFound
            or guildInviteFailureByType[errorType]
        name = pattern and characterName(message:match(pattern))
    end
    if name then addon.OnGuildInviteFailed(name, message) end
end

local function guildMembership()
    if type(IsInGuild) ~= "function" then return nil, false end
    local ok, result = pcall(IsInGuild)
    if ok and not isSecret(result) and type(result) == "boolean" then return result, true end
    return nil, true
end

local function guildClubKey()
    if not C_Club or type(C_Club.GetGuildClubId) ~= "function" then return end
    local ok, value = pcall(C_Club.GetGuildClubId)
    if ok then return addon.GuildIdentity.ClubKey(value) end
end

local function heldGreeting(message, now)
    for text, record in pairs(retiredGreetings) do
        if now >= record.waitUntil then retiredGreetings[text] = nil end
    end
    return retiredGreetings[message]
end

local function holdGreeting(record, now)
    record.waitUntil = record.waitUntil or now + echoWait
    if now < record.waitUntil then retiredGreetings[record.message] = record end
end

local function holdQuickGreeting(message)
    local now, count, oldest, earliest = GetTime(), 0, nil, math.huge
    for text, expires in pairs(quickGreetingEchoUntil) do
        if expires <= now or text == message then
            quickGreetingEchoUntil[text] = nil
        else
            count = count + 1
            if expires < earliest then oldest, earliest = text, expires end
        end
    end
    if count >= quickEchoLimit then quickGreetingEchoUntil[oldest] = nil end
    quickGreetingEchoUntil[message] = now + echoWait
end

function addon.TrackQuickGreetingEcho(edit)
    local record = quickDraft
    if not record or not record.attemptedWrite or record.detached or isSecret(edit) or record.edit ~= edit then return end
    local getActive = Draft.GetActiveReader()
    if not getActive then return end
    local ok, message = pcall(function()
        if not Draft.Owns(record, getActive) then return end
        local text = cleanString(edit:GetText())
        local substitute = ChatFrameUtil and ChatFrameUtil.SubstituteChatMessageBeforeSend
        if text and substitute then text = cleanString(substitute(text)) end
        if model.IsPlainMessage(text) and Draft.Owns(record, getActive) then return text end
    end)
    if ok and message and quickDraft == record then
        record.sentMessage = message
        holdQuickGreeting(message)
    end
end

if ChatFrameUtil and type(ChatFrameUtil.DeactivateChat) == "function" and type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, ChatFrameUtil, "DeactivateChat", function(edit)
        if isSecret(edit) then return end
        -- Chat activates the same EditBox again for unrelated messages.
        if draft and draft.edit == edit then
            draft.detached = true
            draft.waitUntil = draft.waitUntil or GetTime() + echoWait
        end
        if quickDraft and quickDraft.edit == edit then
            local record = quickDraft
            quickDraft = nil
            record.detached = true
            if record.attemptedWrite and not record.sentMessage then holdQuickGreeting(record.message) end
        end
        if deferredClear and deferredClear.edit == edit then deferredClear.detached = true end
        for record in pairs(clearingDrafts) do
            if record.edit == edit then record.detached = true end
        end
    end)
end

local function clearOwnedDraft(record, retry)
    if not record.attemptedWrite or record.detached then return end
    local getActive = Draft.GetActiveReader()
    if not getActive then return end
    clearingDrafts[record] = true
    local ok, readable, cleared = pcall(Draft.Clear, record, record.message, getActive)
    clearingDrafts[record] = nil
    if (not ok or not readable) and retry and C_Timer and C_Timer.After then
        deferredClear = record
        C_Timer.After(0, function()
            if deferredClear ~= record then return end
            deferredClear = nil
            clearOwnedDraft(record, false)
        end)
    end
    if cleared and retiredGreetings[record.message] == record then retiredGreetings[record.message] = nil end
    return ok and cleared
end

local function cancelDraft()
    if not draft then return end
    local record = draft
    draft = nil
    if not record.attemptedWrite then return end
    local now = GetTime()
    heldGreeting(record.message, now)
    if not clearOwnedDraft(record, true) then holdGreeting(record, now) end
end

local function cancelQuickDraft()
    local record = quickDraft
    quickDraft = nil
    if record and record.attemptedWrite and not clearOwnedDraft(record, true) and not record.sentMessage then
        holdQuickGreeting(record.message)
    end
end

local function currentGuild()
    local revision = guildRevision
    local member, membershipAPI = guildMembership()
    local readable, guildName = pcall(GetGuildInfo, "player")
    local name = readable and cleanString(guildName)
    local clubAPI = C_Club and type(C_Club.GetGuildClubId) == "function"
    local club = member ~= false and clubAPI and guildClubKey()
    if guildRevision ~= revision then return nil end
    if name == "" then name = nil end
    if member == false then name = nil end
    if member ~= false and ((membershipAPI and member == nil) or not name or (clubAPI and not club)) then
        if guildAvailable then guildRevision = guildRevision + 1 end
        revision = guildRevision
        guildAvailable = false
        cancelDraft()
        if guildRevision == revision then cancelQuickDraft() end
        -- Departures can still be attributed to a verified club while its name is loading.
        if guildRevision == revision and member == true then return nil, club end
        return nil
    end
    local ownerClub, available = name and club or nil, name ~= nil
    local renamed = name ~= guild
    local switched = (guildClub and ownerClub and guildClub ~= ownerClub) or (not (guildClub and ownerClub) and renamed)
    if renamed or guildClub ~= ownerClub or guildAvailable ~= available then
        guildRevision = guildRevision + 1
    end
    revision = guildRevision
    guild, guildClub, guildAvailable = name, ownerClub, available
    if switched then queue, recent = {}, {} end
    if switched or renamed then cancelDraft() end
    if guildRevision ~= revision then return end
    if quickDraft and quickDraft.guildRevision ~= guildRevision then cancelQuickDraft() end
    if guildRevision == revision then return guild end
end

local function render(template, name, guildName)
    local tokens = { name = name, guild = guildName }
    return trim((template:gsub("{(%a+)}", tokens)))
end

local function readTemplate()
    return trim(panel.editor:GetText():gsub("[\r\n]", " "))
end

local function previewMessage(template)
    return render(template or readTemplate(), queue[1] and queue[1].name or L("Арсений"), guild or L("Название гильдии"))
end

local function refresh()
    if not panel then return end
    local revision = panel.previewRevision + 1
    panel.previewRevision = revision
    local message = previewMessage()
    local valid = model.IsPlainMessage(message)
    local preview = valid and message or ""
    if not valid and message ~= "" then
        preview = #message > limit and L("Готовое сообщение длиннее 255 байт.")
            or L("Введи обычный текст приветствия без команд и разметки.")
    end
    local previewLocale = valid and Locale.MessageLocale() or false
    if panel.previewLocale ~= previewLocale then
        panel.previewLocale = previewLocale
        Locale.Font(panel.preview, panel.workspace and 17 or 15, previewLocale or nil)
    end
    if panel.previewRevision ~= revision then return end
    panel.preview:SetText(preview)
    Locale.PaintTemplateSet(panel.welcomeSet)
    if panel.previewRevision ~= revision then return end
    panel.status:SetText(queue[1] and (L("В очереди: %d. Следующий: %s")):format(#queue, queue[1].name)
        or L("Очередь пока пуста"))
    panel.length:SetText((L("%d / %d байт")):format(#message, limit))
    panel.length:SetTextColor(#message > limit and 1 or 0.8, #message > limit and 0.3 or 0.8, 0.8)
    panel.prepare:SetEnabled(guildAvailable and queue[1] ~= nil and valid)
    panel.skip:SetEnabled(queue[1] ~= nil)
    if panel.resetTemplate then
        local default = model.GetDefaultWelcome()
        panel.resetTemplate:SetEnabled(panel.editor:GetText() ~= default or model.GetWelcomeTemplate(db) ~= default)
    end
end

local function notice(text)
    print("|cffffd100Guild Welcome:|r " .. text)
end

local function claimClubEvent(club, memberID)
    local members = pendingClubEvents[club]
    if not members then members = {} pendingClubEvents[club] = members end
    local pending = { club = club, memberID = memberID, members = members, ownerQueue = guildClub == club and queue or nil }
    members[memberID] = pending
    return pending
end

local function isPendingClubEvent(pending)
    return pending.members[pending.memberID] == pending
end

local function releaseClubEvent(pending)
    if not isPendingClubEvent(pending) then return end
    local members = pending.members
    members[pending.memberID] = nil
    if not next(members) then pendingClubEvents[pending.club] = nil end
end

local function ownsNewcomerQueue(owner, ownerClub, ownerQueue, pending)
    local current = currentGuild()
    return current and guildClub == ownerClub and (ownerClub or current == owner)
        and queue == ownerQueue and (not pending or isPendingClubEvent(pending))
end

local function pruneRecent(now)
    for index = #recent, 1, -1 do
        if now - recent[index].at >= 30 then table.remove(recent, index) end
    end
end

-- An ID identifies one membership. Keep only the original and latest alternate spelling.
local function findMembership(key, memberID)
    local found, list, position
    for _, entries in ipairs({ queue, recent }) do
        for index, entry in ipairs(entries) do
            if memberID and entry.memberID then
                if entry.memberID == memberID then return entry, entries, index end
            elseif key and (entry.key == key or entry.alias == key) then
                -- A name-only event cannot disambiguate two known memberships.
                if found then return false, nil, nil, found end
                found, list, position = entry, entries, index
            end
        end
    end
    return found, list, position
end

local function removeMembership(entry, list, index)
    table.remove(list, index)
    if list == queue then
        if draft and draft.entry == entry then cancelDraft() end
        refresh()
    end
end

local function addNewcomer(value, pending, systemJoin)
    local owner = currentGuild()
    local ownerClub, ownerQueue = guildClub, queue
    if not owner or (pending and (ownerClub ~= pending.club or pending.ownerQueue ~= ownerQueue
        or not isPendingClubEvent(pending))) then return end
    local character = characterName(value)
    local selfName = characterName(UnitName("player"))
    local key, selfKey, name = character, selfName, character
    if model then
        key, name = model.ResolveIdentity(character)
        selfKey = model.NameKey(selfName)
    end
    if not key or key == "" or key == selfKey or not name or name == "" then return true end
    local lookup = pending or systemJoin
    local memberID = pending and pending.memberID
    local now = GetTime()
    if not ownsNewcomerQueue(owner, ownerClub, ownerQueue, pending) then return end
    if lookup.departed and lookup.departed[key] then return true end
    if addon and addon.OnGuildJoin and (not pending or not pending.reported) then
        if pending then pending.reported = true end
        local reported = addon.OnGuildJoin(character, ownerClub, owner, key)
        if pending and reported == false then
            pending.reported = nil
            return
        end
        if not ownsNewcomerQueue(owner, ownerClub, ownerQueue, pending) then return end
    end
    if lookup.departed and lookup.departed[key] then return true end
    pruneRecent(now)
    local entry, list, index = findMembership(key, memberID)
    if entry == false then return true end
    if entry then
        if memberID then entry.memberID = memberID end
        if key ~= entry.key and key ~= entry.alias then
            -- System chat may have queued the new spelling before the club linked it to this ID.
            local other, source, position = findMembership(key)
            entry.alias = key
            if other and not other.memberID then
                if source == recent and (list == queue or other.at > entry.at) then
                    other.memberID, other.alias = memberID, entry.key
                    removeMembership(entry, list, index)
                else
                    removeMembership(other, source, position)
                end
            end
        end
        return true
    end
    if #queue >= 25 then return true end
    queue[#queue + 1] = { key = key, name = name, memberID = memberID }
    refresh()
    notice((L("В гильдию вступил %s. Открыть приветствие: /gwelcome")):format(name))
    return true
end

local function departureContext()
    local owner, club = currentGuild()
    if owner then return queue, guildClub end
    if club then return club == guildClub and queue or pendingClubEvents[club], club end
end

local function discardDeparted(key, memberID, club, ownerQueue)
    -- Only lookups already in flight can refer to the membership that just ended.
    if key then
        local function invalidate(lookups)
            for _, lookup in pairs(lookups) do
                lookup.departed = lookup.departed or {}
                lookup.departed[key] = true
            end
        end
        if club and pendingClubEvents[club] then invalidate(pendingClubEvents[club]) end
        -- Pending lookups may precede the new guild's active queue.
        if queue ~= ownerQueue then return end
        invalidate(systemJoins)
    end
    local entry, list, index, first = findMembership(key, memberID)
    if entry == false and #recent > 0 then
        -- Only a previously matched waiting entry may become unambiguous during this read.
        local owner = queue
        local now = GetTime()
        if queue ~= owner then return end
        pruneRecent(now)
        entry, list, index = findMembership(key, memberID)
        if entry ~= first or list ~= queue then return end
    end
    if entry then removeMembership(entry, list, index) end
end

local function removeFirst(entry, record)
    if not entry or queue[1] ~= entry or draft ~= record then return end
    local at = GetTime()
    if queue[1] ~= entry or draft ~= record then return end
    table.remove(queue, 1)
    if record and retiredGreetings[record.message] == record then retiredGreetings[record.message] = nil end
    draft = nil
    entry.at = at
    if #recent >= 128 then table.remove(recent, 1) end
    recent[#recent + 1] = entry
    refresh()
end

local function ownsGreeting(record)
    return currentGuild() == record.guild and guildClub == record.club and queue[1] == record.entry
end

local function idleChatForGreeting()
    if Draft.IsChatLocked() then
        notice(L("Чат сейчас ограничен. Попробуй позже."))
        return
    end
    local openChat, getActive, reason = Draft.GetIdleChat()
    if reason then
        notice(reason == "busy" and L("Сначала закрой текущий ввод в чате.")
            or L("Не удалось открыть игровой чат."))
    end
    return openChat, getActive
end

local function openGuildEditor(openChat, getActive)
    local ok, edit = pcall(openChat, nil, DEFAULT_CHAT_FRAME)
    if not ok or isSecret(edit) or not edit then
        notice(L("Не удалось открыть поле чата гильдии."))
        return
    end
    local changed, channel, blocked = pcall(function()
        local opened = getActive()
        if isSecret(opened) or opened ~= edit then return end
        if cleanString(edit:GetText()) ~= "" then return end
        if Draft.IsChatLocked() then return nil, true end
        opened = getActive()
        if isSecret(opened) or opened ~= edit or cleanString(edit:GetText()) ~= "" then return end
        opened = getActive()
        if isSecret(opened) or opened ~= edit then return end
        edit:SetChatType("GUILD")
        return cleanString(edit:GetChatType())
    end)
    if blocked then
        notice(L("Чат сейчас ограничен. Попробуй позже."))
    elseif not changed or channel ~= "GUILD" then
        notice(L("Клиент не переключил чат на канал гильдии."))
    else
        return edit
    end
end

local function clearTruncatedGreeting(record, actual, getActive)
    local message = record.message
    if actual and #actual > 0 and #actual < #message and message:sub(1, #actual) == actual then
        Draft.Clear(record, actual, getActive)
    end
end

local function stageGreetingWrite(record, getActive, isCurrent, verifyWrite)
    if not Draft.CanStage(record, getActive) or not isCurrent() then return false end
    record.attemptedWrite = true
    Draft.Write(record, record.message)
    if not verifyWrite(true) then return false end
    local edit = record.edit
    if isCurrent() and edit.UpdateHeader then
        pcall(edit.UpdateHeader, edit)
    end
    return true
end

function addon.DraftQuickGuildGreeting()
    if not currentGuild() then return false end
    local revision = guildRevision
    local openChat, getActive = idleChatForGreeting()
    if not openChat then return false end
    local locale = Locale.MessageLocale()
    local choices = quickGreetings[locale == "esMX" and "esES" or locale] or quickGreetings.enUS
    local now, available = GetTime(), {}
    -- Both buttons send through the same chat box. A matching echo has no draft identifier.
    for _, choice in ipairs(choices) do
        if not (draft and draft.message == choice and (not draft.waitUntil or now < draft.waitUntil))
            and not heldGreeting(choice, now) then
            available[#available + 1] = choice
        end
    end
    if #available == 0 then
        notice(L("Ждём подтверждение предыдущего приветствия."))
        return false
    end
    local message = available[math.random(#available)]
    if guildRevision ~= revision then return false end
    local edit = openGuildEditor(openChat, getActive)
    if not edit or not currentGuild() or guildRevision ~= revision then return false end
    local record = { edit = edit, kind = "GUILD", message = message, guildRevision = revision }
    quickDraft = record
    local function isCurrent() return quickDraft == record end
    local function verifyWrite(allowTrim)
        local actual = cleanString(edit:GetText())
        if not isCurrent() or not Draft.Owns(record, getActive) or Draft.WasEdited(record) then return false end
        if allowTrim then clearTruncatedGreeting(record, actual, getActive) end
        return actual == message
    end
    local ok, verified = pcall(function()
        if not stageGreetingWrite(record, getActive, isCurrent, verifyWrite) then return false end
        return currentGuild() and verifyWrite(false) and isCurrent()
    end)
    if ok and verified then return true end
    if quickDraft == record then
        cancelQuickDraft()
    elseif not quickDraft and not draft then
        -- Revocation can run before the client's SetText has finished writing.
        clearOwnedDraft(record, true)
    end
    notice(L("Не удалось подтвердить черновик. Проверь текст и канал чата."))
    return false
end

local function prepare()
    if not currentGuild() or not queue[1] then refresh() return end
    local record = { guild = guild, club = guildClub, entry = queue[1], kind = "GUILD" }
    local message = render(readTemplate(), record.entry.name, record.guild)
    if not model.IsPlainMessage(message) or not ownsGreeting(record) then return end
    record.message = message
    local openChat, getActive = idleChatForGreeting()
    if not openChat then return end
    local now = GetTime()
    local previous = draft
    if previous and not previous.attemptedWrite then return end
    if previous then holdGreeting(previous, now) end
    if (previous and now < previous.waitUntil) or heldGreeting(message, now)
        or (quickGreetingEchoUntil[message] or 0) > now then
        notice(L("Ждём подтверждение предыдущего приветствия."))
        return
    end
    panel.editor:ClearFocus()
    if draft ~= previous or not ownsGreeting(record) then refresh() return end
    if not Draft.IsIdle(getActive) then notice(L("Сначала закрой текущий ввод в чате.")) return end
    if draft ~= previous then return end
    draft, deferredClear = nil, nil
    local edit = openGuildEditor(openChat, getActive)
    if not edit then return end
    if not ownsGreeting(record) or draft then refresh() return end
    record.edit, draft = edit, record
    local knownMismatch, lostOwnership
    local function isCurrent() return draft == record end
    local function verifyWrite(allowTrim)
        local actual = cleanString(edit:GetText())
        local owned = Draft.Owns(record, getActive)
        lostOwnership = owned == false
        knownMismatch = lostOwnership or Draft.WasEdited(record) or (actual ~= nil and actual ~= message)
        if allowTrim and owned then clearTruncatedGreeting(record, actual, getActive) end
        return owned and not knownMismatch and actual == message
    end
    local written, verified = pcall(stageGreetingWrite, record, getActive, isCurrent, verifyWrite)
    local owns = isCurrent() and ownsGreeting(record)
    -- The final guild read can move focus or change the edit box.
    if owns and isCurrent() and written and verified then
        written, verified = pcall(verifyWrite, false)
    end
    if not owns or draft ~= record then
        if draft == record then cancelDraft()
        elseif not draft then clearOwnedDraft(record, true) end
        refresh()
        return
    end
    if not written or not verified then
        if not record.attemptedWrite or knownMismatch then
            draft = nil
            if lostOwnership then
                local now = GetTime()
                heldGreeting(record.message, now)
                holdGreeting(record, now)
            end
        end
        notice(L("Не удалось подтвердить черновик. Проверь текст и канал чата."))
        return
    end
end

local function makeLabel(parent, size)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Locale.Font(label, size)
    label:SetJustifyH("LEFT")
    return label
end

local function makeButton(parent, text, width, callback, primary)
    local window = addon.RecruitmentWindow
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 26)
    window.Style(button)
    local caption = makeLabel(button, 14)
    caption:SetPoint("LEFT", 5, 0)
    caption:SetPoint("RIGHT", -5, 0)
    caption:SetJustifyH("CENTER")
    caption:SetMaxLines(1)
    button:SetFontString(caption)
    Locale.Bind(button, text)
    local function paint(hover)
        local enabled = button:IsEnabled()
        window.PaintControl(button, caption, enabled and (primary and "primary" or "plain") or "disabled", hover and enabled)
    end
    button:SetScript("OnEnter", function() paint(true) end)
    button:SetScript("OnLeave", function() paint(false) end)
    button:SetScript("OnEnable", function() paint(false) end)
    button:SetScript("OnDisable", function() paint(false) end)
    button:SetScript("OnClick", callback)
    paint(false)
    return button
end

local function fitPanel(frame)
    addon.RecruitmentWindow.Fit(frame, panelWidth, panelHeight)
end

local function buildPanel()
    panel = CreateFrame("Frame", "GuildWelcomeForeverPanel", UIParent, "BackdropTemplate")
    panel.workspace = false
    panel:Hide()
    panel:SetSize(panelWidth, panelHeight)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    addon.RecruitmentWindow.Style(panel, 36)
    tinsert(UISpecialFrames, panel:GetName())

    local title = makeLabel(panel, 18)
    panel.title = title
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetTextColor(0.95, 0.91, 0.81)
    Locale.Bind(title, "Приветствие в гильдии")
    local close = makeButton(panel, "×", 28, function() panel:Hide() end)
    close:SetPoint("TOPRIGHT", -12, -8)
    panel.close = close

    local hint = makeLabel(panel, 13)
    panel.hint = hint
    hint:SetPoint("TOPLEFT", 16, -46)
    hint:SetWidth(panelWidth - 166)
    hint:SetMaxLines(1)
    Locale.Bind(hint, "Шаблон: {name} — имя новичка, {guild} — гильдия")

    panel.welcomeSet = makeLabel(panel, 13)
    panel.welcomeSet:SetPoint("TOPLEFT", 16, -61)
    panel.welcomeSet:SetTextColor(0.73, 0.69, 0.61)
    local editor = CreateFrame("EditBox", nil, panel)
    addon.RecruitmentWindow.StyleInput(editor)
    panel.editor = editor
    editor:SetPoint("TOPLEFT", 20, -79)
    editor:SetPoint("TOPRIGHT", -20, -79)
    editor:SetHeight(28)
    editor:SetAutoFocus(false)
    editor:SetMaxLetters(255)
    panel.templateLocale, panel.templateDrafts = Locale.MessageLocale(), {}
    Locale.Font(editor, 14, panel.templateLocale)
    Locale.KeepReadable(editor)
    editor:SetText(model.GetWelcomeTemplate(db))
    editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    panel.preview = makeLabel(panel, 15)
    Locale.KeepReadable(panel.preview)
    panel.previewLocale, panel.previewRevision = false, 0
    panel.preview:SetPoint("TOPLEFT", 16, -115)
    panel.preview:SetPoint("TOPRIGHT", -16, -115)
    panel.preview:SetMaxLines(3)
    panel.previewSurface = panel:CreateTexture(nil, "BACKGROUND")
    panel.previewSurface:SetPoint("TOPLEFT", 16, -115)
    panel.previewSurface:SetPoint("TOPRIGHT", -16, -115)
    panel.previewSurface:SetHeight(63)
    panel.previewSurface:SetColorTexture(0.105, 0.100, 0.089, 1)
    panel.previewSurface:Hide()
    panel.status = makeLabel(panel, 14)
    Locale.KeepReadable(panel.status)
    panel.status:SetPoint("BOTTOMLEFT", 16, 56)
    panel.length = makeLabel(panel, 13)
    panel.length:SetPoint("BOTTOMRIGHT", -16, 56)
    editor:SetScript("OnTextChanged", refresh)

    local function save(_, reset)
        local locale = Locale.MessageLocale()
        local template = reset == true and model.GetDefaultWelcome() or readTemplate()
        if Locale.MessageLocale() ~= locale then return end
        local message = previewMessage(template)
        if not model.IsPlainMessage(template) or not model.IsPlainMessage(message) then
            notice((#template > limit or #message > limit) and L("Готовое сообщение длиннее 255 байт.")
                or L("Введи обычный текст приветствия без команд и разметки."))
            return
        end
        model.SetWelcomeTemplate(db, template)
        panel.templateDrafts[locale] = nil
        if reset == true then editor:SetText(template) else refresh() end
        editor:ClearFocus()
        notice(L("Шаблон сохранён."))
    end

    editor:SetScript("OnEnterPressed", save)
    local saveButton = makeButton(panel, "Сохранить", 106, save)
    panel.saveTemplate = saveButton
    saveButton:SetPoint("BOTTOMLEFT", 16, 14)
    panel.resetTemplate = makeButton(panel, "По умолчанию", 130, function() save(nil, true) end)
    panel.resetTemplate:SetPoint("TOPRIGHT", -16, -38)
    panel.prepare = makeButton(panel, "Вставить в чат", 150, prepare, true)
    panel.prepare:SetPoint("BOTTOMRIGHT", -16, 14)
    panel.skip = makeButton(panel, "Пропустить", 110, function()
        local entry = queue[1]
        cancelDraft()
        removeFirst(entry)
    end)
    panel.skip:SetPoint("RIGHT", panel.prepare, "LEFT", -8, 0)
    if addon and addon.OpenRecruitment then
        local recruitment = makeButton(panel, "Рекрутинг", 102, function() addon.OpenRecruitment() end)
        recruitment:SetPoint("TOPRIGHT", -48, -8)
        panel.recruitment = recruitment
    end
    panel:SetScript("OnHide", function()
        cancelDraft()
        editor:ClearFocus()
    end)
    local window = addon and addon.RecruitmentWindow
    if window then
        local handle = CreateFrame("Frame", nil, panel)
        handle:SetPoint("TOPLEFT", 0, 0)
        handle:SetSize(300, 41)
        panel.dragHeader = handle
        window.Attach(panel, handle, db, "welcomeWindowPosition")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:RegisterEvent("UI_INFO_MESSAGE")
events:RegisterEvent("CHAT_MSG_GUILD")
if C_Club and C_Club.GetGuildClubId and C_Club.GetMemberInfo then
    events:RegisterEvent("CLUB_MEMBER_ADDED")
    events:RegisterEvent("CLUB_MEMBER_REMOVED")
end
if C_Club and C_Club.GetGuildClubId then events:RegisterEvent("INITIAL_CLUBS_LOADED") end

local function readClubJoin(clubID, pending, attempt)
    local memberID, eventClub = pending.memberID, pending.club
    local currentClub = guildClubKey()
    if not isPendingClubEvent(pending) then return end
    if currentClub == eventClub and currentGuild() and guildClub == eventClub and isPendingClubEvent(pending) then
        if pending.ownerQueue and pending.ownerQueue ~= queue then
            releaseClubEvent(pending)
            return
        end
        pending.ownerQueue = queue
        local ok, member = pcall(C_Club.GetMemberInfo, clubID, memberID)
        if ok then
            local info, own = addon.GuildIdentity.CheckedMember(member, memberID)
            local name = info and cleanString(info.name)
            if own or (name and name ~= "" and addNewcomer(name, pending)) then
                releaseClubEvent(pending)
                return
            end
        end
    end
    if not isPendingClubEvent(pending) then return end
    if pending.ownerQueue and pending.ownerQueue ~= queue then
        releaseClubEvent(pending)
        return
    end
    local delay = joinRetryDelays[attempt]
    if delay and C_Timer and C_Timer.After then
        currentClub = guildClubKey()
        local membership = guildMembership()
        if isPendingClubEvent(pending) and membership ~= false
            and (currentClub == eventClub
                or (not currentClub and (membership == true or guildClub == eventClub))) then
            C_Timer.After(delay, function()
                if isPendingClubEvent(pending) then readClubJoin(clubID, pending, attempt + 1) end
            end)
            return
        end
    end
    releaseClubEvent(pending)
end

events:SetScript("OnEvent", function(_, event, first, second, ...)
    if event == "ADDON_LOADED" and first == addonName then
        if type(GuildWelcomeForeverDB) ~= "table" then GuildWelcomeForeverDB = {} end
        db = GuildWelcomeForeverDB
        model.GetWelcomeTemplate(db)
        model.MigrateRecruitmentTemplates(db)
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "INITIAL_CLUBS_LOADED" then
        currentGuild()
        refresh()
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if panel and panel:IsShown() and addon.RecruitmentWindow then addon.RecruitmentWindow.Reflow(panel, fitPanel) end
    elseif event == "UI_ERROR_MESSAGE" or event == "UI_INFO_MESSAGE" then
        local message = cleanString(second)
        if message and not isSecret(first) and type(first) == "number" then
            local invited = first == LE_GAME_ERR_GUILD_INVITE_S and guildInvite
                and characterName(message:match(guildInvite))
            if invited and addon.OnGuildInviteConfirmed then
                addon.OnGuildInviteConfirmed(invited)
            else
                reportInviteFailure(message, first)
            end
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        local message = cleanString(first)
        if not message then return end
        local joined = guildJoin and message:match(guildJoin)
        local left = guildLeave and message:match(guildLeave)
        if joined then
            local lookup = {}
            systemJoins[lookup] = lookup
            addNewcomer(joined, nil, lookup)
            systemJoins[lookup] = nil
        elseif left then
            local ownerQueue, ownerClub = departureContext()
            if not ownerQueue then return end
            local name = characterName(left)
            local key = model and model.NameKey(name) or name
            local currentQueue, club = departureContext()
            -- The pending club can become the active guild during the name lookup.
            if key and club == ownerClub and (currentQueue == ownerQueue or pendingClubEvents[club] == ownerQueue) then
                discardDeparted(key, nil, club, ownerQueue)
            end
        else
            local invited = guildInvite and characterName(message:match(guildInvite))
            if invited and addon.OnGuildInviteConfirmed then
                addon.OnGuildInviteConfirmed(invited, select(9, ...))
            else
                reportInviteFailure(message)
            end
        end
    elseif (event == "CLUB_MEMBER_ADDED" or event == "CLUB_MEMBER_REMOVED") and not isSecret(second) and second then
        local eventClub = addon.GuildIdentity.ClubKey(first)
        if not eventClub then return end
        -- A club lookup can process another event for the same member before returning.
        local pending = claimClubEvent(eventClub, second)
        if event == "CLUB_MEMBER_ADDED" then
            readClubJoin(first, pending, 1)
        else
            currentGuild()
            if not isPendingClubEvent(pending) then return end
            releaseClubEvent(pending)
            if guildClub == eventClub and (not pending.ownerQueue or pending.ownerQueue == queue) then
                discardDeparted(nil, second)
            end
        end
    elseif event == "CHAT_MSG_GUILD" and currentGuild() then
        local record = draft
        if not record or not record.attemptedWrite or record.entry ~= queue[1] or cleanString(first) ~= record.message then return end
        local senderGUID = cleanString(select(10, ...))
        local ok, identity = pcall(UnitGUID, "player")
        local playerGUID = ok and cleanString(identity)
        local receivedAt = GetTime()
        if senderGUID and playerGUID and senderGUID == playerGUID and draft == record and ownsGreeting(record)
            and draft == record and (not record.waitUntil or receivedAt < record.waitUntil)
            and (quickGreetingEchoUntil[record.message] or 0) <= receivedAt then
            removeFirst(record.entry, record)
        end
    end
end)

local function arrangeWelcome(workspace)
    local width = workspace and workspace.contentWidth or panelWidth
    panel.minimumWorkspaceHeight = workspace and 245 or nil
    local height = workspace and math.max(panel.minimumWorkspaceHeight, workspace.contentHeight or 0) or panelHeight
    if panel.workspace == workspace then
        if workspace then
            panel:SetSize(width, height)
            if panel.workspace ~= workspace then return false end
            panel.hint:SetWidth(width - 32)
        end
        return panel.workspace == workspace
    end
    addon.RecruitmentWindow.Dock(panel, workspace)
    if panel.workspace ~= workspace then return false end
    panel:SetSize(width, height)
    if panel.workspace ~= workspace then return false end
    panel.hint:SetWidth(workspace and width - 32 or panelWidth - 166)
    local increase = workspace and 2 or 0
    for _, font in ipairs({ { panel.title, 18 }, { panel.hint, 13 }, { panel.length, 13 }, { panel.status, 14 },
        { panel.editor, 14, panel.templateLocale }, { panel.preview, 15, panel.previewLocale or nil } }) do
        if panel.workspace ~= workspace then return false end
        Locale.Font(font[1], font[2] + increase, font[3])
    end
    for _, button in ipairs({ panel.saveTemplate, panel.resetTemplate, panel.skip, panel.prepare }) do
        local label = button:GetFontString()
        if panel.workspace ~= workspace then return false end
        Locale.Font(label, 14 + increase)
    end
    if panel.workspace ~= workspace then return false end
    panel.saveTemplate:SetWidth(workspace and 120 or 106)
    panel.resetTemplate:SetWidth(workspace and 148 or 130)
    panel.skip:SetWidth(workspace and 130 or 110)
    panel.prepare:SetWidth(workspace and 172 or 150)
    panel.previewSurface:SetShown(not not workspace)
    panel.preview:ClearAllPoints()
    panel.preview:SetPoint("TOPLEFT", workspace and 28 or 16, workspace and -123 or -115)
    panel.preview:SetPoint("TOPRIGHT", workspace and -28 or -16, workspace and -123 or -115)
    panel.resetTemplate:ClearAllPoints()
    if workspace then
        panel.resetTemplate:SetPoint("LEFT", panel.saveTemplate, "RIGHT", 8, 0)
        panel.previewSurface:ClearAllPoints()
        panel.previewSurface:SetPoint("TOPLEFT", 16, -115)
        panel.previewSurface:SetPoint("BOTTOMRIGHT", -16, 82)
    else
        panel.resetTemplate:SetPoint("TOPRIGHT", -16, -38)
    end
    if workspace then panel:SetBackdropBorderColor(0, 0, 0, 0)
    else panel:SetBackdropBorderColor(0.30, 0.28, 0.24, 1) end
    panel.close:SetShown(not workspace)
    if panel.recruitment then panel.recruitment:SetShown(not workspace) end
    if panel.dragHeader then panel.dragHeader:EnableMouse(not workspace) end
    return panel.workspace == workspace
end

function addon.ReflowDockedWelcome(workspace)
    if panel and panel.workspace == workspace and panel:IsVisible() then arrangeWelcome(workspace) end
end

local function openWelcome(workspace)
    if not db then return false end
    if not workspace and addon.OpenGuildWorkspace then
        local embedded = addon.OpenGuildWorkspace("welcome")
        if embedded ~= nil then return embedded end
    end
    workspace = workspace or false
    if panel and panel:IsShown() and panel.workspace == workspace then return true end
    currentGuild()
    if not panel then buildPanel() end
    if not arrangeWelcome(workspace) then return false end
    if workspace then workspace.welcome = panel
    elseif addon.RecruitmentWindow then addon.RecruitmentWindow.Reflow(panel, fitPanel) end
    refresh()
    panel:Show()
    if not panel:IsShown() then return false end
    if not workspace and addon.HideGuildManagement and addon.HideGuildManagement() == false then
        panel:Hide()
        return false
    end
    if not panel:IsShown() then return false end
    if not workspace and addon.HideRecruitment then addon.HideRecruitment() end
    return true
end

addon.OpenWelcome = openWelcome
addon.HideWelcome = function() if panel then panel:Hide() end end
addon.HideEmbeddedWelcome = function(workspace)
    if panel and panel.workspace == workspace then panel:Hide() end
end
SLASH_GUILDWELCOMEFOREVER1 = "/gwelcome"
SlashCmdList.GUILDWELCOMEFOREVER = function()
    if panel and panel:IsShown() then
        if panel.workspace then addon.HideGuildManagement() else panel:Hide() end
    else openWelcome() end
end
Locale.Observe(refresh)
Locale.ObserveMessages(function()
    if not panel then return end
    local locale = Locale.MessageLocale()
    if locale == panel.templateLocale then return end
    local previous = panel.templateLocale
    local text = panel.editor:GetText()
    if panel.templateLocale ~= previous or Locale.MessageLocale() ~= locale then return end
    panel.templateDrafts[previous] = text
    panel.templateLocale = locale
    panel.editor:SetText(panel.templateDrafts[locale] or model.GetWelcomeTemplate(db))
    if panel.templateLocale ~= locale or Locale.MessageLocale() ~= locale then return end
    Locale.Font(panel.editor, panel.workspace and 16 or 14, locale)
    refresh()
end)
