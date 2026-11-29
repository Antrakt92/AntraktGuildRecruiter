local addonName, addon = ...
local Locale = addon.Localization
local L = Locale.Text
local model = addon and addon.RecruitmentModel
local defaultTemplate = "Добро пожаловать в {guild}, {name}! Сомнительные намерения уже одобрены."
local limit = 255
local echoWait = 10
local panelWidth, panelHeight = 460, 225
local joinRetryDelays = { 1, 2, 4 }
local queue, recent = {}, {}
local retiredGreetings = {}
local pendingClubEvents = {}
local clearingDrafts = {}
local guild, draft, deferredClear, db, panel
local guildClub, guildAvailable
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

local function guildMembership()
    if type(IsInGuild) ~= "function" then return end
    local ok, result = pcall(IsInGuild)
    if ok and not isSecret(result) and type(result) == "boolean" then return result end
end

local function clubKey(value)
    if isSecret(value) then return end
    if type(value) == "number" and value >= 1 and value <= 9007199254740991 and value % 1 == 0 then
        return ("%.0f"):format(value)
    end
    if type(value) == "string" and value:match("^%d+$") then return value:match("^0*([1-9]%d*)$") end
end

local function guildClubKey()
    if not C_Club or type(C_Club.GetGuildClubId) ~= "function" then return end
    local ok, value = pcall(C_Club.GetGuildClubId)
    if ok then return clubKey(value) end
end

local function activeChatReader()
    return (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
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

if ChatFrameUtil and type(ChatFrameUtil.DeactivateChat) == "function" and type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, ChatFrameUtil, "DeactivateChat", function(edit)
        if isSecret(edit) then return end
        -- Chat activates the same EditBox again for unrelated messages.
        if draft and draft.edit == edit then
            draft.detached = true
            draft.waitUntil = draft.waitUntil or GetTime() + echoWait
        end
        if deferredClear and deferredClear.edit == edit then deferredClear.detached = true end
        for record in pairs(clearingDrafts) do
            if record.edit == edit then record.detached = true end
        end
    end)
end

local function clearOwnedDraft(record, retry)
    if record.detached then return end
    local getActive = activeChatReader()
    if not getActive then return end
    clearingDrafts[record] = true
    local ok, readable, cleared = pcall(function()
        local active = getActive()
        if isSecret(active) then return false end
        if active ~= record.edit then return true end
        local channel = cleanString(active:GetChatType())
        if not channel then return false end
        if channel == "GUILD" then
            local text = cleanString(active:GetText())
            if not text then return false end
            if text == record.message then
                local finalChannel = cleanString(active:GetChatType())
                local current = getActive()
                if not finalChannel or isSecret(current) then return false end
                if record.detached or finalChannel ~= "GUILD" or current ~= active then return true end
                active:SetText("")
                local after = cleanString(active:GetText())
                return after ~= nil, not record.detached and after == ""
            end
        end
        return true
    end)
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
    local now = GetTime()
    heldGreeting(record.message, now)
    if not clearOwnedDraft(record, true) then holdGreeting(record, now) end
end

local function currentGuild()
    local member = guildMembership()
    local readable, guildName = pcall(GetGuildInfo, "player")
    local name = readable and cleanString(guildName)
    local clubAPI = C_Club and type(C_Club.GetGuildClubId) == "function"
    local club = member ~= false and clubAPI and guildClubKey()
    if name == "" then name = nil end
    if member == false then name = nil end
    if member ~= false and (not name or (clubAPI and not club)) then
        guildAvailable = false
        cancelDraft()
        return nil
    end
    local renamed = name ~= guild
    local switched = (guildClub and club and guildClub ~= club) or (not (guildClub and club) and renamed)
    if switched or renamed then
        cancelDraft()
        if switched then queue, recent = {}, {} end
    end
    guild, guildClub, guildAvailable = name, name and club or nil, name ~= nil
    return guild
end

local function render(template, name, guildName)
    local tokens = { name = name, guild = guildName }
    return trim((template:gsub("{(%a+)}", tokens)))
end

local function readTemplate()
    return trim(panel.editor:GetText():gsub("[\r\n]", " "))
end

local function previewMessage()
    return render(readTemplate(), queue[1] and queue[1].name or L("Арсений"), guild or L("Название гильдии"))
end

local function plainMessage(text)
    if model and model.IsPlainMessage then return model.IsPlainMessage(text) end
    return #text > 0 and #text <= limit and text:sub(1, 1) ~= "/" and not text:find("[%c|]")
end

