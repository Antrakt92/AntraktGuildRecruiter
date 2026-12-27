local clock, combat = 100, false
local timerQueue, requests, callbackLog = {}, {}, {}
local listener, data, reportedTotal, route, nativeVisible
local sendError, sendBlocked, routeError
local secret = {}
local sortUpdate, nestedFilter

local function emit(event, ...)
    listener(nil, event, ...)
end

function issecretvalue(value) return value == secret end
function GetTime() return clock end
function InCombatLockdown() return combat end
function CreateFrame()
    return {
        RegisterEvent = function() end,
        SetScript = function(_, _, callback) listener = callback end,
    }
end

function hooksecurefunc(target, key, callback)
    local original = target[key]
    target[key] = function(...)
        original(...)
        callback(...)
    end
end

C_Timer = {
    After = function(delay, callback)
        timerQueue[#timerQueue + 1] = { time = clock + delay, callback = callback }
    end,
}

local function advance(seconds)
    local deadline = clock + seconds
    while true do
        table.sort(timerQueue, function(a, b) return a.time < b.time end)
        local timer = timerQueue[1]
        if not timer or timer.time > deadline then break end
        table.remove(timerQueue, 1)
        clock = timer.time
        timer.callback()
    end
    clock = deadline
end

Enum = { SocialWhoOrigin = { Social = 1, Chat = 2 } }
LFGWhoListFrame = { IsVisible = function() return nativeVisible end }
C_FriendList = {
    SendWho = function(filter, origin, filters)
        requests[#requests + 1] = { filter = filter, origin = origin, filters = filters }
        if nestedFilter then
            local competing = nestedFilter
            nestedFilter = nil
            C_FriendList.SendWho(competing, origin, filters)
        end
        if sendError then error("native function failed") end
        if sendBlocked then emit("ADDON_ACTION_FORBIDDEN", sendBlocked, "C_FriendList.SendWho()") end
    end,
    GetNumWhoResults = function() return #data, reportedTotal end,
    GetWhoInfo = function(index) return data[index] end,
    SetWhoToUi = function(value)
        if routeError then error("route was not applied") end
        route = value
    end,
    SortWho = function()
        if sortUpdate then emit("WHO_LIST_UPDATE") end
    end,
}

local addon = {}
assert(loadfile((arg[1]:gsub("WhoSearch%.lua$", "RecruitmentWindow.lua"))))("GuildWelcomeForever", addon)
assert(loadfile(assert(arg[1]):gsub("WhoSearch%.lua$", "Localization.lua")))("GuildWelcomeForever", addon)
assert(loadfile(assert(arg[1])))("GuildWelcomeForever", addon)
local search = addon.WhoSearch
local function callback(rows, reason, total)
    callbackLog[#callbackLog + 1] = { rows = rows, reason = reason, total = total }
end
local function player(name, guild, level, class, area)
    return { fullName = name, fullGuildName = guild, level = level, classStr = class or "Друид", area = area }
end
local function statusContains(text)
    assert(search:GetStatus():find(text, 1, true), search:GetStatus())
end

statusContains("ещё не запускался")
assert(search:CooldownRemaining() == 0)
assert(not search:Search("", callback))
assert(not search:Search("20-30\n", callback))
assert(not search:Search(secret, callback))
combat = true
assert(not search:Search("20-30", callback))
assert(#requests == 0)
combat = false
routeError = true
assert(not search:Search("20-30", callback))
assert(#requests == 0 and search:CooldownRemaining() == 0)
statusContains("не может направить")
routeError = false

assert(search:Search('20-30 z-"Штормград"', callback))
statusContains("SendWho вызван")
statusContains("включён на время запроса")
assert(search:CooldownRemaining() == 12)
assert(route and requests[1].origin == Enum.SocialWhoOrigin.Social)
assert(requests[1].filter == '20-30 z-"Штормград"')
assert(not search:Search("20-30", callback))
data, reportedTotal = { player("Старый ответ", "", 60) }, 1
emit("WHO_LIST_UPDATE")
assert(#callbackLog == 0)
statusContains("вне диапазона")
data = {
    player("Новый Игрок", "", 21),
    player("Новый Игрок", "", 21),
    player("Из Гильдии", "Guild", 23),
    player("Скрытое Присутствие", secret, 22),
    player(secret, "", 22),
    player("Некорректный Уровень", "", math.huge),
    player("Неизвестный Класс", "", 25, secret),
}
reportedTotal = 75
emit("WHO_LIST_UPDATE")
advance(0)
assert(#callbackLog == 1 and #callbackLog[1].rows == 6 and callbackLog[1].total == 75)
statusContains("получено 6 из 75")
assert(callbackLog[1].rows[1].name == "Новый Игрок" and callbackLog[1].rows[1].guild == "")
assert(callbackLog[1].rows[3].guild == "Guild" and callbackLog[1].rows[3].class == "Друид")
assert(callbackLog[1].rows[4].guild == nil)
assert(callbackLog[1].rows[5].name == "Некорректный Уровень" and callbackLog[1].rows[5].level == nil)
assert(callbackLog[1].rows[6].class == "")
-- A native pane opening on the same event takes precedence over our restoration.
C_FriendList.SetWhoToUi(true)
advance(0)
assert(route)
assert(not search:Search("20-30", callback))
advance(12)
assert(#callbackLog == 1)
assert(search:CooldownRemaining() == 0)

C_FriendList.SetWhoToUi(false)
assert(search:Search("20-30", callback))
C_FriendList.SendWho("30-40", Enum.SocialWhoOrigin.Chat)
assert(#callbackLog == 2 and callbackLog[2].reason and not callbackLog[2].rows)
statusContains("Другой поиск")
emit("WHO_LIST_UPDATE")
advance(0)
assert(route == false and #callbackLog == 2)
advance(12)

assert(search:Search("20-30", callback))
emit("ADDON_ACTION_BLOCKED", "OtherAddon", "C_FriendList.SendWho()")
C_FriendList.SetWhoToUi(false)
statusContains("сменило маршрут")
advance(8)
assert(#callbackLog == 3 and callbackLog[3].reason and not callbackLog[3].rows and route == false)
statusContains("за 8 сек.")
statusContains("изменился маршрут")
assert(search:CooldownRemaining() == 4)
advance(4)

sendBlocked = "OtherAddon"
local started, reason = search:Search("20-30", callback)
assert(not started and reason:find("Клиент заблокировал", 1, true) and #callbackLog == 3)
statusContains("Клиент заблокировал")
advance(12)
sendBlocked, sendError = false, true
assert(not search:Search("20-30", callback))
advance(12)
assert(route == false and #callbackLog == 3)

sendError = false
nativeVisible = true
assert(search:Search("20-30", callback))
assert(route == true)
data, reportedTotal = {}, 0
emit("WHO_LIST_UPDATE")
advance(0)
assert(#callbackLog == 4 and #callbackLog[4].rows == 0 and callbackLog[4].total == 0)
assert(route == false)
advance(12)

assert(search:Search("20-30", callback))
sortUpdate = true
C_FriendList.SortWho("name")
sortUpdate = false
advance(0)
assert(#callbackLog == 5 and callbackLog[5].reason and not callbackLog[5].rows)
data, reportedTotal = { player("Новый Игрок", "", 21) }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
Enum.GameRule = { IngameWhoListDisabled = 321 }
C_GameRules = { IsGameRuleActive = function(rule) return rule == 321 end }
local started, unavailable = search:Search("10-30", callback)
assert(not started and unavailable:find("отключил", 1, true))
assert(not search:OpenNative("10-30"))
C_GameRules = nil
advance(12)

local nativeSearchText, nativeFocus, nativeTab
local nativeFilters = { classIDs = {}, raceIDs = {}, uiMapIDs = {} }
LFGVanilla_ShowFrame = function(tab) nativeTab = tab end
LFGWhoListFrame = {
    IsVisible = function() return true end,
    EditBox = {
        SetText = function(_, text) nativeSearchText = text end,
        GetText = function() return nativeSearchText end,
        SetFocus = function() nativeFocus = true end,
    },
}
assert(not search:OpenNative(nil))
assert(not search:OpenNative("10-30\n"))
assert(search:Search("20-30", callback))
assert(not search:OpenNative("10-30") and nativeTab == nil)
advance(12)

assert(search:OpenNative("10-30"))
assert(nativeTab == 3 and nativeSearchText == "10-30" and nativeFocus)
statusContains("Нажми Search")
assert(not search:ImportLatest())
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())

C_FriendList.SendWho("10-30", Enum.SocialWhoOrigin.Social)
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
advance(12)

C_FriendList.SendWho("10-30", Enum.SocialWhoOrigin.Social, nativeFilters)
statusContains("запрос замечен")
local _, waiting = search:ImportLatest()
assert(waiting:find("Дождись ответа", 1, true))
data, reportedTotal = { player("Старый Ответ", "", 60) }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
data = { player("Новый Игрок", "", 21) }
local observedAt = clock
emit("WHO_LIST_UPDATE")
data = { player("Подменённый Игрок", "", 22) }
advance(17)
local imported, importError, importedTotal, _, importedAt, minimum, maximum = search:ImportLatest()
assert(not importError and #imported == 1 and imported[1].name == "Новый Игрок" and importedTotal == 1)
assert(importedAt == observedAt and importedAt < clock)
assert(minimum == 10 and maximum == 30)
statusContains("Можно импортировать")
advance(103)
assert(select(5, search:ImportLatest()) == observedAt)
advance(1)
assert(not search:ImportLatest())
statusContains("устарел")

C_FriendList.SendWho("10-30", Enum.SocialWhoOrigin.Social, nativeFilters)
C_FriendList.SendWho("10-30", Enum.SocialWhoOrigin.Chat)
statusContains("сменил список")
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
advance(12)

C_FriendList.SendWho("10-30", Enum.SocialWhoOrigin.Social, nativeFilters)
advance(9)
statusContains("не пришло событие WHO_LIST_UPDATE")
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
advance(12)

sendBlocked = "GuildWelcomeForever"
C_FriendList.SendWho("10-30", Enum.SocialWhoOrigin.Social, nativeFilters)
statusContains("заблокировал штатный Who")
assert(not search:ImportLatest())

advance(12)
sendBlocked = nil
local panelVisible, onPanelShow, onListHide, dismissed = false, nil, nil, 0
local function showPanel()
    if panelVisible then return end
    panelVisible = true
    C_FriendList.SetWhoToUi(true)
    if onPanelShow then onPanelShow() end
end
LFGParentFrame = {
    IsVisible = function() return panelVisible end,
    HookScript = function(_, event, fn)
        assert(event == "OnShow")
        onPanelShow = fn
    end,
}
LFGWhoListFrame.IsVisible = function() return panelVisible end
LFGWhoListFrame.HookScript = function(_, event, fn)
    assert(event == "OnHide")
    onListHide = fn
end
LFGWhoListFrame.UpdateWhoList = showPanel
LFGVanilla_ShowFrame = function() showPanel() end
HideUIPanel = function(panel)
    assert(panel == LFGParentFrame and panelVisible)
    dismissed = dismissed + 1
    panelVisible = false
    C_FriendList.SetWhoToUi(false)
    if onListHide then onListHide() end
end
data, reportedTotal = { player("Test Candidate", "", 21) }, 1

-- Both event listener orderings must close the window opened by our result.
for _, first in ipairs({ true, false }) do
    assert(search:Search("20-30", callback, true))
    if first then LFGWhoListFrame:UpdateWhoList() end
    emit("WHO_LIST_UPDATE")
    if not first then LFGWhoListFrame:UpdateWhoList() end
    assert(panelVisible)
    advance(0)
    assert(not panelVisible and not route)
    advance(12)
end
assert(dismissed == 2)
showPanel()
local before = #requests
assert(search:IsWindowOpen())
assert(not search:Search("20-30", callback, true))
assert(panelVisible and #requests == before)
panelVisible = false

assert(search:Search("20-30", callback, true))
showPanel() -- The player opened Group Finder independently while waiting.
advance(0)
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(panelVisible and dismissed == 2)
panelVisible = false
advance(12)

assert(search:Search("20-30", callback))
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(panelVisible and dismissed == 2)
panelVisible = false
advance(12)

assert(search:Search("20-30", callback, true))
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
C_FriendList.SendWho("30-40", Enum.SocialWhoOrigin.Chat)
advance(0)
assert(panelVisible and dismissed == 2)

HideUIPanel(LFGParentFrame)
advance(12)
local newZone, oldZone = '20-30 z-"New Zone"', '20-30 z-"Old Zone"'
local beforeMismatch = #callbackLog
assert(search:Search(oldZone, callback, true, "Old Zone"))
advance(12)
assert(#callbackLog == beforeMismatch + 1 and not callbackLog[#callbackLog].rows)
assert(search:Search(newZone, callback, true, "New Zone"))
local beforePopup = dismissed
data, reportedTotal = { player("Late old area", "", 21, nil, "Old Zone") }, 1
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
statusContains("из другой зоны")
assert(#callbackLog == beforeMismatch + 1)
assert(dismissed == beforePopup + 1 and not panelVisible and route)

data = {
    player("Same exact name", "", 21, nil, "New Zone"),
    player("Same exact name", "Existing Guild", secret, nil, secret),
    player("Unknown area", "", 21, nil, secret),
    player("Recognizable name", secret, secret, secret, "New Zone"),
}
reportedTotal = #data
emit("WHO_LIST_UPDATE")
LFGWhoListFrame:UpdateWhoList()
advance(0)
assert(#callbackLog == beforeMismatch + 2)
local recent = callbackLog[#callbackLog].rows
assert(#recent == 4 and recent[1].guild == "" and recent[2].guild == "Existing Guild" and recent[3].guild == nil)
assert(recent[2].level == nil)
assert(recent[4].name == "Recognizable name" and recent[4].guild == nil and recent[4].level == nil)
assert(not panelVisible and not route)
advance(12)

local hidePanel = HideUIPanel
HideUIPanel = function(panel)
    hidePanel(panel)
    C_FriendList.SendWho("21-25", Enum.SocialWhoOrigin.Chat)
end
local beforeInterruption = #callbackLog
assert(search:Search(newZone, callback, true, "New Zone"))
data, reportedTotal = { player("Late old area", "", 21, nil, "Old Zone") }, 1
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(#callbackLog == beforeInterruption + 1 and not callbackLog[#callbackLog].rows)
statusContains("Другой поиск")
assert(not route)
HideUIPanel = hidePanel
advance(12)
assert(not route)

-- A reply can open the native popup after combat starts and defer ownership cleanup.
assert(search:Search(newZone, callback, true, "New Zone"))
combat = true
data = { player("Combat reply", "", 21, nil, "New Zone") }
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(panelVisible and search:IsWindowOpen())
combat = false
emit("PLAYER_REGEN_ENABLED")
assert(not panelVisible and not route)
advance(12)

assert(search:Search(newZone, callback, true, "New Zone"))
combat = true
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
LFGVanilla_ShowFrame(3) -- The player now owns the already-visible popup.
combat = false
emit("PLAYER_REGEN_ENABLED")
assert(panelVisible and route)
HideUIPanel(LFGParentFrame)
advance(12)

assert(search:Search(newZone, callback, true, "New Zone"))
combat = true
data = { player("Late old area", "", 21, nil, "Old Zone") }
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(panelVisible)
combat = false
emit("PLAYER_REGEN_ENABLED")
assert(not panelVisible and route)
data = { player("Current result after combat", "", 21, nil, "New Zone") }
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(not panelVisible and not route and callbackLog[#callbackLog].rows[1].name == "Current result after combat")
advance(12)

assert(not search:Search(newZone, callback, true, secret))
assert(not search:OpenNative(newZone, " "))
assert(search:OpenNative(newZone, "New Zone"))
C_FriendList.SendWho(newZone, Enum.SocialWhoOrigin.Social, nativeFilters)
data, reportedTotal = { player("Before transition", "", 21, nil, "Old Zone") }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
data = { player("Current zone", "", 21, nil, "New Zone") }
emit("WHO_LIST_UPDATE")
advance(0)
local verified, _, verifiedTotal, verifiedZone, _, zoneMinimum, zoneMaximum = search:ImportLatest()
assert(#verified == 1 and verified[1].name == "Current zone" and verifiedTotal == 1 and verifiedZone == "New Zone")
assert(zoneMinimum == 20 and zoneMaximum == 30)
advance(12)

nativeSearchText = "20-30"
C_FriendList.SendWho("20-30", Enum.SocialWhoOrigin.Social, nativeFilters)
data = { player("Edited search", "", 21, nil, "Old Zone") }
emit("WHO_LIST_UPDATE")
advance(0)
local edited, _, _, editedZone = search:ImportLatest()
assert(#edited == 1 and edited[1].name == "Edited search" and editedZone == nil)
HideUIPanel(LFGParentFrame)
advance(12)

assert(search:Search("20-30", callback, true))
local manualDismissals = dismissed
LFGVanilla_ShowFrame(3)
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
advance(0)
assert(panelVisible and dismissed == manualDismissals, "manual open in the result frame cannot be dismissed")
HideUIPanel(LFGParentFrame)
advance(12)

for _, filter in ipairs({ "20-30", "25-30" }) do
    local beforeNested = #callbackLog
    nestedFilter = filter
    local sent, nestedReason = search:Search("20-30", callback, true)
    assert(not sent and nestedReason:find("Другой поиск", 1, true), "nested requests must not be attributed to the recruiter")
    emit("WHO_LIST_UPDATE")
    advance(12)
    assert(#callbackLog == beforeNested)
end

assert(search:Search("20-30", callback, true))
local beforeUnreadable = dismissed
local oldCounts = C_FriendList.GetNumWhoResults
C_FriendList.GetNumWhoResults = function() return secret, secret end
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
C_FriendList.GetNumWhoResults = oldCounts
advance(0)
assert(not panelVisible and dismissed == beforeUnreadable + 1 and not route)
assert(not callbackLog[#callbackLog].rows and callbackLog[#callbackLog].reason:find("не дал прочитать", 1, true))

local originalRoute = C_FriendList.SetWhoToUi
local function competeWhenRouting()
    C_FriendList.SetWhoToUi = function(value)
        originalRoute(value)
        if value then
            C_FriendList.SendWho("20-30 n-OnlyOne", Enum.SocialWhoOrigin.Chat)
        end
    end
end

advance(12)
competeWhenRouting()
local beforeRoutedRequests, beforeRoutedCallbacks = #requests, #callbackLog
local routed, routeReason = search:Search("20-30", callback, true)
assert(not routed and routeReason:find("Другой поиск", 1, true))
assert(#requests == beforeRoutedRequests + 1 and requests[#requests].filter == "20-30 n-OnlyOne")
emit("WHO_LIST_UPDATE")
advance(12)
assert(#callbackLog == beforeRoutedCallbacks and not route)
C_FriendList.SetWhoToUi = originalRoute

assert(search:Search(newZone, callback, true, "New Zone"))
data, reportedTotal = { player("Other area", "", 21, nil, "Old Zone") }, 1
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
competeWhenRouting()
advance(0)
assert(#callbackLog == beforeRoutedCallbacks + 1 and not callbackLog[#callbackLog].rows)
statusContains("Другой поиск")
assert(not route)
C_FriendList.SetWhoToUi = originalRoute
advance(12)
assert(not route)

for _, competingValue in ipairs({ false, true }) do
    originalRoute(false)
    C_FriendList.SetWhoToUi = function(value)
        originalRoute(value)
        if value then originalRoute(competingValue) end
    end
    local beforeContested = #requests
    local sent, reason = search:Search("20-30", callback, true)
    assert(not sent and reason:find("не может направить", 1, true))
    advance(0)
    assert(#requests == beforeContested and route == competingValue)
end
C_FriendList.SetWhoToUi = originalRoute
assert(search:Search("20-30", callback, true))
data, reportedTotal = { player("Preserve external route", "", 21) }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(route and callbackLog[#callbackLog].rows[1].name == "Preserve external route")

originalRoute(false)
advance(12)
local observedSend = C_FriendList.SendWho
C_FriendList.SendWho = function() end
local beforeUnobservedRequests, beforeUnobservedCallbacks = #requests, #callbackLog
assert(not search:Search("20-30", callback, true))
statusContains("Не удалось подтвердить отправку")
emit("WHO_LIST_UPDATE")
advance(0)
assert(#requests == beforeUnobservedRequests and #callbackLog == beforeUnobservedCallbacks and not route)
assert(search:CooldownRemaining() == 12, "the unobserved API call may have reached the client")
C_FriendList.SendWho = observedSend
advance(12)
assert(search:Search("20-30", callback, true))
emit("WHO_LIST_UPDATE")
advance(0)
assert(#callbackLog == beforeUnobservedCallbacks + 1 and not route)

advance(12)
assert(search:Search("20-30", callback, true))
C_FriendList.SetWhoToUi = function(value)
    if value then originalRoute(value) end
end
emit("WHO_LIST_UPDATE")
advance(0)
assert(route, "the temporary wrapper left routing on without notifying the observer")
C_FriendList.SetWhoToUi = originalRoute
advance(12)
assert(search:Search("20-30", callback, true))
emit("WHO_LIST_UPDATE")
advance(0)
assert(not route, "a new observed route setup releases the previous unverified route")

for _, filter in ipairs({ "20-30x", "30-20", "0-30", "20-61", "Player Name" }) do
    advance(12)
    assert(search:OpenNative(filter))
    C_FriendList.SendWho(filter, Enum.SocialWhoOrigin.Social, nativeFilters)
    data, reportedTotal = { player("Free search", "", 25) }, 1
    emit("WHO_LIST_UPDATE")
    advance(0)
    local rows, err, _, _, _, low, high = search:ImportLatest()
    assert(not err and #rows == 1 and low == nil and high == nil)
end

HideUIPanel(LFGParentFrame)
advance(12)
local startedAt, beforeTimeout = clock, #callbackLog
assert(search:Search(newZone, callback, true, "New Zone"))
clock = startedAt + 7.99
data, reportedTotal = { player("Wrong zone near timeout", "", 21, nil, "Old Zone") }, 1
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
assert(panelVisible)
clock = startedAt + 8.02
-- The next frame can dispatch the older timeout before the popup's deferred close.
local function dispatchFrame()
    local ready = timerQueue
    timerQueue = {}
    for _, timer in ipairs(ready) do
        if timer.time <= clock then timer.callback() else timerQueue[#timerQueue + 1] = timer end
    end
end
dispatchFrame()
assert(#callbackLog == beforeTimeout + 1 and not callbackLog[#callbackLog].rows)
assert(not panelVisible and not route, "the timed-out request must dispose of its own popup")
advance(12)

startedAt, beforeTimeout = clock, #callbackLog
assert(search:Search(newZone, callback, true, "New Zone"))
data, reportedTotal = { player("Match near timeout", "", 21, nil, "New Zone") }, 1
clock = startedAt + 7.99
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
clock = startedAt + 8.02
dispatchFrame()
assert(#callbackLog == beforeTimeout + 1 and callbackLog[#callbackLog].rows[1].name == "Match near timeout")
assert(not panelVisible and not route)

advance(12)
startedAt, beforeTimeout = clock, #callbackLog
assert(search:Search(newZone, callback, true, "New Zone"))
clock = startedAt + 7.99
emit("WHO_LIST_UPDATE")
C_FriendList.SendWho("20-30", Enum.SocialWhoOrigin.Chat)
clock = startedAt + 8.02
dispatchFrame()
assert(#callbackLog == beforeTimeout + 1 and not callbackLog[#callbackLog].rows)
statusContains("Другой поиск")

advance(12)
local edit = LFGWhoListFrame.EditBox
local setText = edit.SetText
edit.SetText = function(self, text)
    setText(self, text:sub(1, -2))
end
assert(not search:OpenNative(newZone, "New Zone"))
statusContains("Введи запрос")
edit.SetText = function(self, text)
    setText(self, text)
    C_FriendList.SendWho(text, Enum.SocialWhoOrigin.Social, nativeFilters)
end
assert(search:OpenNative(newZone, "New Zone"))
statusContains("запрос замечен")
data, reportedTotal = { player("Wrong reentrant zone", "", 21, nil, "Old Zone") }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
data = { player("Reentrant native match", "", 21, nil, "New Zone") }
emit("WHO_LIST_UPDATE")
advance(0)
local nativeMatch, _, _, nativeZone, _, nativeLow, nativeHigh = search:ImportLatest()
assert(nativeMatch[1].name == "Reentrant native match" and nativeZone == "New Zone")
assert(nativeLow == 20 and nativeHigh == 30)
edit.SetText = setText

HideUIPanel(LFGParentFrame)
advance(12)
local showNative = LFGVanilla_ShowFrame
LFGVanilla_ShowFrame = function(tab)
    showNative(tab)
    C_FriendList.SendWho(edit:GetText(), Enum.SocialWhoOrigin.Social, nativeFilters)
end
assert(edit:GetText() == newZone, "a previous native visit can leave the same filter in the edit box")
assert(search:OpenNative(newZone, "New Zone"))
LFGVanilla_ShowFrame = showNative
statusContains("запрос замечен")
data, reportedTotal = { player("Out-of-zone OnShow match", "", 21, nil, "Old Zone") }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())
data = { player("Same-scope OnShow match", "", 21, nil, "New Zone") }
emit("WHO_LIST_UPDATE")
advance(0)
local openedRows, _, _, openedZone = search:ImportLatest()
assert(openedRows[1].name == "Same-scope OnShow match" and openedZone == "New Zone")

HideUIPanel(LFGParentFrame)
advance(12)
edit:SetText("20-30 n-Previous")
LFGVanilla_ShowFrame = function(tab)
    showNative(tab)
    C_FriendList.SendWho(edit:GetText(), Enum.SocialWhoOrigin.Social, nativeFilters)
end
assert(search:OpenNative("20-30"))
LFGVanilla_ShowFrame = showNative
statusContains("отправил прежний запрос")
data = { player("Previous filter result", "", 21) }
emit("WHO_LIST_UPDATE")
advance(0)
assert(not search:ImportLatest())

advance(12)
edit:SetText("20-30 n-Manual")
C_FriendList.SendWho(edit:GetText(), Enum.SocialWhoOrigin.Social, nativeFilters)
data = { player("Intentional edit", "", 21) }
emit("WHO_LIST_UPDATE")
advance(0)
local manuallyEdited = search:ImportLatest()
assert(manuallyEdited[1].name == "Intentional edit")

local function recoverReadBeforeCommit()
    local readCount = C_FriendList.GetNumWhoResults
    C_FriendList.GetNumWhoResults = function() return secret, secret end
    emit("WHO_LIST_UPDATE")
    C_FriendList.GetNumWhoResults = readCount
    data, reportedTotal = { player("Recovered result", "", 21, nil, "New Zone") }, 1
    emit("WHO_LIST_UPDATE")
    data = { player("Later buffer", "", 21, nil, "New Zone") }
    emit("WHO_LIST_UPDATE")
    advance(0)
end

HideUIPanel(LFGParentFrame)
advance(12)
local beforeRecovery = #callbackLog
assert(search:Search(newZone, callback, true, "New Zone"))
recoverReadBeforeCommit()
assert(#callbackLog == beforeRecovery + 1 and callbackLog[#callbackLog].rows[1].name == "Recovered result")

advance(12)
assert(search:OpenNative(newZone, "New Zone"))
C_FriendList.SendWho(newZone, Enum.SocialWhoOrigin.Social, nativeFilters)
recoverReadBeforeCommit()
local recoveredNative, _, _, recoveredZone = search:ImportLatest()
assert(recoveredNative[1].name == "Recovered result" and recoveredZone == "New Zone")

local function updateDuringRead()
    reportedTotal = 2
    data = { player("Old first", "", 21, nil, "New Zone"), player("Old second", "", 22, nil, "New Zone") }
    local getInfo = C_FriendList.GetWhoInfo
    C_FriendList.GetWhoInfo = function(index)
        local row = getInfo(index)
        C_FriendList.GetWhoInfo = getInfo
        data = { player("New first", "", 21, nil, "New Zone"), player("New second", "", 22, nil, "New Zone") }
        emit("WHO_LIST_UPDATE")
        return row
    end
    emit("WHO_LIST_UPDATE")
    advance(0)
end

HideUIPanel(LFGParentFrame)
advance(12)
local beforeNestedUpdate = #callbackLog
assert(search:Search(newZone, callback, true, "New Zone"))
updateDuringRead()
assert(#callbackLog == beforeNestedUpdate + 1)
local directUpdate = callbackLog[#callbackLog].rows
assert(directUpdate[1].name == "New first" and directUpdate[2].name == "New second")

advance(12)
assert(search:OpenNative(newZone, "New Zone"))
C_FriendList.SendWho(newZone, Enum.SocialWhoOrigin.Social, nativeFilters)
updateDuringRead()
local nativeUpdate = search:ImportLatest()
assert(nativeUpdate[1].name == "New first" and nativeUpdate[2].name == "New second")

HideUIPanel(LFGParentFrame)
for _, count in ipairs({ 0, 1, 50 }) do
    advance(12)
    assert(search:Search(newZone, callback, true, "New Zone"))
    data, reportedTotal = {}, secret
    for index = 1, count do
        data[index] = player("Result " .. index, "", 21, nil, "New Zone")
    end
    emit("WHO_LIST_UPDATE")
    advance(0)
    local result = callbackLog[#callbackLog]
    if count < 50 then
        assert(not result.rows and result.reason:find("не дал прочитать", 1, true))
    else
        assert(#result.rows == 50 and result.total == 50, "a full page still proves the cap")
    end
end

advance(12)
assert(search:Search(newZone, callback, true, "New Zone"))
data, reportedTotal = {}, 0
emit("WHO_LIST_UPDATE")
advance(0)
local empty = callbackLog[#callbackLog]
assert(#empty.rows == 0 and empty.total == 0, "a verified empty result is still accepted")

advance(12)
local readClock = GetTime
local clockMaySend = false
C_FriendList.SetWhoToUi = function(value)
    originalRoute(value)
    if value then clockMaySend = true end
end
GetTime = function()
    if clockMaySend then
        clockMaySend = false
        C_FriendList.SendWho("20-30 n-Competing", Enum.SocialWhoOrigin.Chat)
    end
    return readClock()
end
local beforeClockQuery, beforeClockCallback = #requests, #callbackLog
assert(not search:Search("20-30", callback, true))
statusContains("прервал подготовку")
assert(#requests == beforeClockQuery + 1 and requests[#requests].filter == "20-30 n-Competing")
assert(#callbackLog == beforeClockCallback)
GetTime = readClock
C_FriendList.SetWhoToUi = originalRoute
advance(0)
assert(not route)

advance(12)
local beforeCombatSetup = #requests
C_FriendList.SetWhoToUi = function(value)
    originalRoute(value)
    if value then combat = true end
end
assert(not search:Search("20-30", callback, true))
statusContains("после боя")
assert(#requests == beforeCombatSetup)
C_FriendList.SetWhoToUi = originalRoute
combat = false
advance(0)
assert(not route)

local innerFilter = "25-30"
LFGVanilla_ShowFrame = function(tab)
    LFGVanilla_ShowFrame = showNative
    showNative(tab)
    assert(search:OpenNative(innerFilter, "Inner Zone"))
end
assert(not search:OpenNative("20-30", "Outer Zone"))
assert(edit:GetText() == innerFilter, "the superseded outer action cannot overwrite the new native filter")
statusContains("Нажми Search")
C_FriendList.SendWho(innerFilter, Enum.SocialWhoOrigin.Social, nativeFilters)
data, reportedTotal = { player("Inner scope result", "", 27, nil, "Inner Zone") }, 1
emit("WHO_LIST_UPDATE")
advance(0)
local innerRows, _, _, innerZone, _, innerLow, innerHigh = search:ImportLatest()
assert(innerRows[1].name == "Inner scope result" and innerZone == "Inner Zone")
assert(innerLow == 25 and innerHigh == 30)

advance(12)
local focus = edit.SetFocus
edit.SetFocus = function(self)
    edit.SetFocus = focus
    focus(self)
    assert(search:OpenNative(innerFilter, "Inner Zone"))
end
assert(not search:OpenNative("20-30", "Outer Zone"))
assert(edit:GetText() == innerFilter)
statusContains("Нажми Search")

local function competeOnClockRead()
    local getTime = GetTime
    GetTime = function()
        GetTime = getTime
        C_FriendList.SendWho("25-30 n-Competing", Enum.SocialWhoOrigin.Chat)
        return getTime()
    end
end

C_FriendList.SendWho(innerFilter, Enum.SocialWhoOrigin.Social, nativeFilters)
competeOnClockRead()
statusContains("сменил список")

advance(12)
C_FriendList.SendWho(innerFilter, Enum.SocialWhoOrigin.Social, nativeFilters)
data, reportedTotal = { player("Cached before competition", "", 27, nil, "Inner Zone") }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(search:ImportLatest())
competeOnClockRead()
local cleared, importReason = search:ImportLatest()
assert(not cleared and importReason:find("обнови список", 1, true))

local function assertNoCompetingNativeImport()
    C_FriendList.SendWho(innerFilter, Enum.SocialWhoOrigin.Social, nativeFilters)
    data, reportedTotal = { player("Competing request rows", "", 27, nil, "Inner Zone") }, 1
    emit("WHO_LIST_UPDATE")
    advance(0)
    assert(not search:ImportLatest(), "an older native query cannot take ownership after a competing send")
    assert(search:CooldownRemaining() == 12)
end

advance(12)
local readText = edit.GetText
edit.GetText = function(self)
    edit.GetText = readText
    C_FriendList.SendWho("25-30 n-Competing", Enum.SocialWhoOrigin.Chat)
    return readText(self)
end
assertNoCompetingNativeImport()

advance(12)
competeOnClockRead()
assertNoCompetingNativeImport()

local function takePanelDuringVisibilityCheck()
    local visible = LFGWhoListFrame.IsVisible
    LFGWhoListFrame.IsVisible = function(self)
        LFGWhoListFrame.IsVisible = visible
        LFGVanilla_ShowFrame(3)
        return visible(self)
    end
end

HideUIPanel(LFGParentFrame)
advance(12)
assert(search:Search(newZone, callback, true, "New Zone"))
data, reportedTotal = { player("Eligible with a manual panel", "", 21, nil, "New Zone") }, 1
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
takePanelDuringVisibilityCheck()
local beforeManualTakeover = dismissed
advance(0)
assert(panelVisible and dismissed == beforeManualTakeover)

HideUIPanel(LFGParentFrame)
advance(12)
assert(search:Search(newZone, callback, true, "New Zone"))
takePanelDuringVisibilityCheck()
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
beforeManualTakeover = dismissed
advance(0)
assert(panelVisible and dismissed == beforeManualTakeover, "a manual open during snapshot observation cancels ownership")

HideUIPanel(LFGParentFrame)
advance(12)
assert(search:Search(newZone, callback, true, "New Zone"))
data, reportedTotal = { player("Direct result before a new native search", "", 21, nil, "New Zone") }, 1
LFGWhoListFrame:UpdateWhoList()
emit("WHO_LIST_UPDATE")
local beforeDirect = #callbackLog
HideUIPanel = function(panel)
    HideUIPanel = hidePanel
    hidePanel(panel)
    LFGVanilla_ShowFrame(3)
    edit:SetText(innerFilter)
    C_FriendList.SendWho(innerFilter, Enum.SocialWhoOrigin.Social, nativeFilters)
end
advance(0)
assert(#callbackLog == beforeDirect + 1 and callbackLog[#callbackLog].rows)
statusContains("Запросы Who перекрылись")

HideUIPanel(LFGParentFrame)
advance(12)
local beforeWindowDuringPreparation = #requests
local readTime = GetTime
local clockReads = 0
GetTime = function()
    clockReads = clockReads + 1
    if clockReads == 2 then
        GetTime = readTime
        LFGVanilla_ShowFrame(3)
    end
    return readTime()
end
local started, windowError = search:Search(newZone, callback, true, "New Zone")
assert(not started and windowError:find("Закрой окно", 1, true))
advance(0)
assert(#requests == beforeWindowDuringPreparation and panelVisible and route)

HideUIPanel(LFGParentFrame)
advance(12)
local pausedAt = clock
assert(search:Search("20-30", callback))
clock = pausedAt + 13
dispatchFrame() -- A delayed frame times out the old query and defers releasing its route.
assert(route and search:CooldownRemaining() == 0)
assert(search:Search("20-30", callback))
dispatchFrame()
assert(route, "the delayed route release must not disable the replacement query")
data, reportedTotal = { player("Replacement after a long frame", "", 21) }, 1
emit("WHO_LIST_UPDATE")
advance(0)
assert(callbackLog[#callbackLog].rows[1].name == "Replacement after a long frame" and not route)

advance(12)
local previousShow, stockShown = LFGVanilla_ShowFrame, false
LFGVanilla_ShowFrame = nil
C_AddOns = { LoadAddOn = function(name)
    assert(name == "Blizzard_GroupFinder_VanillaStyle")
    LFGVanilla_ShowFrame = function(tab)
        stockShown = true
        return previousShow(tab)
    end
    assert(search:Search("20-30", callback)) -- A synchronous ADDON_LOADED listener.
end }
local opened = search:OpenNative("25-30")
assert(not opened and not stockShown, "the stock opener must yield to a direct search started during loading")
emit("WHO_LIST_UPDATE")
advance(0)
assert(callbackLog[#callbackLog].rows[1].name == "Replacement after a long frame" and not route)

advance(12)
LFGVanilla_ShowFrame = nil
C_AddOns.LoadAddOn = function()
    LFGVanilla_ShowFrame = previousShow
    assert(search:OpenNative(innerFilter, "Inner Zone"))
end
assert(not search:OpenNative(newZone, "New Zone"))
assert(panelVisible and edit:GetText() == innerFilter, "a nested opener must keep its own filter")

HideUIPanel(LFGParentFrame)
advance(12)
LFGVanilla_ShowFrame = function(tab)
    previousShow(tab)
    assert(search:Search("20-30", callback))
end
assert(not search:OpenNative(newZone, "New Zone"), "a direct search started by OnShow owns the request")
assert(edit:GetText() == innerFilter, "a superseded opener must leave the stock filter alone")
LFGVanilla_ShowFrame = previousShow
local beforeShowResult = #callbackLog
emit("WHO_LIST_UPDATE")
advance(0)
assert(#callbackLog == beforeShowResult + 1 and callbackLog[#callbackLog].rows[1].name == "Replacement after a long frame")
assert(route, "the visible stock window still owns routing")

HideUIPanel(LFGParentFrame)
advance(12)
LFGVanilla_ShowFrame = function(tab)
    previousShow(tab)
    sendBlocked = "GuildWelcomeForever"
    assert(not search:Search("20-30", callback))
    sendBlocked = nil
end
assert(search:OpenNative(newZone, "New Zone"), "a blocked direct query must leave the stock fallback available")
assert(edit:GetText() == newZone and route)
LFGVanilla_ShowFrame = previousShow

HideUIPanel(LFGParentFrame)
advance(12)
local received, observed = clock, nil
assert(search:Search("20-30", function(rows, reason, total, observedAt)
    assert(rows and not reason and total == 1)
    observed = observedAt
end))
emit("WHO_LIST_UPDATE")
clock = received + 301
dispatchFrame()
assert(observed == received, "the direct callback must keep the snapshot time across a delayed frame")
dispatchFrame()
assert(not route)
do
    local show, load, setText, focus = LFGVanilla_ShowFrame, C_AddOns.LoadAddOn, edit.SetText, edit.SetFocus
    local originalCombatRead = InCombatLockdown
    local calls = 0
    edit.SetFocus = function() calls = calls + 1 end
    advance(12)
    LFGVanilla_ShowFrame = nil
    C_AddOns.LoadAddOn = function()
        combat = true
        LFGVanilla_ShowFrame = function(tab)
            calls = calls + 1
            return show(tab)
        end
    end
    assert(not search:OpenNative("20-30"))
    assert(calls == 0, "an addon loading callback must not open stock Who after combat starts")
    statusContains("после боя")

    combat, C_AddOns.LoadAddOn = false, load
    local oldFilter = edit:GetText()
    LFGVanilla_ShowFrame = function(tab)
        show(tab)
        combat = true
    end
    assert(not search:OpenNative("20-30"))
    assert(edit:GetText() == oldFilter and calls == 0, "entering combat on show must leave the edit box alone")

    combat, LFGVanilla_ShowFrame = false, show
    edit.SetText = function(self, value)
        setText(self, value)
        combat = true
    end
    assert(not search:OpenNative("20-30"))
    assert(edit:GetText() == "20-30" and calls == 0, "entering combat while changing the filter must not focus the edit box")

    combat, edit.SetText = false, setText
    edit.SetFocus = function()
        combat = true
    end
    assert(not search:OpenNative("20-30"), "a focus callback that enters combat must abort the native preparation")
    statusContains("после боя")

    combat, edit.SetFocus = false, focus
    InCombatLockdown = function() return secret end
    assert(not search:OpenNative("20-30"))
    assert(not search:Search("20-30", callback), "an unreadable combat state cannot authorize a query")
    InCombatLockdown = originalCombatRead
    assert(search:OpenNative("20-30"), "native Who remains available when combat ends")
end
do
    HideUIPanel(LFGParentFrame)
    advance(12)
    local originalVisible = LFGParentFrame.IsVisible
    local reads, before = 0, #requests
    LFGParentFrame.IsVisible = function(...)
        reads = reads + 1
        if reads == 2 then combat = true end
        return originalVisible(...)
    end
    assert(not search:Search("20-30", callback, true))
    advance(0)
    assert(reads == 2 and #requests == before and not route,
        "combat starting during the final stock window check must prevent /who and release its route")
    statusContains("после боя")
    combat, LFGParentFrame.IsVisible = false, originalVisible
    assert(search:Search("20-30", callback, true) and #requests == before + 1,
        "the aborted request must leave background search available after combat")
end
do
    data, reportedTotal = { player("Last result before classic Who", "", 25) }, 1
    emit("WHO_LIST_UPDATE")
    advance(0)
    advance(13)
    local before = #requests
    WhoFrame = { IsVisible = function() return true end }
    assert(search:IsWindowOpen(), "a visible classic Who panel occupies the shared result buffer")
    assert(not search:Search("20-30", callback, true))
    assert(#requests == before, "background recruitment must not overwrite the visible native Who panel")
    for _, unavailable in ipairs({ function() return secret end, function() error("visibility unavailable") end }) do
        WhoFrame.IsVisible = unavailable
        assert(search:IsWindowOpen(), "unknown visibility must not authorize use of the shared result buffer")
        assert(not search:Search("20-30", callback, true) and #requests == before)
        local reads = 0
        WhoFrame.IsVisible = function()
            reads = reads + 1
            if reads == 2 then return unavailable() end
            return false
        end
        assert(not search:Search("20-30", callback, true))
        advance(0)
        assert(reads == 2 and #requests == before and not route,
            "a failed final visibility check must release the route without dispatch")
    end
    WhoFrame.IsVisible = function() return false end
    assert(search:Search("20-30", callback, true) and #requests == before + 1)
    WhoFrame = nil
end
print("WhoSearch: all integration assertions passed")
