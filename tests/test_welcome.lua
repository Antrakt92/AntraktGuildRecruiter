local secret = {}
function issecretvalue(value) return rawequal(value, secret) end
local notices, timers = {}, {}
local guild, memberName, activeChat, opened = "Demo Guild"
local guildClubID = 12
local wrongChannel
local membership
local textReadErrors, setTextError, headerError
local initialChatText, mutateChatText
local now = 0
local eventFrame
local joined
local frameMethods = {}

function frameMethods:SetScript(event, handler) self[event] = handler end
function frameMethods:SetEnabled(value) self.enabled = value end
function frameMethods:GetName() return self.name end
function frameMethods:SetText(value)
    self.text = value
    if self.OnTextChanged then self:OnTextChanged() end
end
function frameMethods:GetText() return self.text end
function frameMethods:Show() self.shown = true end
function frameMethods:Hide()
    self.shown = false
    if self.OnHide then self:OnHide() end
end
function frameMethods:IsShown() return self.shown end
function frameMethods:GetFontString() return self end
function frameMethods:SetScale(scale) self.scale = scale end
function frameMethods:SetFont(path, size) self.fontPath, self.fontSize = path, size return true end
function frameMethods:GetFont() return self.fontPath, self.fontSize end

function CreateFrame(_, name)
    local frame = setmetatable({ name = name }, {
        __index = function(_, key)
            if frameMethods[key] then return frameMethods[key] end
            if key:match("^On") then return nil end
            return function() end
        end,
    })
    frame.CreateFontString = CreateFrame
    frame.CreateTexture = CreateFrame
    eventFrame = eventFrame or frame
    if name then _G[name] = frame end
    return frame
end