local function refresh()
    if not panel then return end
    local message = previewMessage()
    local valid = plainMessage(message)
    local preview = valid and message or ""
    if not valid and message ~= "" then
        preview = #message > limit and L("Готовое сообщение длиннее 255 байт.")
            or L("Введи обычный текст приветствия без команд и разметки.")
    end
    panel.preview:SetText(preview)
    panel.status:SetText(queue[1] and (L("В очереди: %d. Следующий: %s")):format(#queue, queue[1].name)
        or L("Очередь пока пуста"))
    panel.length:SetText((L("%d / %d байт")):format(#message, limit))
    panel.length:SetTextColor(#message > limit and 1 or 0.8, #message > limit and 0.3 or 0.8, 0.8)
    panel.prepare:SetEnabled(guildAvailable and queue[1] ~= nil and valid)
    panel.skip:SetEnabled(queue[1] ~= nil)
end

local function notice(text)
    print("|cffffd100Guild Welcome:|r " .. text)
end

local function claimClubEvent(club, memberID)
    local members = pendingClubEvents[club]
    if not members then members = {} pendingClubEvents[club] = members end
    local pending = { club = club, memberID = memberID, members = members }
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

local function addNewcomer(value, pending)
    local owner = currentGuild()
    local ownerClub, ownerQueue = guildClub, queue
    if not owner or (pending and (ownerClub ~= pending.club or not isPendingClubEvent(pending))) then return end
    local character = characterName(value)
    local selfName = characterName(UnitName("player"))
    local key, selfKey, name = character, selfName, character
    if model then
        key, selfKey, name = model.NameKey(character), model.NameKey(selfName), model.DisplayName(character)
    end
    if not key or key == "" or key == selfKey then return end
    if not name or name == "" then return end
    local memberID = pending and pending.memberID
    if pending and not isPendingClubEvent(pending) then return end
    if addon and addon.OnGuildJoin then
        addon.OnGuildJoin(character)
    end
    local now = GetTime()
    local current = currentGuild()
    if not current or guildClub ~= ownerClub or (not ownerClub and current ~= owner)
        or queue ~= ownerQueue or (pending and not isPendingClubEvent(pending)) then return end
    for previous, timestamp in pairs(recent) do
        if now - timestamp >= 30 then recent[previous] = nil end
    end
    for _, waiting in ipairs(queue) do
        if waiting.key == key then
            if memberID then waiting.memberID = memberID end
            return
        end
    end
    if recent[key] or #queue >= 25 then return end
    recent[key] = now
    queue[#queue + 1] = { key = key, name = name, memberID = memberID }
    refresh()
    notice((L("В гильдию вступил %s. Открыть приветствие: /gwelcome")):format(name))
end

local function discardDeparted(key, memberID)
    for index, entry in ipairs(queue) do
        if (key and entry.key == key) or (memberID and entry.memberID == memberID) then
            table.remove(queue, index)
            recent[entry.key] = nil
            if draft and draft.entry == entry then cancelDraft() end
            refresh()
            return
        end
    end
end

local function removeFirst()
    local entry = table.remove(queue, 1)
    if entry then recent[entry.key] = GetTime() end
    if draft and retiredGreetings[draft.message] == draft then retiredGreetings[draft.message] = nil end
    draft = nil
    refresh()
end

local function ownsGreeting(record)
    return currentGuild() == record.guild and guildClub == record.club and queue[1] == record.entry
end

local function prepare()
    if not currentGuild() or not queue[1] then refresh() return end
    local message = previewMessage()
    if not plainMessage(message) then return end
    local record = { guild = guild, club = guildClub, entry = queue[1], message = message }
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if isSecret(locked) or locked == true then
        notice(L("Чат сейчас ограничен. Попробуй позже."))
        return
    end
    local openChat = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    local getActive = activeChatReader()
    if not openChat or not getActive then notice(L("Не удалось открыть игровой чат.")) return end
    local readable, active = pcall(getActive)
    if not readable or isSecret(active) or active then notice(L("Сначала закрой текущий ввод в чате.")) return end
    local now = GetTime()
    local previous = draft
    if previous then holdGreeting(previous, now) end
    if (previous and now < previous.waitUntil) or heldGreeting(message, now) then
        notice(L("Ждём подтверждение предыдущего приветствия."))
        return
    end
    panel.editor:ClearFocus()
    if draft ~= previous or not ownsGreeting(record) then refresh() return end
    readable, active = pcall(getActive)
    if not readable or isSecret(active) or active then notice(L("Сначала закрой текущий ввод в чате.")) return end
    if draft ~= previous then return end
    draft, deferredClear = nil, nil
    local ok, edit = pcall(openChat, nil, DEFAULT_CHAT_FRAME)
    if not ok or isSecret(edit) or not edit then
        notice(L("Не удалось открыть поле чата гильдии."))
        return
    end
    local changed, channel = pcall(function()
        local opened = getActive()
        if isSecret(opened) or opened ~= edit then return end
        if cleanString(edit:GetText()) ~= "" then return end
        edit:SetChatType("GUILD")
        return cleanString(edit:GetChatType())
    end)
    if not changed or channel ~= "GUILD" then
        notice(L("Клиент не переключил чат на канал гильдии."))
        return
    end
    if not ownsGreeting(record) then refresh() return end
    record.edit, draft = edit, record
    local knownMismatch
    local written, verified = pcall(function()
        edit:SetText(message)
        local actualText = cleanString(edit:GetText())
        local actualChannel = cleanString(edit:GetChatType())
        knownMismatch = (actualText ~= nil and actualText ~= message) or (actualChannel and actualChannel ~= "GUILD")
        local shortened = actualText and #actualText > 0 and #actualText < #message
            and message:sub(1, #actualText) == actualText
        if shortened or (actualText == message and actualChannel and actualChannel ~= "GUILD") then
            local currentEdit = getActive()
            if not isSecret(currentEdit) and currentEdit == edit and cleanString(edit:GetText()) == actualText then
                edit:SetText("")
            end
        end
        return actualText == message and actualChannel == "GUILD"
    end)
    if written and verified and not record.detached and edit.UpdateHeader then pcall(edit.UpdateHeader, edit) end
    if draft ~= record or not ownsGreeting(record) then
        if draft == record then cancelDraft()
        elseif not draft then clearOwnedDraft(record, true) end
        refresh()
        return
    end
    if not written or not verified then
        if knownMismatch and draft == record then draft = nil end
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

local function makeButton(parent, text, width, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 26)
    Locale.Bind(button, text)
    Locale.Font(button:GetFontString(), 14)
    button:SetScript("OnClick", callback)
    return button
end

local function fitPanel(frame)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if isSecret(width) or isSecret(height) or type(width) ~= "number" or type(height) ~= "number"
        or not (width > 24 and height > 24 and width < math.huge and height < math.huge) then return end
    frame:SetScale(math.min(1, (width - 24) / panelWidth, (height - 24) / panelHeight))
end

local function buildPanel()
    panel = CreateFrame("Frame", "GuildWelcomeForeverPanel", UIParent, "BackdropTemplate")
    panel:SetSize(panelWidth, panelHeight)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    panel:SetBackdropColor(0.06, 0.06, 0.07, 0.98)
    panel:SetBackdropBorderColor(0.55, 0.47, 0.26, 1)
    tinsert(UISpecialFrames, panel:GetName())

    local title = makeLabel(panel, 18)
    title:SetPoint("TOPLEFT", 16, -14)
    Locale.Bind(title, "Приветствие в гильдии")
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    local hint = makeLabel(panel, 13)
    hint:SetPoint("TOPLEFT", 16, -46)
    Locale.Bind(hint, "Шаблон: {name} — имя новичка, {guild} — гильдия")

    local editor = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    panel.editor = editor
    editor:SetPoint("TOPLEFT", 20, -64)
    editor:SetPoint("TOPRIGHT", -20, -64)
    editor:SetHeight(28)
    Locale.Font(editor, 14)
    editor:SetAutoFocus(false)
    editor:SetMaxLetters(255)
    editor:SetText(db.template)
    editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    panel.preview = makeLabel(panel, 15)
    panel.preview:SetPoint("TOPLEFT", 16, -105)
    panel.preview:SetPoint("TOPRIGHT", -16, -105)
    panel.preview:SetMaxLines(3)
    panel.status = makeLabel(panel, 14)
    panel.status:SetPoint("BOTTOMLEFT", 16, 56)
    panel.length = makeLabel(panel, 13)
    panel.length:SetPoint("BOTTOMRIGHT", -16, 56)
    editor:SetScript("OnTextChanged", refresh)

    local function save()
        local template = readTemplate()
        if not plainMessage(template) then
            notice(#template > limit and L("Готовое сообщение длиннее 255 байт.")
                or L("Введи обычный текст приветствия без команд и разметки."))
            return
        end
        db.template = template
        editor:ClearFocus()
        notice(L("Шаблон сохранён."))
    end

    editor:SetScript("OnEnterPressed", save)
    local saveButton = makeButton(panel, "Сохранить", 106, save)
    saveButton:SetPoint("BOTTOMLEFT", 16, 14)
    panel.prepare = makeButton(panel, "Вставить в чат", 150, prepare)
    panel.prepare:SetPoint("BOTTOMRIGHT", -16, 14)
    panel.skip = makeButton(panel, "Пропустить", 110, function()
        cancelDraft()
        removeFirst()
    end)
    panel.skip:SetPoint("RIGHT", panel.prepare, "LEFT", -8, 0)
    if addon and addon.OpenRecruitment then
        local recruitment = makeButton(panel, "Рекрутинг", 102, function()
            panel:Hide()
            addon.OpenRecruitment()
        end)
        recruitment:SetPoint("TOPRIGHT", -38, -10)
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
        local ok, member = pcall(C_Club.GetMemberInfo, clubID, memberID)
        local name = ok and not isSecret(member) and type(member) == "table" and cleanString(member.name)
        if name and name ~= "" then
            addNewcomer(name, pending)
            releaseClubEvent(pending)
            return
        end
    end
    if not isPendingClubEvent(pending) then return end
    local delay = joinRetryDelays[attempt]
    if delay and (currentClub == eventClub or (not currentClub and guildMembership() == true)) and C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            if isPendingClubEvent(pending) then readClubJoin(clubID, pending, attempt + 1) end
        end)
    else
        releaseClubEvent(pending)
    end
end

events:SetScript("OnEvent", function(_, event, first, second, ...)
    if event == "ADDON_LOADED" and first == addonName then
        if type(GuildWelcomeForeverDB) ~= "table" then GuildWelcomeForeverDB = {} end
        db = GuildWelcomeForeverDB
        if type(db.template) ~= "string" or trim(db.template) == "" then db.template = defaultTemplate end
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "INITIAL_CLUBS_LOADED" then
        currentGuild()
        refresh()
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if panel and panel:IsShown() and addon.RecruitmentWindow then addon.RecruitmentWindow.Reflow(panel, fitPanel) end
    elseif event == "CHAT_MSG_SYSTEM" then
        local message = cleanString(first)
        if not message then return end
        local joined = guildJoin and message:match(guildJoin)
        local left = guildLeave and message:match(guildLeave)
        if joined then
            addNewcomer(joined)
        elseif left and currentGuild() then
            local name = characterName(left)
            discardDeparted(model and model.NameKey(name) or name)
        elseif guildInvite and addon and addon.OnGuildInviteConfirmed then
            local invited = characterName(message:match(guildInvite))
            if invited then addon.OnGuildInviteConfirmed(invited, select(9, ...)) end
        end
    elseif (event == "CLUB_MEMBER_ADDED" or event == "CLUB_MEMBER_REMOVED") and not isSecret(second) and second then
        local eventClub = clubKey(first)
        if not eventClub then return end
        -- A club lookup can process another event for the same member before returning.
        local pending = claimClubEvent(eventClub, second)
        if event == "CLUB_MEMBER_ADDED" then
            readClubJoin(first, pending, 1)
        else
            currentGuild()
            if not isPendingClubEvent(pending) then return end
            releaseClubEvent(pending)
            if guildClub == eventClub then discardDeparted(nil, second) end
        end
    elseif event == "CHAT_MSG_GUILD" and currentGuild() and draft and draft.entry == queue[1]
        and (not draft.waitUntil or GetTime() < draft.waitUntil)
        and cleanString(first) == draft.message then
        local record = draft
        local senderGUID = cleanString(select(10, ...))
        local ok, identity = pcall(UnitGUID, "player")
        local playerGUID = ok and cleanString(identity)
        if senderGUID and playerGUID and senderGUID == playerGUID and draft == record and ownsGreeting(record)
            and draft == record and (not record.waitUntil or GetTime() < record.waitUntil) then
            removeFirst()
        end
    end
end)

local function openWelcome()
    currentGuild()
    if panel and panel:IsShown() then panel:Hide() return end
    if addon and addon.HideRecruitment then addon.HideRecruitment() end
    if not panel then buildPanel() end
    if addon.RecruitmentWindow then addon.RecruitmentWindow.Reflow(panel, fitPanel) end
    refresh()
    panel:Show()
end

if addon then
    addon.HideWelcome = function() if panel then panel:Hide() end end
end
SLASH_GUILDWELCOMEFOREVER1 = "/gwelcome"
SlashCmdList.GUILDWELCOMEFOREVER = openWelcome
Locale.Observe(refresh)
