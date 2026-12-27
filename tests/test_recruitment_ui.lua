local root = assert(arg[1], "pass addon directory")
local priorityRuntime = arg[2] == "priority-runtime"
local combatStart = arg[2] == "combat-runtime"
local keyboardFallback = arg[2] == "keyboard-fallback-runtime"
local foreverInvite = arg[2] == "forever-invite-runtime"
local lateGuild = arg[2] == "resume-late-runtime"
local hiddenLogin = arg[2] == "hidden-login" or lateGuild
local generalStart = arg[2] == "general-start-runtime"
local generalRelog = arg[2] == "general-relog-runtime"
local resumeAfterRelog = arg[2] == "resume-runtime" or lateGuild
local statsHistory = arg[2] == "stats-history-runtime"
local badgeHistory = arg[2] == "badge-history-runtime" or statsHistory
local languageRuntime = arg[2] == "language-runtime"
local fullRuntime = arg[2] == "runtime" or combatStart or keyboardFallback or foreverInvite or hiddenLogin or generalStart
    or generalRelog or resumeAfterRelog or badgeHistory or languageRuntime or priorityRuntime
local addon, notices = {}, {}
local frames = {}
local methods = {}
local noop = function() end
local guild = "Demo Guild"
local clock = 1000
local serverOffset = 0
local restrictedClubID = {}
issecretvalue = function(value) return value == restrictedClubID end
local nativeObservedAt, nativeRows, nativeBounds
local guildMembership = true
local zone = "Западный Край"
local searchCallback, searchFilter, opened, activeEdit, badRecipient, wrongChannel, nativeFilter
local draftReadFailures = 0
local timers, contacts, invites, announcements = {}, {}, {}, {}
local combat, instanceType, chatLocked, keyboardFocus, sendMode, held = false, "none", false, nil, "silent", {}
local publicChannel, publicSendMode
local blockInvite, inviteCalls = false, 0
local inviteBlockSource = "GuildWelcomeForever"
local boundChord, controlDown

function methods:SetScript(event, action) self.scripts[event] = action end
function methods:SetFont(path, size)
    self.fontPath, self.fontSize = path, size
    return true
end
function methods:GetFont() return self.fontPath, self.fontSize end
function methods:SetTexture(path) self.texture = path end
function methods:SetAtlas(atlas) self.atlas = atlas end
function methods:SetOwner(owner) self.owner = owner end
function methods:IsOwned(owner) return self.owner == owner end
function methods:AddLine(text) self.tooltipLine = text end
function methods:NumLines() return 2 end
function methods:SetEnabled(enabled) self.enabled = enabled end
function methods:IsEnabled() return self.enabled ~= false end
function methods:GetName() return self.name end
function methods:SetText(text)
    self.text = text
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text or "" end
function methods:SetChecked(checked) self.checked = checked end
function methods:GetChecked() return self.checked end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local parent = rawget(self, "parent")
    return self:IsShown() and (not parent or parent:IsVisible())
end
function methods:SetShown(shown) self.shown = shown end
function methods:Show()
    if self.shown ~= true then
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
end
function methods:Hide()
    if self.shown ~= false then
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
end
function methods:GetFontString() return self end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:HasFocus() return self.focused == true end
function methods:ClearFocus() self.focused = false end
function methods:SetFocus() self.focused = true end
function methods:EnableMouse(enabled) self.mouseEnabled = enabled end
function methods:EnableMouseWheel(enabled) self.mouseWheelEnabled = enabled end
function methods:HighlightText() self.highlighted = true end
function methods:EnableKeyboard(enabled) self.keyboard = enabled end
function methods:SetPropagateKeyboardInput(enabled) self.propagate = enabled end
if keyboardFallback then
    function methods:GetPropagateKeyboardInput() error("Keyboard propagation query unavailable") end
end
if not keyboardFallback then
    function methods:GetPropagateKeyboardInput() return self.propagate end
end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:SetPoint(...) self.point = { ... } end
function methods:SetParent(parent) self.parent = parent end
function methods:SetFrameLevel(level) self.frameLevel = level end
function methods:GetFrameLevel() return rawget(self, "frameLevel") or 1 end
function methods:SetHitRectInsets(...) self.hitInsets = { ... } end
function methods:SetBackdropColor(...) self.backdropColor = { ... } end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:GetFrameStrata() return rawget(self, "strata") or "MEDIUM" end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetScale(scale) self.scale = scale end
function methods:GetEffectiveScale() return rawget(self, "scale") or 1 end
function methods:GetCenter() return 640, 400 end
function methods:HookScript(event, action)
    local previous = self.scripts[event]
    self.scripts[event] = function(...)
        if previous then previous(...) end
        action(...)
    end
end

function CreateFrame(_, name, parent, template)
    local frame = setmetatable({ name = name, parent = parent, scripts = {}, events = {} }, {
        __index = function(_, key)
            if key == "entry" or key == "rankBy" or key == "openJournal"
                or key == "openManagement" or key == "openWelcome" or key == "guildHeading"
                or key == "guildRule" then return nil end
            return methods[key] or noop
        end,
    })
    frame.CreateFontString = function(self) return CreateFrame("FontString", nil, self) end
    frame.CreateTexture = frame.CreateFontString
    frame.template = template
    if template == "CommunitiesFrameTabTemplate" then frame.Icon = frame:CreateTexture() end
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end