local function equal(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function event(name, ...) eventFrame:OnEvent(name, ...) end
local function guildMessage(message, guid)
    event("CHAT_MSG_GUILD", message, "sender", nil, nil, nil, nil, nil, nil, nil, nil, nil, guid)
end

SlashCmdList, UISpecialFrames = {}, {}
DEFAULT_CHAT_FRAME = {}
tinsert = table.insert
ERR_GUILD_JOIN_S = "Игрок %1$s вступил в гильдию."
ERR_GUILD_LEAVE_S = "Игрок %1$s покинул гильдию."
GetGuildInfo = function() return guild end
GetRealmName = function() return "Сервер" end
RegionalUniqueNamesEnabled = function() return true end
IsInGuild = function()
    if membership ~= nil then return membership end
    return guild ~= nil
end
UnitName = function() return "Рекрутёр" end
UnitGUID = function() return "Player-mine" end
GetTime = function() return now end
print = function(text) notices[#notices + 1] = text end
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
C_Club = {
    GetGuildClubId = function() return guildClubID end,
    GetMemberInfo = function() return memberName and { name = memberName } end,
}
ChatFrameUtil = {
    OpenChat = function(text, chatFrame)
        equal(text, nil)
        equal(chatFrame, DEFAULT_CHAT_FRAME)
        local scripts = {}
        local edit = {
            text = initialChatText or "",
            HookScript = function(_, name, callback) scripts[name] = callback end,
            SetChatType = function(self, value)
                self.channel = value
                if scripts.OnAttributeChanged then scripts.OnAttributeChanged(self, "chatType", value) end
            end,
            GetChatType = function(self) return wrongChannel and "SAY" or self.channel end,
            SetText = function(self, value)
                if mutateChatText then value = mutateChatText(value) end
                self.text = value opened = value
                if scripts.OnTextChanged then scripts.OnTextChanged(self) end
                if setTextError then error("chat set failed after changing edit box") end
            end,
            GetText = function(self)
                if self.text ~= "" and textReadErrors and textReadErrors > 0 then
                    textReadErrors = textReadErrors - 1
                    error("chat content temporarily unavailable")
                end
                return self.text
            end,
            UpdateHeader = function()
                if headerError then error("header update failed") end
            end,
        }
        activeChat = edit
        return edit
    end,
    GetActiveWindow = function() return activeChat end,
    DeactivateChat = function(edit)
        if activeChat == edit then activeChat = nil end
        edit:SetText("")
    end,
}

hooksecurefunc = function(owner, method, hook)
    local original = owner[method]
    owner[method] = function(...)
        original(...)
        hook(...)
    end
end

local addon = { OnGuildJoin = function(name) joined = name end }
local viewportWidth, viewportHeight = 1024, 768
UIParent = {
    GetWidth = function() return viewportWidth end,
    GetHeight = function() return viewportHeight end,
}
assert(loadfile(arg[1]:gsub("GuildWelcomeForever%.lua$", "RecruitmentWindow.lua")))("GuildWelcomeForever", addon)
eventFrame = nil
addon.RecruitmentWindow.Attach = function() end
addon.RecruitmentWindow.Reflow = function(frame, fit) fit(frame) end
assert(loadfile(arg[1]:gsub("GuildWelcomeForever%.lua$", "Localization.lua")))("GuildWelcomeForever", addon)
assert(loadfile(arg[1]:gsub("GuildWelcomeForever%.lua$", "GuildIdentity.lua")))("GuildWelcomeForever", addon)
assert(loadfile(arg[1]:gsub("GuildWelcomeForever%.lua$", "ChatDraft.lua")))("GuildWelcomeForever", addon)
local modelPath = arg[1]:gsub("GuildWelcomeForever%.lua$", "RecruitmentModel.lua")
assert(loadfile(modelPath))("GuildWelcomeForever", addon)
assert(loadfile(arg[1]))("GuildWelcomeForever", addon)
local dormantProfile = { template = "Личка для {first}", announcementTemplate = "Набор в {guild}" }
local dormantClub = { template = "Вступай в {guild}", announcementTemplate = "Ищем игроков в {guild}" }
GuildWelcomeForeverDB = {
    recruitment = { ["Other Guild"] = dormantProfile },
    recruitmentByClub = { ["81"] = dormantClub },
}
event("ADDON_LOADED", "GuildWelcomeForever")
assert(addon.Localization.Set("enUS"))
for _, settings in ipairs({ dormantProfile, dormantClub }) do
    local profile = addon.RecruitmentModel.New(settings)
    equal(profile:GetTemplate(), profile:GetDefaultTemplate())
    equal(profile:GetAnnouncementTemplate(), profile:GetDefaultAnnouncement())
end
assert(addon.Localization.Set("auto"))
equal(dormantProfile.whisperTemplates.ruRU, "Личка для {first}")
equal(dormantProfile.announcementTemplates.ruRU, "Набор в {guild}")
equal(dormantClub.whisperTemplates.ruRU, "Вступай в {guild}")
equal(dormantClub.announcementTemplates.ruRU, "Ищем игроков в {guild}")
do
    local otherWindowClosed = 0
    addon.HideGuildManagement = function() return false end
    addon.HideRecruitment = function() otherWindowClosed = otherWindowClosed + 1 end
    assert(not addon.OpenWelcome() and not GuildWelcomeForeverPanel:IsShown())
    equal(otherWindowClosed, 0)
    addon.HideGuildManagement = function() return true end
    local reflow = addon.RecruitmentWindow.Reflow
    addon.RecruitmentWindow.Reflow = function() error("welcome failed to fit") end
    assert(not pcall(addon.OpenWelcome) and not GuildWelcomeForeverPanel:IsShown())
    equal(otherWindowClosed, 0)
    addon.RecruitmentWindow.Reflow = reflow
    local show, guildWindowClosed = GuildWelcomeForeverPanel.Show, false
    GuildWelcomeForeverPanel.Show = function() end
    addon.HideGuildManagement = function() guildWindowClosed = true return true end
    assert(not addon.OpenWelcome() and not guildWindowClosed)
    GuildWelcomeForeverPanel.Show = show
    assert(addon.OpenWelcome() and GuildWelcomeForeverPanel:IsShown())
    assert(addon.OpenWelcome() and GuildWelcomeForeverPanel:IsShown())
    equal(otherWindowClosed, 1)
    SlashCmdList.GUILDWELCOMEFOREVER()
    assert(not GuildWelcomeForeverPanel:IsShown())
    addon.HideGuildManagement, addon.HideRecruitment = nil, nil
end
SlashCmdList.GUILDWELCOMEFOREVER()
local panel = GuildWelcomeForeverPanel
equal(panel.prepare.enabled, false)

event("CHAT_MSG_SYSTEM", "Игрок Рекрутёр вступил в гильдию.")
event("CHAT_MSG_SYSTEM", "Игрок Лютик вступил в гильдию!")
event("CLUB_MEMBER_ADDED", 42, 1)
equal(#notices, 0)
equal(#timers, 0)

event("CLUB_MEMBER_ADDED", 12, 1)
equal(#timers, 1)
memberName = "Лютик Длинный-Сервер"
timers[1]()
event("CHAT_MSG_SYSTEM", "Игрок |Hplayer:Лютик Длинный-Сервер|h[Лютик Длинный]|h вступил в гильдию.")
equal(#notices, 1)
equal(joined, "Лютик Длинный-Сервер")
equal(panel.status.text, "В очереди: 1. Следующий: Лютик Длинный")
equal(opened, nil)

panel.editor:SetText(string.rep("я", 128))
equal(panel.prepare.enabled, false)
panel.prepare:OnClick()
equal(opened, nil)

panel.editor:SetText("/say неверный канал")
equal(panel.prepare.enabled, false)
panel.prepare:OnClick()
equal(opened, nil)

panel.editor:SetText("Привет, {name}! Добро пожаловать в {guild} :)")
panel.editor:OnEnterPressed()
equal(GuildWelcomeForeverDB.welcomeTemplates.ruRU, "Привет, {name}! Добро пожаловать в {guild} :)")
equal(panel.preview.text, "Привет, Лютик Длинный! Добро пожаловать в Demo Guild :)")
activeChat = true
panel.prepare:OnClick()
equal(opened, nil)
activeChat = nil
wrongChannel = true
panel.prepare:OnClick()
equal(opened, nil)
wrongChannel, activeChat = nil, nil
panel.prepare:OnClick()
equal(opened, panel.preview.text)
guildMessage(panel.preview.text, "Player-other")
equal(panel.prepare.enabled, true)
guildMessage(panel.preview.text, "Player-mine")
equal(panel.prepare.enabled, false)

event("CHAT_MSG_SYSTEM", "Игрок Лютик Длинный вступил в гильдию.")
equal(panel.prepare.enabled, false)
now = 31
event("CHAT_MSG_SYSTEM", "Игрок Лютик Длинный вступил в гильдию.")
equal(panel.prepare.enabled, true)
guild, guildClubID = "Другая гильдия", 13
event("PLAYER_GUILD_UPDATE")
equal(panel.prepare.enabled, false)
event("CHAT_MSG_SYSTEM", "Игрок Лана-Лесная вступил в гильдию.")
event("CHAT_MSG_SYSTEM", "Игрок Лана Лесная вступил в гильдию.")
equal(panel.status.text, "В очереди: 1. Следующий: Лана Лесная")
panel.skip:OnClick()
equal(panel.prepare.enabled, false)

local callbacks = #timers
guildClubID, memberName = nil, "Новый Рекрут"
event("CLUB_MEMBER_ADDED", 13, 2)
equal(#timers, callbacks + 1)
guildClubID = 13
timers[#timers]()
equal(joined, "Новый Рекрут")
equal(panel.prepare.enabled, true)
panel.skip:OnClick()

callbacks = #timers
local current = guild
guild, memberName = "", "Рекрут После Загрузки"
event("CLUB_MEMBER_ADDED", 13, 3)
equal(#timers, callbacks + 1)
guild = current
timers[#timers]()
equal(joined, "Рекрут После Загрузки")
equal(panel.prepare.enabled, true)

activeChat = nil
panel.prepare:OnClick()
UnitGUID = function() error("player identity temporarily unavailable") end
guildMessage(panel.preview.text, "Player-mine")
equal(panel.prepare.enabled, true)
UnitGUID = function() return "Player-mine" end
guildMessage(panel.preview.text, "Player-mine")
equal(panel.prepare.enabled, false)

callbacks = #timers
guildClubID, memberName = nil, "Игрок Другого Клуба"
event("CLUB_MEMBER_ADDED", 13, 4)
equal(#timers, callbacks + 1)
guildClubID = 42
timers[#timers]()
equal(joined, "Рекрут После Загрузки")
equal(panel.prepare.enabled, false)

event("CHAT_MSG_SYSTEM", "Игрок Пропуск вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText():find("Пропуск", 1, true))
panel.skip:OnClick()
equal(activeChat:GetText(), "")
equal(panel.prepare.enabled, false)

event("CHAT_MSG_SYSTEM", "Игрок Закрытие вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText():find("Закрытие", 1, true))
SlashCmdList.GUILDWELCOMEFOREVER()
equal(activeChat:GetText(), "")
SlashCmdList.GUILDWELCOMEFOREVER()
equal(panel.prepare.enabled, true)
activeChat = nil
panel.prepare:OnClick()
activeChat:SetText("Мой отредактированный текст")
panel.skip:OnClick()
equal(activeChat:GetText(), "Мой отредактированный текст")

event("CHAT_MSG_SYSTEM", "Игрок Чужое Окно вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
local originalEdit = activeChat
local otherEdit = ChatFrameUtil.OpenChat(nil, DEFAULT_CHAT_FRAME)
local sameText = originalEdit:GetText()
otherEdit:SetChatType("GUILD")
otherEdit:SetText(sameText)
panel.skip:OnClick()
equal(otherEdit:GetText(), sameText)

event("CHAT_MSG_SYSTEM", "Игрок Смена вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText():find("Смена", 1, true))
guild, guildClubID = "Ещё одна гильдия", 43
event("PLAYER_GUILD_UPDATE")
equal(activeChat:GetText(), "")
equal(panel.prepare.enabled, false)

event("CHAT_MSG_SYSTEM", "Игрок Выход вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText():find("Выход", 1, true))
membership = false -- The cached guild name can still be populated.
event("PLAYER_ENTERING_WORLD")
equal(activeChat:GetText(), "")
equal(panel.prepare.enabled, false)
membership = nil

event("CHAT_MSG_SYSTEM", "Игрок Загрузка вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText():find("Загрузка", 1, true))
local previousGuild = guild
guild, membership = "", true
event("PLAYER_GUILD_UPDATE")
equal(activeChat:GetText(), "")
guild, membership = previousGuild, nil
event("PLAYER_GUILD_UPDATE")
equal(panel.prepare.enabled, true)

activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText():find("Загрузка", 1, true))
local previousClub = guildClubID
guildClubID = nil
event("PLAYER_GUILD_UPDATE")
equal(activeChat:GetText(), "")
equal(panel.prepare.enabled, false)
event("CHAT_MSG_SYSTEM", "Игрок Цель Без Клуба вступил в гильдию.")
guildClubID = "000" .. previousClub
event("INITIAL_CLUBS_LOADED")
equal(panel.status.text, "В очереди: 1. Следующий: Загрузка")
equal(panel.prepare.enabled, true)
activeChat = nil
panel.prepare:OnClick()
guildClubID = previousClub + 1
event("PLAYER_GUILD_UPDATE")
equal(activeChat:GetText(), "")
equal(panel.prepare.enabled, false)
guildClubID = previousClub
event("PLAYER_GUILD_UPDATE")
local getMemberInfo = C_Club.GetMemberInfo
C_Club.GetMemberInfo = function()
    guildClubID = previousClub + 1
    return { name = "Игрок Старого Клуба" }
end
event("CLUB_MEMBER_ADDED", previousClub, 5)
equal(panel.prepare.enabled, false)
assert(joined ~= "Игрок Старого Клуба")
C_Club.GetMemberInfo = getMemberInfo
guildClubID = previousClub
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Загрузка вступил в гильдию.")
equal(panel.prepare.enabled, true)
panel.skip:OnClick()
event("CHAT_MSG_SYSTEM", "Игрок Ошибка Чтения вступил в гильдию.")
activeChat = nil
textReadErrors = 1
panel.prepare:OnClick()
assert(activeChat:GetText():find("Ошибка Чтения", 1, true))
textReadErrors = 1
local retries = #timers
panel.skip:OnClick()
equal(#timers, retries + 1)
timers[#timers]()
equal(activeChat:GetText(), "")

event("CHAT_MSG_SYSTEM", "Игрок Ошибка Записи вступил в гильдию.")
activeChat = nil
setTextError = true
panel.prepare:OnClick()
setTextError = nil
assert(activeChat:GetText():find("Ошибка Записи", 1, true))
panel.skip:OnClick()
equal(activeChat:GetText(), "")

event("CHAT_MSG_SYSTEM", "Игрок Изменённый Повтор вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
textReadErrors = 1
retries = #timers
panel.skip:OnClick()
equal(#timers, retries + 1)
activeChat:SetText("Мой ввод перед повторной проверкой")
timers[#timers]()
equal(activeChat:GetText(), "Мой ввод перед повторной проверкой")

event("CHAT_MSG_SYSTEM", "Игрок Ошибка Заголовка вступил в гильдию.")
activeChat = nil
headerError = true
panel.prepare:OnClick()
headerError = nil
guildMessage(activeChat:GetText(), "Player-mine")
equal(panel.prepare.enabled, false)

guild, guildClubID = "Guild With Draft Checks", 44
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Short Greeting вступил в гильдию.")
panel.editor:SetText("Congratulations, new member {name}!")
activeChat = nil
mutateChatText = function(value) return value:sub(1, 16) end
panel.prepare:OnClick()
equal(activeChat:GetText(), "")
mutateChatText = nil
equal(panel.prepare.enabled, true)

activeChat = nil
initialChatText = "My existing chat input"
panel.prepare:OnClick()
equal(activeChat:GetText(), initialChatText)
initialChatText = nil

activeChat = nil
mutateChatText = function() return "Text inserted by another addon" end
panel.prepare:OnClick()
equal(activeChat:GetText(), "Text inserted by another addon")
mutateChatText = nil

activeChat = nil
panel.prepare:OnClick()
activeChat:SetText("Congratulations,") -- The same prefix but edited after preparation.
panel.skip:OnClick()
equal(activeChat:GetText(), "Congratulations,")

local openForGuildTransition = ChatFrameUtil.OpenChat
for _, phase in ipairs({ "open", "write", "header" }) do
    guild, guildClubID = "Same Welcome Guild Name", 601
    event("PLAYER_GUILD_UPDATE")
    event("CHAT_MSG_SYSTEM", "Игрок Цель Старой Гильдии вступил в гильдию.")
    activeChat = nil
    ChatFrameUtil.OpenChat = function(...)
        local edit = openForGuildTransition(...)
        if phase == "open" then
            guildClubID = 602
            event("PLAYER_GUILD_UPDATE")
        elseif phase == "write" then
            local write = edit.SetText
            function edit:SetText(value)
                if value ~= "" then
                    guildClubID = 602
                    event("PLAYER_GUILD_UPDATE")
                end
                write(self, value)
            end
        else
            function edit:UpdateHeader()
                guildClubID = 602 -- The next event has not yet announced the change.
            end
        end
        return edit
    end
    panel.prepare:OnClick()
    equal(activeChat:GetText(), "")
    equal(panel.prepare.enabled, false)
end
ChatFrameUtil.OpenChat = openForGuildTransition

guild, guildClubID = "Delayed Welcome Echoes", 701
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Первый Участник вступил в гильдию.")
event("CHAT_MSG_SYSTEM", "Игрок Второй Участник вступил в гильдию.")
panel.editor:SetText("Одинаковое приветствие.")
activeChat = nil
panel.prepare:OnClick()
local greeting = activeChat:GetText()
activeChat = nil -- Enter closed chat and the server echo has not arrived.
panel.prepare:OnClick()
equal(activeChat, nil)
panel.skip:OnClick()
panel.prepare:OnClick()
equal(activeChat, nil)
guildMessage(greeting, "Player-mine")
equal(panel.status.text, "В очереди: 1. Следующий: Второй Участник")
now = now + 10
panel.prepare:OnClick()
equal(activeChat:GetText(), greeting)
now = now + 30 -- Reading an open draft does not expire its acknowledgement.
guildMessage(greeting, "Player-mine")
equal(panel.status.text, "Очередь пока пуста")

event("CHAT_MSG_SYSTEM", "Игрок Третий Участник вступил в гильдию.")
event("CHAT_MSG_SYSTEM", "Игрок Четвёртый Участник вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
equal(activeChat:GetText(), greeting)
panel.skip:OnClick()
equal(activeChat:GetText(), "")
activeChat = nil
panel.prepare:OnClick()
equal(activeChat:GetText(), greeting)
equal(panel.status.text, "В очереди: 1. Следующий: Четвёртый Участник")

guild, guildClubID = "Chat Frame Reuse", 825
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Игрок Со Старым Черновиком вступил в гильдию.")
panel.editor:SetText("Поздравляю!")
activeChat = nil
panel.prepare:OnClick()
local reused = activeChat
ChatFrameUtil.DeactivateChat(reused)
activeChat = reused
reused:SetText("Поздравляю!")
panel:Hide()
equal(reused:GetText(), "Поздравляю!")

now = now + 10
activeChat = nil
SlashCmdList.GUILDWELCOMEFOREVER()
panel.prepare:OnClick()
reused = activeChat
textReadErrors = 1
panel:Hide()
ChatFrameUtil.DeactivateChat(reused)
activeChat = reused
reused:SetText("Поздравляю!")
timers[#timers]()
equal(reused:GetText(), "Поздравляю!")

guild, guildClubID = "Same Guild After Greeting Echo", 826
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Первый Из Первой Гильдии вступил в гильдию.")
activeChat = nil
SlashCmdList.GUILDWELCOMEFOREVER()
panel.editor:SetText("Новое приветствие для {name}!")
panel.prepare:OnClick()
local previousGreeting = activeChat:GetText()
local playerGUID = UnitGUID
UnitGUID = function(...)
    UnitGUID = playerGUID
    guildClubID = 827
    event("PLAYER_GUILD_UPDATE")
    event("CHAT_MSG_SYSTEM", "Игрок Первый Из Второй Гильдии вступил в гильдию.")
    return playerGUID(...)
end
guildMessage(previousGreeting, "Player-mine")
equal(panel.status.text, "В очереди: 1. Следующий: Первый Из Второй Гильдии")

guild, guildClubID = "Departing Newcomers", 901
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Покидающий Игрок вступил в гильдию.")
activeChat = nil
panel.prepare:OnClick()
assert(activeChat:GetText() ~= "")
event("CHAT_MSG_SYSTEM", "Игрок |Hplayer:Покидающий Игрок:2|h[Покидающий Игрок]|h покинул гильдию.")
equal(panel.prepare.enabled, false)
equal(activeChat:GetText(), "")

event("CHAT_MSG_SYSTEM", "Игрок Покидающий Игрок вступил в гильдию.")
equal(panel.prepare.enabled, true)
memberName = "Покидающий Игрок"
event("CLUB_MEMBER_ADDED", 901, 2) -- Add the ID to the entry first seen in system chat.
event("CLUB_MEMBER_REMOVED", 902, 2)
equal(panel.prepare.enabled, true)
event("CLUB_MEMBER_REMOVED", 901, 2)
equal(panel.prepare.enabled, false)

memberName = nil
local beforeDepartureRetry = #timers
event("CLUB_MEMBER_ADDED", 901, 3)
equal(#timers, beforeDepartureRetry + 1)
event("CLUB_MEMBER_REMOVED", 901, 3)
memberName = "Быстро Покинувший Игрок"
timers[#timers]()
equal(panel.prepare.enabled, false)
event("CLUB_MEMBER_ADDED", 901, 3)
equal(panel.status.text, "В очереди: 1. Следующий: Быстро Покинувший Игрок")

guild, guildClubID = "Departing During Lookup", 902
event("PLAYER_GUILD_UPDATE")
local savedMemberReader = C_Club.GetMemberInfo
C_Club.GetMemberInfo = function(...)
    C_Club.GetMemberInfo = savedMemberReader
    event("CLUB_MEMBER_REMOVED", 902, 4)
    return { name = "Покинувший Во Время Чтения" }
end
event("CLUB_MEMBER_ADDED", 902, 4)
equal(panel.prepare.enabled, false)

for _, removeForeign in ipairs({ false, true }) do
    guild, guildClubID = removeForeign and "Shared Member Identifier After Removal" or "Shared Member Identifier", nil
    event("PLAYER_GUILD_UPDATE")
    local previousTimers = #timers
    event("CLUB_MEMBER_ADDED", 918, 42)
    event("CLUB_MEMBER_ADDED", 919, 42)
    equal(#timers, previousTimers + 2)
    if removeForeign then event("CLUB_MEMBER_REMOVED", 919, 42) end
    guildClubID = 918
    event("INITIAL_CLUBS_LOADED")
    local reads = 0
    C_Club.GetMemberInfo = function(club, member)
        equal(club, 918)
        equal(member, 42)
        reads = reads + 1
        return { name = "Игрок Нужного Клуба" }
    end
    timers[previousTimers + 2]()
    timers[previousTimers + 1]()
    equal(panel.status.text, "В очереди: 1. Следующий: Игрок Нужного Клуба")
    equal(reads, 1)
    timers[previousTimers + 1]()
    timers[previousTimers + 2]()
    equal(reads, 1)
    C_Club.GetMemberInfo = savedMemberReader
end

guild, guildClubID = "Departure Before Queue Insertion", 920
event("PLAYER_GUILD_UPDATE")
memberName = "Ушедший Перед Добавлением"
local savedGetTime = GetTime
GetTime = function()
    GetTime = savedGetTime
    event("CLUB_MEMBER_REMOVED", 920, 42)
    return savedGetTime()
end
event("CLUB_MEMBER_ADDED", 920, 42)
equal(panel.prepare.enabled, false)

guild, guildClubID = "Reopen During Welcome Ownership Read", 925
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Смена Во Время Чтения вступил в гильдию.")
activeChat = nil
panel:Show()
panel.editor:SetText("Одинаковый текст другой активации")
panel.prepare:OnClick()
local editDuringClear = activeChat
local messageDuringClear = editDuringClear:GetText()
local savedEditReader = editDuringClear.GetText
function editDuringClear:GetText()
    self.GetText = savedEditReader
    ChatFrameUtil.DeactivateChat(self)
    activeChat = self
    self:SetText(messageDuringClear)
    return savedEditReader(self)
end
panel:Hide()
equal(editDuringClear:GetText(), messageDuringClear)

guild, guildClubID = "Welcome Template Encoding", 926
event("PLAYER_GUILD_UPDATE")
event("CHAT_MSG_SYSTEM", "Игрок Проверка Кодировки вступил в гильдию.")
panel:Show()
local originalTemplate = GuildWelcomeForeverDB.welcomeTemplates.ruRU
for _, invalid in ipairs({ string.rep("界", 86), "Привет" .. string.char(240, 159),
    "Привет" .. string.char(194, 133), string.rep("x", 247) .. " {guild}" }) do
    panel.editor:SetText(invalid)
    panel.editor:OnEnterPressed()
    equal(GuildWelcomeForeverDB.welcomeTemplates.ruRU, originalTemplate)
    equal(panel.prepare.enabled, false)
end
local valid = string.rep("界", 85)
panel.editor:SetText(valid)
panel.editor:OnEnterPressed()
equal(GuildWelcomeForeverDB.welcomeTemplates.ruRU, valid)
equal(panel.prepare.enabled, true)

panel.editor:SetText("Welcome {name}!")
activeChat = nil
local userEdit = ChatFrameUtil.OpenChat(nil, DEFAULT_CHAT_FRAME)
userEdit:SetText("My own draft")
activeChat = nil
function panel.editor:ClearFocus()
    self.ClearFocus = nil
    activeChat = userEdit
end
panel.prepare:OnClick()
equal(activeChat, userEdit)
equal(userEdit:GetText(), "My own draft")
equal(panel.prepare.enabled, true)

viewportWidth = 300
event("DISPLAY_SIZE_CHANGED")
equal(panel.scale, (300 - 24) / 460)
viewportHeight = 120
event("UI_SCALE_CHANGED")
equal(panel.scale, (120 - 24) / 225)
panel:Hide()
viewportWidth, viewportHeight = 1024, 768
event("DISPLAY_SIZE_CHANGED")
SlashCmdList.GUILDWELCOMEFOREVER()
equal(panel.scale, 1)

guild, guildClubID, memberName = "Newcomer event ordering", 930, "Member In Transition"
event("PLAYER_GUILD_UPDATE")
local initialClubRead = C_Club.GetGuildClubId
C_Club.GetGuildClubId = function()
    C_Club.GetGuildClubId = initialClubRead
    event("CLUB_MEMBER_REMOVED", guildClubID, 404)
    return initialClubRead()
end
event("CLUB_MEMBER_ADDED", guildClubID, 404)
equal(panel.status.text, "Очередь пока пуста")

C_Club.GetGuildClubId = function()
    C_Club.GetGuildClubId = initialClubRead
    event("CLUB_MEMBER_ADDED", guildClubID, 404)
    return initialClubRead()
end
event("CLUB_MEMBER_REMOVED", guildClubID, 404)
equal(panel.status.text, "В очереди: 1. Следующий: Member In Transition")
panel.skip:OnClick()

memberName = nil
local previousTimers = #timers
event("CLUB_MEMBER_ADDED", guildClubID, 405)
equal(#timers, previousTimers + 1)
timers[previousTimers + 1]()
equal(#timers, previousTimers + 2)
memberName = "Delayed Member"
timers[previousTimers + 2]()
equal(panel.status.text, "В очереди: 1. Следующий: Delayed Member")
equal(#timers, previousTimers + 2)

guildClubID = nil
event("CLUB_MEMBER_REMOVED", 931, 405)
equal(panel.status.text, "В очереди: 1. Следующий: Delayed Member")
event("CLUB_MEMBER_REMOVED", 930, 405)
guildClubID = 930
event("INITIAL_CLUBS_LOADED")
equal(panel.status.text, "Очередь пока пуста")

memberName = nil
previousTimers = #timers
event("CLUB_MEMBER_ADDED", 930, 406)
for retry = 1, 3 do
    equal(#timers, previousTimers + retry)
    timers[#timers]()
end
equal(#timers, previousTimers + 3)
equal(panel.status.text, "Очередь пока пуста")

guild, guildClubID, activeChat = "Original Guild Name", 931, nil
memberName = "Queued Under Original Name"
event("PLAYER_GUILD_UPDATE")
event("CLUB_MEMBER_ADDED", 931, 408)
panel.editor:SetText("Welcome to {guild}, {name}")
panel.prepare:OnClick()
local oldDraft = activeChat
assert(oldDraft:GetText():find("Original Guild Name", 1, true))
guild = "New Guild Name"
event("PLAYER_GUILD_UPDATE")
equal(panel.status.text, "В очереди: 1. Следующий: Queued Under Original Name")
equal(panel.preview.text, "Welcome to New Guild Name, Queued Under Original Name")
equal(oldDraft:GetText(), "")

guild, guildClubID, memberName = "Guild Before Rename", 940, "Member Joining During Rename"
event("PLAYER_GUILD_UPDATE")
local clockRead = GetTime
GetTime = function()
    GetTime = clockRead
    guild = "Guild After Rename"
    event("PLAYER_GUILD_UPDATE")
    return clockRead()
end
event("CLUB_MEMBER_ADDED", 940, 412)
equal(panel.status.text, "В очереди: 1. Следующий: Member Joining During Rename")
equal(panel.preview.text, "Welcome to Guild After Rename, Member Joining During Rename")

activeChat = nil
panel.prepare:OnClick()
local rerouted = assert(activeChat)
local originalText = rerouted:GetText()
local getText = rerouted.GetText
local reads = 0
rerouted.GetText = function(self)
    reads = reads + 1
    if reads == 2 then self:SetChatType("SAY") end
    return getText(self)
end
panel:Hide()
equal(rerouted:GetChatType(), "SAY")
equal(getText(rerouted), originalText)

guild, guildClubID, memberName = "Chat ownership changes", 941, "Welcome Target"
event("PLAYER_GUILD_UPDATE")
event("CLUB_MEMBER_ADDED", 941, 413)
activeChat = nil
panel:Show()
local openForRoute = ChatFrameUtil.OpenChat
ChatFrameUtil.OpenChat = function(...)
    local edit = openForRoute(...)
    local change = edit.SetChatType
    edit.SetChatType = function(self, channel)
        change(self, channel)
        self:SetText("Other addon drafted this in the channel-change callback")
    end
    return edit
end
panel.prepare:OnClick()
equal(activeChat:GetText(), "Other addon drafted this in the channel-change callback")
panel:Hide()
equal(activeChat:GetText(), "Other addon drafted this in the channel-change callback")

activeChat = nil
panel:Show()
local supersededEdit
ChatFrameUtil.OpenChat = function(...)
    local edit = openForRoute(...)
    supersededEdit = edit
    local change = edit.SetChatType
    edit.SetChatType = function(self, channel)
        change(self, channel)
        activeChat = openForRoute(nil, DEFAULT_CHAT_FRAME)
        activeChat:SetText("Another active chat")
    end
    return edit
end
panel.prepare:OnClick()
equal(activeChat:GetText(), "Another active chat")
equal(supersededEdit:GetText(), "")
ChatFrameUtil.OpenChat = openForRoute
equal(panel.status.text, "В очереди: 1. Следующий: Welcome Target")

guild, guildClubID, memberName, activeChat = "First Switch Guild", 942, "First Guild Greeting", nil
event("PLAYER_GUILD_UPDATE")
event("CLUB_MEMBER_ADDED", 942, 414)
panel.prepare:OnClick()
local outgoing = assert(activeChat)
assert(outgoing:GetText():find("First Guild Greeting", 1, true))
local write = outgoing.SetText
outgoing.SetText = function(self, value)
    write(self, value)
    if value == "" then
        self.SetText = write
        guild, guildClubID, memberName = "Final Switch Guild", 944, "New Guild Greeting"
        event("PLAYER_GUILD_UPDATE")
        event("CLUB_MEMBER_ADDED", 944, 415)
    end
end
guild, guildClubID = "Obsolete Middle Guild", 943
event("PLAYER_GUILD_UPDATE")
equal(panel.status.text, "В очереди: 1. Следующий: New Guild Greeting")
equal(panel.preview.text, "Welcome to Final Switch Guild, New Guild Greeting")

local readClubDuringSwitch = C_Club.GetGuildClubId
C_Club.GetGuildClubId = function()
    local oldClub = readClubDuringSwitch()
    C_Club.GetGuildClubId = readClubDuringSwitch
    guild, guildClubID, memberName = "Club During Read", 946, "Club Read Greeting"
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 946, 416)
    return oldClub
end
guild, guildClubID = "Obsolete Club Lookup", 945
event("PLAYER_GUILD_UPDATE")
equal(panel.status.text, "В очереди: 1. Следующий: Club Read Greeting")
equal(panel.preview.text, "Welcome to Club During Read, Club Read Greeting")

do
    guild, guildClubID, memberName, activeChat = "Old Welcome Guild", 952, "Old Welcome Applicant", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 952, 418)
    panel:Show()
    local read = panel.editor.GetText
    function panel.editor:GetText()
        self.GetText = read
        guild, guildClubID, memberName = "New Welcome Guild", 953, "New Welcome Applicant"
        event("PLAYER_GUILD_UPDATE")
        event("CLUB_MEMBER_ADDED", 953, 419)
        return read(self)
    end
    panel.prepare:OnClick()
    equal(activeChat, nil)
    equal(panel.status.text, "В очереди: 1. Следующий: New Welcome Applicant")
end

do
    guild, guildClubID, memberName, activeChat = "Old Skip Guild", 955, "Old Skipped Applicant", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 955, 418)
    local readTime = GetTime
    GetTime = function()
        GetTime = readTime
        guild, guildClubID, memberName = "New Skip Guild", 956, "New Preserved Applicant"
        event("PLAYER_GUILD_UPDATE")
        event("CLUB_MEMBER_ADDED", 956, 419)
        panel.prepare:OnClick()
        return readTime()
    end
    panel.skip:OnClick()
    local newDraft = assert(activeChat)
    assert(newDraft:GetText():find("New Preserved Applicant", 1, true))
    panel:Hide()
    equal(newDraft:GetText(), "")
end

do
    guild, guildClubID, memberName, activeChat = "Pending Chat Guild", 957, "Pending Chat Member", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 957, 420)
    panel:Show()
    local identicalUserText = panel.preview.text
    ChatFrameUtil.OpenChat = function(...)
        local edit = openForRoute(...)
        local read, count = edit.GetText, 0
        function edit:GetText()
            local text = read(self)
            count = count + 1
            if count == 2 then
                self.GetText = read
                self:SetText(identicalUserText)
                guild, guildClubID = "Guild After Unowned Text", 958
                event("PLAYER_GUILD_UPDATE")
            end
            return text
        end
        return edit
    end
    panel.prepare:OnClick()
    equal(activeChat:GetText(), identicalUserText)
    ChatFrameUtil.OpenChat = openForRoute
end

do
    guild, guildClubID, memberName, activeChat = "Welcome Native Text Watch", 959, "Watched Welcome Member", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 959, 422)
    ChatFrameUtil.OpenChat = function(...)
        local edit = openForRoute(...)
        local read, reads = edit.GetText, 0
        function edit:GetText()
            local text = read(self)
            reads = reads + 1
            if reads == 3 then self:SetText("Other addon changed the final native text read") end
            return text
        end
        return edit
    end
    panel.prepare:OnClick()
    equal(activeChat:GetText(), "Other addon changed the final native text read")
    ChatFrameUtil.OpenChat = openForRoute
end

do
    guild, guildClubID, memberName, activeChat = "Truncated Reroute", 961, "Rerouted Short Greeting", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 961, 423)
    panel:Show()
    local open = ChatFrameUtil.OpenChat
    mutateChatText = function(value) return value:sub(1, 16) end
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local read, reads = edit.GetText, 0
        function edit:GetText()
            local text = read(self)
            reads = reads + 1
            if reads == 5 then self:SetChatType("SAY") end
            return text
        end
        return edit
    end
    local shortened = panel.preview.text:sub(1, 16)
    panel.prepare:OnClick()
    equal(activeChat:GetChatType(), "SAY")
    equal(activeChat:GetText(), shortened)
    equal(panel.status.text, "В очереди: 1. Следующий: Rerouted Short Greeting")
    ChatFrameUtil.OpenChat, mutateChatText = open, nil
end

for index, editAgain in ipairs({
    function(edit, original)
        edit:SetText("A different draft selected by the user")
        edit:SetText(original)
    end,
    function(edit)
        edit:SetChatType("SAY")
        edit:SetChatType("GUILD")
    end,
}) do
    guild, guildClubID, memberName, activeChat = "Second Edit Generation " .. index, 962 + index, "Exact Typed Greeting", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", guildClubID, 424)
    panel:Show()
    panel.prepare:OnClick()
    local original = activeChat:GetText()
    assert(original ~= "")
    editAgain(activeChat, original)
    panel:Hide()
    equal(activeChat:GetText(), original)
end

do
    guild, guildClubID, memberName, activeChat = "Post-write Guild", 965, "Post-write Member", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 965, 425)
    panel:Show()
    local open, expected = ChatFrameUtil.OpenChat, panel.preview.text
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local read = edit.GetText
        function edit:GetText()
            local text = read(self)
            if text == expected then
                self.GetText = read
                self:SetText("Draft owned by the player")
                self:SetText(text)
            end
            return text
        end
        return edit
    end
    panel.prepare:OnClick()
    equal(activeChat:GetText(), expected)
    panel:Hide()
    equal(activeChat:GetText(), expected)
    ChatFrameUtil.OpenChat = open
end

do
    guild, guildClubID, memberName, activeChat = "During Write Guild", 966, "During Write Member", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 966, 425)
    panel:Show()
    local open, expected = ChatFrameUtil.OpenChat, panel.preview.text
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local write = edit.SetText
        function edit:SetText(text)
            self.SetText = write
            write(self, text)
            write(self, "Draft owned by the player")
            write(self, text)
        end
        return edit
    end
    panel.prepare:OnClick()
    equal(activeChat:GetText(), expected)
    panel:Hide()
    equal(activeChat:GetText(), expected)
    ChatFrameUtil.OpenChat = open
end

do
    guild, guildClubID, memberName = "Join Attributed To Original Guild", 967, "Old Guild Join"
    event("PLAYER_GUILD_UPDATE")
    local notify, names = addon.OnGuildJoin, {}
    addon.OnGuildJoin = function(name, club, guildName) names[#names + 1] = { name, club, guildName } end
    local read = UnitName
    UnitName = function(...)
        UnitName = read
        guild, guildClubID = "New Guild During Join Parse", 968
        event("PLAYER_GUILD_UPDATE")
        return read(...)
    end
    event("CLUB_MEMBER_ADDED", 967, 425)
    equal(#names, 0)
    equal(panel.status.text, "Очередь пока пуста")
    memberName = "New Guild Join"
    event("CLUB_MEMBER_ADDED", 968, 426)
    equal(#names, 1)
    equal(names[1][1], "New Guild Join")
    equal(names[1][2], "968")
    equal(names[1][3], "New Guild During Join Parse")
    addon.OnGuildJoin = notify
end

do
    guild, guildClubID, memberName, activeChat = "Cached Stale Guild", 969, "Member from Previous Guild", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", 969, 430)
    panel:Show()
    local previous = IsInGuild
    IsInGuild = function() error("guild membership temporarily unreadable") end
    event("PLAYER_GUILD_UPDATE")
    equal(panel.prepare.enabled, false)
    panel.prepare:OnClick()
    equal(activeChat, nil)
    equal(panel.status.text, "В очереди: 1. Следующий: Member from Previous Guild")
    IsInGuild = previous
    event("PLAYER_GUILD_UPDATE")
    equal(panel.prepare.enabled, true)
end

do
    guild, guildClubID, memberName = "Original Queue Guild", 970, "Member from Original Queue"
    event("PLAYER_GUILD_UPDATE")
    local readClub, before = C_Club.GetGuildClubId, #notices
    C_Club.GetGuildClubId = function()
        C_Club.GetGuildClubId = readClub
        guild, guildClubID = "Intervening Guild", 971
        event("PLAYER_GUILD_UPDATE")
        guild, guildClubID = "Original Queue Guild", 970
        event("PLAYER_GUILD_UPDATE")
        return readClub()
    end
    event("CLUB_MEMBER_ADDED", 970, 431)
    equal(panel.status.text, "Очередь пока пуста")
    equal(#notices, before)
end

for _, phase in ipairs({ "member read", "guild switch", "round-trip switch", "join callback", "bridge refusal",
    "both membership fields unavailable", "both unavailable before round-trip switch" }) do
    guild, guildClubID, memberName = "Late Welcome Membership: " .. phase, guildClubID + 1, "Member Waiting for Membership"
    event("PLAYER_GUILD_UPDATE")
    local readMember, memberCheck = C_Club.GetMemberInfo, IsInGuild
    local notify, reports = addon.OnGuildJoin, 0
    local readClub = C_Club.GetGuildClubId
    local function unavailable() return nil end
    addon.OnGuildJoin = function()
        reports = reports + 1
        if phase == "join callback" then IsInGuild = unavailable end
        if phase == "bridge refusal" and reports == 1 then return false end
    end
    if phase ~= "join callback" and phase ~= "bridge refusal" then
        C_Club.GetMemberInfo = function(...)
            C_Club.GetMemberInfo = readMember
            local info = readMember(...)
            IsInGuild = unavailable
            return info
        end
    end
    local before, inbox = #timers, #notices
    if phase:find("^both") then
        IsInGuild, C_Club.GetGuildClubId = unavailable, unavailable
        C_Club.GetMemberInfo = readMember
    end
    event("CLUB_MEMBER_ADDED", guildClubID, 431)
    equal(panel.status.text, "Очередь пока пуста")
    equal(#timers, before + 1)
    IsInGuild, C_Club.GetGuildClubId = memberCheck, readClub
    local roundTrip = phase == "round-trip switch" or phase == "both unavailable before round-trip switch"
    local switched = phase == "guild switch" or roundTrip
    if switched then
        local previousGuild, previousClub = guild, guildClubID
        guild, guildClubID = "A Different Guild During Recovery", guildClubID + 1
        event("PLAYER_GUILD_UPDATE")
        if roundTrip then
            guild, guildClubID = previousGuild, previousClub
            event("PLAYER_GUILD_UPDATE")
        end
    end
    timers[before + 1]()
    timers[before + 1]()
    if switched then
        equal(panel.status.text, "Очередь пока пуста")
        equal(reports, 0)
        equal(#notices, inbox)
    else
        equal(panel.status.text, "В очереди: 1. Следующий: Member Waiting for Membership")
        equal(reports, phase == "bridge refusal" and 2 or 1)
        equal(#notices, inbox + 1)
    end
    equal(#timers, before + 1)
    addon.OnGuildJoin = notify
end

do
    local locale = addon.Localization
    assert(locale.SetMessageLanguage("enUS"))
    equal(panel.editor:GetText(), "Welcome to {guild}, {name}!")
    panel.editor:SetText("Welcome to the team, {name}!")
    panel.editor:OnEnterPressed()
    assert(locale.SetMessageLanguage("zhCN"))
    equal(panel.editor:GetText(), "{name}，欢迎加入 {guild}！")
    assert(locale.SetMessageLanguage("enUS"))
    equal(panel.editor:GetText(), "Welcome to the team, {name}!")
    panel.editor:SetText("Welcome to {guild}, {name}!")
    assert(panel.resetTemplate.enabled)
    panel.editor:OnEnterPressed()
    assert(not panel.resetTemplate.enabled, "saving the default by hand must disable reset")
    panel.editor:SetText("Welcome to the team, {name}!")
    panel.saveTemplate:OnClick()
    assert(panel.resetTemplate.enabled)
    panel.resetTemplate:OnClick()
    equal(panel.editor:GetText(), "Welcome to {guild}, {name}!")
    equal(GuildWelcomeForeverDB.welcomeTemplates.enUS, nil)
    assert(locale.Set("zhTW"))
    panel.editor:SetText("/say blocked")
    equal(panel.preview:GetText(), locale.Text("Введи обычный текст приветствия без команд и разметки."))
    equal(panel.preview.fontPath, "Fonts\\bHEI00M.ttf")
    equal(panel.editor.fontPath, "Fonts\\ARIALN.TTF")
    panel.editor:SetText("Welcome to the team, {name}!")
    equal(panel.preview.fontPath, "Fonts\\ARIALN.TTF")
    assert(locale.Set("auto"))

    local setFont = panel.editor.SetFont
    panel.editor.SetFont = function(self, path, size)
        local applied = setFont(self, path, size)
        self.SetFont = setFont
        assert(locale.SetMessageLanguage("enUS"))
        return applied
    end
    assert(locale.SetMessageLanguage("zhCN"))
    equal(locale.MessageLocale(), "enUS")
    equal(panel.editor:GetText(), "Welcome to the team, {name}!")
    assert(locale.SetMessageLanguage("zhCN"))
    equal(panel.editor:GetText(), "{name}，欢迎加入 {guild}！")

    assert(locale.SetMessageLanguage("enUS"))
    local expectedPreview = panel.preview:GetText()
    local setPreviewFont = panel.preview.SetFont
    panel.preview.SetFont = function(self, path, size)
        local applied = setPreviewFont(self, path, size)
        self.SetFont = setPreviewFont
        assert(locale.SetMessageLanguage("enUS"))
        return applied
    end
    assert(locale.SetMessageLanguage("zhCN"))
    equal(locale.MessageLocale(), "enUS")
    equal(panel.preview:GetText(), expectedPreview)
    equal(panel.preview.fontPath, "Fonts\\ARIALN.TTF")
end

do
    guild, guildClubID, memberName, activeChat = "Chat Lockdown Guild", 980, "Waiting Member", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", guildClubID, 499)
    panel:Show()
    local originalChatInfo, open = C_ChatInfo, ChatFrameUtil.OpenChat
    local attempts = 0
    ChatFrameUtil.OpenChat = function(...)
        attempts = attempts + 1
        return open(...)
    end
    for _, probe in ipairs({
        function() error("chat lockdown unavailable") end,
        function() return nil end,
    }) do
        C_ChatInfo = { InChatMessagingLockdown = probe }
        panel.prepare:OnClick()
        equal(attempts, 0)
        assert(notices[#notices]:find("Чат сейчас ограничен", 1, true))
    end
    local locked = false
    C_ChatInfo = { InChatMessagingLockdown = function() return locked end }
    for _, lockAfterRead in ipairs({ false, true }) do
        locked = false
        ChatFrameUtil.OpenChat = function(...)
            local edit = open(...)
            if lockAfterRead then
                local read = edit.GetText
                edit.GetText = function(self)
                    locked = true
                    return read(self)
                end
            else
                locked = true
            end
            return edit
        end
        panel.prepare:OnClick()
        equal(activeChat:GetText(), "")
        equal(activeChat:GetChatType(), nil)
        equal(panel.prepare.enabled, true)
        activeChat = nil
    end
    ChatFrameUtil.OpenChat = function(...)
        attempts = attempts + 1
        return open(...)
    end
    C_ChatInfo = { InChatMessagingLockdown = function() return false end }
    panel.prepare:OnClick()
    equal(attempts, 1)
    assert(activeChat:GetText():find("Waiting Member", 1, true))
    panel:Hide()
    C_ChatInfo, ChatFrameUtil.OpenChat = originalChatInfo, open
end

do
    guild, guildClubID, memberName, activeChat = "Guild Chat Route Owner", 981, "Protected Recipient", nil
    event("PLAYER_GUILD_UPDATE")
    event("CLUB_MEMBER_ADDED", guildClubID, 499)
    panel:Show()
    local originalChatInfo, open = C_ChatInfo, ChatFrameUtil.OpenChat
    for _, phase in ipairs({ "lock", "readback" }) do
        local displaced, userEdit = nil, { text = "Message in another edit" }
        activeChat = nil
        ChatFrameUtil.OpenChat = function(...)
            displaced = open(...)
            if phase == "lock" then
                C_ChatInfo = { InChatMessagingLockdown = function()
                    activeChat = userEdit
                    return false
                end }
            else
                local read, reads = displaced.GetText, 0
                function displaced:GetText()
                    reads = reads + 1
                    if reads == 2 then activeChat = userEdit end
                    return read(self)
                end
            end
            return displaced
        end
        panel.prepare:OnClick()
        C_ChatInfo, ChatFrameUtil.OpenChat = originalChatInfo, open
        equal(displaced:GetChatType(), nil)
        equal(displaced:GetText(), "")
        equal(activeChat, userEdit)
    end
end

do
    guild, guildClubID, activeChat = "Quick Greeting Guild", 982, nil
    event("PLAYER_GUILD_UPDATE")
    local originalRandom, originalChatInfo, originalSend = math.random, C_ChatInfo, SendChatMessage
    local sends = 0
    SendChatMessage = function() sends = sends + 1 end
    C_ChatInfo = { SendChatMessage = SendChatMessage, InChatMessagingLockdown = function() return false end }
    local nextChoice = 1
    math.random = function(count)
        equal(count, 3)
        return nextChoice
    end
    assert(addon.Localization.SetMessageLanguage("ruRU"))
    guildMessage("Привет всем!", "Player-other")
    equal(activeChat, nil)
    equal(panel.prepare.enabled, false)
    assert(addon.DraftQuickGuildGreeting())
    equal(activeChat:GetChatType(), "GUILD")
    equal(activeChat:GetText(), "Привет!")
    assert(not addon.DraftQuickGuildGreeting())
    equal(activeChat:GetText(), "Привет!")
    event("CHAT_MSG_SYSTEM", "Игрок Новый Человек вступил в гильдию.")
    equal(panel.prepare.enabled, true)
    equal(activeChat:GetText(), "Привет!")

    ChatFrameUtil.DeactivateChat(activeChat)
    nextChoice = 3
    assert(addon.DraftQuickGuildGreeting())
    equal(activeChat:GetText(), "Ку-ку!")
    guild, guildClubID = "Other Greeting Guild", 983
    event("PLAYER_GUILD_UPDATE")
    equal(activeChat:GetText(), "")

    ChatFrameUtil.DeactivateChat(activeChat)
    assert(addon.Localization.SetMessageLanguage("esMX"))
    nextChoice = 2
    assert(addon.DraftQuickGuildGreeting())
    equal(activeChat:GetText(), "¡Buenas!")
    activeChat:SetText("My own greeting")
    guild, guildClubID = "Third Greeting Guild", 984
    event("PLAYER_GUILD_UPDATE")
    equal(activeChat:GetText(), "My own greeting")
    ChatFrameUtil.DeactivateChat(activeChat)
    C_ChatInfo.InChatMessagingLockdown = function() return true end
    assert(not addon.DraftQuickGuildGreeting())
    equal(activeChat, nil)
    guild = nil
    assert(not addon.DraftQuickGuildGreeting())
    equal(activeChat, nil)
    equal(sends, 0)
    math.random, C_ChatInfo, SendChatMessage = originalRandom, originalChatInfo, originalSend
end

do
    local originalRandom = math.random
    math.random = function() return 1 end
    guild, guildClubID, activeChat = "Greeting Echo Isolation", 985, nil
    event("PLAYER_GUILD_UPDATE")
    assert(addon.Localization.SetMessageLanguage("ruRU"))
    assert(addon.DraftQuickGuildGreeting())
    local quickText = activeChat:GetText()
    ChatFrameUtil.DeactivateChat(activeChat)
    event("CHAT_MSG_SYSTEM", "Игрок Новичок вступил в гильдию.")
    panel.editor:SetText(quickText)
    panel.prepare:OnClick()
    equal(activeChat, nil)
    guildMessage(quickText, "Player-mine")
    equal(panel.prepare.enabled, true)
    now = now + 10
    panel.prepare:OnClick()
    equal(activeChat:GetText(), quickText)
    ChatFrameUtil.DeactivateChat(activeChat)
    assert(addon.DraftQuickGuildGreeting())
    local nextQuickText = activeChat:GetText()
    assert(nextQuickText ~= quickText, "a quick greeting must not match an outstanding welcome")
    guildMessage(nextQuickText, "Player-mine")
    equal(panel.prepare.enabled, true)
    guildMessage(quickText, "Player-mine")
    equal(panel.prepare.enabled, false)
    math.random = originalRandom
end

do
    local originalOpen = ChatFrameUtil.OpenChat
    for _, phase in ipairs({ "write", "header" }) do
        guild, guildClubID, activeChat = "Quick Draft Guild Switch", 986, nil
        event("PLAYER_GUILD_UPDATE")
        ChatFrameUtil.OpenChat = function(...)
            local edit = originalOpen(...)
            if phase == "write" then
                local write = edit.SetText
                function edit:SetText(text)
                    if text ~= "" then
                        guildClubID = 987
                        event("PLAYER_GUILD_UPDATE")
                    end
                    write(self, text)
                end
            else
                function edit:UpdateHeader()
                    guildClubID = 987
                end
            end
            return edit
        end
        assert(not addon.DraftQuickGuildGreeting())
        equal(activeChat:GetText(), "")
    end
    ChatFrameUtil.OpenChat = originalOpen
end

do
    guild, guildClubID, activeChat = "Edited Greeting Echo", 988, nil
    event("PLAYER_GUILD_UPDATE")
    assert(addon.DraftQuickGuildGreeting())
    local edited = "Рад видеть вас в нашей гильдии!"
    activeChat:SetText(edited)
    if addon.TrackQuickGreetingEcho then addon.TrackQuickGreetingEcho(activeChat) end
    ChatFrameUtil.DeactivateChat(activeChat)
    event("CHAT_MSG_SYSTEM", "Игрок Участник Очереди вступил в гильдию.")
    panel.editor:SetText(edited)
    panel.prepare:OnClick()
    equal(activeChat, nil)
    guildMessage(edited, "Player-mine")
    equal(panel.prepare.enabled, true)
    now = now + 10
    panel.prepare:OnClick()
    equal(activeChat:GetText(), edited)
    ChatFrameUtil.DeactivateChat(activeChat)
    assert(addon.DraftQuickGuildGreeting())
    activeChat:SetText(edited)
    if addon.TrackQuickGreetingEcho then addon.TrackQuickGreetingEcho(activeChat) end
    ChatFrameUtil.DeactivateChat(activeChat)
    guildMessage(edited, "Player-mine")
    equal(panel.prepare.enabled, true)
end

do
    guild, guildClubID, activeChat = "Quick Draft Cleanup Guild", 989, nil
    event("PLAYER_GUILD_UPDATE")
    assert(addon.DraftQuickGuildGreeting())
    local original = activeChat:GetText()
    textReadErrors = 1
    local count = #timers
    guildClubID = 990
    event("PLAYER_GUILD_UPDATE")
    equal(#timers, count + 1)
    equal(activeChat:GetText(), original)
    timers[#timers]()
    equal(activeChat:GetText(), "")

    ChatFrameUtil.DeactivateChat(activeChat)
    assert(addon.DraftQuickGuildGreeting())
    textReadErrors = 1
    guildClubID = 991
    event("PLAYER_GUILD_UPDATE")
    activeChat:SetText("My unrelated chat draft")
    timers[#timers]()
    equal(activeChat:GetText(), "My unrelated chat draft")
end

for index, phase in ipairs({ "write", "header", "guild-read" }) do
    guild, guildClubID, activeChat = "Greeting Lost Focus", 992 + index, nil
    event("PLAYER_GUILD_UPDATE")
    event("CHAT_MSG_SYSTEM", "Игрок Первый Новичок вступил в гильдию.")
    event("CHAT_MSG_SYSTEM", "Игрок Второй Новичок вступил в гильдию.")
    panel.editor:SetText("Добро пожаловать!")
    assert(panel.prepare.enabled)
    local open, isInGuild = ChatFrameUtil.OpenChat, IsInGuild
    local draftEdit, headerUpdates
    local function displace() activeChat = { text = "Unrelated active draft" } end
    if phase == "guild-read" then
        IsInGuild = function(...)
            if headerUpdates == 1 then displace() end
            return isInGuild(...)
        end
    end
    ChatFrameUtil.OpenChat = function(...)
        local edit = open(...)
        local write = edit.SetText
        draftEdit, headerUpdates = edit, 0
        function edit:SetText(text)
            write(self, text)
            if text ~= "" and phase == "write" then displace() end
        end
        function edit:UpdateHeader()
            headerUpdates = headerUpdates + 1
            if phase == "header" then displace() end
        end
        return edit
    end
    panel.prepare:OnClick()
    ChatFrameUtil.OpenChat, IsInGuild = open, isInGuild
    equal(headerUpdates, phase == "write" and 0 or 1)
    equal(activeChat.text, "Unrelated active draft")
    local previousText = draftEdit:GetText()
    guildMessage(previousText, "Player-mine")
    equal(panel.prepare.enabled, true)
    panel.skip:OnClick()
    activeChat = nil
    panel.prepare:OnClick()
    equal(activeChat, nil)
    guildMessage(previousText, "Player-mine")
    equal(panel.prepare.enabled, true)
    now = now + 10
    panel.prepare:OnClick()
    assert(activeChat and activeChat:GetText() == previousText)
    guildMessage(previousText, "Player-mine")
    equal(panel.prepare.enabled, false)
end

do
    local open = ChatFrameUtil.OpenChat
    local isInGuild = IsInGuild
    for index, phase in ipairs({ "focus", "channel", "text", "guild-read" }) do
        guild, guildClubID, activeChat = "Quick Greeting Header", 1000 + index, nil
        event("PLAYER_GUILD_UPDATE")
        local replacement = { text = "Unrelated active draft" }
        local headerUpdated
        IsInGuild = function(...)
            if phase == "guild-read" and headerUpdated then activeChat = replacement end
            return isInGuild(...)
        end
        ChatFrameUtil.OpenChat = function(...)
            local edit = open(...)
            function edit:UpdateHeader()
                if phase == "focus" then
                    activeChat = replacement
                elseif phase == "channel" then
                    self:SetChatType("SAY")
                elseif phase == "text" then
                    self:SetText("Player's own text")
                end
                headerUpdated = true
            end
            return edit
        end
        assert(not addon.DraftQuickGuildGreeting())
        if phase == "focus" or phase == "guild-read" then
            equal(activeChat, replacement)
        elseif phase == "channel" then
            equal(activeChat:GetChatType(), "SAY")
        else
            equal(activeChat:GetText(), "Player's own text")
        end
    end
    ChatFrameUtil.OpenChat, IsInGuild = open, isInGuild
end

for _, stage in ipairs({ "parent", "size" }) do
    local outer = { contentWidth = 720, contentHeight = 330 }
    local newer = { contentWidth = 930, contentHeight = 400 }
    panel.recruitment = false -- This fixture omits the optional navigation button.
    function panel:SetSize(width, height)
        self.fixtureWidth, self.fixtureHeight = width, height
        if stage == "size" and width == outer.contentWidth then assert(addon.OpenWelcome(newer)) end
    end
    function panel:SetParent(parent)
        self.fixtureParent = parent
        if stage == "parent" and parent == outer then assert(addon.OpenWelcome(newer)) end
    end
    assert(not addon.OpenWelcome(outer), "the superseded host cannot claim the welcome panel")
    equal(outer.welcome, nil)
    equal(newer.welcome, panel)
    equal(panel.fixtureParent, newer)
    equal(panel.fixtureWidth, newer.contentWidth)
    equal(panel.fixtureHeight, newer.contentHeight)
end

do
    local outer = { contentWidth = 761, contentHeight = 370 }
    local font, entered = addon.Localization.Font, false
    function panel.close:SetShown(shown) self.shown = shown end
    addon.Localization.Font = function(control, ...)
        if control == panel.title and not entered then
            entered = true
            assert(addon.OpenWelcome())
        end
        return font(control, ...)
    end
    assert(not addon.OpenWelcome(outer), "a font callback can move the welcome panel back to standalone")
    addon.Localization.Font = font
    assert(entered and not panel.workspace and not outer.welcome)
    assert(panel.close:IsShown(), "a superseded dock cannot hide the standalone close button")
end

do
    guild, guildClubID, activeChat = "Departed Guild", 1061, nil
    event("PLAYER_GUILD_UPDATE")
    event("CHAT_MSG_SYSTEM", "Игрок Twin-Stayer вступил в гильдию.")
    local regional = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function()
        RegionalUniqueNamesEnabled = regional
        guild, guildClubID = "New Greeting Guild", 1062
        event("PLAYER_GUILD_UPDATE")
        event("CHAT_MSG_SYSTEM", "Игрок Twin Stayer вступил в гильдию.")
        return true
    end
    event("CHAT_MSG_SYSTEM", "Игрок Twin-Stayer покинул гильдию.")
    assert(panel.prepare.enabled, "the former guild's leave cannot discard a newcomer in the current guild")
end

do
    guild, guildClubID = "Regional Greeting Guild", 1063
    event("PLAYER_GUILD_UPDATE")
    local regional, reads = RegionalUniqueNamesEnabled, 0
    local onJoin, reportedKey = addon.OnGuildJoin
    addon.OnGuildJoin = function(name, club, owner, key)
        equal(name, "Split-Alias")
        equal(owner, guild)
        reportedKey = key
    end
    RegionalUniqueNamesEnabled = function()
        reads = reads + 1
        return reads == 1
    end
    event("CHAT_MSG_SYSTEM", "Игрок Split-Alias вступил в гильдию.")
    RegionalUniqueNamesEnabled, addon.OnGuildJoin = regional, onJoin
    equal(reads, 1)
    equal(reportedKey, "split alias")
    assert(panel.status:GetText():find("Split Alias", 1, true), "the greeting label must use the same read as its identity")
end

do
    guild, guildClubID, memberName = "Rejoining Guild", 1064, "Returning Member"
    event("PLAYER_GUILD_UPDATE")
    local join = "Игрок Returning Member вступил в гильдию."
    event("CHAT_MSG_SYSTEM", join)
    panel.skip:OnClick()
    event("CHAT_MSG_SYSTEM", join)
    equal(panel.prepare.enabled, false)
    event("CHAT_MSG_SYSTEM", "Игрок Returning Member покинул гильдию.")
    event("CHAT_MSG_SYSTEM", join)
    assert(panel.prepare.enabled, "a confirmed departure ends suppression of a skipped welcome")
    panel.skip:OnClick()
    event("CLUB_MEMBER_ADDED", guildClubID, 42)
    event("CLUB_MEMBER_REMOVED", 1065, 42)
    event("CHAT_MSG_SYSTEM", join)
    equal(panel.prepare.enabled, false)
    event("CLUB_MEMBER_REMOVED", guildClubID, 42)
    event("CLUB_MEMBER_ADDED", guildClubID, 43)
    assert(panel.prepare.enabled, "a late member ID must link the departure to the previous join")
end

do
    guild, guildClubID, memberName = "Delayed event", 1066, nil
    event("PLAYER_GUILD_UPDATE")
    event("CHAT_MSG_SYSTEM", "Игрок Stale Name вступил в гильдию.")
    panel.skip:OnClick()
    event("CLUB_MEMBER_ADDED", guildClubID, 42)
    event("CHAT_MSG_SYSTEM", "Игрок Stale Name покинул гильдию.")
    memberName = "Stale Name"
    joined = nil
    timers[#timers]()
    assert(not panel.prepare.enabled and not joined, "a delayed lookup cannot revive a departed member")
    event("CLUB_MEMBER_ADDED", guildClubID, 42)
    assert(panel.prepare.enabled and joined == memberName)
end

do
    guild, guildClubID = "Nested departure", 1067
    event("PLAYER_GUILD_UPDATE")
    local saved = addon.OnGuildJoin
    addon.OnGuildJoin = function()
        event("CHAT_MSG_SYSTEM", "Игрок Vanished Member покинул гильдию.")
    end
    local join = "Игрок Vanished Member вступил в гильдию."
    event("CHAT_MSG_SYSTEM", join)
    assert(not panel.prepare.enabled, "a departure during join reporting must cancel the pending welcome")
    addon.OnGuildJoin = function()
        local prior = GetGuildInfo
        GetGuildInfo = function(...)
            GetGuildInfo = prior
            event("CHAT_MSG_SYSTEM", "Игрок Vanished Member покинул гильдию.")
            return prior(...)
        end
    end
    event("CHAT_MSG_SYSTEM", join)
    addon.OnGuildJoin = saved
    assert(not panel.prepare.enabled, "a departure during guild validation must cancel the pending welcome")
    event("CHAT_MSG_SYSTEM", join)
    assert(panel.prepare.enabled)
end

do
    guild, guildClubID, joined = "Join identity", 1068, nil
    event("PLAYER_GUILD_UPDATE")
    local readMember = C_Club.GetMemberInfo
    local info = { memberId = 42, isSelf = true, name = "Own Character" }
    C_Club.GetMemberInfo = function() return info end
    local count = #timers
    event("CLUB_MEMBER_ADDED", guildClubID, 42)
    assert(not panel.prepare.enabled and not joined, "the native self flag takes precedence over a different display name")
    equal(#timers, count)
    info = { memberId = 44, name = "Stale Member" }
    event("CLUB_MEMBER_ADDED", guildClubID, 43)
    assert(not panel.prepare.enabled and not joined, "a different member must not be welcomed or reported")
    equal(#timers, count + 1)
    info = { memberId = 43, isSelf = secret, name = "Unverified Member" }
    timers[#timers]()
    assert(not panel.prepare.enabled and not joined)
    equal(#timers, count + 2)
    info = { memberId = 43, name = "Correct Member" }
    timers[#timers]()
    assert(panel.prepare.enabled and joined == info.name)
    C_Club.GetMemberInfo = readMember
end

do
    guild, guildClubID, memberName = "One membership", 1069, "Twin-Stayer"
    event("PLAYER_GUILD_UPDATE")
    local original = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() return false end
    event("CLUB_MEMBER_ADDED", guildClubID, 74)
    RegionalUniqueNamesEnabled = original
    event("CLUB_MEMBER_ADDED", guildClubID, 74)
    event("CLUB_MEMBER_REMOVED", guildClubID, 74)
    assert(not panel.prepare.enabled, "one departure must clear the member even after an alias change")

    event("CLUB_MEMBER_ADDED", guildClubID, 74)
    panel.skip:OnClick()
    RegionalUniqueNamesEnabled = function() return false end
    event("CLUB_MEMBER_ADDED", guildClubID, 74)
    assert(not panel.prepare.enabled, "a different alias must not undo the skip for the same membership")
    event("CLUB_MEMBER_REMOVED", guildClubID, 74)
    event("CLUB_MEMBER_ADDED", guildClubID, 74)
    assert(panel.prepare.enabled, "a new membership can be welcomed again")
    RegionalUniqueNamesEnabled = original
end

do
    local original = RegionalUniqueNamesEnabled
    local join = "Игрок Twin Stayer вступил в гильдию."
    local leave = "Игрок Twin Stayer покинул гильдию."
    for index, skip in ipairs({ "before", "after", "none" }) do
        guild, guildClubID, memberName = "Aliases " .. index, 1070 + index, "Twin-Stayer"
        event("PLAYER_GUILD_UPDATE")
        RegionalUniqueNamesEnabled = function() return false end
        event("CLUB_MEMBER_ADDED", guildClubID, 74)
        if skip == "before" then panel.skip:OnClick() end
        RegionalUniqueNamesEnabled = original
        event("CLUB_MEMBER_ADDED", guildClubID, 74)
        if skip == "after" then panel.skip:OnClick() end
        event("CHAT_MSG_SYSTEM", join)
        if skip == "none" then
            equal(panel.status.text, "В очереди: 1. Следующий: Twin-Stayer")
        else
            assert(not panel.prepare.enabled, "system alias must respect skip")
        end
        event("CHAT_MSG_SYSTEM", leave)
        assert(not panel.prepare.enabled, "system departure can use the second alias")
        event("CLUB_MEMBER_ADDED", guildClubID, 74)
        assert(panel.prepare.enabled, "a departure ends skip suppression")
    end
    event("CLUB_MEMBER_ADDED", guildClubID, 75)
    event("CLUB_MEMBER_REMOVED", guildClubID, 75)
    assert(panel.prepare.enabled, "a second ID cannot replace the first membership")
    panel.skip:OnClick()
    event("CLUB_MEMBER_ADDED", guildClubID, 75)
    assert(panel.prepare.enabled, "a skipped ID cannot suppress another membership")
    event("CHAT_MSG_SYSTEM", leave)
    assert(panel.prepare.enabled, "a name-only departure cannot select between two matching IDs")
    now = now + 30
    event("CHAT_MSG_SYSTEM", leave)
    assert(not panel.prepare.enabled, "expired history cannot block an unambiguous departure")

    event("CLUB_MEMBER_ADDED", guildClubID, 76)
    local clock = GetTime
    GetTime = function()
        GetTime = clock
        event("CLUB_MEMBER_REMOVED", guildClubID, 76)
        return now
    end
    panel.skip:OnClick()
    event("CLUB_MEMBER_ADDED", guildClubID, 76)
    assert(panel.prepare.enabled, "departure while skipping must not suppress a new membership")
end

do
    local original = RegionalUniqueNamesEnabled
    local join = "Игрок Twin Stayer вступил в гильдию."
    for index, skip in ipairs({ "none", "known", "provisional", "both" }) do
        guild, guildClubID, memberName = "Provisional " .. index, 1080 + index, "Twin-Stayer"
        event("PLAYER_GUILD_UPDATE")
        if skip == "provisional" then
            event("CHAT_MSG_SYSTEM", join)
            panel.skip:OnClick()
        end
        RegionalUniqueNamesEnabled = function() return false end
        event("CLUB_MEMBER_ADDED", guildClubID, 88)
        if skip == "known" or skip == "both" then panel.skip:OnClick() end
        RegionalUniqueNamesEnabled = original
        event("CHAT_MSG_SYSTEM", join)
        if skip == "both" then panel.skip:OnClick() end
        event("CLUB_MEMBER_ADDED", guildClubID, 88)
        equal(panel.prepare.enabled, skip == "none", "linking a provisional alias preserves a skip")
        event("CLUB_MEMBER_REMOVED", guildClubID, 88)
        assert(not panel.prepare.enabled, "linking a provisional alias leaves no duplicate")
        event("CHAT_MSG_SYSTEM", join)
        assert(panel.prepare.enabled, "departure clears both aliases")
    end

    guild, guildClubID = "Independent memberships", 1085
    event("PLAYER_GUILD_UPDATE")
    RegionalUniqueNamesEnabled = function() return false end
    event("CLUB_MEMBER_ADDED", guildClubID, 88)
    RegionalUniqueNamesEnabled = original
    event("CLUB_MEMBER_ADDED", guildClubID, 89)
    event("CLUB_MEMBER_ADDED", guildClubID, 88)
    event("CLUB_MEMBER_REMOVED", guildClubID, 88)
    assert(panel.prepare.enabled, "the second spelling can belong to a different known ID")
    event("CLUB_MEMBER_REMOVED", guildClubID, 89)
    assert(not panel.prepare.enabled)
end

do
    local join = "Игрок Transient Member вступил в гильдию."
    local leave = "Игрок Transient Member покинул гильдию."
    for index, state in ipairs({ "waiting", "skipped", "pending", "different club" }) do
        guild, guildClubID, memberName = "Transient Guild", 1090 + index, nil
        local club, readName = guildClubID, GetGuildInfo
        event("PLAYER_GUILD_UPDATE")
        if state == "pending" then
            event("CLUB_MEMBER_ADDED", club, 51)
        else
            event("CHAT_MSG_SYSTEM", join)
            if state == "skipped" then panel.skip:OnClick() end
        end
        if state == "different club" then guildClubID = 1100 end
        GetGuildInfo = function() return nil end
        event("CHAT_MSG_SYSTEM", leave)
        GetGuildInfo, guildClubID = readName, club
        event("PLAYER_GUILD_UPDATE")
        if state == "pending" then
            memberName = "Transient Member"
            timers[#timers]()
        elseif state == "skipped" then
            event("CHAT_MSG_SYSTEM", join)
        end
        assert(panel.prepare.enabled == (state == "skipped" or state == "different club"),
            "departure with missing guild name and verified club: " .. state)
    end
end

for index, missingReads in ipairs({ 0, 1, 2 }) do
    guild, guildClubID, memberName = "Loading Guild", nil, nil
    local club, readName = 1100 + index, GetGuildInfo
    event("PLAYER_GUILD_UPDATE")
    local before = #timers
    event("CLUB_MEMBER_ADDED", club, 52)
    equal(#timers, before + 1)
    guildClubID = club
    GetGuildInfo = function()
        if missingReads == 0 then return guild end
        missingReads = missingReads - 1
    end
    event("CHAT_MSG_SYSTEM", "Игрок Transient Member покинул гильдию.")
    GetGuildInfo = readName
    memberName = "Transient Member"
    timers[before + 1]()
    assert(not panel.prepare.enabled, "the first valid club read can be the system departure")
end

io.write("GuildWelcomeForever: all integration assertions passed\n")