local function equal(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function emit(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local function advance(seconds)
    clock = clock + seconds
    local due = {}
    for i = #timers, 1, -1 do
        if timers[i].at <= clock then table.insert(due, 1, table.remove(timers, i)) end
    end
    for _, timer in ipairs(due) do timer.callback() end
end

local function click(control) control.scripts.OnClick(control) end

local function keyDown(key)
    local listener = assert(GuildRecruiterForeverInput)
    held[key] = true
    listener.scripts.OnKeyDown(listener, key)
end

local function keyUp(key)
    local listener = assert(GuildRecruiterForeverInput)
    held[key] = nil
    listener.scripts.OnKeyUp(listener, key)
end

local function press(key)
    keyDown(key)
    keyUp(key)
end

local function worldClick()
    WorldFrame.scripts.OnMouseDown(WorldFrame, "LeftButton")
end

SlashCmdList, UISpecialFrames = {}, {}
DEFAULT_CHAT_FRAME = {}
GuildWelcomeForeverDB = { template = "Старое приветствие" }
tinsert = table.insert
GetGuildInfo = function() return guild end
ERR_GUILD_INVITE_S = "Ты пригласил %s вступить в гильдию."
ERR_GUILD_PLAYER_NOT_FOUND_S = 'Игрок "%s" не найден.'
ERR_ALREADY_IN_GUILD_S = "Игрок %s уже в гильдии."
LE_GAME_ERR_GUILD_PLAYER_NOT_FOUND_S = 1126
LE_GAME_ERR_ALREADY_IN_GUILD_S = 1104
ERR_GUILD_DECLINE_S = "%1$s отклоняет приглашение в гильдию."
ERR_GUILD_DECLINE_AUTO_S = "%s отклоняет все приглашения в гильдию."
ERR_ALREADY_INVITED_TO_GUILD_S = "%s уже приглашён в гильдию."
LE_GAME_ERR_GUILD_INVITE_S = 1102
LE_GAME_ERR_GUILD_DECLINE_AUTO_S = 1110
IsInGuild = function() return guildMembership end
GetServerTime = function() return clock + serverOffset end
GetTime = function() return clock end
GetRealmName = function() return "Realm" end
GetNormalizedRealmName = GetRealmName
UnitFullName = function() return "Моё Имя", "Realm" end
UnitGUID = function(unit) if unit == "player" then return "Player-1-00000001" end end
GetRealZoneText = function() return zone end
WHO_TAG_ZONE = "z-"
CanGuildInvite = function() return true end
InCombatLockdown = function() return combat end
IsInInstance = function() return instanceType ~= "none", instanceType end
IsKeyDown = function(key) return held[key] == true end
IsControlKeyDown = function() return controlDown == true end
GetBindingAction = function(chord)
    return boundChord == chord and "GUILDRECRUITFOREVER_NEXT" or ""
end
GetCurrentKeyBoardFocus = function() return keyboardFocus end
WorldFrame = CreateFrame("Frame", "WorldFrame")
C_Timer = { After = function(seconds, callback)
    timers[#timers + 1] = { at = clock + seconds, callback = callback }
end }
C_ChatInfo = {
    InChatMessagingLockdown = function() return chatLocked end,
    GetGeneralChannelLocalID = function() return publicChannel end,
    SendChatMessage = function(message, channel, language, target)
        if channel == "CHANNEL" then
            if publicSendMode == "blocked" then
                emit("ADDON_ACTION_BLOCKED", "GuildWelcomeForever", "C_ChatInfo.SendChatMessage")
            else
                announcements[#announcements + 1] = { message = message, target = target }
            end
            return
        end
        equal(channel, "WHISPER")
        equal(language, nil)
        if sendMode == "forbidden" then
            emit("ADDON_ACTION_FORBIDDEN", "GuildWelcomeForever", "C_ChatInfo.SendChatMessage")
            return
        end
        if sendMode == "error" then error("SendChatMessage unavailable") end
        contacts[#contacts + 1] = { name = target, message = message }
        if sendMode == "confirmed" then emit("CHAT_MSG_WHISPER_INFORM", message, target) end
    end,
}
C_GuildInfo = { Invite = function(target)
    inviteCalls = inviteCalls + 1
    if blockInvite then
        emit("ADDON_ACTION_BLOCKED", inviteBlockSource, "C_GuildInfo.Invite")
    else
        invites[#invites + 1] = target
    end
end }
print = function(text) notices[#notices + 1] = text end

addon.WhoSearch = {
    Search = function(_, filter, callback)
        searchFilter, searchCallback = filter, callback
        return true
    end,
    ImportLatest = function()
        local rows = nativeRows or { { name = "Импортированный Игрок", guild = "", level = 20 } }
        local panel = GuildRecruiterForeverPanel
        local limits = nativeBounds or { tonumber(panel.minimum:GetText()), tonumber(panel.maximum:GetText()) }
        return rows, nil, #rows, nil, nativeObservedAt or clock, limits[1], limits[2]
    end,
    OpenNative = function(_, filter)
        nativeFilter = filter
        return true
    end,
}
addon.RecruitmentWindow = {
    Attach = function(frame, handle, preferences, key, defaultPosition)
        assert(frame and handle and preferences == GuildWelcomeForeverDB)
        frame.layoutKey = key
        frame.layoutDefault = defaultPosition
    end,
    Reset = function(frame, preferences, key)
        assert(frame.layoutKey == key and preferences == GuildWelcomeForeverDB)
    end,
    Reflow = function(frame, beforeRestore)
        assert(frame.layoutKey)
        if beforeRestore then beforeRestore(frame) end
        frame.reflowCount = (rawget(frame, "reflowCount") or 0) + 1
    end,
}
ChatFrameUtil = {
    GetActiveWindow = function() return activeEdit end,
    DeactivateChat = function(edit) if activeEdit == edit then activeEdit = nil end end,
    OpenChat = function(initial, chatFrame)
        assert(chatFrame == DEFAULT_CHAT_FRAME)
        opened = {
            initial = initial, kind = "SAY", text = "", hooks = {},
            HookScript = function(self, script, hook) self.hooks[script] = hook end,
            SetText = function(self, text)
                self.text = text
                if self.hooks.OnTextChanged then self.hooks.OnTextChanged(self) end
            end,
            SetTellTarget = function(self, name) self.target = name end,
            SetChatType = function(self, kind) self.kind = kind end,
            GetChatType = function(self) return wrongChannel and "GUILD" or self.kind end,
            GetTellTarget = function(self) return badRecipient and "Другой Игрок" or self.target end,
            GetText = function(self)
                if self.text ~= "" and draftReadFailures > 0 then
                    draftReadFailures = draftReadFailures - 1
                    error("Temporarily unavailable draft text")
                end
                return self.text
            end,
        }
        activeEdit = opened
        return opened
    end,
}

local preSendChat, preSendOwner
EventRegistry = {
    RegisterCallback = function(_, event, callback, owner)
        assert(event == "ChatFrame.OnEditBoxPreSendText")
        preSendChat, preSendOwner = callback, owner
    end,
}

hooksecurefunc = function(object, key, callback)
    local original = object[key]
    object[key] = function(...)
        original(...)
        callback(...)
    end
end

local function loadModule(file)
    assert(loadfile(root .. "/" .. file))("GuildWelcomeForever", addon)
end

if fullRuntime then
    if foreverInvite then WOW_PROJECT_ID, WOW_PROJECT_CAMELOT = 18, 18 end
    if languageRuntime then
        GetLocale = function() return "enGB" end
        WOW_PROJECT_ID, WOW_PROJECT_CAMELOT = 18, 18
    end
    local whoRows, whoQueries = {}, 0
    UIParent = CreateFrame("Frame", "UIParent")
    UIParent:SetSize(1280, 800)
    Enum = { SocialWhoOrigin = { Social = 1 } }
    local historyClub, historyRequests = 81, 0
    if badgeHistory then
        C_Club = { GetGuildClubId = function() return historyClub end }
        QueryGuildEventLog = function() historyRequests = historyRequests + 1 end
        GetNumGuildEvents = function() return 4 end
        GetGuildEventInfo = function(index)
            local character = index == 3 and "Другой Рекрутер" or "Моё Имя"
            return index == 4 and "join" or "invite", character, "Другой Игрок " .. index, nil, 0, 0, 1, 0
        end
    end
    C_FriendList = {
        SendWho = function(filter, origin)
            assert(origin == 1)
            whoQueries, searchFilter = whoQueries + 1, filter
        end,
        SetWhoToUi = function() end,
        GetNumWhoResults = function() return #whoRows, #whoRows end,
        GetWhoInfo = function(index) return whoRows[index] end,
    }
    local toc = assert(io.open(root .. "/GuildWelcomeForever.toc"))
    for line in toc:lines() do
        local file = line:match("^([%w]+%.lua)%s*$")
        if file then loadModule(file) end
    end
    toc:close()
    if languageRuntime then GuildWelcomeForeverDB.forceLocale = "ruRU" end
    emit("ADDON_LOADED", "GuildWelcomeForever")
    if languageRuntime then
        local catalogs = {}
        assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", {
            Localization = { AddTranslations = function(locale, strings) catalogs[locale] = strings end },
        })
        local function formatSignature(text)
            local args = {}
            for specifier in text:gmatch("%%(%d*[ds])") do args[#args + 1] = specifier end
            return table.concat(args, "/")
        end
        for locale, strings in pairs(catalogs) do
            for key, translated in pairs(strings) do
                assert(type(translated) == "string" and translated ~= "" and not translated:find("⁇", 1, true),
                    locale .. " has an unreadable translation for " .. key)
                equal(formatSignature(translated), formatSignature(key))
            end
        end
        local template = "Моя личка для {first}"
        GuildWelcomeForeverDB.recruitment = { [guild] = { template = template } }
        emit("PLAYER_ENTERING_WORLD", true, false)
        local badge = assert(GuildRecruiterForeverCompact)
        local panel = assert(GuildRecruiterForeverPanel)
        equal(badge.toggle.text, "Старт")
        equal(panel.language.text, "Русский")
        local arrowFound
        for _, region in ipairs(frames) do
            if region.parent == panel.language and rawget(region, "texture") ==
                "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up" then
                arrowFound = true
            end
        end
        assert(arrowFound, "the language selector needs a font-independent arrow")
        equal(BINDING_NAME_GUILDRECRUITFOREVER_NEXT, "Действие рекрутера (доп. клавиша)")

        click(badge.expand)
        equal(panel.advancedView:IsShown(), false)
        do
            local getActive = ChatFrameUtil.GetActiveWindow
            local before = whoQueries
            ChatFrameUtil.GetActiveWindow = function() error("chat is temporarily unavailable") end
            click(panel.sessionToggle)
            panel.scripts.OnUpdate(panel, 0.6)
            equal(whoQueries, before)
            equal(#contacts, 0)
            equal(panel.sessionStatus.text, "Ждём завершения ввода текста")
            ChatFrameUtil.GetActiveWindow = getActive
            click(panel.sessionToggle)
        end
        assert(not rawget(panel, "mainNotice"), "settings must have no trailing status footer")
        UIParent:SetSize(550, 360)
        emit("DISPLAY_SIZE_CHANGED")
        equal(panel.point[1], "TOP")
        local anchor, scale = panel.point[5], panel:GetEffectiveScale()
        assert(scale < 1 and panel.fitHeight * scale <= UIParent:GetHeight())
        for _, name in ipairs({ "candidates", "replies", "statistics", "settings" }) do
            click(panel.navigation[name])
            equal(panel.point[5], anchor)
            equal(panel:GetEffectiveScale(), scale)
        end
        local basicHeight = panel.height
        click(panel.advancedToggle)
        assert(panel.advancedView:IsShown() and panel.height > basicHeight)
        equal(panel.point[5], anchor)
        equal(panel:GetEffectiveScale(), scale)
        UIParent:SetSize(1280, 800)
        emit("DISPLAY_SIZE_CHANGED")
        local tooLong = string.rep("a", 245) .. "{first}"
        panel.template:SetText(tooLong)
        equal(panel.saveWhisper.enabled, false)
        click(panel.language)
        equal(panel.languageMenu:IsShown(), true)
        local function selectLanguage(caption)
            for _, control in ipairs(frames) do
                if control.parent == panel.languageMenu and control:GetText() == caption then
                    click(control)
                    return
                end
            end
            error("missing language option: " .. caption)
        end
        selectLanguage("English")
        equal(GuildWelcomeForeverDB.forceLocale, "enUS")
        equal(panel.languageMenu:IsShown(), false)
        equal(panel.sessionToggle.text, "Start")
        equal(panel.navigation.statistics.text, "My stats")
        equal(panel.sessionMetrics[1].text, "Queue 0")
        equal(panel.sessionMetrics[2].text, "Sent 0")
        equal(panel.sessionMetrics[3].text, "Searches 0")
        equal(panel.repeatButtons.month.text, "• 30 days")
        equal(badge.toggle.text, "Start")
        assert(panel.template:GetText():find("is recruiting", 1, true))
        click(panel.messageLanguage)
        equal(panel.messageLanguageMenu:IsShown(), true)
        for _, option in ipairs(frames) do
            if option.parent == panel.messageLanguageMenu and option:GetText() == "Русский" then click(option) break end
        end
        equal(panel.messageLanguageMenu:IsShown(), false)
        equal(GuildWelcomeForeverDB.messageLocale, "ruRU")
        equal(panel.whisperSet.text, "Set · Русский")
        equal(panel.announcementSet.text, "Set · Русский")
        equal(panel.template:GetText(), tooLong)
        equal(panel.sessionToggle.text, "Start")
        assert(addon.Localization.SetMessageLanguage("auto"))
        equal(panel.saveWhisper.enabled, false)
        equal(GuildWelcomeForeverDB.recruitment[guild].whisperTemplates.ruRU, template)
        local profile = GuildWelcomeForeverDB.recruitment[guild]
        equal(panel.announcementTemplate:GetText(), addon.RecruitmentModel.New(profile):GetDefaultAnnouncement())
        -- A whisper that fits the English preview must also save with that preview name.
        panel.template:SetText(tooLong)
        equal(panel.saveWhisper.enabled, true)
        panel.saveWhisper.scripts.OnClick(panel.saveWhisper, "LeftButton")
        equal(profile.whisperTemplates.enUS, tooLong)
        click(panel.resetWhisper)
        equal(profile.whisperTemplates.enUS, nil)
        assert(panel.announcementTemplate:GetText():find("is recruiting", 1, true))
        click(panel.openGeneral)
        equal(panel.announcementIntervals[30].text, "30 min")
        click(panel.announcementIntervals[60])
        equal(profile.announcementMinutes, 60)
        equal(panel.openGeneral.text, "General · 60 min")
        panel.announcementTemplate:SetText("Join the {guild} team!")
        click(panel.saveAnnouncement)
        equal(profile.announcementTemplates.enUS, "Join the {guild} team!")
        panel.announcementTemplate:SetText("English draft")
        assert(addon.Localization.Set("ruRU"))
        equal(panel.announcementTemplate:GetText(), addon.RecruitmentModel.DefaultAnnouncement)
        panel.announcementTemplate:SetText("Набор в {guild}!")
        click(panel.saveAnnouncement)
        assert(addon.Localization.Set("enUS"))
        equal(panel.announcementTemplate:GetText(), "English draft")
        click(panel.resetAnnouncement)
        equal(profile.announcementTemplates.enUS, nil)
        equal(profile.announcementTemplates.ruRU, "Набор в {guild}!")
        equal(panel.announcementIntervals[60].selected, true)
        click(panel.navigation.settings)
        equal(addon.WhoSearch:GetStatus(), "No Who search has run yet.")
        assert(addon.WhoSearch:Search("1-30", function() end))
        assert(addon.WhoSearch:GetStatus():find("waiting for WHO_LIST_UPDATE", 1, true))
        assert(addon.Localization.Set("ruRU"))
        assert(addon.WhoSearch:GetStatus():find("жду WHO_LIST_UPDATE", 1, true))
        emit("WHO_LIST_UPDATE")
        advance(0)
        equal(addon.WhoSearch:GetStatus(), "Прямой Who: получено 0 из 0.")
        assert(addon.Localization.Set("enUS"))
        equal(addon.WhoSearch:GetStatus(), "Direct Who: received 0 of 0.")
        equal(addon.RecruitmentModel.New({}):Render("Alex", "Guild", ""), nil)
        SlashCmdList.GUILDWELCOMEFOREVER()
        equal(GuildWelcomeForeverPanel.prepare.text, "Draft in chat")
        equal(GuildWelcomeForeverPanel.status.text, "The queue is empty")
        equal(GuildWelcomeForeverPanel.welcomeSet.text, "Set · English")
        SlashCmdList.GUILDRECRUITERFOREVER_MANAGE()
        equal(GuildRecruiterForeverManagement.tabs.journal.text, "Guild Log")
        badge:Hide()
        combat = true
        SlashCmdList.GUILDRECRUITERFOREVER("stats")
        assert(GuildRecruiterForeverManagement:IsShown() and not panel:IsShown() and not badge:IsShown(),
            "combat keeps the active roster and hidden badge as they were")
        combat = false
        SlashCmdList.GUILDRECRUITERFOREVER("stats")
        assert(panel.statisticsView:IsShown() and panel:IsShown() and not GuildRecruiterForeverManagement:IsShown())
        SlashCmdList.GUILDRECRUITERFOREVER()
        assert(not panel:IsShown())
        SlashCmdList.GUILDRECRUITERFOREVER()
        assert(panel:IsShown() and panel.statisticsView:IsShown(), "the default command toggles the last view")
        click(panel.navigation.settings)
        click(panel.openWelcome)
        assert(GuildWelcomeForeverPanel:IsShown() and not panel:IsShown())
        assert(addon.OpenRecruitment("replies"))
        assert(panel.navigation.replies.selected and panel.detailsView:IsShown() and not GuildWelcomeForeverPanel:IsShown())
        click(panel.navigation.settings)

        assert(addon.Localization.Set("ruRU"))
        equal(GuildWelcomeForeverPanel.prepare.text, "Вставить в чат")
        equal(GuildRecruiterForeverManagement.tabs.journal.text, "Журнал гильдии")
        addon.OpenRecruitment()
        click(panel.language)
        selectLanguage("Авто (English)")
        equal(panel.language.text, "Auto (English)")
        equal(GuildWelcomeForeverDB.forceLocale, "auto")
        local expected = {
            { "Deutsch", "deDE", "Start", "Gildenprotokoll" },
            { "Español (España)", "esES", "Iniciar", "Registro" },
            { "Español (Latinoamérica)", "esMX", "Iniciar", "Registro" },
            { "Français", "frFR", "Démarrer", "Journal de guilde" },
            { "Italiano", "itIT", "Avvia", "Registro gilda" },
            { "Português (Brasil)", "ptBR", "Iniciar", "Registro da guilda" },
            { "한국어", "koKR", "시작", "길드 기록", "Fonts\\2002.TTF" },
            { "简体中文", "zhCN", "开始", "公会日志", "Fonts\\ARKai_T.ttf" },
            { "繁體中文", "zhTW", "開始", "公會紀錄", "Fonts\\bHEI00M.ttf" },
        }
        equal(#addon.Localization.Options, 12)
        for _, locale in ipairs(expected) do
            click(panel.language)
            selectLanguage(locale[1])
            equal(GuildWelcomeForeverDB.forceLocale, locale[2])
            equal(panel.sessionToggle.text, locale[3])
            equal(GuildRecruiterForeverManagement.tabs.journal.text, locale[4])
            equal(panel.language.fontPath, locale[5] or "Fonts\\ARIALN.TTF")
            equal(GuildWelcomeForeverDB.recruitment[guild].whisperTemplates.ruRU, template)
        end
        assert(addon.Localization.Set("zhTW"))
        assert(addon.Localization.SetMessageLanguage("enUS"))
        panel.template:SetText("/say blocked")
        panel.announcementTemplate:SetText("/say blocked")
        assert(panel.example.text:find("[\128-\255]"))
        assert(panel.announcementPreview.text:find("[\128-\255]"))
        equal(panel.example.fontPath, "Fonts\\bHEI00M.ttf")
        equal(panel.announcementPreview.fontPath, "Fonts\\bHEI00M.ttf")
        equal(panel.template.fontPath, "Fonts\\ARIALN.TTF")
        equal(panel.announcementTemplate.fontPath, "Fonts\\ARIALN.TTF")
        panel.template:SetText("Hi {first}!")
        panel.announcementTemplate:SetText("Join {guild}!")
        equal(panel.example.fontPath, "Fonts\\ARIALN.TTF")
        equal(panel.announcementPreview.fontPath, "Fonts\\ARIALN.TTF")
        assert(addon.Localization.SetMessageLanguage("auto"))
        assert(addon.Localization.Set("auto"))
        do
            local locale = addon.Localization
            local base = "Interface\\AddOns\\AntraktFonts\\fonts\\AntraktUISans.ttf"
            local game = "Fonts\\ARIALN.TTF"
            local unavailablePath
            equal(panel.fontChoice:GetText(), "Auto (Game font)")
            CreateFont = function()
                local probe = CreateFrame("Font")
                function probe:SetFont(path, size)
                    if path == unavailablePath then return false end
                    return methods.SetFont(self, path, size)
                end
                return probe
            end
            click(panel.language)
            local simplified
            for _, row in ipairs(frames) do
                if row.parent == panel.languageMenu and row:GetText() == "简体中文" then simplified = row end
            end
            assert(simplified)
            simplified.scripts.OnEnter(simplified)
            equal(panel.sessionToggle.text, "开始")
            equal(panel.sessionToggle.fontPath, "Fonts\\ARKai_T.ttf")
            equal(locale.Get(), "auto")
            equal(locale.MessageLocale(), "enUS")
            equal(locale.Text("Старт"), "Start")
            local catcher = panel.settingsMenuCatcher
            equal(catcher:IsShown(), true)
            equal(catcher:GetFrameStrata(), panel:GetFrameStrata())
            equal(panel.languageMenu:GetFrameStrata(), panel:GetFrameStrata())
            equal(catcher:GetFrameLevel() + 1, panel.languageMenu:GetFrameLevel())
            catcher.scripts.OnMouseDown(catcher, "LeftButton")
            equal(panel.languageMenu:IsShown(), false)
            equal(catcher:IsShown(), false)
            equal(panel.sessionToggle.text, "Start")
            equal(locale.Get(), "auto")
            click(panel.messageLanguage)
            equal(catcher:IsShown(), true)
            catcher.scripts.OnKeyDown(catcher, "ESCAPE")
            equal(catcher:IsShown(), false)
            equal(panel.messageLanguageMenu:IsShown(), false)
            equal(panel:IsShown(), true)

            local pack = {}
            for index = 1, 18 do
                local file = "Face" .. index .. ".ttf"
                pack[index] = {
                    id = "face-" .. index, name = "Face " .. index, file = file,
                    path = "Interface\\AddOns\\AntraktFonts\\fonts\\" .. file, sha256 = string.rep("a", 64),
                    latin = true, cyrillic = false, hans = false, hant = false, hangul = false, japanese = false,
                }
            end
            unavailablePath = pack[18].path
            local shared = {
                id = "antrakt-ui-sans", name = "Antrakt UI Sans", path = base,
                latin = true, cyrillic = true, hans = true, hant = true, hangul = true, japanese = true,
            }
            AntraktFonts = { GetCatalog = function()
                return { formatMajor = 1, catalogRevision = string.rep("b", 64), fonts = pack, baseline = shared }
            end }
            assert(locale.SetMessageLanguage("zhCN"))
            equal(panel.whisperSet:GetText(), "Set · Chinese (Simplified)")
            emit("ADDON_LOADED", "AntraktFonts")
            equal(panel.whisperSet:GetText(), "Set · 简体中文")
            assert(locale.SetMessageLanguage("auto"))
            equal(#locale.ListFonts(), 18)
            equal(locale.FontChoiceName("antrakt-ui-sans"), "Antrakt UI Sans")
            assert(locale.SetFontChoice("antrakt-ui-sans"))
            assert(locale.ToggleFontFavorite("antrakt-ui-sans"))
            equal(panel.sessionToggle.fontPath, base)
            GuildWelcomeForeverDB.recruiterFont = "face-18"
            equal(locale.EffectiveFontChoice(), "auto")
            equal(locale.FontChoiceName("face-18"), "Auto (Game font)")
            assert(not locale.SetFontChoice("face-18"))
            equal(GuildWelcomeForeverDB.recruiterFont, "face-18")
            assert(locale.SetFontChoice("auto"))
            do
                local previousShift, shared = IsShiftKeyDown
                IsShiftKeyDown = function() return true end
                AntraktFonts.PickerHint = function(code) return code .. " Shift" end
                AntraktFonts.OpenPicker = function(options) shared = options; return true end
                AntraktFonts.SupportsLocale = function(id, code)
                    if id == "face-4" and code == "enUS" then return false end
                end
                panel.fontChoice.scripts.OnEnter(panel.fontChoice)
                equal(GuildRecruiterForeverTooltip.text, "enUS Shift")
                click(panel.fontChoice)
                equal(panel.fontMenu:IsShown(), false)
                equal(shared.owner, panel.fontChoice)
                equal(shared.locale, "enUS")
                equal(GuildWelcomeForeverDB.recruiterFont, nil)
                local offered = {}
                for _, item in ipairs(shared.choices) do offered[item.path] = item end
                assert(offered[base].favorite and offered[pack[1].path])
                assert(not offered[pack[4].path] and not offered[unavailablePath])
                assert(not shared.onSelect(pack[4].path, "face-4"))
                assert(not shared.onSelect(pack[2].path, "face-1"))
                assert(shared.onSelect(pack[1].path, "face-1"))
                equal(GuildWelcomeForeverDB.recruiterFont, "face-1")
                equal(panel.fontChoice:GetText(), "Face 1")
                assert(not shared.onSelect(pack[2].path, "face-2"))
                assert(locale.SetFontChoice("auto"))
                AntraktFonts.OpenPicker = function() error("unavailable") end
                click(panel.fontChoice)
                assert(panel.fontMenu:IsShown())
                catcher.scripts.OnMouseDown(catcher, "LeftButton")
                AntraktFonts.PickerHint, AntraktFonts.OpenPicker, AntraktFonts.SupportsLocale = nil, nil, nil
                IsShiftKeyDown = previousShift
            end
            click(panel.fontChoice)
            local fontRow
            for _, row in ipairs(frames) do
                if row.parent == panel.fontMenu and row:GetText() == "Face 1" then fontRow = row end
            end
            assert(fontRow and fontRow:IsVisible())
            local setStableFont = methods.SetFont
            local stableFontWrites = 0
            function badge.summary:SetFont(path, size)
                stableFontWrites = stableFontWrites + 1
                return setStableFont(self, path, size)
            end
            fontRow.scripts.OnEnter(fontRow)
            equal(panel.sessionToggle.fontPath, pack[1].path)
            equal(stableFontWrites, 0)
            equal(badge.summary.fontPath, base)
            equal(GuildWelcomeForeverDB.recruiterFont, nil)
            catcher.scripts.OnMouseDown(catcher, "LeftButton")
            equal(panel.fontMenu:IsShown(), false)
            equal(catcher:IsShown(), false)
            equal(panel.sessionToggle.fontPath, game)
            click(panel.fontChoice)

            fontRow.scripts.OnMouseDown(fontRow, "LeftButton")
            fontRow.scripts.OnMouseWheel(fontRow, -1)
            equal(fontRow:GetText(), "Face 3")
            click(fontRow)
            equal(GuildWelcomeForeverDB.recruiterFont, nil)
            click(fontRow)
            equal(GuildWelcomeForeverDB.recruiterFont, "face-3")
            equal(panel.sessionToggle.fontPath, pack[3].path)
            equal(panel.template.fontPath, base)
            equal(panel.command.fontPath, base)
            local tooltipTitle = CreateFrame("FontString", "GuildRecruiterForeverTooltipTextLeft1")
            local tooltipDetail = CreateFrame("FontString", "GuildRecruiterForeverTooltipTextLeft2")
            badge.quickReplies.scripts.OnEnter(badge.quickReplies)
            equal(tooltipTitle.fontPath, base)
            equal(tooltipDetail.fontPath, base)
            badge.quickReplies.scripts.OnLeave(badge.quickReplies)
            local management = assert(GuildRecruiterForeverManagement)
            local welcome = assert(GuildWelcomeForeverPanel)
            local mixed = "Ёжик Жёлтый / 青龍 / 한글"
            local readableFields = {
                {"compact status", badge.detail}, {"compact invite", badge.command},
                {"recruitment status", panel.sessionStatus}, {"candidate preview", panel.preview},
                {"recruitment feedback", panel.status}, {"whisper feedback", panel.whisperNotice},
                {"guild name", management.subtitle}, {"guild feedback", management.actionStatus},
                {"rank filter", management.rankFilter:GetFontString()}, {"next welcome", welcome.status},
            }
            for _, item in ipairs(readableFields) do
                local label, control = item[1], item[2]
                local previousText = control:GetText()
                control:SetText(mixed)
                assert(control.fontPath == base, label .. " must keep the multilingual font")
                equal(control:GetText(), mixed)
                control:SetText(previousText)
            end
            equal(panel.fontMenu:IsShown(), false)
            click(panel.fontChoice)
            for _, row in ipairs(frames) do
                if row.parent == panel.fontMenu and row:GetText() == "Face 5" then click(row.star) break end
            end
            assert(locale.IsFontFavorite("face-5"))
            equal(fontRow:GetText(), "Antrakt UI Sans")
            equal(GuildWelcomeForeverDB.recruiterFont, "face-3")
            catcher.scripts.OnMouseDown(catcher, "RightButton")
            equal(catcher:IsShown(), false)

            assert(locale.Set("zhCN"))
            equal(panel.sessionToggle.text, "开始")
            equal(panel.sessionToggle.fontPath, "Fonts\\ARKai_T.ttf")
            equal(GuildWelcomeForeverDB.recruiterFont, "face-3")
            click(panel.language)
            local autoCaption
            for _, choice in ipairs(frames) do
                if choice.parent == panel.languageMenu and choice:GetText():find("自动", 1, true) then
                    autoCaption = choice
                    break
                end
            end
            assert(autoCaption, "the Auto row needs a translated caption")
            equal(autoCaption.fontPath, base)
            panel.languageMenu:Hide()
            equal(locale.EffectiveFontChoice(), "auto")
            assert(locale.Set("auto"))
            equal(panel.sessionToggle.fontPath, pack[3].path)
            assert(locale.SetMessageLanguage("zhCN"))
            assert(panel.whisperSet:GetText():find("简体中文", 1, true))
            equal(panel.whisperSet.fontPath, base)
            unavailablePath = base
            AntraktFonts.GetCatalog = function()
                return { formatMajor = 1, catalogRevision = string.rep("b", 64), fonts = pack, baseline = shared }
            end
            locale.RefreshFonts()
            equal(locale.FontChoiceName("antrakt-ui-sans"), "Auto (Game font)")
            equal(panel.whisperSet:GetText(), "Set · Chinese (Simplified)")
            assert(locale.SetMessageLanguage("auto"))
            equal(panel.command.fontPath, game)
            assert(locale.IsFontFavorite("antrakt-ui-sans"))
            AntraktFonts = { GetCatalog = function()
                return { formatMajor = 1, catalogRevision = string.rep("b", 64), fonts = pack }
            end }
            locale.RefreshFonts()
            equal(locale.FontChoiceName("antrakt-ui-sans"), "Auto (Game font)")
            assert(locale.IsFontFavorite("antrakt-ui-sans"))
            equal(panel.sessionToggle.fontPath, pack[3].path)
            unavailablePath = "Fonts\\ARKai_T.ttf"
            assert(locale.SetMessageLanguage("zhCN"))
            AntraktFonts = nil
            locale.RefreshFonts()
            equal(panel.sessionToggle.fontPath, game)
            equal(panel.fontChoice:GetText(), "Auto (Game font)")
            equal(simplified:GetText(), "Chinese (Simplified)")
            equal(panel.messageLanguage:GetText(), "Chinese (Simplified)")
            AntraktFonts = { GetCatalog = function()
                return { formatMajor = 1, catalogRevision = string.rep("b", 64), fonts = pack, baseline = shared }
            end }
            emit("ADDON_LOADED", "AntraktFonts")
            equal(panel.fontChoice:GetText(), "Face 3")
            equal(simplified:GetText(), "简体中文")
            equal(panel.messageLanguage:GetText(), "简体中文")
            assert(locale.SetMessageLanguage("auto"))
            AntraktFonts = nil
            locale.RefreshFonts()
            equal(GuildWelcomeForeverDB.recruiterFont, "face-3")
            assert(locale.SetFontChoice("auto"))
            -- A provider entry cannot take over Auto or impersonate the multilingual fallback.
            for _, reserved in ipairs({ "auto", "antrakt-ui-sans" }) do
                pack[1].id = reserved
                AntraktFonts = { GetCatalog = function()
                    return { formatMajor = 1, catalogRevision = string.rep("b", 64), fonts = pack }
                end }
                locale.RefreshFonts()
                equal(locale.FontChoiceName(reserved), "Auto (Game font)")
                equal(panel.command.fontPath, game)
                assert(not locale.ToggleFontFavorite(reserved))
            end
            AntraktFonts = nil
            locale.RefreshFonts()
            CreateFont = nil
        end
        assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
        equal(addon.Localization.Get(), "auto")
        equal(addon.Localization.Text("Старт"), "Start")
        equal(addon.Localization.Name("koKR", false), "Korean")
        GetLocale = function() return "zhTW" end
        assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
        assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", addon)
        equal(addon.Localization.Resolve(), "zhTW")
        equal(addon.Localization.Text("Старт"), "開始")
        assert(addon.Localization.Set("koKR"))
        equal(addon.Localization.Resolve("auto"), "zhTW")
        equal(addon.Localization.Name("auto", true), "자동 (繁體中文)")
        io.write("GuildWelcomeForever: language picker, live refresh, templates and persistence passed\n")
        return
    end
    if badgeHistory then
        GuildWelcomeForeverDB.recruitmentByClub = {
            ["81"] = { statistics = { startedAt = clock, guildInvites = 1, recoveredWhispers = 1200 } },
        }
        if statsHistory then GuildWelcomeForeverDB.showRecruitmentBadge = false end
        emit("PLAYER_ENTERING_WORLD", true, false)
        if statsHistory then
            equal(GuildRecruiterForeverCompact, nil)
            equal(historyRequests, 0)
            SlashCmdList.GUILDRECRUITERFOREVER("stats")
            local panel = assert(GuildRecruiterForeverPanel)
            equal(historyRequests, 1)
            equal(panel.statValues[2].text, "0 / 1")
            emit("GUILD_EVENT_LOG_UPDATE")
            panel.scripts.OnUpdate(panel, 0.5)
            equal(panel.statValues[2].text, "0 / 2")
            click(panel.openJournal)
            local management = assert(GuildRecruiterForeverManagement)
            local journal = assert(GuildRecruiterForeverActivity)
            assert(management:IsShown() and journal:IsVisible() and not panel:IsShown())
            click(journal.personalStats)
            assert(panel:IsShown() and panel.statisticsView:IsShown() and not management:IsShown())
            io.write("GuildWelcomeForever: personal stats load the guild journal without a login badge\n")
            return
        end
        local badge = assert(GuildRecruiterForeverCompact)
        equal(GuildRecruiterForeverManagement, nil)
        equal(historyRequests, 1)
        equal(badge.invites.text, "Инвайты 0/1")
        equal(badge.summary.text, "Очередь 0 · ЛС 0/1200")
        emit("GUILD_EVENT_LOG_UPDATE")
        badge.scripts.OnUpdate(badge, 0.5)
        equal(badge.invites.text, "Инвайты 0/2")
        equal(GuildWelcomeForeverDB.recruitmentByClub["81"].statistics.guildInvites, 1)
        equal(GuildWelcomeForeverDB.guildManagement["81"].inviteFloor, 2)
        addon.OnGuildInviteConfirmed("Другой Игрок 1", 71)
        equal(badge.invites.text, "Инвайты 0/2")
        addon.OnGuildInviteConfirmed("Новый Получатель", 72)
        equal(badge.invites.text, "Инвайты 0/3")
        historyClub = 82
        emit("PLAYER_GUILD_UPDATE")
        badge.scripts.OnUpdate(badge, 0.5)
        equal(badge.invites.text, "Инвайты 0/0")
        historyClub = 81
        emit("PLAYER_GUILD_UPDATE")
        badge.scripts.OnUpdate(badge, 0.5)
        equal(badge.invites.text, "Инвайты 0/3")
        SlashCmdList.GUILDRECRUITERFOREVER("stats")
        local panel = assert(GuildRecruiterForeverPanel)
        equal(panel.statValues[1].text, "0 / 1200")
        equal(panel.statValues[2].text, "0 / 3")
        io.write("GuildWelcomeForever: compact invite floor from WoW journal passed\n")
        return
    end
    GuildWelcomeForeverDB.recruitment = {
        [guild] = { announcementEnabled = generalStart or generalRelog, nextAnnouncementAt = clock + 1800 },
    }
    local persistedProfile = GuildWelcomeForeverDB.recruitment[guild]
    if generalStart or generalRelog then publicChannel = 7 end
    if generalRelog then
        persistedProfile.lastAnnouncementAt = clock - 60
        persistedProfile.lastConfirmedAnnouncementAt = clock - 59
        persistedProfile.lastStartedAt = clock - 60
        persistedProfile.lastStoppedAt = clock - 10
    end
    if resumeAfterRelog then
        persistedProfile.recruitmentActive = true
        persistedProfile.lastStartedAt = clock - 90
        persistedProfile.statistics = { startedAt = clock - 90, guildInvites = 7 }
    end
    if hiddenLogin then GuildWelcomeForeverDB.showRecruitmentBadge = false end
    local initialGuild = guild
    if lateGuild then guild = nil end
    emit("PLAYER_ENTERING_WORLD", true, false)
    if hiddenLogin then
        equal(GuildRecruiterForeverCompact, nil)
        equal(GuildRecruiterForeverPanel, nil)
        if lateGuild then
            guild = initialGuild
            emit("PLAYER_GUILD_UPDATE")
            equal(GuildRecruiterForeverCompact, nil)
            equal(GuildRecruiterForeverPanel.shown, false)
            equal(GuildRecruiterForeverInput.shown, true)
        end
        SlashCmdList.GUILDRECRUITERFOREVER("compact")
    end
    local panel = assert(GuildRecruiterForeverPanel)
    local badge = assert(GuildRecruiterForeverCompact)
    equal(badge.shown, true)
    equal(panel.shown, false)
    equal(badge.toggle.text, resumeAfterRelog and "Стоп" or "Старт")
    equal(#announcements, 0)
    equal(badge.width, 328)
    equal(badge.height, 106)
    assert(badge.detail.point[3] < badge.toggle.point[3] - badge.toggle.height)
    assert(badge.detail.point[2] + badge.detail.width < badge.width)
    assert(badge.invites.parent.point[2] + badge.invites.width <= badge.greet.point[2])
    assert(badge.greet.point[2] + badge.greet.width < badge.quickReplies.point[2])
    assert(badge.summaryButton.point[3] - badge.summaryButton.height >= badge.quickReplies.point[3])
    assert(badge.expand.point[2] + badge.expand.width < badge.width)
    equal(badge.quickReplies.text, "Ответы · 0")
    equal(badge.greet.text, "Привет")
    local originalGreeting = addon.DraftQuickGuildGreeting
    local greetingClicks = 0
    addon.DraftQuickGuildGreeting = function() greetingClicks = greetingClicks + 1 end
    click(badge.greet)
    equal(greetingClicks, 1)
    addon.DraftQuickGuildGreeting = originalGreeting
    local originalEcho, observedEdit = addon.TrackQuickGreetingEcho
    addon.TrackQuickGreetingEcho = function(edit) observedEdit = edit end
    local sampleEdit = {}
    preSendChat(preSendOwner, sampleEdit)
    equal(observedEdit, sampleEdit)
    addon.TrackQuickGreetingEcho = originalEcho
    equal(badge.quickReplies.attention, false)
    if not resumeAfterRelog then equal(badge.detail.text, "Остановлен") end
    equal(badge.invites.text, resumeAfterRelog and "Инвайты 0/7" or "Инвайты 0/0")
    if fullRuntime then
        click(badge.minimize)
        local icon = assert(GuildRecruiterForeverIcon)
        equal(icon.width, 34)
        equal(icon.height, 34)
        equal(icon.shown, true)
        equal(badge.shown, false)
        equal(GuildWelcomeForeverDB.recruitmentIconOnly, true)
        icon.hit.scripts.OnClick(icon.hit, "RightButton")
        equal(panel.shown, true)
        equal(icon.shown, false)
        click(panel.collapse)
        equal(icon.shown, true)
        click(icon.hit)
        equal(icon.shown, false)
        equal(badge.shown, true)
        equal(GuildWelcomeForeverDB.recruitmentIconOnly, nil)
    end
    equal(panel.settingsView.shown, true)
    equal(panel.detailsView.shown, false)
    equal(rawget(panel, "sessionNext"), nil)
    equal(panel.repeatButtons.month.text, "• 30 дней")
    combat = combatStart
    if resumeAfterRelog then
        equal(whoQueries, 0)
        local lastStarted = persistedProfile.lastStartedAt
        advance(1)
        press("D")
        equal(whoQueries, 0)
        advance(1)
        press("D")
        equal(persistedProfile.lastStartedAt, lastStarted)
    else
        click(badge.toggle)
        equal(persistedProfile.lastStartedAt, clock)
    end
    if generalRelog then
        equal(#announcements, 0)
        equal(persistedProfile.lastAnnouncementAt, clock - 60)
        equal(persistedProfile.lastConfirmedAnnouncementAt, clock - 59)
    end
    if generalStart then
        equal(#announcements, 1)
        equal(announcements[1].target, "7")
        assert(announcements[1].message:find(guild, 1, true))
        equal(whoQueries, 0)
        equal(GuildWelcomeForeverDB.recruitment[guild].lastAnnouncementAt, clock)
        advance(1)
        press("W")
    end
    if combatStart then
        equal(GuildRecruiterForeverInput, nil)
        equal(whoQueries, 0)
        equal(badge.detail.text, "Поиск после боя")
        combat = false
        emit("PLAYER_REGEN_ENABLED")
        equal(whoQueries, 0)
        badge.scripts.OnUpdate(badge, 0.5)
        equal(badge.detail.text, "Клик в мире или клавиша · поиск")
        press("W")
    end
    equal(searchFilter, "1-30")
    equal(badge.toggle.text, "Стоп")
    equal(badge.detail.text, "Идёт поиск")
    if keyboardFallback then
        equal(rawget(GuildRecruiterForeverInput, "keyboard"), nil)
        whoRows = { { fullName = "Кандидат Мышью", fullGuildName = "", level = 15 } }
        emit("WHO_LIST_UPDATE")
        advance(1)
        badge.scripts.OnUpdate(badge, 0.5)
        equal(badge.detail.text, "Клик в мире или клавиша · личка")
        worldClick()
        equal(contacts[1].name, "Кандидат Мышью")
        io.write("GuildWelcomeForever: keyboard fallback after propagation API error passed\n")
        return
    end
    click(badge.expand)
    equal(badge.shown, false)
    equal(panel.shown, true)
    equal(GuildRecruiterForeverInput.keyboard, true)
    equal(GuildRecruiterForeverInput.propagate, true)
    press("SPACE")
    equal(whoQueries, 1)

    whoRows = {
        { fullName = "Альма Длинная", fullGuildName = "", level = 13, classStr = "Друид", filename = "DRUID" },
        { fullName = "Из Гильдии", fullGuildName = "Other Guild", level = 14, classStr = "Воин" },
    }
    if priorityRuntime then
        whoRows[#whoRows + 1] = { fullName = "Новичок Ранний", fullGuildName = "", level = 4 }
        whoRows[#whoRows + 1] = { fullName = "Старший Поздний", fullGuildName = "", level = 25 }
        whoRows[#whoRows + 1] = { fullName = "В Гильдии", fullGuildName = "Other Guild", level = 30 }
    end
    emit("WHO_LIST_UPDATE")
    equal(opened, nil)
    advance(0)
    if priorityRuntime then
        local order = { "Старший Поздний", "Альма Длинная", "Новичок Ранний" }
        for index, name in ipairs(order) do
            equal(panel.rows[index].entry.name, name)
        end
        for index, name in ipairs(order) do
            advance(6)
            worldClick()
            equal(contacts[index] and contacts[index].name, name)
            emit("CHAT_MSG_WHISPER_INFORM", contacts[index].message, name)
        end
        equal(#contacts, #order)
        io.write("GuildWelcomeForever: actual whisper dispatch follows level priority\n")
        return
    end
    equal(panel.rows[1].entry.name, "Альма Длинная")
    equal(panel.rows[2].entry, nil)

    advance(1)
    equal(#contacts, 0)
    if combatStart then
        combat, chatLocked = true, true
        worldClick()
        equal(#contacts, 0)
        advance(1)
        chatLocked, instanceType = false, "pvp"
        worldClick()
        equal(#contacts, 0)
        advance(1)
        instanceType = "none"
    end
    keyDown("W")
    equal(contacts[1].name, "Альма Длинная")
    if combatStart then combat = false end
    local message = contacts[1].message
    equal(opened, nil)
    keyDown("W")
    equal(#contacts, 1)
    keyUp("W")
    local replySounds, soundKit = 0, 880
    if foreverInvite then
        SOUNDKIT = { IG_PLAYER_INVITE = soundKit }
        PlaySound = function(id)
            equal(id, soundKit)
            replySounds = replySounds + 1
        end
    end
    local consent = foreverInvite and "Ну, попробуем!" or "да"
    if foreverInvite and not arg[3] then consent = "Хай, окей, давай, кидай инвайт :)" end
    if foreverInvite and arg[3] == "submitted" then consent = "Привет, давй" end
    if foreverInvite and arg[3] == "typed-success" then consent = "Привет ) го)" end
    if foreverInvite and arg[3] == "offline" then consent = "Привет, ну давай)" end
    if foreverInvite and arg[3] == "declined" then consent = "приглос" end
    if foreverInvite and arg[3] == "already-invited" then consent = "привет, зови)" end
    if foreverInvite and arg[3] == "already-in-guild" then consent = "davai" end
    emit("CHAT_MSG_WHISPER", consent, "Альма Длинная")
    equal(#notices, 0)
    equal(replySounds, 0)
    emit("CHAT_MSG_WHISPER_INFORM", message, "Альма Длинная")
    if combatStart then serverOffset = -600 end
    if foreverInvite then
        local contact = persistedProfile.history[addon.RecruitmentModel.NameKey("Альма Длинная")]
        equal(contact.character.level, 13)
        equal(contact.character.classFile, "DRUID")
        C_Texture = { GetAtlasInfo = function(atlas) return atlas == "classicon-druid" and {} or nil end }
        GetPlayerInfoByGUID = function(guid)
            equal(guid, "Player-1-00000001")
            return "Друид", "DRUID", nil, nil, nil, nil, nil, 14
        end
        emit("CHAT_MSG_WHISPER", consent, "Альма Длинная",
            nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-00000001")
        GetPlayerInfoByGUID = nil
        click(panel.navigation.replies)
        local replyRow = panel.rows[1]
        equal(replyRow.replyLevel.text, "14")
        equal(replyRow.replyClass.text, "Друид")
        equal(replyRow.classIcon.shown, true)
        equal(replyRow.classIcon.atlas, "classicon-druid")
        equal(replyRow.label.text, "Альма Длинная")
        equal(replyRow.detail.text, consent)
        replyRow.scripts.OnEnter(replyRow)
        local hint = assert(GuildRecruiterForeverTooltip)
        equal(hint.text, "Альма Длинная")
        equal(hint.tooltipLine, "14 · Друид\n" .. consent)
        click(panel.navigation.candidates)
        equal(replyRow.classIcon.shown, false)
        equal(hint.shown, false)
    else
        emit("CHAT_MSG_WHISPER", consent, "Альма Длинная")
    end
    equal(#notices, 1)
    if combatStart then serverOffset = 0 end
    if foreverInvite then
        equal(replySounds, 1)
        emit("CHAT_MSG_WHISPER", "Hi, invite me!", "Альма Длинная")
        equal(replySounds, 1, "a repeated reply has no second sound")
        local initialContacts = #contacts
        advance(1)
        worldClick()
        equal(inviteCalls, 0)
        click(panel.collapse)
        equal(badge.quickReplies.text, "Ответы · 1")
        local attentionColor = badge.quickReplies.backdropColor
        badge.scripts.OnUpdate(badge, 0.5)
        local glow = badge.replyGlow.shown
        advance(0.5)
        badge.scripts.OnUpdate(badge, 0.5)
        assert(badge.replyGlow.shown ~= glow, "pending replies pulse")
        assert(badge.quickReplies.attention and badge.quickReplies.backdropColor == attentionColor,
            "the reply button keeps its accent throughout the pulse")
        local checkInvite = CanGuildInvite
        CanGuildInvite = function() return false end
        click(badge.quickReplies)
        equal(badge.command.shown, false)
        assert(panel.status.text:find("права приглашать", 1, true))
        CanGuildInvite = checkInvite
        click(badge.quickReplies)
        equal(badge.command.focused, true)
        local previousGuild, previousMembership = guild, guildMembership
        guild, guildMembership = nil, true -- The membership remains, but the guild identity is unavailable.
        emit("PLAYER_GUILD_UPDATE")
        equal(badge.command.shown, false)
        equal(badge.command.focused, false)
        guild, guildMembership = previousGuild, previousMembership
        emit("PLAYER_GUILD_UPDATE")
        click(badge.quickReplies)
        equal(badge.command.focused, true)
        CanGuildInvite = function() return false end
        badge.scripts.OnUpdate(badge, 0.5)
        equal(badge.command.shown, false)
        CanGuildInvite = checkInvite
        click(badge.quickReplies)
        equal(panel.shown, false)
        equal(badge.command.text, "/ginvite Альма Длинная")
        equal(badge.command.focused, true)
        equal(badge.command.highlighted, true)
        equal(badge.summary.shown, false)
        badge.command.scripts.OnKeyDown(badge.command, "C")
        advance(0)
        equal(badge.command.focused, true)
        controlDown = true
        badge.command.scripts.OnKeyDown(badge.command, "C")
        equal(badge.command.focused, true) -- Native copy runs before focus is cleared.
        advance(0)
        controlDown = false
        equal(badge.command.focused, false)
        equal(badge.command.shown, false)
        equal(badge.summary.shown, true)
        click(badge.quickReplies)
        controlDown = true
        badge.command.scripts.OnKeyDown(badge.command, "C")
        click(badge.quickReplies)
        advance(0)
        controlDown = false
        equal(badge.command.focused, true) -- An older copy callback cannot close a reopened command.
        badge.quickReplies.scripts.OnClick(badge.quickReplies, "RightButton")
        equal(panel.primary.text, "Выделить команду")
        equal(panel.command.text, "/ginvite Альма Длинная")
        assert(panel.command:IsShown() and panel.blockContact:IsShown())
        assert(panel.command.point[3] - panel.blockContact.point[3] >= panel.command.height,
            "command copy and exclusion controls occupy distinct rows")
        click(panel.primary)
        equal(panel.command.focused, true)
        equal(panel.command.highlighted, true)
        equal(inviteCalls, 0)
        equal(opened, nil)
        equal(#contacts, initialContacts, "preparing a guild invite must not send another whisper")
        equal(panel.rows[1].entry.inviteAttempted, false)
        click(panel.collapse)
        click(badge.quickReplies)
        local function inviteReceipt(message, lineId)
            emit("CHAT_MSG_SYSTEM", message, "", "", "", "", "", 0, 0, "", 0, lineId)
        end
        local missing = ERR_GUILD_PLAYER_NOT_FOUND_S:format("Альма Длинная")
        local previousStatus = panel.status.text
        inviteReceipt(missing, 100)
        emit("UI_ERROR_MESSAGE", 999, missing)
        equal(panel.status.text, previousStatus, "an ambiguous not-found message is ignored")
        local outcome = arg[3]
        if outcome then
            local player = "Альма Длинная"
            local expected = "dismissed"
            if outcome == "offline" then
                emit("UI_ERROR_MESSAGE", LE_GAME_ERR_GUILD_PLAYER_NOT_FOUND_S, missing)
                equal(panel.status.text, missing, "the native guild error remains visible")
            elseif outcome == "declined" then
                inviteReceipt(ERR_GUILD_DECLINE_S:gsub("%%1%$s", player), 101)
            elseif outcome == "auto-declined" then
                emit("UI_INFO_MESSAGE", LE_GAME_ERR_GUILD_DECLINE_AUTO_S, ERR_GUILD_DECLINE_AUTO_S:format(player))
            elseif outcome == "already-invited" then
                inviteReceipt(ERR_ALREADY_INVITED_TO_GUILD_S:format(player), 101)
            elseif outcome == "already-in-guild" then
                inviteReceipt(ERR_ALREADY_IN_GUILD_S:format(player), 101)
            elseif outcome == "without-line-id" then
                inviteReceipt(ERR_GUILD_INVITE_S:format(player), 0)
                expected = "invited"
            elseif outcome == "typed-success" then
                emit("UI_INFO_MESSAGE", LE_GAME_ERR_GUILD_INVITE_S, ERR_GUILD_INVITE_S:format(player))
                expected = "invited"
            elseif outcome == "submitted" then
                C_GuildInfo.Invite("Другой Игрок")
                equal(badge.quickReplies.text, "Ответы · 1", "another player's invite preserves this reply")
                C_GuildInfo.Invite(restrictedClubID)
                equal(badge.quickReplies.text, "Ответы · 1", "an unreadable target preserves this reply")
                CanGuildInvite = function() return false end
                C_GuildInfo.Invite(player)
                equal(badge.quickReplies.text, "Ответы · 1", "a known permission failure preserves this reply")
                CanGuildInvite = checkInvite
                blockInvite, inviteBlockSource = true, "AnotherAddon"
                C_GuildInfo.Invite(player)
                blockInvite, inviteBlockSource = false, "GuildWelcomeForever"
                equal(badge.quickReplies.text, "Ответы · 1", "a blocked manual invite preserves the reply")
                local setStatus = panel.status.SetText
                panel.status.SetText = function(self, text)
                    self.SetText = setStatus
                    setStatus(self, text)
                    blockInvite = false
                    C_GuildInfo.Invite("Nested status invite")
                    blockInvite = true
                end
                blockInvite = true
                C_GuildInfo.Invite(player)
                blockInvite = false
                equal(badge.quickReplies.text, "Ответы · 1", "a nested invite cannot consume the original block")
                C_GuildInfo.Invite(player)
            elseif outcome == "excluded" then
                badge.quickReplies.scripts.OnClick(badge.quickReplies, "RightButton")
                click(panel.primary)
                assert(panel.command.focused)
                click(panel.blockContact)
                assert(not panel.command:IsShown() and not panel.command.focused,
                    "blocking a reply immediately removes the focused invite copy field")
                local contact = addon.RecruitmentModel.New(persistedProfile)
                local key = addon.RecruitmentModel.NameKey(player)
                assert(contact:IsContactKeyBlocked(key))
                click(panel.navigation.settings)
                click(panel.openBlocked)
                equal(panel.blockedRows[1].name:GetText(), player)
                click(panel.blockedRows[1].remove)
                assert(not contact:IsContactKeyBlocked(key))
                click(panel.collapse)
            elseif outcome == "dismissed" then
                badge.quickReplies.scripts.OnClick(badge.quickReplies, "RightButton")
                click(panel.finish)
                click(panel.collapse)
            else
                error("Unknown test outcome: " .. outcome)
            end
            equal(badge.quickReplies.text, "Ответы · 0", "the outcome closes the reply")
            equal(badge.replyGlow.shown, false)
            equal(badge.command.shown, false)
            equal(persistedProfile.history[addon.RecruitmentModel.NameKey(player)].status, expected)
            equal(persistedProfile.statistics.guildInvites, 0)
            emit("CHAT_MSG_WHISPER", consent, player)
            equal(badge.quickReplies.text, "Ответы · 0", "the resolved contact cannot reopen the same reply")
            if outcome == "submitted" then
                local success = ERR_GUILD_INVITE_S:format(player)
                inviteReceipt(success, 109)
                inviteReceipt(success, 109)
                equal(persistedProfile.statistics.guildInvites, 1, "only the deduplicated receipt counts")
            end
            return
        end
        inviteReceipt("Ты пригласил Альма Длинная в группу.", 101)
        inviteReceipt("Ты пригласил Второй Игрок вступить в гильдию.", 103)
        equal(badge.quickReplies.text, "Ответы · 1", "a different invite must not remove this reply")
        inviteReceipt(("Ты пригласил |Hplayer:Альма Длинная:2|h[Альма Длинная]|h вступить в гильдию."), 102)
        equal(badge.command.shown, false)
        equal(badge.replyGlow.shown, false)
        equal(badge.quickReplies.attention, false)
        equal(panel.rows[1].entry, nil, "the matching receipt removes the reply without waiting for a guild join")
        equal(persistedProfile.history[addon.RecruitmentModel.NameKey("Альма Длинная")].status, "invited")
        addon.OnGuildJoin("Альма Длинная")
        inviteReceipt("Ты пригласил Альма Длинная вступить в гильдию.", 102)
        inviteReceipt("Ты пригласил Альма Длинная вступить в гильдию.", 102)
        inviteReceipt("Ты пригласил Без LineID вступить в гильдию.", 0)
        inviteReceipt("Ты пригласил Дробный LineID вступить в гильдию.", 104.5)
        inviteReceipt("Ты пригласил Секретный LineID вступить в гильдию.", restrictedClubID)
        local recorded = persistedProfile.statistics
        equal(recorded.whispers, 1)
        equal(recorded.searches, 1)
        equal(recorded.scanned, 2)
        equal(recorded.uniqueScanned, 2)
        equal(recorded.guildInvites, 2)
        equal(badge.invites.text, "Инвайты 2/2")
        assert(badge.summary.text:find("ЛС 1/1", 1, true))
        click(badge.summaryButton)
        equal(panel.statisticsView.shown, true)
        equal(panel.statValues[2].text, "2 / 2")
        equal(panel.statValues[4].text, "2 / 2")
        click(panel.collapse)
        click(badge.invites.parent)
        assert(panel.statisticsView:IsShown() and panel:IsShown())
        equal(panel.statValues[2].text, "2 / 2")
        local readJournal, journalReads = addon.RecruitmentModel.GetJournalCounts, 0
        addon.RecruitmentModel.GetJournalCounts = function(self, timestamp)
            journalReads = journalReads + 1
            return readJournal(self, timestamp)
        end
        click(panel.collapse)
        assert(panel.statisticsView.shown and not panel.shown)
        badge.scripts.OnUpdate(badge, 0.5)
        equal(journalReads, 0)
        click(badge.summaryButton)
        assert(journalReads > 0)
        addon.RecruitmentModel.GetJournalCounts = readJournal
        local originalGuild = guild
        guild = "Другая Гильдия После Инвайта"
        emit("PLAYER_GUILD_UPDATE")
        local secondProfile = GuildWelcomeForeverDB.recruitment[guild]
        inviteReceipt("Ты пригласил Цель Старой Гильдии вступить в гильдию.", 104)
        equal(secondProfile.statistics.guildInvites, 0)
        advance(5)
        inviteReceipt("Ты пригласил Цель Старой Гильдии вступить в гильдию.", 104)
        inviteReceipt("Ты пригласил Альма Длинная вступить в гильдию.", 102)
        equal(secondProfile.statistics.guildInvites, 0)
        inviteReceipt("Ты пригласил Цель Новой Гильдии вступить в гильдию.", 105)
        equal(secondProfile.statistics.guildInvites, 1)
        equal(badge.invites.text, "Инвайты 0/1")
        guild = originalGuild
        emit("PLAYER_GUILD_UPDATE")
        equal(recorded.guildInvites, 2)
        equal(badge.invites.text, "Инвайты 0/2")
        click(panel.collapse)
        click(badge.expand)
        click(panel.openManagement)
        local management = GuildRecruiterForeverManagement
        equal(management.shown, true)
        equal(panel.shown, false)
        click(management.tabs.recruitment)
        equal(management.shown, false)
        equal(panel.shown, true)
        click(panel.collapse)
        do
            local previousClub, previousDriver = C_Club, RegisterStateDriver
            C_Club = { GetGuildClubId = function() return 81 end }
            RegisterStateDriver = noop
            local native = CreateFrame("Frame", nil, UIParent)
            native.ChatTab, native.RosterTab = CreateFrame("Button", nil, native), CreateFrame("Button", nil, native)
            native.GuildBenefitsTab, native.GuildInfoTab, native.GuildPreferredPlaySettingsTab = false, false, false
            native.ChatTab:Show()
            native.RosterTab:Show()
            native.ChatTab:SetScript("OnClick", noop)
            local nativeWidth = 814
            native.GetRect = function() return 40, 100, nativeWidth, 426 end
            native.GetSelectedClubId = function() return 81 end
            native.GetDisplayMode = function() return 1 end
            native:Show()
            CommunitiesFrame = native
            click(badge.expand)
            local host = management.pageHost
            local welcome
            equal(management.shown, true)
            equal(management.page, "recruitment")
            equal(management.title.shown, false)
            equal(management.close.shown, false)
            equal(management.refresh.shown, false)
            equal(panel.parent, host)
            equal(panel.width, host.contentWidth)
            equal(panel.advancedView.shown, true)
            equal(panel.settingsRules[1].shown, true)
            equal(panel.settingsRules[2].shown, true)
            equal(panel.perRound.parent, panel.settingsView)
            equal(panel.delay.parent, panel.settingsView)
            equal(panel.sessionToggle.point[4] + panel.sessionToggle.width, panel.width - 18)
            equal(panel.navigation.whisper.shown, true)
            equal(panel.navigation.general.shown, true)
            equal(panel.navigation.settings:GetFontString().fontSize, 16)
            assert(math.abs(panel.navigation.general.point[4] + panel.navigation.general.width - (panel.width - 18)) < 0.001)
            equal(panel.minimum.fontSize, 16)
            local originalWidth = host.contentWidth
            nativeWidth = 934
            emit("DISPLAY_SIZE_CHANGED")
            addon.ReflowDockedRecruitment(host)
            equal(panel.width, host.contentWidth)
            assert(panel.width > originalWidth)
            assert(math.abs(panel.navigation.general.point[4] + panel.navigation.general.width - (panel.width - 18)) < 0.001)
            nativeWidth = 814
            emit("DISPLAY_SIZE_CHANGED")
            addon.ReflowDockedRecruitment(host)
            equal(panel.width, originalWidth)
            equal(panel.openManagement.shown, false)
            equal(panel.collapse.shown, false)
            click(panel.navigation.whisper)
            equal(panel.whisperView.shown, true)
            equal(panel.navigation.whisper.selected, true)
            assert(panel.template.point[4] + panel.template.width < panel.whisperPreviewSurface.point[4])
            equal(panel.whisperPreviewSurface.shown, true)
            click(panel.navigation.general)
            equal(panel.generalView.shown, true)
            equal(panel.announcementTemplate.point[2], panel.generalView)
            equal(panel.announcementTemplate.point[4], 18)
            assert(panel.announcementTemplate.point[4] + panel.announcementTemplate.width < panel.generalPreviewSurface.point[4])
            equal(panel.generalPreviewSurface.point[4] + panel.generalPreviewSurface.width, panel.width - 18)
            equal(panel.generalPreviewSurface.shown, true)
            assert(management.scale * management.width > 803)
            click(management.tabs.welcome)
            welcome = assert(GuildWelcomeForeverPanel)
            equal(management.page, "welcome")
            equal(welcome.parent, host)
            equal(welcome.shown, true)
            equal(welcome.previewSurface.shown, true)
            equal(welcome.resetTemplate.point[1], "LEFT")
            equal(welcome.editor.fontSize, 16)
            nativeWidth = 934
            emit("DISPLAY_SIZE_CHANGED")
            addon.ReflowDockedWelcome(host)
            equal(welcome.width, host.contentWidth)
            assert(welcome.width > originalWidth)
            nativeWidth = 814
            emit("DISPLAY_SIZE_CHANGED")
            addon.ReflowDockedWelcome(host)
            equal(welcome.width, originalWidth)
            equal(panel.shown, false)
            click(management.tabs.roster)
            equal(management.page, "roster")
            equal(management.refresh.shown, true)
            equal(welcome.shown, false)
            equal(management.shown, true)
            assert(addon.OpenRecruitment("replies"))
            equal(panel.parent, host)
            equal(panel.navigation.replies.selected, true)
            click(panel.navigation.statistics)
            equal(panel.statRows[1].point[5], panel.statRows[5].point[5])
            assert(panel.statRows[5].point[4] > panel.statRows[1].width)
            equal(panel.openJournal.shown, false)
            equal(panel.empty.width, host.contentWidth - 36)
            equal(panel.import.width, 128)
            equal(panel.search.point[4] + panel.search.width, host.contentWidth - 18)
            click(native.ChatTab)
            equal(management.shown, false)
            equal(panel.shown, false)
            native:Hide()
            CommunitiesFrame, C_Club, RegisterStateDriver = nil, previousClub, previousDriver
            assert(addon.OpenRecruitment("settings"))
            equal(panel.parent, UIParent)
            equal(panel.width, 420)
            equal(panel.navigation.settings:GetFontString().fontSize, 14)
            equal(panel.minimum.fontSize, 14)
            equal(panel.statRows[1].width, 396)
            equal(panel.openJournal.shown, true)
            equal(panel.empty.width, 384)
            equal(panel.import.width, 86)
            equal(panel.settingsRules[1].shown, false)
            equal(panel.settingsRules[2].shown, false)
            equal(panel.delay.parent, panel.advancedView)
            equal(panel.collapse.shown, true)
            equal(panel.navigation.whisper.shown, false)
            equal(panel.announcementTemplate.point[4], 22)
            equal(panel.template.width, 379)
            equal(panel.announcementTemplate.width, 379)
            click(panel.collapse)
        end
        local testedGuild = "Гильдия перед проверкой прав"
        guild = testedGuild
        local testedName, mutedName = "Старый Отклик", "Тихий Отклик"
        local mutedKey = addon.RecruitmentModel.NameKey(mutedName)
        local mutedProfile = { inviteOnReply = false, inviteOnReplyConfigured = true, history = {
            [mutedKey] = { name = mutedName, contactedAt = clock },
            [addon.RecruitmentModel.NameKey(testedName)] = {
                name = testedName, contactedAt = clock, status = "pending", message = "+", time = clock,
            },
        } }
        GuildWelcomeForeverDB.recruitment[guild] = mutedProfile
        emit("PLAYER_GUILD_UPDATE")
        equal(badge.quickReplies.text, "Ответы · 1")
        CanGuildInvite = function()
            CanGuildInvite = checkInvite
            guild = "Гильдия после проверки прав"
            emit("PLAYER_GUILD_UPDATE")
            return true
        end
        click(badge.quickReplies)
        equal(badge.command.shown, false)
        equal(rawget(badge.command, "text") or "", "")
        guild = testedGuild
        emit("PLAYER_GUILD_UPDATE")
        local setCommand = badge.command.SetText
        badge.command.SetText = function(edit, text)
            badge.command.SetText = setCommand
            setCommand(edit, text)
            guild = "Гильдия при заполнении команды"
            emit("PLAYER_GUILD_UPDATE")
        end
        click(badge.quickReplies)
        equal(badge.command.shown, false)
        equal(badge.command.focused, false)
        equal(badge.summary.shown, true)
        guild = testedGuild
        emit("PLAYER_GUILD_UPDATE")
        local focusCommand = badge.command.SetFocus
        badge.command.SetFocus = function(edit)
            badge.command.SetFocus = focusCommand
            guild = "Гильдия при установке фокуса команды"
            emit("PLAYER_GUILD_UPDATE")
            focusCommand(edit)
        end
        click(badge.quickReplies)
        equal(badge.command.shown, false)
        equal(badge.command.focused, false)
        guild = testedGuild
        emit("PLAYER_GUILD_UPDATE")
        click(badge.quickReplies)
        local clearCommandFocus = badge.command.ClearFocus
        badge.command.ClearFocus = function(edit)
            badge.command.ClearFocus = clearCommandFocus
            clearCommandFocus(edit)
            click(badge.quickReplies)
            equal(edit.text, "/ginvite " .. testedName)
        end
        badge.command.scripts.OnEditFocusLost(badge.command)
        equal(badge.command.text, "/ginvite " .. testedName)
        equal(badge.command.shown, true)
        equal(badge.summary.shown, false)
        emit("CHAT_MSG_WHISPER", "Hey there, can I join please?", mutedName)
        equal(mutedProfile.history[mutedKey].status, "pending")
        equal(replySounds, 1, "disabling reply notifications mutes new replies")
        guild = "Гильдия для ручной проверки"
        local reviewName = "Вечерний Игрок"
        GuildWelcomeForeverDB.recruitment[guild] = { announcementEnabled = false, history = {
            [addon.RecruitmentModel.NameKey(reviewName)] = { name = reviewName, contactedAt = clock },
        } }
        emit("PLAYER_GUILD_UPDATE")
        emit("CHAT_MSG_WHISPER", "А вы по вечерам играете?", reviewName)
        emit("CHAT_MSG_WHISPER", "нет, не хочу)", reviewName)
        equal(badge.quickReplies.text, "Ответы · 0")
        equal(replySounds, 1, "a non-consenting reply does not play an invite alert")
        click(badge.quickReplies)
        assert(not badge.command:IsShown(), "there is no invite command for a non-consenting reply")
        assert(panel.navigation.replies.selected and not panel.rows[1]:IsShown(),
            "clicking an empty badge opens the empty Replies tab")
        click(panel.collapse)
        emit("CHAT_MSG_WHISPER", "да можно", reviewName)
        equal(badge.quickReplies.text, "Ответы · 1")
        click(badge.quickReplies)
        equal(badge.command:GetText(), "/ginvite " .. reviewName)
        io.write("GuildWelcomeForever: Forever reply queue and manual invite command passed\n")
        return
    end
    click(panel.collapse)
    equal(badge.quickReplies.text, "Ответы · 1")
    click(badge.quickReplies)
    assert(panel.height < 334)
    equal(panel.command.text, "")
    equal(panel.primary.text, "Пригласить")
    click(panel.primary)
    equal(invites[1], "Альма Длинная")
    equal(opened, nil)
    equal(panel.primary.text, "Запрос отправлен")
    equal(panel.primary.enabled, false)
    equal(whoQueries, 1)
    local oldStop = persistedProfile.lastStoppedAt
    emit("PLAYER_LOGOUT")
    equal(persistedProfile.lastStoppedAt, oldStop)
    equal(persistedProfile.lastDisconnectedAt, clock)
    equal(persistedProfile.recruitmentActive, true)
    equal(GuildRecruiterForeverInput.shown, false)
    click(panel.collapse)
    equal(badge.shown, true)
    equal(panel.shown, false)
    click(badge.expand)
    equal(panel.settingsView.shown, true)
    equal(panel.width, 420)
    assert(panel.height < 430 and not panel.advancedView:IsShown())
    worldClick()
    equal(whoQueries, 1)
    equal(GuildRecruiterForeverInput.shown, false)
    io.write("GuildWelcomeForever: installed TOC and end-to-end session assertions passed\n")
    return
end

loadModule("Localization.lua")
loadModule("GuildIdentity.lua")
loadModule("ChatDraft.lua")
local windowStub = addon.RecruitmentWindow
loadModule("RecruitmentWindow.lua")
for name, method in pairs(windowStub) do addon.RecruitmentWindow[name] = method end
loadModule("RecruitmentModel.lua")
loadModule("RecruitmentScan.lua")
loadModule("RecruitmentSession.lua")
loadModule("RecruitmentUI.lua")
SlashCmdList.GUILDRECRUITERFOREVER()
local panel = assert(GuildRecruiterForeverPanel)
equal(panel.layoutKey, "recruitmentWindowPosition")
equal(panel.navigation.settings.selected, true)
equal(panel.navigation.statistics.text, "Мои итоги")
local basicSettingsHeight = panel.height
assert(basicSettingsHeight < 430 and not panel.advancedView:IsShown())
assert(panel.minimum.parent == panel.settingsView and panel.repeatButtons.month.parent == panel.settingsView)
do
    local message
    UIErrorsFrame = { AddMessage = function(_, text) message = text end }
    local template = panel.template:GetText()
    panel.template:SetText("/invalid")
    click(panel.sessionToggle)
    assert(message and message:find("команды", 1, true), "start validation stays visible without a settings footer")
    panel.template:SetText(template)
    UIErrorsFrame = nil
end
assert(panel.language.parent == panel.advancedView and panel.perRound.parent == panel.advancedView)
click(panel.advancedToggle)
assert(panel.advancedView:IsShown() and panel.height > basicSettingsHeight)
click(panel.language)
assert(panel.languageMenu:IsShown())
panel.perRound:SetFocus()
click(panel.advancedToggle)
assert(not panel.advancedView:IsShown() and not panel.languageMenu:IsShown() and not panel.perRound:HasFocus())
equal(panel.height, basicSettingsHeight)
click(panel.navigation.replies)
equal(panel.detailsView.shown, true)
equal(panel.navigation.replies.selected, true)
click(panel.navigation.statistics)
equal(panel.statisticsView.shown, true)
equal(panel.navigation.statistics.selected, true)
equal(panel.navigation.replies.selected, false)
assert(panel.navigation.statistics.point[2] + panel.navigation.statistics.width < panel.width)
click(panel.navigation.settings)
equal(panel.settingsView.shown, true)
equal(panel.navigation.settings.selected, true)
equal(panel.statisticsView.shown, false)
assert(panel.zone.hitInsets[2] < 0 and panel.showOnLogin.hitInsets[2] < 0)
assert(panel.autoInvite.point[2] + panel.autoInvite.width - panel.autoInvite.hitInsets[2] < panel.showOnLogin.point[2],
    "the expanded checkbox targets must not overlap")
click(panel.navigation.candidates)
local emptyHeight = panel.height
assert(emptyHeight < 260)
equal(panel.minimum.text, "1")
equal(panel.maximum.text, "30")
equal(panel.primary.enabled, false)
equal(GuildWelcomeForeverDB.template, "Старое приветствие")

panel.zone:SetChecked(true)
click(panel.search)
equal(searchFilter, '1-30 z-"Западный Край"')
equal(panel.search.enabled, false)
searchCallback({
    { name = "Лана Лесная-Realm", guild = "", level = 13, class = "Друид" },
    { name = "Том Длинный", guild = "", level = 19, class = "Воин" },
    { name = "Союзник", guild = "Demo Guild", level = 12, class = "Жрец" },
}, nil, 3)
equal(panel.rows[1].entry.name, "Том Длинный")
equal(panel.rows[2].entry.name, "Лана Лесная-Realm")
equal(panel.rows[3].entry, nil)
click(panel.rows[2])
equal(panel.primary.enabled, true)
assert(panel.height > emptyHeight and panel.height < 360)
assert(panel.preview.point[3] < panel.rows[2].point[3] - panel.rows[2].height)
assert(panel.primary.point[3] < panel.status.point[3])

panel.template:SetText("Привет, {first}! Ответь ginv.")
equal(panel.primary.enabled, false)
panel.template.scripts.OnEnterPressed(panel.template)
equal(panel.primary.enabled, true)

activeEdit = {}
click(panel.primary)
equal(opened, nil)
activeEdit = nil
chatLocked = true
click(panel.primary)
equal(opened, nil)
chatLocked = false
badRecipient = true
click(panel.primary)
equal(opened.text, "")
badRecipient, activeEdit = nil, nil
wrongChannel = true
click(panel.primary)
equal(opened.text, "")
wrongChannel, activeEdit = nil, nil
click(panel.primary)
local body = opened.text
equal(opened.kind, "WHISPER")
equal(opened.target, "Лана Лесная-Realm")
equal(body, "Привет, Лана! Ответь ginv.")
equal(opened.initial, nil)
emit("CHAT_MSG_WHISPER", "ginv", "Лана Лесная")
equal(#notices, 0)
emit("CHAT_MSG_WHISPER_INFORM", body, "Том Длинный")
equal(panel.rows[2].entry.name, "Лана Лесная-Realm")
emit("CHAT_MSG_WHISPER_INFORM", body, "Лана Лесная")
equal(panel.rows[1].entry.name, "Том Длинный")
equal(panel.rows[2].entry, nil)
click(panel.search)
searchCallback({ { name = "Лана Лесная-Realm", guild = "", level = 13 } }, nil, 1)
equal(panel.rows[1].entry, nil)
equal(panel.empty.text, "Нет кандидатов, которым можно написать.")
equal(panel.primary.enabled, false)
emit("CHAT_MSG_WHISPER", "ginv", "Лана Лесная")
emit("CHAT_MSG_WHISPER", "ginv", "Лана Лесная")
equal(#notices, 1)
click(panel.navigation.replies)
equal(panel.rows[1].entry.name, "Лана Лесная-Realm")
local nativeInvite = C_GuildInfo.Invite
C_GuildInfo.Invite = nil
click(panel.navigation.replies)
equal(panel.command.text, "/ginvite Лана Лесная-Realm")
activeEdit = nil
click(panel.primary)
equal(opened.initial, nil)
equal(opened.text, "/ginvite Лана Лесная-Realm")
CanGuildInvite = function() return false end
activeEdit, opened = nil, nil
click(panel.primary)
equal(opened, nil)
C_GuildInfo.Invite = nativeInvite

addon.OnGuildJoin("Лана Лесная")
equal(panel.rows[1].entry, nil)
guild = "Другая гильдия"
emit("PLAYER_GUILD_UPDATE")
equal(panel.rows[1].entry, nil)
equal(GuildWelcomeForeverDB.template, "Старое приветствие")
click(panel.navigation.candidates)
click(panel.nativeWho)
equal(nativeFilter, "1-30")
equal(panel.shown, false)
SlashCmdList.GUILDRECRUITERFOREVER()
click(panel.import)
equal(panel.rows[1].entry.name, "Импортированный Игрок")
clock = clock + 301
opened = nil
click(panel.primary)
equal(opened, nil)
equal(panel.primary.enabled, false)
clock = clock + 1
click(panel.search)
local currentSearch = searchCallback
local rememberedGuild = guild
guild = nil
currentSearch({}, nil, 0)
equal(panel.search.enabled, true)
guild = rememberedGuild
click(panel.search)
equal(searchFilter, "1-30")
searchCallback({ { name = "Том Длинный", guild = "", level = 19 } }, nil, 50)
equal(panel.search.text, "Далее 1–15")
click(panel.search)
equal(searchFilter, "1-15")
searchCallback({ { name = "Джо Короткий", guild = "", level = 10 } }, nil, 10)
equal(panel.search.text, "Далее 16–30")
equal(panel.rows[1].entry.name, "Том Длинный")
equal(panel.rows[2].entry.name, "Джо Короткий")
click(panel.search)
equal(searchFilter, "16-30")
searchCallback({ { name = "Том Длинный", guild = "Guild", level = 19 },
    { name = "Хью Новый", guild = "", level = 20 } }, nil, 12)
equal(panel.search.text, "Поиск /who")
equal(panel.rows[1].entry.name, "Хью Новый")
equal(panel.rows[2].entry.name, "Джо Короткий")
equal(panel.rows[3].entry, nil)
SlashCmdList.GUILDRECRUITERFOREVER("status")
assert(notices[#notices - 1]:find("окно: создано", 1, true))

click(panel.navigation.settings)
equal(panel.settingsView.shown, true)
equal(panel.detailsView.shown, false)
click(panel.repeatButtons.never)
equal(GuildWelcomeForeverDB.recruitment[guild].contactInterval, "never")
panel.perRound:SetText("2")
panel.delay:SetText("9")
panel.autoInvite:SetChecked(true)
C_GuildInfo.CanGuildInvite = function() return true end
sendMode = "confirmed"
local startColor = panel.sessionToggle.backdropColor
click(panel.sessionToggle)
equal(panel.sessionToggle.text, "Стоп")
assert(startColor[2] > startColor[1] and panel.sessionToggle.backdropColor[1] > panel.sessionToggle.backdropColor[2])
equal(searchFilter, "1-30")
local firstQuery = searchCallback
local scoutRows = {
    { name = "Моё Имя-Realm", guild = "", level = 1 },
    { name = "Белый Ветер", guild = "", level = 13 },
    { name = "Красный Ветер", guild = "", level = 19 },
    { name = "Синий Ветер", guild = "", level = 20 },
}
firstQuery(scoutRows, nil, #scoutRows)
advance(1)
combat, chatLocked = true, true
press("W")
combat, chatLocked, instanceType = false, false, "arena"
worldClick()
instanceType, keyboardFocus = "none", {}
press("W")
keyboardFocus, chatLocked = nil, true
worldClick()
chatLocked = false
equal(#contacts, 0)
keyDown("W")
equal(contacts[1].name, "Синий Ветер")
equal(panel.sessionMetrics[2].text, "Отправлено 1")
advance(8)
worldClick()
equal(#contacts, 1)
advance(1)
keyDown("W") -- Holding a key cannot dispatch even when the cooldown has elapsed.
equal(#contacts, 1)
keyUp("W")
SlashCmdList.GUILDRECRUITERFOREVER()
equal(panel.shown, false)
worldClick()
equal(contacts[2].name, "Красный Ветер")
equal(panel.sessionMetrics[2].text, "Отправлено 2")
emit("CHAT_MSG_WHISPER", "ДА!", "Незнакомец")
emit("CHAT_MSG_WHISPER", "да, но не сегодня", "Синий Ветер")
emit("CHAT_MSG_WHISPER", "не кидай", "Синий Ветер")
advance(1)
press("W")
equal(#invites, 0)
assert(searchCallback ~= firstQuery, "the round cap must return to search")
searchCallback(scoutRows, nil, #scoutRows)
emit("CHAT_MSG_WHISPER", "Кидай!", "Синий Ветер")
advance(1)
press("W")
equal(invites[1], "Синий Ветер")
advance(5)
worldClick()
equal(#invites, 1)
equal(#contacts, 2)
advance(2)
worldClick()
equal(contacts[3].name, "Белый Ветер")
advance(1)
worldClick()
local cancelledSearch = searchCallback
assert(cancelledSearch ~= firstQuery)
SlashCmdList.GUILDRECRUITERFOREVER("stop")
cancelledSearch({ { name = "Отменённый Запрос", guild = "", level = 9 } }, nil, 1)
worldClick()
equal(#contacts, 3)
equal(panel.sessionToggle.text, "Старт")

SlashCmdList.GUILDRECRUITERFOREVER()
advance(1)
click(panel.sessionToggle)
searchCallback({ { name = "Тихий Игрок", guild = "", level = 16 } }, nil, 1)
advance(1)
sendMode = "silent"
worldClick()
equal(#contacts, 3) -- Stop and Start cannot reset the configured whisper delay.
advance(6)
worldClick()
equal(contacts[4].name, "Тихий Игрок")
emit("CHAT_MSG_WHISPER_INFORM", "different text", "Тихий Игрок")
emit("CHAT_MSG_WHISPER_INFORM", contacts[4].message, "Другой Игрок")
advance(9)
worldClick()
equal(#contacts, 4)
advance(1)
equal(panel.sessionToggle.text, "Стоп")
assert(panel.status.text:find("не подтвердил", 1, true))
assert(GuildWelcomeForeverDB.recruitment[guild].history["тихий игрок"].awaitingEcho)
emit("CHAT_MSG_WHISPER_INFORM", contacts[4].message, "Тихий Игрок")
equal(GuildWelcomeForeverDB.recruitment[guild].history["тихий игрок"].awaitingEcho, nil)

advance(1)
worldClick()
searchCallback({ { name = "Блокированный Игрок", guild = "", level = 17 } }, nil, 1)
advance(13)
worldClick()
equal(#contacts, 4)
advance(1)
sendMode = "forbidden"
worldClick()
equal(panel.sessionToggle.text, "Стоп")
assert(panel.status.text:find("WoW заблокировал", 1, true))
equal(GuildWelcomeForeverDB.recruitment[guild].history["блокированный игрок"], nil)

advance(1)
worldClick()
local failure = searchCallback
for index = 1, 3 do
    failure(nil, "Сервер не ответил.")
    if index < 3 then
        advance(11)
        worldClick()
        equal(searchCallback, failure)
        advance(1)
        worldClick()
        assert(searchCallback ~= failure, "query retry should wait twelve seconds")
        failure = searchCallback
    end
end
equal(panel.sessionToggle.text, "Стоп")
assert(panel.status.text:find("через 36 сек.", 1, true))
advance(35)
worldClick()
equal(searchCallback, failure)
advance(1)
worldClick()
assert(searchCallback ~= failure, "search resumes after three failed queries")
local beforeGuildChange = searchCallback
guild = "Новая Гильдия"
emit("PLAYER_GUILD_UPDATE")
beforeGuildChange(scoutRows, nil, #scoutRows)
worldClick()
equal(panel.sessionToggle.text, "Старт")
equal(panel.repeatButtons.month.text, "• 30 дней")
equal(#contacts, 4)

advance(1)
panel.zone:SetChecked(true)
click(panel.sessionToggle)
equal(searchFilter, '1-30 z-"Западный Край"')
zone = "Элвиннский лес"
local inOldZone = searchCallback
emit("ZONE_CHANGED_NEW_AREA")
assert(panel.sessionStatus.text:find("новой локации", 1, true))
inOldZone({ { name = "Игрок Из Другой Зоны", guild = "", level = 13 } }, nil, 1)
advance(1)
sendMode = "confirmed"
worldClick()
equal(#contacts, 4)
equal(searchCallback, inOldZone)
advance(1)
worldClick()
assert(searchCallback ~= inOldZone)
equal(searchFilter, '1-30 z-"Элвиннский лес"')
click(panel.sessionToggle)
searchCallback({}, nil, 0)

SlashCmdList.GUILDRECRUITERFOREVER("compact")
local bar = assert(GuildRecruiterForeverCompact)
equal(bar.strata, "LOW")
equal(panel.strata, "DIALOG")
equal(bar.layoutKey, "recruitmentCompactPosition")
equal(bar.layoutDefault.x, -0.34)
equal(bar.layoutDefault.y, -0.08)
equal(panel.shown, false)
equal(bar.shown, true)
emit("DISPLAY_SIZE_CHANGED")
equal(bar.reflowCount, 1)
equal(bar.toggle.text, "Старт")
click(bar.expand)
equal(panel.shown, true)
equal(bar.shown, false)
emit("UI_SCALE_CHANGED")
equal(panel.reflowCount, 1)
click(panel.openWhisper)
equal(panel.whisperView.shown, true)
equal(panel.settingsView.shown, false)
equal(panel.height, 350)
panel.template:SetText("Привет, {first}!")
equal(panel.saveWhisper.enabled, true)
click(panel.saveWhisper)
equal(GuildWelcomeForeverDB.recruitment[guild].whisperTemplates.ruRU, "Привет, {first}!")
equal(panel.saveWhisper.enabled, false)
click(panel.navigation.settings)
equal(panel.height, basicSettingsHeight)
equal(panel.whisperView.shown, false)
click(panel.advancedToggle)
panel.showOnLogin:SetChecked(false)
click(panel.showOnLogin)
equal(GuildWelcomeForeverDB.showRecruitmentBadge, false)
panel:Hide()
equal(bar.shown, false)
SlashCmdList.GUILDRECRUITERFOREVER("compact")
equal(bar.shown, true)
SlashCmdList.GUILDRECRUITERFOREVER("hide")
equal(bar.shown, false)
emit("PLAYER_ENTERING_WORLD", false, false)
equal(bar.shown, false)

guild = "Гильдия Объявлений"
emit("PLAYER_GUILD_UPDATE")
SlashCmdList.GUILDRECRUITERFOREVER("compact")
click(bar.expand)
click(panel.openGeneral)
equal(panel.generalView.shown, true)
equal(panel.announcementEnabled.checked, true)
panel.announcementTemplate:SetText("Набор в {guild}! Для приглашения напиши «+» в личку.")
equal(panel.saveAnnouncement.enabled, true)
click(panel.saveAnnouncement)
equal(GuildWelcomeForeverDB.recruitment[guild].announcementTemplates.ruRU, "Набор в {guild}! Для приглашения напиши «+» в личку.")
equal(panel.saveAnnouncement.enabled, false)
advance(1)
click(panel.sessionToggle)
searchCallback({}, nil, 0)
local profile = GuildWelcomeForeverDB.recruitment[guild]
equal(profile.lastAnnouncementAt, nil)
equal(#announcements, 0)
assert(panel.generalNotice.text:find("недоступен", 1, true))
advance(1)
worldClick()
equal(#announcements, 0) -- No joined General channel.
searchCallback({}, nil, 0)
advance(1)
publicChannel, combat, chatLocked = 7, true, true
press("W")
equal(#announcements, 0)
combat, chatLocked = false, true
worldClick()
equal(#announcements, 0)
searchCallback({}, nil, 0)
advance(1)
combat, chatLocked = true, false
press("W")
combat = false
equal(#announcements, 1)
equal(announcements[1].message, "Набор в Гильдия Объявлений! Для приглашения напиши «+» в личку.")
equal(announcements[1].target, "7")
equal(profile.lastAnnouncementAt, clock)
assert(panel.generalNotice.text:find("Ждём подтверждение", 1, true))
local function publicEcho(guid, channel)
    emit("CHAT_MSG_CHANNEL", announcements[1].message, "Тестовое Имя", "", "", "", "", 1, channel, "", 0, 1, guid)
end
publicEcho("Player-1-99999999", 7)
publicEcho(UnitGUID("player"), 8)
local readGUID = UnitGUID
UnitGUID = function() error("Temporarily restricted player identity") end
publicEcho(readGUID("player"), 7)
UnitGUID = readGUID
assert(panel.generalNotice.text:find("Ждём подтверждение", 1, true))
equal(profile.lastConfirmedAnnouncementAt, nil)
advance(11) -- Current-profile confirmations can arrive after the initial waiting notice.
serverOffset = -600
publicEcho(UnitGUID("player"), 7)
assert(panel.generalNotice.text:find("опубликовано", 1, true))
equal(profile.lastConfirmedAnnouncementAt, profile.lastAnnouncementAt + 11, "elapsed delay survives a server clock rollback")
emit("CHAT_MSG_WHISPER", "+", "Первый Отклик")
assert(profile.history[addon.RecruitmentModel.NameKey("Первый Отклик")])
serverOffset = 0
assert(panel.announcementHistory.text:find("Последняя публикация", 1, true))
local priorInvites = #invites
emit("CHAT_MSG_CHANNEL", "+", "Отклик из канала", "", "", "", "", 1, 7, "", 0, 1, "Player-1-99999999")
emit("CHAT_MSG_WHISPER", "погнали завтра", "Неподтверждённый Отклик")
advance(1)
emit("CHAT_MSG_WHISPER", "ГО!", "Второй Отклик")
equal(#invites, priorInvites)
advance(1)
worldClick()
equal(invites[priorInvites + 1], "Первый Отклик")
advance(5)
press("W")
equal(invites[priorInvites + 2], "Второй Отклик")
emit("CHAT_MSG_WHISPER", "погнали", "Второй Отклик")
advance(5)
press("W")
equal(#invites, priorInvites + 2)
searchCallback({}, nil, 0)

local lastPost = profile.lastAnnouncementAt
click(panel.sessionToggle)
advance(1)
click(panel.sessionToggle)
searchCallback({}, nil, 0)
equal(profile.lastAnnouncementAt, lastPost)
equal(#announcements, 1)
advance(lastPost + 1799 - clock)
serverOffset = 3600
panel.scripts.OnUpdate(panel, 0.5)
assert(panel.announcementCountdown.text:find("00:01", 1, true))
worldClick()
equal(#announcements, 1)
searchCallback({}, nil, 0)
serverOffset = 0
panel.announcementEnabled:SetChecked(false)
click(panel.announcementEnabled)
advance(1800)
worldClick()
equal(#announcements, 1)
searchCallback({}, nil, 0)
advance(1)
panel.announcementEnabled:SetChecked(true)
click(panel.announcementEnabled)
publicChannel = 9
emit("ZONE_CHANGED_NEW_AREA")
worldClick()
equal(#announcements, 1)
advance(1)
publicChannel = 11
worldClick()
equal(#announcements, 1)
advance(1)
worldClick()
equal(#announcements, 2)
equal(announcements[2].target, "11")
local acrossZone = profile.lastAnnouncementAt
emit("PLAYER_ENTERING_WORLD", false, false)
advance(2)
worldClick()
equal(#announcements, 2)
equal(profile.lastAnnouncementAt, acrossZone)
searchCallback({}, nil, 0)
advance(1798)
publicSendMode = "blocked"
worldClick()
equal(#announcements, 2)
assert(panel.generalNotice.text:find("WoW заблокировал", 1, true))
equal(panel.sessionToggle.text, "Стоп") -- Public restriction does not stop private recruiting.
equal(profile.lastAnnouncementAt, clock)
assert(panel.announcementHistory.text:find("Последняя попытка", 1, true))
click(panel.sessionToggle)
equal(profile.lastStoppedAt, clock)
equal(profile.recruitmentActive, false)

guild = "Проверка Приглашений"
emit("PLAYER_GUILD_UPDATE")
panel.announcementEnabled:SetChecked(false)
click(panel.announcementEnabled)
advance(1)
do
    local draft = "Черновик для {guild}"
    local profile = GuildWelcomeForeverDB.recruitment[guild]
    panel.announcementTemplate:SetText(draft)
    click(panel.sessionToggle)
    equal(panel.announcementTemplate:GetText(), draft, "starting whispers keeps an unpublished General draft")
    equal(panel.saveAnnouncement.enabled, true)
    equal(profile.announcementEnabled, false)
    equal(profile.announcementTemplates.ruRU, nil, "starting whispers does not save the disabled announcement")
    assert(addon.Localization.SetMessageLanguage("enUS"))
    assert(panel.announcementTemplate:GetText() ~= draft)
    assert(addon.Localization.SetMessageLanguage("auto"))
    equal(panel.announcementTemplate:GetText(), draft)
end
searchCallback({ { name = "Последний Отклик", guild = "", level = 14 } }, nil, 1)
advance(1)
sendMode = "confirmed"
worldClick()
emit("CHAT_MSG_WHISPER", "Погнали!", "Последний Отклик")
local beforeBlock = #invites
advance(1)
blockInvite = true
worldClick()
equal(#invites, beforeBlock)
equal(panel.sessionToggle.text, "Стоп")
assert(panel.status.text:find("заблокировал приглашение", 1, true))
advance(29)
blockInvite = false
worldClick()
equal(#invites, beforeBlock)
searchCallback({}, nil, 0)
advance(1)
worldClick()
equal(invites[beforeBlock + 1], "Последний Отклик")
click(panel.sessionToggle)

guild = "Проверка Ручного Поиска"
emit("PLAYER_GUILD_UPDATE")
if not panel.settingsView:IsShown() then click(panel.navigation.settings) end
click(panel.openGeneral)
panel.announcementEnabled:SetChecked(false)
click(panel.announcementEnabled)
click(panel.navigation.settings)
panel.zone:SetChecked(true)
zone = "Старая Зона"
click(panel.navigation.candidates)
click(panel.search)
local oldManual = searchCallback
zone = "Новая Зона"
emit("ZONE_CHANGED_NEW_AREA")
oldManual({ { name = "Старый Игрок", guild = "", level = 15 } }, nil, 1)
equal(panel.rows[1].entry, nil)
click(panel.search)
local oldRange = searchCallback
click(panel.navigation.settings)
panel.minimum:SetText("40")
panel.maximum:SetText("50")
panel.zone:SetChecked(false)
advance(1)
click(panel.sessionToggle)
oldRange({ { name = "Игрок Не По Уровню", guild = "", level = 15 } }, nil, 1)
local beforeScope = #contacts
advance(1)
worldClick()
equal(#contacts, beforeScope)
equal(searchFilter, "40-50")
searchCallback({
    { name = "Подходящий Один", guild = "", level = 42 },
    { name = "Подходящий Два", guild = "", level = 44 },
}, nil, 2)
boundChord, controlDown = "CTRL-G", true
advance(1)
press("ENTER")
equal(#contacts, beforeScope)
keyDown("LCTRL")
equal(#contacts, beforeScope)
keyDown("G")
equal(#contacts, beforeScope)
advance(7)
controlDown = false
keyDown("G")
equal(#contacts, beforeScope)
keyUp("G")
keyUp("LCTRL")
GuildRecruiterForeverNext() -- Bindings.xml releases the physical chord once.
equal(#contacts, beforeScope + 1)
boundChord, controlDown = nil, nil
click(panel.sessionToggle)

local namedProfile = function(name, age)
    local key = addon.RecruitmentModel.NameKey(name)
    return { announcementEnabled = false, history = {
        [key] = { name = name, contactedAt = clock - age, status = "pending", message = "ginv", time = clock - age },
    } }
end
local saved = GuildWelcomeForeverDB.recruitment
saved["Видимая Гильдия"] = namedProfile("Видимый Получатель", 10)
saved["Новая Гильдия Для Кнопки"] = namedProfile("Сменившийся Получатель", 10)
guild = "Видимая Гильдия"
emit("PLAYER_GUILD_UPDATE")
click(panel.navigation.replies)
equal(panel.rows[1].entry.name, "Видимый Получатель")
local beforeWrongGuild = #invites
guild = "Новая Гильдия Для Кнопки"
click(panel.primary)
equal(#invites, beforeWrongGuild)
assert(panel.status.text:find("изменились", 1, true))
click(panel.primary)
equal(invites[beforeWrongGuild + 1], "Сменившийся Получатель")

guild = "Приглашение Без Who"
saved[guild] = namedProfile("Свежий Отклик", 20)
local older = namedProfile("Старый Отклик", 1801)
for key, person in pairs(older.history) do saved[guild].history[key] = person end
local withdrawn = namedProfile("Отзывающий Отклик", 30)
for key, person in pairs(withdrawn.history) do saved[guild].history[key] = person end
emit("PLAYER_GUILD_UPDATE")
advance(1)
click(panel.sessionToggle)
emit("CHAT_MSG_WHISPER", "Да, но позже.", "Отзывающий Отклик")
assert(panel.status.text:find("отозван", 1, true))
searchCallback(nil, "Поиск заблокирован.")
local beforeIndependentInvite = #invites
advance(1)
worldClick()
equal(invites[beforeIndependentInvite + 1], "Свежий Отклик")
advance(5)
worldClick()
equal(#invites, beforeIndependentInvite + 1)
click(panel.sessionToggle)

guild = "Описание Гильдии Длинное"
saved[guild] = { recruitmentActive = true, announcementTemplate = string.rep("a", 245) .. "{guild}" }
emit("PLAYER_GUILD_UPDATE")
advance(2)
local beforeInvalidAnnouncement = #announcements
worldClick()
equal(#announcements, beforeInvalidAnnouncement)
assert(panel.generalNotice.text:find("255 байт", 1, true))
local previousCallback = searchCallback
advance(1)
worldClick()
assert(searchCallback ~= previousCallback, "a resumed invalid broadcast cannot starve search")
searchCallback({}, nil, 0)
click(panel.sessionToggle)

guild = "Один Кандидат За Раунд"
saved[guild] = { announcementEnabled = false, perRound = 1 }
emit("PLAYER_GUILD_UPDATE")
advance(1)
click(panel.sessionToggle)
local firstRound = searchCallback
firstRound({
    { name = "Первый Без Эха", guild = "", level = 15 },
    { name = "Второй Без Эха", guild = "", level = 16 },
}, nil, 2)
advance(1)
sendMode = "silent"
local attemptsBefore = #contacts
boundChord = "BUTTON1"
worldClick()
equal(#contacts, attemptsBefore) -- Binding release owns this mouse button.
GuildRecruiterForeverNext()
equal(#contacts, attemptsBefore + 1)
boundChord = nil
advance(10)
advance(15)
worldClick()
equal(#contacts, attemptsBefore + 1)
assert(searchCallback ~= firstRound, "an unconfirmed send still exhausts the round's attempt budget")
searchCallback({}, nil, 0)
click(panel.sessionToggle)

guild = "Видимая Активная Гильдия"
saved[guild] = { recruitmentActive = true, announcementEnabled = false }
saved["Другая Активная Гильдия"] = namedProfile("Из Другой Сессии", 10)
saved["Другая Активная Гильдия"].recruitmentActive = true
emit("PLAYER_GUILD_UPDATE")
advance(2)
local beforeSwitch = #invites
guild = "Другая Активная Гильдия"
worldClick()
equal(#invites, beforeSwitch)
advance(1)
worldClick()
equal(#invites, beforeSwitch)
advance(1)
worldClick()
equal(invites[beforeSwitch + 1], "Из Другой Сессии")
click(panel.sessionToggle)

guild = "Гильдия Ручных Настроек"
saved[guild] = {}
emit("PLAYER_GUILD_UPDATE")
if not panel.settingsView:IsShown() then click(panel.navigation.settings) end
panel.minimum:SetText("12")
panel.maximum:SetText("28")
panel.perRound:SetText("3")
panel.delay:SetText("9")
panel.minimum.scripts.OnEditFocusLost(panel.minimum)
equal(saved[guild].minimum, 12)
equal(saved[guild].maximum, 28)
equal(saved[guild].perRound, 3)
equal(saved[guild].delay, 9)
do
    for _, sample in ipairs({ "+1", " 1", "1e1", "0xA", "1.0", "001" }) do
        panel.minimum:SetText(sample)
        panel.delay:SetText(sample)
        panel.minimum.scripts.OnEditFocusLost(panel.minimum)
        equal(saved[guild].minimum, 12, "invalid recruitment level must not replace the saved level")
        equal(saved[guild].delay, 9, "invalid pacing must not replace the saved delay")
    end
    local getText = panel.delay.GetText
    panel.delay.GetText = function() error("unavailable input") end
    panel.delay.scripts.OnEditFocusLost(panel.delay)
    equal(saved[guild].delay, 9)
    panel.delay.GetText = getText
    panel.delay:SetText("9")
end
panel.minimum:SetText("55")
panel.perRound:SetText("0")
emit("PLAYER_LOGOUT")
equal(saved[guild].minimum, 12)
equal(saved[guild].maximum, 28)
equal(saved[guild].perRound, 3)
panel.minimum:SetText("13")
panel.announcementTemplate:SetText("Набор в {guild}.")
click(panel.sessionToggle)
equal(panel.sessionToggle.text, "Старт")
equal(saved[guild].announcementTemplate, nil)
panel.perRound:SetText("4")
panel.zone:SetChecked(true)
emit("PLAYER_LOGOUT")
equal(saved[guild].minimum, 13)
equal(saved[guild].perRound, 4)
equal(saved[guild].localZone, true)
local previousPreferences = saved[guild]
guild = "Гильдия Других Настроек"
saved[guild] = { minimum = 1, maximum = 30 }
panel.minimum:SetText("17")
panel.minimum.scripts.OnEditFocusLost(panel.minimum)
equal(previousPreferences.minimum, 13)
equal(saved[guild].minimum, 1)
emit("PLAYER_GUILD_UPDATE")

click(panel.navigation.candidates)
click(panel.search)
searchCallback({ { name = "Старый Диапазон", guild = "", level = 15 } }, nil, 1)
equal(panel.primary.enabled, true)
click(panel.navigation.settings)
panel.minimum:SetText("40")
panel.maximum:SetText("50")
click(panel.navigation.candidates)
equal(panel.primary.enabled, false)
opened, activeEdit = nil, nil
click(panel.primary)
equal(opened, nil)
click(panel.import)
equal(panel.rows[1].entry, nil) -- Native Who's level 20 is outside 40–50.
click(panel.navigation.settings)
panel.minimum:SetText("10")
panel.maximum:SetText("30")
click(panel.navigation.candidates)
nativeObservedAt = clock - 119
nativeRows = { { name = "Импортированный Игрок", guild = "", level = 20 } }
local beforeNativeImports = GuildWelcomeForeverDB.recruitment[guild].statistics.searches
nativeBounds = {10, 20}
click(panel.import)
equal(GuildWelcomeForeverDB.recruitment[guild].statistics.searches, beforeNativeImports)
equal(panel.primary.enabled, false)
assert(panel.status.text:find("Для этого диапазона уровней", 1, true))
nativeBounds = {}
click(panel.import)
equal(GuildWelcomeForeverDB.recruitment[guild].statistics.searches, beforeNativeImports)
nativeBounds = {10, 30}
click(panel.import)
click(panel.import)
equal(GuildWelcomeForeverDB.recruitment[guild].statistics.searches, beforeNativeImports + 1)
equal(panel.rows[1].entry.level, 20)
equal(panel.primary.enabled, true)
advance(182)
opened = nil
click(panel.primary)
equal(opened, nil)
equal(panel.primary.enabled, false)
nativeObservedAt = nil
nativeRows = nil
nativeBounds = nil
click(panel.import)
equal(panel.primary.enabled, true)
click(panel.navigation.settings)
panel.zone:SetChecked(true)
click(panel.zone)
click(panel.navigation.candidates)
equal(panel.primary.enabled, false)
click(panel.import)
equal(panel.primary.enabled, false) -- A world-wide result cannot authorize a local draft.
assert(panel.status.text:find("свежий поиск", 1, true))

click(panel.navigation.settings)
panel.zone:SetChecked(false)
click(panel.zone)
click(panel.navigation.candidates)
nativeRows = {
    { name = "Строка В Гильдии", guild = "", level = 20 },
    { name = "СТРОКА В ГИЛЬДИИ", guild = "Known Guild" },
}
click(panel.import)
equal(panel.rows[1].entry, nil)

guild = "Вышедший Из Гильдии"
saved[guild] = { recruitmentActive = true, announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
advance(2)
worldClick()
searchCallback({ { name = "Игрок После Выхода", guild = "", level = 20 } }, nil, 1)
local beforeLeaving = #contacts
guildMembership = false -- GetGuildInfo still returns the previous guild name.
emit("PLAYER_GUILD_UPDATE")
advance(2)
worldClick()
equal(#contacts, beforeLeaving)
equal(panel.sessionToggle.enabled, false)

guildMembership, activeEdit, publicChannel, publicSendMode = true, nil, 7, nil
local sharedAnnouncement = "Набираем игроков. Для приглашения напиши «+» в личку."
guild = "Объявление Первой Гильдии"
saved[guild] = { recruitmentActive = true, announcementTemplate = sharedAnnouncement }
emit("PLAYER_GUILD_UPDATE")
advance(10)
local beforeSharedAnnouncement = #announcements
worldClick()
equal(#announcements, beforeSharedAnnouncement + 1)
advance(11) -- A transport timeout alone cannot authorize an identical post in another guild.
guild = "Объявление Второй Гильдии"
local nextProfile = { recruitmentActive = true, announcementTemplate = sharedAnnouncement }
saved[guild] = nextProfile
emit("PLAYER_GUILD_UPDATE")
advance(2)
worldClick()
equal(#announcements, beforeSharedAnnouncement + 1)
emit("CHAT_MSG_CHANNEL", sharedAnnouncement, "Моё Имя", "", "", "", "", 1, 7, "", 0, 1, UnitGUID("player"))
equal(nextProfile.lastConfirmedAnnouncementAt, nil)
emit("CHAT_MSG_WHISPER", "+", "Отклик Из Первой")
searchCallback({}, nil, 0)
advance(288)
worldClick()
equal(#announcements, beforeSharedAnnouncement + 2)
local beforeConsent = #invites
emit("CHAT_MSG_CHANNEL", sharedAnnouncement, "Моё Имя", "", "", "", "", 1, 7, "", 0, 1, UnitGUID("player"))
equal(nextProfile.lastConfirmedAnnouncementAt, clock)
emit("CHAT_MSG_WHISPER", "+", "Отклик Из Второй")
advance(1)
worldClick()
equal(#invites, beforeConsent + 1)
equal(invites[#invites], "Отклик Из Второй")
click(panel.sessionToggle)

local sharedWhisper = "Привет! Ответь ginv."
local contactName = "Общий Кандидат"
guild = "Личка Первой Гильдии"
saved[guild] = { recruitmentActive = true, announcementEnabled = false, template = sharedWhisper }
emit("PLAYER_GUILD_UPDATE")
advance(2)
worldClick()
searchCallback({ { name = contactName, guild = "", level = 15 } }, nil, 1)
advance(1)
local beforeSharedWhisper = #contacts
sendMode = "silent"
worldClick()
equal(#contacts, beforeSharedWhisper + 1)
guild = "Личка Второй Гильдии"
saved[guild] = { recruitmentActive = true, announcementEnabled = false, template = sharedWhisper }
emit("PLAYER_GUILD_UPDATE")
advance(2)
worldClick()
searchCallback({ { name = contactName, guild = "", level = 15 } }, nil, 1)
advance(12)
worldClick()
equal(#contacts, beforeSharedWhisper + 1)
searchCallback({ { name = contactName, guild = "", level = 15 } }, nil, 1)
emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, contactName)
emit("CHAT_MSG_WHISPER", "кидай", contactName)
equal(saved[guild].history[addon.RecruitmentModel.NameKey(contactName)], nil)
advance(286)
worldClick()
equal(#contacts, beforeSharedWhisper + 2)
emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, contactName)
emit("CHAT_MSG_WHISPER", "кидай", contactName)
advance(1)
worldClick()
equal(invites[#invites], contactName)
click(panel.sessionToggle)

guild = "Гильдия Ручного Черновика"
saved[guild] = { localZone = true, announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
click(panel.navigation.candidates)
click(panel.search)
searchCallback({ { name = "Игрок Старой Зоны", guild = "", level = 15 } }, nil, 1)
click(panel.primary)
assert(opened.text ~= "")
draftReadFailures = 1
zone = "Другая Зона"
emit("ZONE_CHANGED_NEW_AREA")
advance(0)
equal(activeEdit.text, "")
activeEdit = nil
click(panel.search)
searchCallback({ { name = "Игрок Новой Зоны", guild = "", level = 15 } }, nil, 1)
draftReadFailures = 1
click(panel.primary)
equal(activeEdit.text, "")
activeEdit = nil
click(panel.primary)
activeEdit:SetText("Мой ручной ввод")
guild = "Новая Гильдия Черновика"
emit("PLAYER_GUILD_UPDATE")
equal(activeEdit.text, "Мой ручной ввод")

activeEdit = nil
guild = "Гильдия Ручного Инвайта"
saved[guild] = namedProfile("Ручной Отклик", 5)
emit("PLAYER_GUILD_UPDATE")
click(panel.navigation.replies)
local inviteDirect = C_GuildInfo.Invite
C_GuildInfo.Invite = nil
draftReadFailures = 1
click(panel.primary)
equal(activeEdit.text, "")
activeEdit = nil
click(panel.primary)
equal(activeEdit.text, "/ginvite Ручной Отклик")
guild = "После Ручного Инвайта"
emit("PLAYER_GUILD_UPDATE")
equal(activeEdit.text, "")
C_GuildInfo.Invite = inviteDirect

activeEdit = nil
guild = "Гильдия Одного Ручного Черновика"
saved[guild] = { localZone = true, template = sharedWhisper, announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
click(panel.navigation.candidates)
click(panel.search)
local manualCandidate = "Ожидающий Подтверждения Игрок"
searchCallback({ { name = manualCandidate, guild = "", level = 15 } }, nil, 1)
click(panel.primary)
equal(activeEdit.target, manualCandidate)
local earlierEdit = opened
preSendChat(preSendOwner, earlierEdit)
ChatFrameUtil.DeactivateChat(earlierEdit) -- Enter closes the edit before CHAT_MSG_WHISPER_INFORM.
advance(4)
click(panel.primary)
equal(activeEdit, nil)
equal(opened, earlierEdit)
activeEdit = earlierEdit
zone = "Зона Перед Подтверждением Черновика"
emit("ZONE_CHANGED_NEW_AREA")
equal(activeEdit.text, sharedWhisper)
activeEdit = nil
emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, manualCandidate)
assert(saved[guild].history[addon.RecruitmentModel.NameKey(manualCandidate)])
earlierEdit:SetText(sharedWhisper)
activeEdit = earlierEdit -- The game can reuse the confirmed draft's field for independent user input.
zone = "Следующая Локация"
emit("ZONE_CHANGED_NEW_AREA")
equal(activeEdit.text, sharedWhisper)
activeEdit = nil
do
    local name = "Кандидат С Изменённым Сообщением"
    local key = addon.RecruitmentModel.NameKey(name)
    local message = "Изменённое приглашение в гильдию"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    click(panel.primary)
    local draft = assert(activeEdit)
    equal(draft.target, name)
    draft:SetText(message .. " {star}")
    advance(301) -- The draft is still active when its original echo window has elapsed.
    ChatFrameUtil.SubstituteChatMessageBeforeSend = function(text)
        return (text:gsub("{star}", "{rt1}"))
    end
    if preSendChat then preSendChat(preSendOwner, draft) end
    ChatFrameUtil.SubstituteChatMessageBeforeSend = nil
    ChatFrameUtil.DeactivateChat(draft)
    emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, name)
    emit("CHAT_MSG_WHISPER_INFORM", message .. " {star}", name)
    emit("CHAT_MSG_WHISPER_INFORM", message .. " {rt1}", "Другой Игрок")
    assert(not saved[guild].history[key])
    emit("CHAT_MSG_WHISPER_INFORM", message .. " {rt1}", name)
    assert(saved[guild].history[key])
end
do
    local name = "Кандидат С Повторно Открытым Чатом"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    click(panel.primary)
    local reused = assert(activeEdit)
    equal(reused.target, name)
    local readText = reused.GetText
    reused.GetText = function(edit)
        reused.GetText = readText
        ChatFrameUtil.DeactivateChat(edit)
        activeEdit = edit
        return readText(edit)
    end
    zone = "Локация при повторном открытии чата"
    emit("ZONE_CHANGED_NEW_AREA")
    equal(reused.text, sharedWhisper)
    activeEdit = nil
end
do
    local name = "Кандидат С Новым Текстом В Чате"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    click(panel.primary)
    local draft = assert(activeEdit)
    equal(draft.target, name)
    local readKind = draft.GetChatType
    local reads = 0
    draft.GetChatType = function(edit)
        reads = reads + 1
        if reads == 3 then edit:SetText("Новый текст игрока") end
        return readKind(edit)
    end
    zone = "Локация при изменении текста"
    emit("ZONE_CHANGED_NEW_AREA")
    equal(draft.text, "Новый текст игрока")
    activeEdit = nil
end
do
    local name = "Кандидат Со Сменой Адресата"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    click(panel.primary)
    local draft = assert(activeEdit)
    equal(draft.target, name)
    local readText = draft.GetText
    local reads = 0
    draft.GetText = function(edit)
        reads = reads + 1
        if reads == 2 then edit:SetTellTarget("Другой Игрок") end
        return readText(edit)
    end
    zone = "Локация при смене адресата"
    emit("ZONE_CHANGED_NEW_AREA")
    equal(draft.target, "Другой Игрок")
    equal(draft.text, sharedWhisper)
    activeEdit = nil
end
local unsentCandidate = "Кандидат Без Отправки"
do
    local name = "Кандидат С Правкой После Вставки"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local open = ChatFrameUtil.OpenChat
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local getText = edit.GetText
        edit.GetText = function(self)
            local text = getText(self)
            if text == sharedWhisper then
                self.GetText = getText
                self:SetText("Личный текст игрока")
                self:SetText(text)
            end
            return text
        end
        return edit
    end
    click(panel.primary)
    ChatFrameUtil.OpenChat = open
    zone = "Локация после правки во время вставки"
    emit("ZONE_CHANGED_NEW_AREA")
    equal(activeEdit.text, sharedWhisper)
    activeEdit = nil
end
do
    local name = "Кандидат С Правкой Во Время Вставки"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local open = ChatFrameUtil.OpenChat
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local setText = edit.SetText
        edit.SetText = function(self, text)
            setText(self, text)
            if text == sharedWhisper then
                self.SetText = setText
                setText(self, "Личный текст из обработчика игрового поля")
                setText(self, text)
            end
        end
        return edit
    end
    click(panel.primary)
    ChatFrameUtil.OpenChat = open
    zone = "Локация после правки во время вызова SetText"
    emit("ZONE_CHANGED_NEW_AREA")
    equal(activeEdit.text, sharedWhisper)
    emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, name)
    equal(saved[guild].history[addon.RecruitmentModel.NameKey(name)], nil)
    activeEdit = nil
end
do
    local name = "Кандидат С Черновиком Во Время Подготовки"
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local open = ChatFrameUtil.OpenChat
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local getText = edit.GetText
        local reads = 0
        edit.GetText = function(self)
            local text = getText(self)
            if self.target == name then
                reads = reads + 1
                if reads == 2 then
                    self.GetText = getText
                    self:SetText("Личный черновик игрока")
                end
            end
            return text
        end
        return edit
    end
    click(panel.primary)
    ChatFrameUtil.OpenChat = open
    equal(activeEdit.text, "Личный черновик игрока")
    activeEdit = nil
end
click(panel.search)
searchCallback({ { name = unsentCandidate, guild = "", level = 15 } }, nil, 1)
click(panel.primary)
equal(activeEdit.target, unsentCandidate)
zone = "Зона После Очистки"
emit("ZONE_CHANGED_NEW_AREA")
equal(activeEdit.text, "") -- The addon can safely release a draft that it actually removed.
activeEdit = nil
click(panel.search)
searchCallback({ { name = unsentCandidate, guild = "", level = 15 } }, nil, 1)
click(panel.primary)
equal(activeEdit.target, unsentCandidate)

activeEdit = nil
guild = "Гильдия Переполненной Очереди"
saved[guild] = { template = sharedWhisper, announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
click(panel.navigation.candidates)
for index = 1, 17 do
    local candidate = "Ожидающий Кандидат " .. index
    click(panel.search)
    searchCallback({ { name = candidate, guild = "", level = 15 } }, nil, 1)
    click(panel.primary)
    equal(activeEdit.target, candidate)
    equal(activeEdit.text, sharedWhisper)
    activeEdit = nil
end
guild = "После Переполненной Очереди"
saved[guild] = { template = sharedWhisper, announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
click(panel.search)
local evictedName = "Ожидающий Кандидат 1"
searchCallback({ { name = evictedName, guild = "", level = 15 } }, nil, 1)
click(panel.primary)
equal(activeEdit, nil)
emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, evictedName)
equal(saved[guild].history[addon.RecruitmentModel.NameKey(evictedName)], nil)

do
    for index, value in ipairs({ "0xA", "1e1", "002", " 9", -1, 0, 1.5, 61, {} }) do
        guild = "Invalid range " .. index
        saved[guild] = { recruitmentActive = true, minimum = value, maximum = 30 }
        emit("PLAYER_GUILD_UPDATE")
        equal(panel.sessionToggle.text, "Старт", "an invalid saved range must not resume recruitment")
        equal(saved[guild].recruitmentActive, false)
        equal(panel.minimum:GetText(), "1")
        equal(panel.maximum:GetText(), "30")
    end
end

do
    for index, sample in ipairs({
        { "delay", 4 }, { "delay", "1e1" }, { "delay", 61 }, { "delay", 6.5 },
        { "perRound", 0 }, { "perRound", 6 }, { "perRound", false },
        { "localZone", "true" }, { "localZone", 1 },
    }) do
        guild = "Invalid pacing " .. index
        local profile = { recruitmentActive = true, minimum = 20, maximum = 30, announcementEnabled = false }
        profile[sample[1]] = sample[2]
        saved[guild] = profile
        emit("PLAYER_GUILD_UPDATE")
        equal(panel.sessionToggle.text, "Старт", "invalid " .. sample[1] .. " must not auto-start with broader defaults")
        equal(profile.recruitmentActive, false)
        equal(profile[sample[1]], sample[2])
    end
end

guild = "Legacy pacing"
saved[guild] = { recruitmentActive = true, perRound = "2", delay = "45", localZone = true, announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
equal(panel.sessionToggle.text, "Стоп")
equal(panel.perRound:GetText(), "2")
equal(panel.delay:GetText(), "45")

guild = "Legacy levels"
saved[guild] = { recruitmentActive = true, minimum = "09", maximum = "60", announcementEnabled = false }
emit("PLAYER_GUILD_UPDATE")
equal(panel.sessionToggle.text, "Стоп")
equal(panel.minimum:GetText(), "9")
equal(panel.maximum:GetText(), "60")

guild = "Одноимённые Гильдии"
guildMembership = true
local clubID
C_Club = { GetGuildClubId = function() return clubID end }
local migrated = { recruitmentActive = true, minimum = 20, maximum = 25, announcementEnabled = false }
local distinctLegacy = { minimum = 42, maximum = 60 }
saved[guild] = migrated
saved["club:101"] = distinctLegacy
emit("PLAYER_GUILD_UPDATE")
equal(saved[guild], migrated)
equal(GuildWelcomeForeverDB.recruitmentByClub, nil)
clubID = 101
emit("INITIAL_CLUBS_LOADED")
local byClub = GuildWelcomeForeverDB.recruitmentByClub
equal(byClub["101"], migrated)
equal(saved[guild], nil)
equal(saved["club:101"], distinctLegacy)
equal(panel.sessionToggle.text, "Стоп")
advance(2)
worldClick()
equal(searchFilter, "20-25")
searchCallback({ { name = "Игрок Первой Гильдии", guild = "", level = 21 } }, nil, 1)
local beforeMissingClub = #contacts
clubID = "000101"
emit("PLAYER_GUILD_UPDATE")
equal(panel.rows[1].entry.name, "Игрок Первой Гильдии")
equal(byClub["101"], migrated)
equal(byClub["000101"], nil)
for _, unreadable in ipairs({ false, restrictedClubID, 9007199254740992, "000" }) do
    clubID = unreadable or nil
    emit("PLAYER_GUILD_UPDATE")
    advance(5)
    worldClick()
    equal(#contacts, beforeMissingClub)
    equal(panel.sessionToggle.text, "Стоп")
end
equal(byClub["9007199254740992"], nil)
clubID = "9007199254740993"
emit("PLAYER_GUILD_UPDATE")
assert(byClub["9007199254740993"] ~= nil)
equal(byClub["9007199254740992"], nil)
clubID = 202
emit("PLAYER_GUILD_UPDATE")
assert(byClub["202"] ~= nil and byClub["202"] ~= migrated)
equal(panel.sessionToggle.text, "Старт")
equal(panel.rows[1].entry, nil)
equal(panel.minimum.text, "1")
guild, clubID = "club:101", 303
emit("PLAYER_GUILD_UPDATE")
equal(byClub["303"], distinctLegacy)
equal(byClub["101"], migrated)
equal(panel.minimum.text, "42")
guild = "Одноимённые Гильдии"
clubID = 101
emit("PLAYER_GUILD_UPDATE")
equal(panel.sessionToggle.text, "Стоп")
equal(panel.minimum.text, "20")
equal(byClub["101"], migrated)
click(panel.sessionToggle)

advance(2)
click(panel.sessionToggle)
local oldSessionCandidate = "Кандидат Остановленной Сессии"
searchCallback({ { name = oldSessionCandidate, guild = "", level = 21 } }, nil, 1)
sendMode = "silent"
advance(1)
worldClick()
assert(panel.status.text:find("подтверждение лички", 1, true))
click(panel.sessionToggle)
advance(1)
click(panel.sessionToggle)
assert(panel.status.text:find("Рекрутинг запущен", 1, true))
advance(9)
assert(panel.status.text:find("Рекрутинг запущен", 1, true), panel.status.text)
local previousSessionSearch = searchCallback
worldClick()
assert(searchCallback ~= previousSessionSearch, "the new session resumes once old confirmation window ends")
searchCallback({}, nil, 0)
click(panel.sessionToggle)

guild, clubID = "Гильдия Проверки Часов", 606
byClub["606"] = { announcementEnabled = false, template = sharedWhisper }
emit("PLAYER_GUILD_UPDATE")
click(panel.navigation.candidates)
local clockCandidate = "Игрок Проверки Часов"
click(panel.search)
searchCallback({ { name = clockCandidate, guild = "", level = 15 } }, nil, 1)
click(panel.finish)
equal(panel.primary.enabled, false)
serverOffset = -600
advance(301)
click(panel.search)
searchCallback({ { name = clockCandidate, guild = "", level = 15 } }, nil, 1)
equal(panel.rows[1].entry.name, clockCandidate)
equal(panel.primary.enabled, true) -- Old skip expires and a new scan is fresh despite wall-clock rollback.
click(panel.primary)
equal(activeEdit.target, clockCandidate)
activeEdit = nil
serverOffset = -1200
advance(301)
emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, clockCandidate)
equal(byClub["606"].history[addon.RecruitmentModel.NameKey(clockCandidate)], nil)

advance(1)
click(panel.sessionToggle)
local failedOnNewClock = searchCallback
failedOnNewClock(nil, "Временно недоступен Who")
equal(bar.detail.text, "Повтор через 12 с")
assert(panel.sessionStatus.text:find("Повтор поиска", 1, true))
serverOffset = -1800
advance(12)
worldClick()
assert(searchCallback ~= failedOnNewClock, "Who retry uses elapsed time after a server correction")
searchCallback({ { name = clockCandidate, guild = "", level = 15 } }, nil, 1)
equal(panel.rows[1].entry.name, clockCandidate)
local contactCountBeforeGuildSwitch = #contacts
local readChatLock = C_ChatInfo.InChatMessagingLockdown
C_ChatInfo.InChatMessagingLockdown = function()
    C_ChatInfo.InChatMessagingLockdown = readChatLock
    guild, clubID = "Гильдия После Проверки Чата", 607
    emit("PLAYER_GUILD_UPDATE")
    return false
end
advance(1)
worldClick()
equal(#contacts, contactCountBeforeGuildSwitch)
equal(panel.sessionToggle.text, "Старт")

publicChannel = nil
click(panel.sessionToggle)
searchCallback({ { name = "Кандидат Второй Проверки", guild = "", level = 15 } }, nil, 1)
local lockReads = 0
C_ChatInfo.InChatMessagingLockdown = function()
    lockReads = lockReads + 1
    if lockReads == 2 then
        C_ChatInfo.InChatMessagingLockdown = readChatLock
        guild, clubID = "Гильдия Перед Отправкой", 608
        emit("PLAYER_GUILD_UPDATE")
    end
    return false
end
advance(1)
worldClick()
equal(lockReads, 2)
equal(#contacts, contactCountBeforeGuildSwitch)
equal(panel.sessionToggle.text, "Старт")

publicChannel = nil
click(panel.sessionToggle)
searchCallback({}, nil, 0)
advance(1)
publicChannel = 7
byClub["609"] = { announcementEnabled = true, recruitmentActive = true, template = sharedWhisper }
local postCountBeforeGuildSwitch = #announcements
local readGeneralChannel, readCount = C_ChatInfo.GetGeneralChannelLocalID, 0
C_ChatInfo.GetGeneralChannelLocalID = function()
    readCount = readCount + 1
    if readCount == 2 then
        C_ChatInfo.GetGeneralChannelLocalID = readGeneralChannel
        guild, clubID = "Гильдия После Проверки Канала", 609
        emit("PLAYER_GUILD_UPDATE")
    end
    return publicChannel
end
worldClick()
equal(readCount, 2)
equal(#announcements, postCountBeforeGuildSwitch)
equal(byClub["609"].lastAnnouncementAt, nil)

advance(3)
for _, moveAt in ipairs({ 2, 4 }) do
    lockReads, publicChannel = 0, 7
    C_ChatInfo.InChatMessagingLockdown = function()
        lockReads = lockReads + 1
        if lockReads == moveAt then
            C_ChatInfo.InChatMessagingLockdown = readChatLock
            publicChannel = 8
        end
        return false
    end
    worldClick()
    equal(lockReads, moveAt)
    equal(#announcements, postCountBeforeGuildSwitch,
        "a new General channel during the chat lock checks retires the old target")
    equal(byClub["609"].lastAnnouncementAt, nil, "the aborted post cannot reserve its interval")
    advance(1)
end
readCount = 0
C_ChatInfo.GetGeneralChannelLocalID = function()
    readCount = readCount + 1
    local id = publicChannel
    if readCount == 2 then
        C_ChatInfo.GetGeneralChannelLocalID = readGeneralChannel
        publicChannel = 9
        emit("ZONE_CHANGED_NEW_AREA")
    end
    return id
end
worldClick()
equal(readCount, 2)
equal(#announcements, postCountBeforeGuildSwitch)
equal(byClub["609"].lastAnnouncementAt, nil)
advance(2)
worldClick()
equal(#announcements, postCountBeforeGuildSwitch + 1)
equal(announcements[#announcements].target, "9")

guild, clubID = "Гильдия Проверки Смены Зоны", 610
byClub["610"] = { announcementEnabled = false, recruitmentActive = true, localZone = true, template = sharedWhisper }
emit("PLAYER_GUILD_UPDATE")
advance(3)
worldClick()
local zoneCandidate = "Кандидат Прежней Зоны"
searchCallback({ { name = zoneCandidate, guild = "", level = 15 } }, nil, 1)
lockReads = 0
C_ChatInfo.InChatMessagingLockdown = function()
    lockReads = lockReads + 1
    if lockReads == 2 then
        C_ChatInfo.InChatMessagingLockdown = readChatLock
        zone = "Новая зона перед отправкой"
        emit("ZONE_CHANGED_NEW_AREA")
    end
    return false
end
advance(1)
worldClick()
equal(lockReads, 2)
equal(#contacts, contactCountBeforeGuildSwitch)

advance(3)
worldClick()
searchCallback({ { name = zoneCandidate, guild = "", level = 15 } }, nil, 1)
local beginWhisper = addon.RecruitmentModel.BeginWhisper
local reserved
addon.RecruitmentModel.BeginWhisper = function(self, name, timestamp)
    local attempt = beginWhisper(self, name, timestamp)
    reserved = attempt ~= nil
    guild, clubID = "Гильдия После Резерва", 611
    emit("PLAYER_GUILD_UPDATE")
    return attempt
end
advance(1)
worldClick()
addon.RecruitmentModel.BeginWhisper = beginWhisper
assert(reserved, "the test must switch guilds after reserving the contact")
equal(byClub["610"].history[addon.RecruitmentModel.NameKey(zoneCandidate)], nil)
equal(#contacts, contactCountBeforeGuildSwitch)

publicChannel = 7
byClub["611"].announcementEnabled = true
advance(3)
click(panel.sessionToggle)
local oldPost = assert(announcements[#announcements]).message
local postsBeforeNewGuild = #announcements
local getPlayerGUID = UnitGUID
byClub["612"] = {
    recruitmentActive = true, announcementEnabled = true, template = sharedWhisper,
    announcementTemplate = "Отдельное объявление гильдии {guild}!",
}
UnitGUID = function(unit)
    UnitGUID = getPlayerGUID
    guild, clubID = "Гильдия Второго Подтверждения", 612
    emit("PLAYER_GUILD_UPDATE")
    advance(3)
    worldClick()
    return getPlayerGUID(unit)
end
emit("CHAT_MSG_CHANNEL", oldPost, "Моё Имя", "", "", "", "", 1, 7, "", 0, 1, "Player-1-00000001")
equal(#announcements, postsBeforeNewGuild + 1)
emit("CHAT_MSG_CHANNEL", announcements[#announcements].message, "Моё Имя", "", "", "", "", 1, 7, "", 0, 1, "Player-1-00000001")
assert(byClub["612"].lastConfirmedAnnouncementAt, "the previous guild's late echo must not clear the new guild's receipt")

do
    local name = "Отклик При Смене Гильдии"
    local key = addon.RecruitmentModel.NameKey(name)
    serverOffset = 0
    byClub["613"] = namedProfile(name, 5)
    byClub["614"] = namedProfile(name, 3)
    guild, clubID = "Гильдия До Отклика", 613
    emit("PLAYER_GUILD_UPDATE")
    local getServerTime = GetServerTime
    GetServerTime = function()
        GetServerTime = getServerTime
        guild, clubID = "Гильдия После Отклика", 614
        emit("PLAYER_GUILD_UPDATE")
        return getServerTime()
    end
    emit("CHAT_MSG_WHISPER", "не приглашай", name)
    equal(byClub["613"].history[key].status, "pending")
    equal(byClub["614"].history[key].status, "pending")
    emit("CHAT_MSG_WHISPER", "не приглашай", name)
    equal(byClub["614"].history[key].status, "dismissed")
end

do
    local name = "Адресат После Смены Гильдии"
    local key = addon.RecruitmentModel.NameKey(name)
    byClub["615"] = { template = sharedWhisper, announcementEnabled = false }
    activeEdit = nil
    local getTime = GetTime
    GetTime = function()
        GetTime = getTime
        guild, clubID = "Гильдия Нового Черновика", 615
        emit("PLAYER_GUILD_UPDATE")
        click(panel.navigation.candidates)
        click(panel.search)
        searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
        click(panel.primary)
        equal(activeEdit.target, name)
        return getTime()
    end
    emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, name)
    equal(byClub["615"].history[key], nil)
    emit("CHAT_MSG_WHISPER_INFORM", sharedWhisper, name)
    assert(byClub["615"].history[key], "the new guild's prepared whisper must retain its receipt")
end

do
    local name = "Адресат При Недоступных Правах"
    byClub["616"] = namedProfile(name, 5)
    activeEdit = nil
    guild, clubID = "Гильдия С Недоступными Правами", 616
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.replies)
    local canInvite = C_GuildInfo.CanGuildInvite
    local sent = #invites
    C_GuildInfo.CanGuildInvite = function() error("Permission unavailable") end
    click(panel.primary)
    equal(#invites, sent)
    assert(panel.status.text:find("нет права", 1, true))
    C_GuildInfo.CanGuildInvite = canInvite
    click(panel.primary)
    equal(invites[sent + 1], name)
end

do
    byClub["617"] = { announcementEnabled = false }
    guild, clubID = "Гильдия Проверки Нечитаемого Поиска", 617
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.candidates)
    click(panel.search)
    searchCallback({}, nil, 2)
    assert(panel.status.text:find("Повтори диапазон", 1, true))
    advance(12)
    click(panel.search)
    searchCallback({}, nil, 2)
    assert(panel.status.text:find("Часть результатов", 1, true), "first Who range must retain its first unreadable attempt")
end

do
    byClub["618"] = { announcementEnabled = false }
    click(panel.search)
    local callback = searchCallback
    local getTime = GetTime
    GetTime = function()
        GetTime = getTime
        guild, clubID = "Гильдия Новой Выдачи", 618
        emit("PLAYER_GUILD_UPDATE")
        return getTime()
    end
    callback({ { name = "Игрок Чужой Выдачи", guild = "", level = 15 } }, nil, 1)
    equal(panel.rows[1].entry, nil)
    equal(byClub["618"].statistics.searches, 0)

    byClub["619"] = { announcementEnabled = false }
    local import = addon.WhoSearch.ImportLatest
    addon.WhoSearch.ImportLatest = function(self)
        addon.WhoSearch.ImportLatest = import
        guild, clubID = "Гильдия После Импорта", 619
        emit("PLAYER_GUILD_UPDATE")
        return import(self)
    end
    click(panel.import)
    equal(panel.rows[1].entry, nil)
    equal(byClub["619"].statistics.searches, 0)
end

do
    local name = "Инвайт При Смене Гильдии"
    byClub["620"], byClub["621"] = namedProfile(name, 5), namedProfile(name, 3)
    guild, clubID = "Гильдия До Проверки Приглашения", 620
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.replies)
    local canInvite = C_GuildInfo.CanGuildInvite
    C_GuildInfo.CanGuildInvite = function()
        C_GuildInfo.CanGuildInvite = canInvite
        guild, clubID = "Гильдия После Проверки Приглашения", 621
        emit("PLAYER_GUILD_UPDATE")
        return true
    end
    local sent = #invites
    click(panel.primary)
    equal(#invites, sent)
    click(panel.primary)
    equal(invites[sent + 1], name)
end

do
    local name = "Игрок После Поздней Ошибки Чата"
    local key = addon.RecruitmentModel.NameKey(name)
    local profile = { announcementEnabled = false, recruitmentActive = true, template = sharedWhisper }
    byClub["622"] = profile
    guild, clubID = "Гильдия Поздней Ошибки Чата", 622
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    worldClick()
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local sent = #contacts
    advance(1)
    sendMode = "silent"
    worldClick()
    equal(#contacts, sent + 1)
    assert(profile.history[key].awaitingEcho)
    emit("ADDON_ACTION_BLOCKED", "GuildWelcomeForever", "C_ChatInfo.SendChatMessage")
    assert(profile.history[key] and profile.history[key].awaitingEcho,
        "an unowned block event cannot roll back an outstanding whisper")
    emit("CHAT_MSG_WHISPER_INFORM", contacts[#contacts].message, name)
    equal(profile.statistics.whispers, 1)

    local blocked = "Блокировка При Смене Гильдии"
    local blockedKey = addon.RecruitmentModel.NameKey(blocked)
    advance(10)
    worldClick()
    searchCallback({ { name = blocked, guild = "", level = 15 } }, nil, 1)
    local send = C_ChatInfo.SendChatMessage
    C_ChatInfo.SendChatMessage = function(_, kind)
        equal(kind, "WHISPER")
        C_ChatInfo.SendChatMessage = send
        guild, clubID = "Гильдия После Блокировки", 623
        emit("PLAYER_GUILD_UPDATE")
        emit("ADDON_ACTION_BLOCKED", "GuildWelcomeForever", "C_ChatInfo.SendChatMessage")
    end
    advance(1)
    worldClick()
    equal(clubID, 623)
    equal(profile.history[blockedKey], nil)
end
do
    local outer, inner = "Приглашение Старой Гильдии", "Приглашение Новой Гильдии"
    byClub["624"], byClub["625"] = namedProfile(outer, 5), namedProfile(inner, 3)
    guild, clubID = "Гильдия Внешнего Приглашения", 624
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.replies)
    local nativeInvite = C_GuildInfo.Invite
    C_GuildInfo.Invite = function(target)
        equal(target, outer)
        C_GuildInfo.Invite = nativeInvite
        guild, clubID = "Гильдия Вложенного Приглашения", 625
        emit("PLAYER_GUILD_UPDATE")
        click(panel.navigation.replies)
        click(panel.primary)
        emit("ADDON_ACTION_BLOCKED", "GuildWelcomeForever", "C_GuildInfo.Invite")
    end
    click(panel.primary)
    equal(byClub["624"].history[addon.RecruitmentModel.NameKey(outer)].inviteAttempted, nil)
    equal(byClub["625"].history[addon.RecruitmentModel.NameKey(inner)].inviteAttempted, true)
end
do
    local profile = { announcementEnabled = true }
    byClub["626"] = profile
    guild, clubID = "Гильдия без API чата", 626
    publicChannel = 7
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local send = C_ChatInfo.SendChatMessage
    C_ChatInfo.SendChatMessage = nil
    local posted = #announcements
    searchCallback = nil
    click(panel.sessionToggle)
    equal(#announcements, posted)
    equal(profile.lastAnnouncementAt, nil)
    assert(searchCallback, "an unavailable announcement API must not delay the first search")
    searchCallback({}, nil, 0)
    C_ChatInfo.SendChatMessage = send
    advance(1)
    worldClick()
    equal(#announcements, posted + 1)
    local message = announcements[#announcements].message
    emit("CHAT_MSG_CHANNEL", message, "Моё Имя", "", "", "", "", 1, 7, "", 0, 1, UnitGUID("player"))
    assert(profile.lastConfirmedAnnouncementAt)

    guild, clubID = "Другая гильдия", 631
    emit("PLAYER_GUILD_UPDATE")
    advance(12)
    serverOffset = 3600
    guild, clubID = "Гильдия без API чата", 626
    emit("PLAYER_GUILD_UPDATE")
    advance(15)
    worldClick()
    equal(#announcements, posted + 1)
    local reply = "Отклик после возврата"
    emit("CHAT_MSG_WHISPER", "+", reply)
    local entry = profile.history[addon.RecruitmentModel.NameKey(reply)]
    assert(entry and entry.status == "pending", "returning to the guild preserves the live announcement reply window")
    serverOffset = 0
end
do
    local first = { template = "Whisper A", announcementTemplate = "Notice A", minimum = 10, maximum = 20 }
    local second = { template = "Whisper B", announcementTemplate = "Notice B", minimum = 30, maximum = 40,
        inviteOnReply = false, inviteOnReplyConfigured = true, announcementEnabled = true }
    byClub["632"], byClub["633"] = first, second
    local function selectGuild(id)
        guild, clubID = "Settings Guild " .. id, id
        emit("PLAYER_GUILD_UPDATE")
    end
    local function switchDuringRead(field, method)
        local read = field[method]
        field[method] = function(self)
            self[method] = nil
            local value = read(self)
            selectGuild(633)
            return value
        end
    end

    selectGuild(632)
    panel.template:SetText("Edited Whisper A")
    switchDuringRead(panel.template, "GetText")
    panel.template.scripts.OnEnterPressed(panel.template)
    equal(second.whisperTemplates.ruRU, "Whisper B")
    equal(panel.template:GetText(), "Whisper B")

    selectGuild(632)
    panel.announcementTemplate:SetText("Edited Notice A")
    switchDuringRead(panel.announcementTemplate, "GetText")
    panel.announcementTemplate.scripts.OnEnterPressed(panel.announcementTemplate)
    equal(first.announcementTemplates.ruRU, "Notice A")
    equal(second.announcementTemplates.ruRU, "Notice B")
    equal(panel.generalNotice.text, "")

    selectGuild(632)
    panel.minimum:SetText("13")
    switchDuringRead(panel.minimum, "GetText")
    panel.minimum.scripts.OnEditFocusLost(panel.minimum)
    equal(second.minimum, 30)
    equal(second.maximum, 40)

    selectGuild(632)
    panel.autoInvite:SetChecked(true)
    switchDuringRead(panel.autoInvite, "GetChecked")
    click(panel.autoInvite)
    equal(second.inviteOnReply, false)

    selectGuild(632)
    panel.announcementEnabled:SetChecked(false)
    switchDuringRead(panel.announcementEnabled, "GetChecked")
    click(panel.announcementEnabled)
    equal(second.announcementEnabled, true)

    selectGuild(632)
    local readClub = C_Club.GetGuildClubId
    C_Club.GetGuildClubId = function()
        local previous = readClub()
        C_Club.GetGuildClubId = readClub
        selectGuild(633)
        return previous
    end
    click(panel.repeatButtons.never)
    equal(second.contactInterval, "month")
end
do
    local abandoned = { template = "Старый шаблон", announcementEnabled = false }
    local current = { template = "Текущий шаблон", announcementEnabled = false }
    byClub["627"], byClub["628"] = abandoned, current
    local getTime = GetTime
    GetTime = function()
        GetTime = getTime
        guild, clubID = "Текущая гильдия", 628
        emit("PLAYER_GUILD_UPDATE")
        return getTime()
    end
    guild, clubID = "Прежняя гильдия", 627
    emit("PLAYER_GUILD_UPDATE")
    equal(panel.template:GetText(), "Текущий шаблон")
end
do
    local name = "Участник при смене гильдии"
    local key = addon.RecruitmentModel.NameKey(name)
    byClub["629"], byClub["630"] = namedProfile(name, 5), namedProfile(name, 3)
    guild, clubID = "Гильдия старого отклика", 629
    emit("PLAYER_GUILD_UPDATE")
    local getServerTime = GetServerTime
    GetServerTime = function()
        GetServerTime = getServerTime
        guild, clubID = "Гильдия нового отклика", 630
        emit("PLAYER_GUILD_UPDATE")
        return getServerTime()
    end
    addon.OnGuildJoin(name)
    equal(byClub["629"].history[key].status, "pending")
    equal(byClub["630"].history[key].status, "pending")
    equal(addon.OnGuildJoin(name, "629", "Гильдия старого отклика"), false)
    equal(byClub["630"].history[key].status, "pending")
    guild = "Гильдия после переименования"
    guildMembership = nil
    equal(addon.OnGuildJoin(name, "630", "Гильдия нового отклика"), false)
    equal(byClub["630"].history[key].status, "pending")
    local membershipCheck = IsInGuild
    IsInGuild = function() error("membership unavailable") end
    equal(addon.OnGuildJoin(name, "630", "Гильдия нового отклика"), false)
    equal(byClub["630"].history[key].status, "pending")
    IsInGuild, guildMembership = membershipCheck, true
    local guildInfo = GetGuildInfo
    GetGuildInfo = function() error("guild info unavailable") end
    equal(addon.OnGuildJoin(name, "630", "Гильдия нового отклика"), false)
    equal(byClub["630"].history[key].status, "pending")
    GetGuildInfo = guildInfo
    equal(addon.OnGuildJoin(name, "630", "Гильдия нового отклика"), true)
    equal(byClub["630"].history[key].status, "invited")
end
do
    local starter = { announcementEnabled = false }
    local destination = { announcementEnabled = false }
    byClub["632"], byClub["633"] = starter, destination
    guild, clubID = "Гильдия с кнопкой старта", 632
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local clear = panel.minimum.ClearFocus
    panel.minimum.ClearFocus = function(self)
        self.ClearFocus = clear
        guild, clubID = "Гильдия после старта", 633
        emit("PLAYER_GUILD_UPDATE")
        return clear(self)
    end
    searchCallback = nil
    click(panel.sessionToggle)
    equal(panel.sessionToggle.text, "Старт")
    equal(destination.recruitmentActive, nil)
    equal(destination.lastStartedAt, nil)
    equal(searchCallback, nil)
end
do
    local stopping = { announcementEnabled = false, recruitmentActive = true }
    local destination = { announcementEnabled = false, recruitmentActive = true }
    byClub["634"], byClub["635"] = stopping, destination
    guild, clubID = "Гильдия с кнопкой стоп", 634
    emit("PLAYER_GUILD_UPDATE")
    local readClock = GetServerTime
    GetServerTime = function()
        GetServerTime = readClock
        guild, clubID = "Гильдия после стопа", 635
        emit("PLAYER_GUILD_UPDATE")
        return readClock()
    end
    click(panel.sessionToggle)
    equal(panel.sessionToggle.text, "Стоп")
    equal(destination.recruitmentActive, true)
    equal(destination.lastStoppedAt, nil)
end
do
    local profile = { announcementEnabled = false, recruitmentActive = true, contactInterval = "day", template = sharedWhisper }
    local name = "Свежий личный отклик"
    local key = addon.RecruitmentModel.NameKey(name)
    byClub["636"] = profile
    guild, clubID = "Гильдия со свежим откликом", 636
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    worldClick()
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    advance(1)
    sendMode = "confirmed"
    local sent = #contacts
    worldClick()
    equal(#contacts, sent + 1)
    guild, clubID = "Временная гильдия", 637
    emit("PLAYER_GUILD_UPDATE")
    serverOffset = 8 * 24 * 60 * 60
    guild, clubID = "Гильдия со свежим откликом", 636
    emit("PLAYER_GUILD_UPDATE")
    advance(15)
    emit("CHAT_MSG_WHISPER", "+", name)
    equal(profile.history[key].status, "pending")
    serverOffset = 31 * 24 * 60 * 60
    panel.scripts.OnUpdate(panel, 0.5)
    click(panel.navigation.replies)
    equal(profile.history[key].status, "pending")
    equal(panel.rows[1].entry.name, name)
    serverOffset = 0
end
do
    local profile = { announcementEnabled = true }
    byClub["638"] = profile
    guild, clubID = "Demo Guild", 638
    publicChannel, publicSendMode, chatLocked = 7, nil, false
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.Localization.Set("enUS"))
    advance(20)
    click(panel.openGeneral)
    click(panel.announcementIntervals[15])
    equal(profile.announcementMinutes, 15)
    local sent = #announcements
    click(panel.sessionToggle)
    equal(#announcements, sent + 1)
    equal(announcements[sent + 1].message, "Demo Guild is recruiting! We play together and help each other. Whisper + to join!")
    local postedAt = clock
    emit("CHAT_MSG_CHANNEL", announcements[sent + 1].message, "Player Name", "", "", "", "", 1, 7, "", 0, 1, UnitGUID("player"))
    assert(addon.Localization.Set("frFR"))
    equal(panel.announcementTemplate.mouseEnabled, true)
    panel.announcementTemplate:SetText("Rejoignez la guilde {guild} !")
    equal(panel.saveAnnouncement.enabled, true)
    click(panel.saveAnnouncement)
    equal(profile.announcementTemplates.frFR, "Rejoignez la guilde {guild} !")
    equal(panel.saveAnnouncement.enabled, false)
    equal(#announcements, sent + 1)
    equal(profile.lastAnnouncementAt, postedAt)
    equal(profile.recruitmentActive, true)
    equal(panel.resetAnnouncement.enabled, true)
    click(panel.resetAnnouncement)
    equal(profile.announcementTemplates.frFR, nil)
    panel.announcementTemplate:SetText("Bienvenue chez {guild} !")
    panel.announcementTemplate.scripts.OnEnterPressed(panel.announcementTemplate)
    equal(profile.announcementTemplates.frFR, "Bienvenue chez {guild} !")
    advance(postedAt + 899 - clock)
    searchCallback = nil
    worldClick()
    equal(#announcements, sent + 1)
    if searchCallback then searchCallback({}, nil, 0) end
    advance(1)
    worldClick()
    equal(#announcements, sent + 2)
    equal(announcements[sent + 2].message, "Bienvenue chez Demo Guild !")
    panel.announcementEnabled:SetChecked(false)
    click(panel.announcementEnabled)
    equal(profile.announcementEnabled, false)
    advance(900)
    worldClick()
    equal(#announcements, sent + 2)
end
do
    local old = { announcementEnabled = false, minimum = 10, maximum = 20, localZone = true }
    local new = { announcementEnabled = false, minimum = 30, maximum = 40, localZone = false }
    byClub["720"], byClub["721"] = old, new
    guild, clubID, guildMembership = "Same named guild", 720, true
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local getZone = GetRealZoneText
    GetRealZoneText = function()
        GetRealZoneText = getZone
        clubID = 721
        emit("PLAYER_GUILD_UPDATE")
        return getZone()
    end
    searchCallback, searchFilter = nil, nil
    click(panel.search)
    assert(not searchCallback and not searchFilter)
    assert(new.minimum == 30 and new.maximum == 40 and new.localZone == false)
end
do
    byClub["726"], byClub["727"] = { announcementEnabled = false }, { announcementEnabled = false }
    guild, clubID, activeEdit = "Same named guild", 726, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    click(panel.search)
    searchCallback({ { name = "Old Guild Candidate", guild = "", level = 15 } }, nil, 1)
    local getServerTime = GetServerTime
    GetServerTime = function()
        GetServerTime = getServerTime
        clubID = 727
        emit("PLAYER_GUILD_UPDATE")
        return getServerTime()
    end
    click(panel.primary)
    assert(activeEdit == nil, "a former guild cannot stage a whisper after a profile switch")
end
do
    local name = "Former Guild Invite Target"
    byClub["728"] = namedProfile(name, 1)
    byClub["729"] = { announcementEnabled = false }
    guild, clubID, activeEdit = "Same named guild", 728, nil
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.replies)
    local invite, open = C_GuildInfo.Invite, ChatFrameUtil.OpenChat
    C_GuildInfo.Invite = nil
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local getKind, reads = edit.GetChatType, 0
        edit.GetChatType = function(self)
            reads = reads + 1
            if reads == 2 then
                clubID = 729
                emit("PLAYER_GUILD_UPDATE")
            end
            return getKind(self)
        end
        return edit
    end
    click(panel.primary)
    C_GuildInfo.Invite, ChatFrameUtil.OpenChat = invite, open
    equal(clubID, 729)
    assert(not activeEdit or activeEdit.text == "")
    assert(not (panel.status.text or ""):find(name, 1, true), "a new guild cannot suggest an old invite")
end
do
    local history, candidates = {}, {}
    for index = 1, 13 do
        local name = ("Wheel Reply %02d"):format(index)
        local profile = namedProfile(name, 5)
        for key, entry in pairs(profile.history) do history[key] = entry end
    end
    for index = 1, 25 do
        candidates[index] = {
            name = ("Wheel Candidate %02d"):format(index), guild = "", level = 15,
            class = "Друид", classFile = index == 2 and "DRUID" or nil,
        }
    end
    local savedTexture = C_Texture
    C_Texture = { GetAtlasInfo = function(atlas) return atlas == "classicon-druid" and {} or nil end }
    byClub["730"] = { announcementEnabled = false, history = history }
    guild, clubID, activeEdit = "Wheel Guild", 730, nil
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.candidates)
    click(panel.search)
    searchCallback(candidates, nil, #candidates)
    local function wheel(frame, delta)
        assert(frame.mouseWheelEnabled and frame.scripts.OnMouseWheel)
        frame.scripts.OnMouseWheel(frame, delta)
    end
    local first, second, third = panel.rows[1], panel.rows[2], panel.rows[3]
    equal(first.point[3], second.point[3], "two candidates share one line")
    assert(first.point[2] + first.width < second.point[2], "candidate cells leave a visible gutter")
    equal(first.point[2], third.point[2], "the third candidate starts the next line")
    assert(first.point[3] > third.point[3])
    equal(panel.rows[12].entry.name, "Wheel Candidate 12")
    equal(first.classIcon.shown, false, "missing class data has no misleading icon")
    equal(second.classIcon.shown, true)
    equal(second.classIcon.atlas, "classicon-druid")
    equal(second.replyLevel.text, "15")
    equal(second.detail.shown, false)
    equal(second.replyClass.shown, false)
    second.scripts.OnEnter(second)
    equal(GuildRecruiterForeverTooltip.text, "Wheel Candidate 02")
    equal(GuildRecruiterForeverTooltip.tooltipLine, "15 · Друид")
    click(second)
    click(panel.primary)
    local rightDraft = assert(activeEdit)
    equal(rightDraft.target, "Wheel Candidate 02")
    ChatFrameUtil.DeactivateChat(rightDraft)
    wheel(first, 1)
    equal(panel.pages.text, "1 / 3")
    wheel(second, -1)
    equal(first.entry.name, "Wheel Candidate 13")
    equal(GuildRecruiterForeverTooltip.shown, false, "paging clears the recycled cell's tooltip")
    click(panel.next)
    equal(first.entry.name, "Wheel Candidate 25")
    equal(second:IsShown(), false, "the odd final candidate has no phantom neighbor")
    assert(panel.preview.point[3] < first.point[3] - first.height)
    wheel(first, -1)
    equal(panel.pages.text, "3 / 3")
    wheel(first, 1)
    equal(panel.pages.text, "2 / 3")
    click(panel.navigation.replies)
    equal(panel.pages.text, "1 / 3")
    equal(first.width, 384, "replies remain a single full-width list")
    equal(first.point[2], second.point[2])
    equal(panel.rows[7]:IsShown(), false, "replies retain the six-row page size")
    wheel(panel.detailsView, -1)
    equal(panel.pages.text, "2 / 3")
    equal(first.entry.name, "Wheel Reply 07")

    click(panel.navigation.candidates)
    click(panel.primary)
    local sent = assert(activeEdit)
    equal(sent.target, "Wheel Candidate 01")
    preSendChat(preSendOwner, sent)
    ChatFrameUtil.DeactivateChat(sent)
    wheel(first, -1)
    equal(first.entry.name, "Wheel Candidate 13")
    emit("CHAT_MSG_WHISPER_INFORM", sent.text, sent.target)
    equal(first.entry.name, "Wheel Candidate 14")
    click(panel.primary)
    equal(activeEdit.target, first.entry.name)
    C_Texture = savedTexture
end
do
    guild, clubID, activeEdit = "Candidate Freshness Guild", 732, nil
    byClub["732"] = { announcementEnabled = false }
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.candidates)
    click(panel.search)
    local target = { name = "Candidate on updated Who", guild = "", level = 15, class = "Druid" }
    searchCallback({ target }, nil, 1)
    local row = panel.rows[1]
    row.scripts.OnEnter(row)
    equal(GuildRecruiterForeverTooltip.tooltipLine, "15 · Druid")
    advance(12)
    click(panel.search)
    target.level = 16
    searchCallback({ target }, nil, 1)
    equal(row.replyLevel.text, "16")
    equal(GuildRecruiterForeverTooltip.shown, false, "updated character data invalidates the old tooltip")
    assert(panel.primary:IsEnabled() and panel.finish:IsEnabled())
    advance(300)
    panel.scripts.OnUpdate(panel, 0.5)
    assert(not panel.primary:IsEnabled() and not panel.finish:IsEnabled(), "visible candidate actions expire on time")
end
do
    local profile = { recruitmentActive = true, announcementTemplate = string.rep("a", 245) .. "{guild}" }
    byClub["731"] = profile
    guild, clubID, activeEdit, publicChannel = "Long Guild Name For Announcements", 731, nil, 7
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local sent = #announcements
    worldClick()
    equal(#announcements, sent)
    equal(profile.lastAnnouncementAt, nil)
    assert(panel.generalNotice.text:find("255", 1, true))
    guild = "Short"
    emit("PLAYER_GUILD_UPDATE")
    advance(1)
    worldClick()
    equal(#announcements, sent + 1)
    equal(announcements[#announcements].message, string.rep("a", 245) .. "Short")
end
do
    byClub["732"] = { announcementEnabled = false }
    guild, clubID, activeEdit = "Who Snapshot Guild", 732, nil
    emit("PLAYER_GUILD_UPDATE")
    click(panel.navigation.candidates)
    click(panel.search)
    local snapshotAt = clock
    advance(301)
    searchCallback({ { name = "Stale Candidate", guild = "", level = 15 } }, nil, 1, snapshotAt)
    equal(panel.rows[1].entry, nil)
    equal(panel.primary.enabled, false)

    click(panel.search)
    searchCallback({ { name = "Fresh Candidate", guild = "", level = 15 } }, nil, 1, clock - 2)
    equal(panel.rows[1].entry.name, "Fresh Candidate")
    equal(panel.primary.enabled, true)

    click(panel.search)
    guild = "Renamed Who Snapshot Guild"
    emit("PLAYER_GUILD_UPDATE")
    searchCallback({ { name = "Rename Candidate", guild = "", level = 15 } }, nil, 1, clock)
    equal(panel.rows[1].entry.name, "Rename Candidate")
end
do
    assert(addon.Localization.SetMessageLanguage("enUS"))
    byClub["12001"] = { announcementEnabled = false, whisperTemplates = { enUS = "Old English", frFR = "Old French" },
        announcementTemplates = { enUS = "Old notice in English", frFR = "Old notice in French" } }
    byClub["12002"] = { announcementEnabled = false, whisperTemplates = { enUS = "New English", frFR = "New French" },
        announcementTemplates = { enUS = "New notice in English", frFR = "New notice in French" } }
    guild, clubID, guildMembership = "Earlier Font Guild", 12001, true
    emit("PLAYER_GUILD_UPDATE")
    local setFont = panel.template.SetFont
    panel.template.SetFont = function(self, ...)
        self.SetFont = setFont
        guild, clubID = "Later Font Guild", 12002
        emit("PLAYER_GUILD_UPDATE")
        return setFont(self, ...)
    end
    assert(addon.Localization.SetMessageLanguage("frFR"))
    equal(panel.template:GetText(), "New French")
    equal(panel.announcementTemplate:GetText(), "New notice in French")
end
do
    assert(addon.Localization.SetMessageLanguage("enUS"))
    byClub["12003"] = { announcementEnabled = false,
        whisperTemplates = { enUS = "English original", frFR = "French current template" } }
    guild, clubID = "Preview Font Reentry Guild", 12003
    emit("PLAYER_GUILD_UPDATE")
    local setFont = panel.example.SetFont
    panel.example.SetFont = function(self, ...)
        self.SetFont = setFont
        assert(addon.Localization.SetMessageLanguage("frFR"))
        return setFont(self, ...)
    end
    panel.template:SetText("/say blocked")
    equal(panel.example:GetText(), "French current template")
end
do
    assert(addon.Localization.SetMessageLanguage("enUS"))
    byClub["12004"] = { announcementEnabled = false,
        whisperTemplates = { enUS = "English original", frFR = "French original", deDE = "German original" },
        announcementTemplates = { enUS = "English notice", frFR = "French notice", deDE = "German notice" } }
    guild, clubID = "Nested Font Locale Guild", 12004
    emit("PLAYER_GUILD_UPDATE")
    panel.template:SetText("Unsaved English whisper")
    panel.announcementTemplate:SetText("Unsaved English notice")
    local setFont = panel.template.SetFont
    panel.template.SetFont = function(self, ...)
        self.SetFont = setFont
        assert(addon.Localization.SetMessageLanguage("deDE"))
        return setFont(self, ...)
    end
    assert(addon.Localization.SetMessageLanguage("frFR"))
    equal(panel.template:GetText(), "German original")
    equal(panel.announcementTemplate:GetText(), "German notice")
    assert(addon.Localization.SetMessageLanguage("frFR"))
    equal(panel.template:GetText(), "French original")
    equal(panel.announcementTemplate:GetText(), "French notice")
    assert(addon.Localization.SetMessageLanguage("enUS"))
    equal(panel.template:GetText(), "Unsaved English whisper")
    equal(panel.announcementTemplate:GetText(), "Unsaved English notice")
end
do
    byClub["12005"] = { minimum = 5, maximum = 55, delay = 9, announcementEnabled = false }
    byClub["12006"] = { minimum = 30, maximum = 40, delay = 17, announcementEnabled = true }
    local setText = panel.minimum.SetText
    panel.minimum.SetText = function(self, text)
        self.SetText = setText
        setText(self, text)
        guild, clubID = "Current Numeric Settings Guild", 12006
        emit("PLAYER_GUILD_UPDATE")
    end
    guild, clubID = "Previous Numeric Settings Guild", 12005
    emit("PLAYER_GUILD_UPDATE")
    equal(panel.minimum:GetText(), "30")
    equal(panel.maximum:GetText(), "40")
    equal(panel.delay:GetText(), "17")
    equal(panel.announcementEnabled:GetChecked(), true)
end
do
    panel:Hide()
    local welcomeShown = true
    local hideWelcome, clear = addon.HideWelcome, panel.minimum.ClearFocus
    addon.HideWelcome = function() welcomeShown = false end
    panel.minimum.ClearFocus = function() error("target editor became temporarily unavailable") end
    local opened = addon.OpenRecruitment("statistics")
    panel.minimum.ClearFocus, addon.HideWelcome = clear, hideWelcome
    assert(not opened and not panel:IsShown())
    assert(welcomeShown, "a failed target preparation must leave the source window visible")
end
for _, showThenFail in ipairs({ false, true }) do
    panel:Hide()
    local welcomeShown = true
    local hideWelcome, show = addon.HideWelcome, panel.Show
    addon.HideWelcome = function() welcomeShown = false end
    panel.Show = function(self)
        if showThenFail then
            show(self)
            error("target failed after becoming visible")
        end
    end
    local opened = addon.OpenRecruitment("statistics")
    panel.Show, addon.HideWelcome = show, hideWelcome
    assert(not opened and not panel:IsShown() and welcomeShown, "a failed show must roll back and keep the source")
end
do
    assert(addon.OpenRecruitment("settings"))
    local clear = panel.minimum.ClearFocus
    panel.minimum.ClearFocus = function(self)
        self.ClearFocus = clear
        clear(self)
        assert(addon.OpenRecruitment("replies"))
    end
    click(panel.navigation.candidates)
    assert(panel.navigation.replies.selected and panel.detailsView:IsShown())
    equal(panel.finish:GetText(), addon.Localization.Text("Закрыть отклик"))
end
do
    byClub["12072"] = { announcementEnabled = false }
    guild, clubID, guildMembership, activeEdit = "Unknown Chat Lock Guild", 12072, true, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    assert(addon.OpenRecruitment("candidates"))
    click(panel.search)
    searchCallback({ { name = "Candidate With Unreadable Chat", guild = "", level = 15 } }, nil, 1)
    local lock = C_ChatInfo.InChatMessagingLockdown
    C_ChatInfo.InChatMessagingLockdown = function() error("chat lock unavailable") end
    click(panel.primary)
    equal(activeEdit, nil)
    assert(panel.status.text == addon.Localization.Text("Чат сейчас ограничен. Подготовь личку, когда ограничение снимется."))
    C_ChatInfo.InChatMessagingLockdown = function() return nil end
    click(panel.primary)
    equal(activeEdit, nil)
    C_ChatInfo.InChatMessagingLockdown = lock
    click(panel.primary)
    assert(activeEdit and activeEdit.target == "Candidate With Unreadable Chat")
end
for _, failure in ipairs({ "fit", "before showing", "after showing" }) do
    assert(addon.OpenRecruitment("settings"))
    local badge = assert(GuildRecruiterForeverCompact)
    assert(not badge:IsShown())
    local fit, show = addon.RecruitmentWindow.Fit, badge.Show
    if failure == "fit" then
        addon.RecruitmentWindow.Fit = function(frame, ...)
            if frame == badge then error("badge fit failed") end
            return fit(frame, ...)
        end
    else
        badge.Show = function(self)
            if failure == "after showing" then show(self) end
            error("badge show failed")
        end
    end
    click(panel.collapse)
    addon.RecruitmentWindow.Fit, badge.Show = fit, show
    assert(panel:IsShown() and not badge:IsShown(), "a failed badge transition lost the source: " .. failure)
end
do
    local badge = GuildRecruiterForeverCompact
    local hide = panel.Hide
    panel.Hide = function() end
    click(panel.collapse)
    panel.Hide = hide
    assert(panel:IsShown() and not badge:IsShown(), "a refused hide must leave only the original window")
    local clear = panel.minimum.ClearFocus
    panel.minimum.ClearFocus = function() error("source focus handler failed during native hide") end
    click(panel.collapse)
    panel.minimum.ClearFocus = clear
    assert(not panel:IsShown() and badge:IsShown(), "a source hidden before an OnHide error must leave the badge visible")
end
do
    byClub["12074"] = { announcementEnabled = false }
    guild, clubID, guildMembership, activeEdit, chatLocked = "Manual Setup Lock Race", 12074, true, nil, false
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    assert(addon.OpenRecruitment("candidates"))
    click(panel.search)
    searchCallback({ { name = "Candidate Waiting For Native Chat", guild = "", level = 15 } }, nil, 1)
    local open = ChatFrameUtil.OpenChat
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        chatLocked = true
        return edit
    end
    click(panel.primary)
    ChatFrameUtil.OpenChat = open
    assert(activeEdit and activeEdit.kind == "SAY" and not activeEdit.target and activeEdit.text == "",
        "new lockdown after opening must not change the native draft or route")
end
do
    local profile = { announcementEnabled = true, recruitmentActive = true }
    byClub["12075"] = profile
    guild, clubID = "Lock During General Lookup", 12075
    publicChannel, chatLocked, combat, activeEdit = 7, false, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local posted, lookups = #announcements, 0
    local read = C_ChatInfo.GetGeneralChannelLocalID
    C_ChatInfo.GetGeneralChannelLocalID = function()
        lookups = lookups + 1
        if lookups == 2 then
            C_ChatInfo.GetGeneralChannelLocalID = read
            chatLocked = true
        end
        return read()
    end
    worldClick()
    C_ChatInfo.GetGeneralChannelLocalID = read
    equal(lookups, 2)
    assert(#announcements == posted and not profile.lastAnnouncementAt,
        "new lockdown during General lookup cannot send or reserve the interval")
end
for index, failure in ipairs({ "lock", "error", "restricted" }) do
    local name = "Candidate In Zone During Lock"
    local profile = { announcementEnabled = false, recruitmentActive = true, localZone = true }
    guild, clubID, chatLocked, activeEdit = "Local Candidate " .. failure, 12180 + index, false, nil
    byClub[tostring(clubID)] = profile
    zone = "Zone Before Lock Change"
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    worldClick()
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local key, sent = addon.RecruitmentModel.NameKey(name), #contacts
    local read, exercised = GetRealZoneText, false
    GetRealZoneText = function()
        local entry = profile.history[key]
        if entry and entry.awaitingEcho then
            exercised = true
            if failure == "error" then error("zone unavailable") end
            if failure == "restricted" then return restrictedClubID end
            chatLocked = true
        end
        return read()
    end
    advance(2)
    worldClick()
    GetRealZoneText = read
    assert(exercised and (failure ~= "lock" or chatLocked), "must check the zone after contact reservation")
    assert(#contacts == sent and not profile.history[key], "failed zone check must roll back an unsent local whisper")
end
do
    local profile = { announcementEnabled = true }
    byClub["12077"] = profile
    guild, clubID, chatLocked, activeEdit = "Unusable General Getter", 12077, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    assert(addon.OpenRecruitment("settings"))
    local readChannel, sent = C_ChatInfo.GetGeneralChannelLocalID, #announcements
    C_ChatInfo.GetGeneralChannelLocalID = function() error("General channel temporarily unreadable") end
    searchCallback = nil
    click(panel.sessionToggle)
    assert(searchCallback and profile.recruitmentActive, "search must start despite an unusable General lookup")
    assert(#announcements == sent and not profile.lastAnnouncementAt)
    C_ChatInfo.GetGeneralChannelLocalID = readChannel
end
do
    local profile = { announcementEnabled = true, recruitmentActive = true }
    byClub["12078"] = profile
    guild, clubID = "Channel Changed During Chat Lock Check", 12078
    publicChannel, chatLocked, combat, activeEdit = 7, false, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local posted, lookups = #announcements, 0
    local readChannel, readLock = C_ChatInfo.GetGeneralChannelLocalID, C_ChatInfo.InChatMessagingLockdown
    C_ChatInfo.GetGeneralChannelLocalID = function()
        lookups = lookups + 1
        return readChannel()
    end
    C_ChatInfo.InChatMessagingLockdown = function()
        if lookups >= 2 then publicChannel = 9 end
        return readLock()
    end
    worldClick()
    C_ChatInfo.GetGeneralChannelLocalID, C_ChatInfo.InChatMessagingLockdown = readChannel, readLock
    assert(publicChannel == 9, "the chat lock query must exercise a late General ID change")
    assert(#announcements == posted and not profile.lastAnnouncementAt,
        "a changed General ID must not send to the old channel or reserve the interval")
    advance(2)
    worldClick()
    equal(#announcements, posted + 1, "a stable General channel is eligible on the next input")
    equal(announcements[#announcements].target, "9")
end
do
    local names = {
        "Candidate Now Guilded", "Candidate With Draft", "Candidate Still Eligible",
        "Candidate Already Sent", "Candidate From Legacy Chat",
    }
    for index, scenario in ipairs({ "guilded", "edited", "partial", "sent", "inactive" }) do
        local name = names[index]
        guild, clubID, guildMembership = "Guild refreshing a staged draft", 12078 + index, true
        local profile = { announcementEnabled = false }
        byClub[tostring(clubID)] = profile
        chatLocked, combat, activeEdit = false, false, nil
        emit("PLAYER_GUILD_UPDATE")
        click(panel.navigation.candidates)
        click(panel.search)
        searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
        click(panel.primary)
        local draft = assert(activeEdit)
        assert(draft.target == name and draft.text ~= "")
        local original = draft.text
        if scenario == "edited" then draft:SetText("My own chat text") end
        if scenario == "sent" then
            preSendChat(preSendOwner, draft)
            ChatFrameUtil.DeactivateChat(draft)
        elseif scenario == "inactive" then
            activeEdit = nil
        end
        local text = draft.text
        advance(12)
        click(panel.search)
        if scenario == "partial" then
            searchCallback({ { name = "Different player", guild = "Their Guild", level = 16 } }, nil, 2)
            equal(panel.rows[1].entry.name, name)
        else
            searchCallback({ { name = name, guild = "Their Guild", level = 15 } }, nil, 1)
            assert(not panel.rows[1]:IsShown(), "refresh must remove the affiliated player from candidates")
        end
        equal(draft.text, scenario == "guilded" and "" or text)
        if scenario == "edited" then
            draft:SetText(original)
            preSendChat(preSendOwner, draft)
            ChatFrameUtil.DeactivateChat(draft)
            emit("CHAT_MSG_WHISPER_INFORM", original, name)
            assert(not profile.history[addon.RecruitmentModel.NameKey(name)], "a revoked active draft cannot track a later manual send")
        elseif scenario == "sent" or scenario == "inactive" then
            emit("CHAT_MSG_WHISPER_INFORM", original, name)
            assert(profile.history[addon.RecruitmentModel.NameKey(name)], "candidate refresh must preserve an in-flight outgoing receipt")
        end
    end
end
do
    clock = 7000000
    local name = "Expired Reply Applicant"
    guild, clubID, guildMembership = "Guild for Aged Replies", 12098, true
    local model = addon.RecruitmentModel
    local recordedAt = GetServerTime() - (30 * 86400) + 1
    byClub[tostring(clubID)] = { history = {
        [model.NameKey(name)] = { name = name, contactedAt = recordedAt, time = recordedAt,
            status = "pending", message = "yes" },
    } }
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("replies"))
    local replyCount = addon.Localization.Text("Ответы (%d)")
    equal(panel.navigation.replies.text, replyCount:format(1))
    equal(panel.rows[1].entry.name, name)
    clock = clock + 2
    panel.scripts.OnUpdate(panel, 0.6)
    equal(panel.navigation.replies.text, replyCount:format(0))
    assert(not panel.rows[1]:IsShown() and not panel.primary:IsShown() and not panel.command:IsShown(),
        "expired replies and their actions disappear when the visible count changes")
end
do
    local highName, lowName = "Recently Contacted", "Uncontacted Candidate"
    guild, clubID, guildMembership = "Guild for Capped Searches", 12099, true
    local model = addon.RecruitmentModel
    byClub[tostring(clubID)] = { minimum = 1, maximum = 2, history = {
        [model.NameKey(highName)] = { name = highName, contactedAt = GetServerTime() - 10 },
    } }
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    local newScan = addon.RecruitmentScan.New
    addon.RecruitmentScan.New = function(signature, low, high, suffix)
        return newScan(signature, low, high, suffix, { pageLimit = 2, candidateLimit = 1 })
    end
    click(panel.search)
    addon.RecruitmentScan.New = newScan
    equal(searchFilter, "1-2")
    searchCallback({ { name = highName, guild = "", level = 2 } }, nil, 2)
    assert(not panel.rows[1]:IsShown(), "recently contacted player stays off the list")
    advance(1)
    click(panel.search)
    equal(searchFilter, "1-1")
    searchCallback({ { name = lowName, guild = "", level = 1 } }, nil, 1)
    assert(panel.rows[1]:IsShown(), "eligible candidate survives a capped search despite blocked higher levels")
    equal(panel.rows[1].entry.name, lowName)
    assert(panel.primary:IsEnabled(), "the eligible candidate can be contacted")

    emit("CHAT_MSG_WHISPER", "yes", highName)
    equal(panel.navigation.replies.text, addon.Localization.Text("Ответы (%d)"):format(1))
    local oldHeight, oldButtonY = panel.height, panel.primary.point[3]
    local nativeSize = panel.SetSize
    panel.SetSize = function(self, width, height)
        self.SetSize = nativeSize
        nativeSize(self, width, height)
        assert(addon.OpenRecruitment("candidates"))
    end
    assert(not addon.OpenRecruitment("replies"), "a newer navigation request supersedes Replies")
    assert(panel.navigation.candidates.selected and panel.height == oldHeight)
    equal(panel.rows[1].entry.name, lowName, "superseded Replies paint cannot overwrite the Candidates row")
    equal(panel.primary.text, addon.Localization.Text("Подготовить личку"))
    equal(panel.primary.point[3], oldButtonY, "the newer view keeps its button anchor")
end
do
    guild, clubID, guildMembership = "Guild for Local Scan Measurement", 12101, true
    combat, activeEdit, chatLocked, instanceType, zone = false, nil, false, "none", "Westfall"
    byClub[tostring(clubID)] = { minimum = 1, maximum = 30, localZone = true, announcementEnabled = false,
        contactInterval = "day", statistics = { startedAt = GetServerTime() - 300, whispers = 12 }, history = {
            ["recent test contact"] = { name = "Recent Test Contact", contactedAt = GetServerTime() - 120 },
            ["older test contact"] = { name = "Older Test Contact", contactedAt = GetServerTime() - 172800 },
        } }
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("settings"))
    advance(20)
    click(panel.sessionToggle)
    local rows = {}
    for index = 1, 49 do rows[index] = { name = "Local Candidate " .. index, guild = "", level = index % 30 + 1 } end
    searchCallback(rows, nil, #rows)
    advance(1)
    local originalZone = GetRealZoneText
    local zoneReads = 0
    GetRealZoneText = function()
        zoneReads = zoneReads + 1
        return originalZone()
    end
    panel.scripts.OnUpdate(panel, 0.6)
    GetRealZoneText = originalZone
    equal(panel.sessionMetrics[1].text, addon.Localization.Text("Очередь %d"):format(49))
    equal(zoneReads, 1, "one status paint observes the zone once for all candidates")
    local workspace = CreateFrame("Frame", nil, UIParent)
    workspace.contentWidth, workspace.contentHeight = 956, 630
    local resize = addon.ResizeGuildWorkspace
    addon.ResizeGuildWorkspace = function() end
    assert(addon.OpenRecruitment("candidates", nil, workspace))
    assert(panel.rows[13]:IsShown() and panel.height == 630, "tall guild windows render additional candidate rows")
    local actionAnchor = panel.primary.point[3]
    click(panel.next)
    assert(panel.rows[1]:IsShown() and panel.primary.point[3] == actionAnchor,
        "moving to the end of the list keeps actions in place")
    workspace.contentHeight = 400
    addon.ReflowDockedRecruitment(workspace)
    assert(panel.height == 400 and not panel.rows[13]:IsShown(), "shrinking the guild window hides overflow rows")
    assert(addon.OpenRecruitment("statistics", nil, workspace))
    equal(panel.statSession[1]:GetText(), "0")
    equal(panel.statValues[1]:GetText(), "12")
    equal(panel.statValues[4]:GetText(), "49")
    equal(panel.statScanned:GetText(), "49")
    equal(panel.statValues[5]:GetText(), "2")
    equal(panel.statValues[7]:GetText(), "1")
    assert(panel.cooldownFill:IsShown() and panel.cooldownFill.width == panel.cooldownTrack.width / 2)

    assert(addon.OpenRecruitment("settings", nil, workspace))
    assert(panel.notificationHeading:IsShown() and panel.languageHeading:IsShown())
    local hintTop = -panel.advancedView.point[5] - panel.templateHint.point[5]
    assert(hintTop + 2 * 15 + 8 <= panel.height, "two translated lines need bottom padding")
    assert(panel.fontChoice.point[5] - panel.templateHint.point[5] >= 31, "hint must clear the font picker")
    assert(panel.perRound.point[5] < panel.minimum.point[5] and panel.language.point[5] < panel.autoInvite.point[5])
    assert(addon.OpenRecruitment("whisper", nil, workspace))
    assert(panel.whisperPreviewHeading:IsShown() and panel.whisperPreviewSurface:IsShown())
    assert(panel.template.point[4] + panel.template.width < panel.whisperPreviewSurface.point[4],
        "the live whisper preview fits beside the template")
    assert(addon.OpenRecruitment("general", nil, workspace))
    assert(panel.generalPreviewHeading:IsShown() and panel.announcementLength:IsShown())
    local announcement = panel.announcementTemplate:GetText()
    panel.announcementTemplate:SetText("Test general {guild}")
    panel.announcementTemplate.scripts.OnTextChanged(panel.announcementTemplate)
    assert(panel.announcementPreview:GetText():find("Test general", 1, true))
    assert(panel.announcementLength:GetText():find(tostring(#panel.announcementPreview:GetText()), 1, true))
    panel.announcementTemplate:SetText(announcement)

    addon.ResizeGuildWorkspace = resize
    assert(addon.OpenRecruitment("statistics"))
    equal(panel.statValues[1]:GetText(), "0 / 12")
    assert(not panel.statSession[1]:IsShown() and not panel.cooldownFill:IsShown() and not panel.statRows[9]:IsShown())
    assert(addon.OpenRecruitment("settings"))
    assert(not panel.notificationHeading:IsShown() and not panel.announcementLength:IsShown())
    zone = "Duskwood"
    panel.scripts.OnUpdate(panel, 0.6)
    equal(panel.sessionMetrics[1].text, addon.Localization.Text("Очередь %d"):format(0))
end
do
    guild, clubID, guildMembership = "Guild for Docked Who", 13615, true
    byClub[tostring(clubID)] = { minimum = 1, maximum = 30, announcementEnabled = false }
    emit("PLAYER_GUILD_UPDATE")
    local workspace = CreateFrame("Frame", nil, UIParent)
    workspace.contentWidth, workspace.contentHeight = 956, 630
    local resize = addon.ResizeGuildWorkspace
    addon.ResizeGuildWorkspace = function() end
    assert(addon.OpenRecruitment("candidates", nil, workspace))
    click(panel.nativeWho)
    equal(nativeFilter, "1-30")
    assert(panel:IsShown() and panel.import:IsVisible(), "embedded Who preserves the Import Who action")
    nativeRows, nativeObservedAt, nativeBounds = nil, nil, nil
    click(panel.import)
    equal(panel.rows[1].entry.name, "Импортированный Игрок")

    local openNative = addon.WhoSearch.OpenNative
    addon.WhoSearch.OpenNative = function(...)
        assert(addon.OpenRecruitment("replies", nil, workspace))
        return openNative(...)
    end
    click(panel.nativeWho)
    addon.WhoSearch.OpenNative, addon.ResizeGuildWorkspace = openNative, resize
    assert(panel:IsShown() and panel.navigation.replies.selected, "late Who opening cannot hide a newer page")
end
for switchAt = 3, 4 do
    local profile = { announcementEnabled = true, recruitmentActive = true }
    guild, clubID = "Guild Before General Query " .. switchAt, 13620 + switchAt * 2
    byClub[tostring(clubID)] = profile
    publicChannel, chatLocked, combat, activeEdit = 7, false, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local posted, lookups = #announcements, 0
    local read = C_ChatInfo.GetGeneralChannelLocalID
    C_ChatInfo.GetGeneralChannelLocalID = function()
        lookups = lookups + 1
        if lookups == switchAt then
            C_ChatInfo.GetGeneralChannelLocalID = read
            guild, clubID = "Guild After General Query " .. switchAt, clubID + 1
        end
        return read()
    end
    worldClick()
    C_ChatInfo.GetGeneralChannelLocalID = read
    equal(lookups, switchAt)
    assert(#announcements == posted and not profile.lastAnnouncementAt,
        "a new guild identity during the final General read cannot send old recruitment prose")
end
do
    local name = "Candidate Waiting For Guild Read"
    local profile = { announcementEnabled = false, recruitmentActive = true }
    byClub["13618"] = profile
    guild, clubID, chatLocked, activeEdit = "Guild Before Chat Check", 13618, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    worldClick()
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local key, sent = addon.RecruitmentModel.NameKey(name), #contacts
    local read = C_ChatInfo.InChatMessagingLockdown
    local changed
    C_ChatInfo.InChatMessagingLockdown = function()
        local entry = profile.history[key]
        if entry and entry.awaitingEcho then
            guild, clubID = "Guild After Chat Check", 13619
            changed = true
        end
        return read()
    end
    advance(2)
    worldClick()
    C_ChatInfo.InChatMessagingLockdown = read
    assert(changed, "late chat-lock read must exercise identity change")
    assert(#contacts == sent and not profile.history[key], "late ownership change rolls back the unsent whisper")
end
do
    local name = "Candidate Waiting For Lock Readback"
    local profile = { announcementEnabled = false, recruitmentActive = true }
    byClub["13622"] = profile
    guild, clubID, chatLocked, activeEdit = "Guild Before Lock Readback", 13622, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    worldClick()
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local key, sent = addon.RecruitmentModel.NameKey(name), #contacts
    local read = C_Club.GetGuildClubId
    C_Club.GetGuildClubId = function()
        local entry = profile.history[key]
        if entry and entry.awaitingEcho then chatLocked = true end
        return read()
    end
    advance(2)
    worldClick()
    C_Club.GetGuildClubId = read
    assert(chatLocked, "late identity read must exercise lockdown change")
    assert(#contacts == sent and not profile.history[key], "late lockdown change rolls back the unsent whisper")
    chatLocked = false
end
do
    local name = "Candidate Waiting For Global Travel"
    local profile = { announcementEnabled = false, recruitmentActive = true }
    byClub["13623"] = profile
    guild, clubID, chatLocked, activeEdit = "Global Search Travel", 13623, false, nil
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    worldClick()
    searchCallback({ { name = name, guild = "", level = 15 } }, nil, 1)
    local key, sent = addon.RecruitmentModel.NameKey(name), #contacts
    local read = C_ChatInfo.InChatMessagingLockdown
    local changed
    C_ChatInfo.InChatMessagingLockdown = function()
        local entry = profile.history[key]
        if not changed and entry and entry.awaitingEcho then
            changed = true
            emit("ZONE_CHANGED_NEW_AREA")
        end
        return read()
    end
    advance(2)
    worldClick()
    C_ChatInfo.InChatMessagingLockdown = read
    assert(changed, "late chat-lock read must exercise travel transition")
    assert(#contacts == sent and not profile.history[key], "late travel cancels a global whisper without consuming its cooldown")
end
do
    local highName, lowName = "Skipped High Applicant", "Available Low Applicant"
    guild, clubID = "Guild for Skip Cap Audit", 12301
    byClub[tostring(clubID)] = { minimum = 1, maximum = 2 }
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    local newScan = addon.RecruitmentScan.New
    addon.RecruitmentScan.New = function(signature, low, high, suffix)
        return newScan(signature, low, high, suffix, { pageLimit = 2, candidateLimit = 1 })
    end
    click(panel.search)
    addon.RecruitmentScan.New = newScan
    searchCallback({ { name = highName, guild = "", level = 2 } }, nil, 2)
    assert(panel.primary:IsEnabled())
    click(panel.finish)
    assert(not panel.primary:IsEnabled())
    advance(1)
    click(panel.search)
    searchCallback({ { name = lowName, guild = "", level = 1 } }, nil, 1)
    equal(panel.rows[1].entry.name, lowName)
    assert(panel.primary:IsEnabled(), "a skipped high-level result cannot replace an available applicant at the cap")
end
do
    for index, import in ipairs({ false, true }) do
        local profile = { minimum = 1, maximum = 30 }
        guild, clubID, guildMembership = "Guild For Result Race", 17300 + index, true
        byClub[tostring(clubID)] = profile
        emit("PLAYER_GUILD_UPDATE")
        assert(addon.OpenRecruitment("candidates"))
        if not import then click(panel.search) end
        local priorSearches, priorScanned = profile.statistics.searches, profile.statistics.scanned
        local readNames = RegionalUniqueNamesEnabled
        local changed
        RegionalUniqueNamesEnabled = function()
            RegionalUniqueNamesEnabled = readNames
            guild, clubID = "Guild After Result Race", 17310 + index
            changed = true
            return true
        end
        local rows = { { name = "Candidate-Alias", guild = "", level = 15 } }
        if import then
            nativeRows, nativeObservedAt, nativeBounds = rows, nil, nil
            click(panel.import)
            nativeRows = nil
        else
            searchCallback(rows, nil, #rows)
        end
        RegionalUniqueNamesEnabled = readNames
        assert(changed, "parsing the candidate alias must exercise an unannounced guild change")
        equal(profile.statistics.searches, priorSearches, "a stale result cannot count as a search for the old guild")
        equal(profile.statistics.scanned, priorScanned, "a stale result cannot enter the old guild's scan totals")
        assert(not panel.rows[1]:IsShown(), "a stale result cannot publish candidate rows")
    end
end
do
    local name = "Confirmed Alias"
    local old, replacement = namedProfile(name, 5), namedProfile(name, 3)
    guild, clubID, guildMembership = "Guild for Confirmation Race", 18411, true
    byClub["18411"], byClub["18412"] = old, replacement
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local key = addon.RecruitmentModel.NameKey(name)
    local prior = old.statistics.guildInvites
    local calls = 0
    local read, readNames = C_Club.GetGuildClubId, RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return true end
    C_Club.GetGuildClubId = function()
        calls = calls + 1
        if calls == 3 then guild, clubID = "Guild After Confirmation Race", 18412 end
        return read()
    end
    addon.OnGuildInviteConfirmed("Confirmed-Alias", 15232)
    C_Club.GetGuildClubId, RegionalUniqueNamesEnabled = read, readNames
    assert(calls >= 3, "late invite accounting must exercise native identity change")
    equal(old.statistics.guildInvites, prior, "invite statistics must stay with their originating guild")
    equal(old.history[key].status, "pending")
    equal(replacement.history[key].status, "pending")
end
do
    guild, clubID = "Guild for Reply Selection", 18666
    local model = addon.RecruitmentModel
    local history = {}
    for index = 1, 24 do
        local name = ("Resize Reply %02d"):format(index)
        local at = GetServerTime() - 100 + index
        history[model.NameKey(name)] = { name = name, contactedAt = at, time = at, status = "pending", message = "yes" }
    end
    byClub[tostring(clubID)] = { history = history }
    emit("PLAYER_GUILD_UPDATE")
    local workspace = CreateFrame("Frame", nil, UIParent)
    workspace.contentWidth, workspace.contentHeight = 956, 630
    local resize = addon.ResizeGuildWorkspace
    addon.ResizeGuildWorkspace = function() end
    assert(addon.OpenRecruitment("replies", nil, workspace))
    equal(panel.pages.text, "1 / 2")
    local target = panel.rows[16].entry.name
    click(panel.rows[16])
    workspace.contentHeight = 400
    addon.ReflowDockedRecruitment(workspace)
    equal(panel.pages.text, "3 / 4", "shrinking the workspace keeps the selected reply in view")
    local invite, canInvite = C_GuildInfo.Invite, C_GuildInfo.CanGuildInvite
    local recipient
    C_GuildInfo.Invite = function(name) recipient = name end
    C_GuildInfo.CanGuildInvite = function() return true end
    click(panel.primary)
    C_GuildInfo.Invite, C_GuildInfo.CanGuildInvite, addon.ResizeGuildWorkspace = invite, canInvite, resize
    equal(recipient, target, "the resized panel still prepares the originally selected invite")
end
do
    local model = addon.RecruitmentModel
    local locale = addon.Localization
    local originalLanguage = locale.GetMessageLanguage()
    locale.SetMessageLanguage("enUS")
    local profile = { announcementTemplates = { enUS = "Join {guild}! Reply + if interested." } }
    guild, clubID, guildMembership = "Guild for Custom General", 18667, true
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("general"))
    assert(panel.announcementTemplate.point[5] > panel.announcementReplies.point[5])
    assert(panel.announcementReplies.point[5] - panel.saveAnnouncement.point[5] >= panel.announcementReplies.height)
    assert(not panel.announcementReplies:GetChecked(), "unrecognized custom prompt defaults to Auto off")
    assert(not panel.announcementRepliesAuto:IsEnabled())
    panel.announcementReplies:SetChecked(true)
    click(panel.announcementReplies)
    assert(model.New(profile):GetAnnouncementReplyChoice())
    assert(panel.announcementRepliesAuto:IsEnabled())
    locale.SetMessageLanguage("ruRU")
    equal(model.New(profile):GetAnnouncementReplyChoice(), nil, "the override follows the selected template set")
    locale.SetMessageLanguage("enUS")
    assert(panel.announcementReplies:GetChecked(), "the explicit choice survives switching template sets")
    chatLocked, combat, activeEdit, publicChannel = false, false, nil, 7
    advance(2)
    local posted = #announcements
    click(panel.sessionToggle)
    if #announcements == posted then
        searchCallback({}, nil, 0)
        advance(1)
        worldClick()
    end
    equal(#announcements, posted + 1)
    local sent = announcements[#announcements].message
    equal(sent, "Join Guild for Custom General! Reply + if interested.")
    emit("CHAT_MSG_WHISPER", "+", "Before Confirming Custom")
    assert(not profile.history[model.NameKey("Before Confirming Custom")])
    panel.announcementReplies:SetChecked(false)
    click(panel.announcementReplies)
    equal(model.New(profile):GetAnnouncementReplyChoice(), false)
    locale.SetMessageLanguage("ruRU")
    chatLocked = true
    local function confirm(text)
        emit("CHAT_MSG_CHANNEL", text, "Тестовое Имя", "", "", "", "", 1, 7, "", 0, 1, UnitGUID("player"))
    end
    confirm(sent .. " Different")
    emit("CHAT_MSG_WHISPER", "+", "Wrong Echo Custom")
    assert(not profile.history[model.NameKey("Wrong Echo Custom")])
    confirm(sent)
    chatLocked = false
    emit("CHAT_MSG_WHISPER", "+", "Confirmed Custom")
    local reply = profile.history[model.NameKey("Confirmed Custom")]
    assert(reply and reply.status == "pending", "the exact send retains its captured opt-in until confirmed")
    locale.SetMessageLanguage("enUS")
    advance(301)
    emit("CHAT_MSG_WHISPER", "+", "Expired Custom")
    assert(not profile.history[model.NameKey("Expired Custom")])
    panel.announcementTemplate:SetText("Join {guild}! Whisper + to join.")
    click(panel.saveAnnouncement)
    assert(not panel.announcementReplies:GetChecked(), "explicit opt-out wins over a recognized prompt")
    advance(1801)
    if searchCallback then searchCallback({}, nil, 0) end
    worldClick()
    equal(#announcements, posted + 2)
    confirm(announcements[#announcements].message)
    equal(profile.lastConfirmedAnnouncementAt, profile.lastAnnouncementAt)
    equal(profile.lastAnnouncementAcceptsShortReplies, false)
    emit("CHAT_MSG_WHISPER", "+", "Disabled Prompt Custom")
    assert(not profile.history[model.NameKey("Disabled Prompt Custom")])
    click(panel.sessionToggle)
    click(panel.announcementRepliesAuto)
    equal(model.New(profile):GetAnnouncementReplyChoice(), nil)
    assert(panel.announcementReplies:GetChecked(), "clearing the override restores recognized prompt detection")
    local workspace = CreateFrame("Frame", nil, UIParent)
    workspace.contentWidth, workspace.contentHeight = 956, 394
    local resize = addon.ResizeGuildWorkspace
    addon.ResizeGuildWorkspace = function() end
    assert(addon.OpenRecruitment("general", nil, workspace))
    assert(panel.saveAnnouncement.point[5] - panel.announcementReplies.point[5] >= panel.saveAnnouncement.height,
        "the docked reply checkbox starts below the editor controls")
    assert(panel.announcementReplies.point[5] == panel.announcementRepliesAuto.point[5])
    assert(panel.announcementRepliesCaption.point[4] + panel.announcementRepliesCaption.width
        < panel.announcementRepliesAuto.point[4], "the docked checkbox caption clears the Auto control")
    addon.ResizeGuildWorkspace = resize
    locale.SetMessageLanguage(originalLanguage)
end
do
    local model = addon.RecruitmentModel
    local name, other = "Excluded Candidate", "Other Candidate"
    local key = model.NameKey(name)
    local profile = { announcementEnabled = false }
    guild, clubID, guildMembership = "Guild for Outreach Exclusions", 18668, true
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    advance(2)
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 28 }, { name = other, guild = "", level = 20 } }, nil, 2)
    equal(panel.rows[1].entry.name, name)
    click(panel.primary)
    local playerDraft = assert(activeEdit)
    playerDraft:SetText("Player-owned chat draft")
    click(panel.blockContact)
    local reopened = model.New(profile)
    assert(reopened:IsContactKeyBlocked(key), "the exclusion persists for the selected character")
    equal(panel.rows[1].entry.name, other, "excluded candidates disappear immediately")
    equal(playerDraft:GetText(), "Player-owned chat draft")
    click(panel.navigation.settings)
    click(panel.openBlocked)
    assert(panel.blockedView:IsShown())
    equal(panel.blockedRows[1].name:GetText(), name)
    local remove = panel.blockedRows[1].remove
    guild, clubID = "Guild Changed with Exclusions Open", 18669
    click(remove)
    assert(reopened:IsContactKeyBlocked(key), "a stale unblocking click cannot modify a former guild")
    emit("PLAYER_GUILD_UPDATE")
    assert(panel.blockedEmpty:IsShown(), "new guild has an independent exclusions list")
    guild, clubID = "Guild for Outreach Exclusions", 18668
    emit("PLAYER_GUILD_UPDATE")
    equal(panel.blockedRows[1].name:GetText(), name)
    click(remove)
    assert(not model.New(profile):IsContactKeyBlocked(key), "the exception list can restore a player")
    assert(panel.blockedEmpty:IsShown())
    activeEdit = nil
    click(panel.navigation.candidates)
    advance(301) -- Let the preserved player-owned draft's stale echo lease lapse.
    click(panel.sessionToggle)
    searchCallback({ { name = name, guild = "", level = 28 }, { name = other, guild = "", level = 20 } }, nil, 2)
    local sent = #contacts
    local readLock, excluded = C_ChatInfo.InChatMessagingLockdown
    C_ChatInfo.InChatMessagingLockdown = function()
        local pending = profile.history[key]
        if not excluded and pending and pending.awaitingEcho then
            excluded = true
            click(panel.blockContact)
        end
        return readLock()
    end
    advance(2)
    worldClick()
    C_ChatInfo.InChatMessagingLockdown = readLock
    assert(excluded and model.New(profile):IsContactKeyBlocked(key), "late exclusion must run after reservation")
    assert(#contacts == sent and not profile.history[key], "late exclusion cancels the unsent whisper and its cooldown")
end
do
    local model = addon.RecruitmentModel
    local name, profile = "Late-Reply", { announcementEnabled = false }
    local read = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return true end
    local key = model.NameKey(name)
    assert(model.New(profile):RecordWhisperKey(key, name, GetServerTime(), GetTime()))
    guild, clubID = "Guild for Incoming Reply Ownership", 18670
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    local switched
    RegionalUniqueNamesEnabled = function()
        for depth = 4, 8 do
            local caller = debug.getinfo(depth, "f")
            if not switched and caller and caller.func == model.RecordReply then
                switched = true
                guild, clubID = "Guild after Incoming Reply Ownership", 18671
                emit("PLAYER_GUILD_UPDATE")
                break
            end
        end
        return true
    end
    emit("CHAT_MSG_WHISPER", "ginv", name)
    RegionalUniqueNamesEnabled = read
    assert(switched, "the native name read must switch guild ownership inside RecordReply")
    assert(not profile.history[key].status, "a late reply cannot mutate the previous guild profile")
    assert(not byClub["18671"].history[key], "the reply cannot be transferred to the new guild")
end
for index, fromAnnouncement in ipairs({ false, true }) do
    local model = addon.RecruitmentModel
    local name = "Late-Afterstop"
    local profile = { announcementEnabled = true, recruitmentActive = true, lastAnnouncementAt = GetServerTime() }
    local read = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return true end
    local recruitment = model.New(profile)
    if fromAnnouncement then
        recruitment:ConfirmAnnouncement(GetServerTime(), true, GetTime())
    else
        assert(recruitment:RecordWhisperKey(model.NameKey(name), name, GetServerTime(), GetTime()))
    end
    local key = model.NameKey(name)
    guild, clubID = "Guild for Stop During Reply " .. index, 18698 + index
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    local stopped
    RegionalUniqueNamesEnabled = function()
        for depth = 4, 8 do
            local caller = debug.getinfo(depth, "f")
            if not stopped and caller and caller.func == model.RecordReply then
                stopped = true
                click(panel.sessionToggle)
                break
            end
        end
        return true
    end
    emit("CHAT_MSG_WHISPER", fromAnnouncement and "+" or "ginv", name)
    RegionalUniqueNamesEnabled = read
    assert(stopped and not profile.recruitmentActive, "Stop must run while RecordReply resolves the sender")
    if fromAnnouncement then
        assert(not profile.history[key], "a stopped session cannot create consent from General")
    else
        assert(profile.history[key].status == "pending", "a stopped session can save a direct reply to its confirmed whisper")
    end
end
for _, switchGuild in ipairs({ false, true }) do
    local model = addon.RecruitmentModel
    local name = "Whisper-Alias"
    local old, replacement = { announcementEnabled = false }, { announcementEnabled = false }
    local read = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return true end
    local key = model.NameKey(name)
    local oldClubID = switchGuild and 18900 or 18904
    guild, clubID, guildMembership = "Guild Before Manual Echo", oldClubID, true
    byClub[tostring(oldClubID)], byClub["18901"] = old, replacement
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    advance(3)
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 22 } }, nil, 1)
    activeEdit = nil
    click(panel.primary)
    local text = assert(activeEdit):GetText()
    local switched, recordedKey
    local recordWhisper = model.RecordWhisperKey
    local readClub = C_Club.GetGuildClubId
    if switchGuild then
        local reads = 0
        C_Club.GetGuildClubId = function()
            reads = reads + 1
            if reads == 3 then
                switched = true
                C_Club.GetGuildClubId = readClub
                guild, clubID = "Guild After Manual Echo", 18901
                emit("PLAYER_GUILD_UPDATE")
            end
            return readClub()
        end
    else
        model.RecordWhisperKey = function(self, receiptKey, ...)
            recordedKey = receiptKey
            RegionalUniqueNamesEnabled = function() return false end
            return recordWhisper(self, receiptKey, ...)
        end
    end
    emit("CHAT_MSG_WHISPER_INFORM", text, name)
    C_Club.GetGuildClubId = readClub
    RegionalUniqueNamesEnabled = read
    model.RecordWhisperKey = recordWhisper
    if switchGuild then
        assert(switched, "the final receipt ownership check must exercise guild switch")
        assert(not old.history[key] and not replacement.history[key],
            "an echo that loses guild ownership cannot store contact history")
        equal(replacement.statistics.whispers, 0)
    else
        equal(recordedKey, key, "the whisper recorder receives the key captured before the name mode changes")
        assert(old.history[key] and not old.history["whisper-alias"],
            "the receipt uses the exact regional identity that matched when the echo arrived")
        equal(old.statistics.whispers, 1)
    end
    activeEdit = nil
end
do
    local readNames, readPlayer = RegionalUniqueNamesEnabled, UnitFullName
    RegionalUniqueNamesEnabled = function() return true end
    UnitFullName = function() return "Local Player", "" end
    guild, clubID, guildMembership = "Guild for Candidate Status Paint", 18902, true
    byClub[tostring(clubID)] = { announcementEnabled = false }
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    advance(3)
    click(panel.search)
    local rows = {}
    for index = 1, 40 do
        rows[index] = { name = ("Regional-Candidate%02d"):format(index), guild = "", level = 22 }
    end
    searchCallback(rows, nil, #rows)
    assert(panel.rows[1].entry and panel.primary:IsEnabled())
    local nameReads = 0
    RegionalUniqueNamesEnabled = function()
        nameReads = nameReads + 1
        return true
    end
    panel.scripts.OnUpdate(panel, 0.5)
    RegionalUniqueNamesEnabled, UnitFullName = readNames, readPlayer
    equal(nameReads, 0, "painting a retained roster must reuse validated candidate keys")
end
do
    local profile = { announcementEnabled = false, minimum = 1, maximum = 30 }
    guild, clubID, guildMembership = "Guild for Stop During Scan", 18905, true
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    local createScan, scan = addon.RecruitmentScan.New
    addon.RecruitmentScan.New = function(signature, low, high, suffix)
        scan = createScan(signature, low, high, suffix, { pageLimit = 2 })
        return scan
    end
    advance(3)
    click(panel.sessionToggle)
    addon.RecruitmentScan.New = createScan
    local originalRange = assert(scan):Next()
    local readNames = RegionalUniqueNamesEnabled
    local stopped
    RegionalUniqueNamesEnabled = function()
        if not stopped then
            stopped = true
            click(panel.sessionToggle)
        end
        return true
    end
    searchCallback({
        { name = "Scan-First", guild = "", level = 22 },
        { name = "Scan-Second", guild = "", level = 20 },
    }, nil, 2)
    RegionalUniqueNamesEnabled = readNames
    assert(stopped and not profile.recruitmentActive, "Stop must occur inside the native scan row read")
    equal(scan:Next(), originalRange, "a stopped scan keeps the same unconsumed search range")
    equal(profile.statistics.searches, 0)
    equal(profile.statistics.scanned, 0)
end
for _, sameWorkspace in ipairs({ false, true }) do
    local oldWorkspace, newWorkspace = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
    oldWorkspace.contentWidth, oldWorkspace.contentHeight = 956, 450
    newWorkspace.contentWidth, newWorkspace.contentHeight = 1100, 480
    local winner = sameWorkspace and oldWorkspace or newWorkspace
    local setParent, resize = panel.SetParent, addon.ResizeGuildWorkspace
    addon.ResizeGuildWorkspace = function() end
    panel.SetParent = function(self, parent)
        setParent(self, parent)
        if parent == oldWorkspace then
            self.SetParent = setParent
            assert(addon.OpenRecruitment("replies", nil, winner))
        end
    end
    assert(not addon.OpenRecruitment("candidates", nil, oldWorkspace))
    panel.SetParent, addon.ResizeGuildWorkspace = setParent, resize
    equal(panel.workspace, winner)
    equal(panel.navigation.replies.width, (winner.contentWidth - 66) / 6)
    equal(rawget(winner, "recruitment"), panel)
    assert(panel.navigation.replies.selected and (sameWorkspace or not rawget(oldWorkspace, "recruitment")),
        "the superseded layout cannot republish its host or overwrite the selected tab")
end
do
    local name = "Cancelled Draft Applicant"
    local key = addon.RecruitmentModel.NameKey(name)
    local profile = { announcementEnabled = false }
    guild, clubID, guildMembership = "Guild for Cancelled Draft", 18920, true
    byClub[tostring(clubID)] = profile
    activeEdit, chatLocked = nil, false
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("candidates"))
    advance(3)
    click(panel.search)
    searchCallback({ { name = name, guild = "", level = 22 } }, nil, 1)
    click(panel.primary)
    local cancelled = assert(activeEdit)
    local text = cancelled:GetText()
    click(panel.navigation.candidates)
    assert(not panel.primary:IsEnabled(), "the active draft temporarily holds its target")
    ChatFrameUtil.DeactivateChat(cancelled)
    emit("CHAT_MSG_WHISPER_INFORM", text, name)
    assert(not profile.history[key], "Escape does not create an outgoing whisper lease")
    panel.scripts.OnUpdate(panel, 0.5)
    assert(panel.primary:IsEnabled(), "the candidate can be prepared again without waiting five minutes")
    click(panel.primary)
    local sent = assert(activeEdit)
    assert(sent ~= cancelled and sent.target == name)
    preSendChat(preSendOwner, sent)
    ChatFrameUtil.DeactivateChat(sent)
    panel.scripts.OnUpdate(panel, 0.5)
    emit("CHAT_MSG_WHISPER_INFORM", sent:GetText(), name)
    assert(profile.history[key], "Enter followed by deactivation still tracks the matching echo")
end
do
    local model = addon.RecruitmentModel
    local history = {}
    local function replyName(index) return ("Sliding Reply %02d"):format(index) end
    for index = 1, 14 do
        local name, at = replyName(index), GetServerTime() - 100 + index
        history[model.NameKey(name)] = { name = name, contactedAt = at, time = at, status = "pending", message = "yes" }
    end
    guild, clubID, guildMembership = "Guild for Moving Reply Selection", 18921, true
    byClub[tostring(clubID)] = { history = history }
    emit("PLAYER_GUILD_UPDATE")
    assert(addon.OpenRecruitment("replies"))
    click(panel.next)
    equal(panel.rows[1].entry.name, replyName(7))
    click(panel.rows[1])
    addon.OnGuildInviteFailed(replyName(1))
    equal(panel.pages.text, "1 / 3")
    local invite, canInvite = C_GuildInfo.Invite, C_GuildInfo.CanGuildInvite
    local target
    C_GuildInfo.Invite = function(name) target = name end
    C_GuildInfo.CanGuildInvite = function() return true end
    click(panel.primary)
    C_GuildInfo.Invite, C_GuildInfo.CanGuildInvite = invite, canInvite
    equal(target, replyName(7), "another reply resolving must not switch the selected invitation target")
end
do
    local model = addon.RecruitmentModel
    local name = "Confirmed-Alias"
    local profile = namedProfile("Confirmed Alias", 30)
    guild, clubID, guildMembership = "Guild for Known Join Alias", 18924, true
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    local read = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return true end
    local key = model.NameKey(name)
    RegionalUniqueNamesEnabled = function() return false end
    assert(addon.OnGuildJoin(name, tostring(clubID), guild, key))
    RegionalUniqueNamesEnabled = read
    equal(profile.history[key].status, "invited",
        "the joined member uses the regional identity already validated by the welcome event")
end
for index, failed in ipairs({ false, true }) do
    local model = addon.RecruitmentModel
    local name = "Outcome-Alias"
    local profile = namedProfile("Outcome Alias", 30)
    guild, clubID, guildMembership = "Guild for Known Outcome Alias " .. index, 18924 + index, true
    byClub[tostring(clubID)] = profile
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local read = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return true end
    local key = model.NameKey(name)
    local method = failed and "DismissKey" or "MarkInvitedKey"
    local resolve, recordInvite = model[method], model.RecordGuildInviteKey
    local resolvedKey, countedKey
    local function preferLegacyNames() return false end
    model[method] = function(self, outcomeKey, ...)
        resolvedKey = outcomeKey
        RegionalUniqueNamesEnabled = preferLegacyNames
        return resolve(self, outcomeKey, ...)
    end
    model.RecordGuildInviteKey = function(self, timestamp, outcomeKey, ...)
        countedKey = outcomeKey
        RegionalUniqueNamesEnabled = preferLegacyNames
        return recordInvite(self, timestamp, outcomeKey, ...)
    end
    if failed then addon.OnGuildInviteFailed(name)
    else addon.OnGuildInviteConfirmed(name, 15300 + index) end
    model[method], model.RecordGuildInviteKey = resolve, recordInvite
    RegionalUniqueNamesEnabled = read
    equal(resolvedKey, key, "the outcome resolver receives the key captured before the name mode changes")
    equal(profile.history[key].status, failed and "dismissed" or "invited",
        "the invite outcome closes the same regional identity it received")
    if not failed then
        equal(countedKey, key, "the invite counter receives the same key as the outcome resolver")
        equal(profile.statistics.invitedTargets[key], 1)
        assert(not profile.statistics.invitedTargets["outcome-alias"])
    end
end
for index, failed in ipairs({ true, false }) do
    local model = addon.RecruitmentModel
    local name = "Fork-Alias"
    local old, replacement = namedProfile("Fork Alias", 30), namedProfile("Fork Alias", 30)
    local oldClub = 18926 + index * 2
    guild, clubID, guildMembership = "Guild before invite outcome " .. index, oldClub, true
    byClub[tostring(oldClub)], byClub[tostring(oldClub + 1)] = old, replacement
    emit("PLAYER_GUILD_UPDATE")
    advance(20)
    local key = model.NameKey("Fork Alias")
    local read = RegionalUniqueNamesEnabled
    local switched
    RegionalUniqueNamesEnabled = function()
        if not switched then
            switched = true
            guild, clubID = "Guild after invite outcome " .. index, oldClub + 1
            emit("PLAYER_GUILD_UPDATE")
            advance(20) -- Exercise the captured owner independently of the ordinary guild-settle delay.
        end
        return true
    end
    if failed then addon.OnGuildInviteFailed(name)
    else addon.OnGuildInviteConfirmed(name, 15310 + index) end
    RegionalUniqueNamesEnabled = read
    assert(switched, "resolving the named outcome must exercise the native guild change")
    equal(old.history[key].status, "pending")
    equal(replacement.history[key].status, "pending")
    equal(old.statistics.guildInvites, 0)
    equal(replacement.statistics.guildInvites, 0)
end
io.write("GuildWelcomeForever: recruitment UI integration assertions passed\n")
