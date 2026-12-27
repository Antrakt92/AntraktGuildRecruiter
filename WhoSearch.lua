local addonName, addon = ...
local L = addon.Localization.Text
local who = {}
addon.WhoSearch = who

local friends = C_FriendList
local isSecret = issecretvalue or function() return false end
local responseTimeout = 8
local queryCooldown = 12
local importLifetime = 120
local maxResults = 50
local pending, lastQueryTime
local queryGeneration = 0
local nativeRequest, latestNativeResults, nativeBlockedAt
local preparedNative
local routeOwner, lastRouteValue
local invoking, routeWrite
local observedWhoPanel, deferredPanelRequest
local panelGeneration = 0
local status = "Поиск Who ещё не запускался."

local function readable(value, kind)
    return not isSecret(value) and type(value) == kind
end

local function integer(value, minimum)
    return readable(value, "number") and value >= minimum and value < math.huge and value % 1 == 0
end

local inCombat = addon.RecruitmentWindow.InCombat

local function nativeSearchUnavailable()
    local rule = Enum and Enum.GameRule and Enum.GameRule.IngameWhoListDisabled
    if rule and C_GameRules and C_GameRules.IsGameRuleActive and C_GameRules.IsGameRuleActive(rule) then
        return "Режим игры отключил список Who."
    end
    if Kiosk and Kiosk.IsEnabled and Kiosk.IsEnabled() then
        return "Список Who недоступен в режиме киоска."
    end
end

local function validFilter(filter)
    return readable(filter, "string") and #filter <= 255 and filter:find("%S") and not filter:find("%c")
end

local function validZone(zone)
    if isSecret(zone) then return false end
    return zone == nil or (type(zone) == "string" and zone:find("%S") and not zone:find("%c"))
end

local function localized(message)
    if type(message) == "function" then return message() end
    return L(message)
end

local function reject(reason)
    status = reason
    return nil, localized(reason)
end

local function remaining(seconds)
    if not lastQueryTime then return 0 end
    return math.max(0, math.ceil(seconds - (GetTime() - lastQueryTime)))
end

function who:CooldownRemaining()
    return remaining(queryCooldown)
end

local function nativeTimeout(request)
    return request.mismatched == "zone" and L("Штатный Who вернул игроков из другой зоны.")
        or request.mismatched and L("Штатный Who вернул игроков вне диапазона.")
        or (L("Штатный Who: за %d сек. не пришло событие WHO_LIST_UPDATE.")):format(responseTimeout)
end

function who:GetStatus()
    local now = (nativeRequest or latestNativeResults) and GetTime()
    if nativeRequest and not nativeRequest.queuedResult and now > nativeRequest.expires then
        return nativeTimeout(nativeRequest)
    end
    if latestNativeResults and now - latestNativeResults.at > importLifetime then
        return L("Результат штатного Who устарел. Обнови список.")
    end
    return localized(status)
end

local function queryContext(filter, expectedZone)
    local minimum, maximum = filter:match("^%s*(%d+)%-(%d+)%f[%s%z]")
    minimum, maximum = tonumber(minimum), tonumber(maximum)
    if not integer(minimum, 1) or not integer(maximum, minimum) or maximum > 60 then
        minimum, maximum = nil, nil
    end
    return { minimum = minimum, maximum = maximum, zone = expectedZone }
end

local function socialOrigin()
    return Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social
end

local function isVisible(frame)
    if not frame then return false end
    local ok, visible = pcall(frame.IsVisible, frame)
    if ok and readable(visible, "boolean") then return visible end
    return nil
end

function who:IsWindowOpen()
    -- Background search can claim the shared buffer only when all panes are known to be closed.
    return isVisible(LFGParentFrame) ~= false or isVisible(LFGWhoListFrame) ~= false or isVisible(WhoFrame) ~= false
end

local function watchBackgroundPanel(request)
    local list, panel = LFGWhoListFrame, LFGParentFrame
    if not list or not panel or not hooksecurefunc or not panel.HookScript
        or type(list.UpdateWhoList) ~= "function" then return end
    if not observedWhoPanel then
        local ok = pcall(hooksecurefunc, list, "UpdateWhoList", function()
            local current = pending
            local opening = current and current.openingPanel
            if opening and current.backgroundPanel == panel and isVisible(list)
                and pending == current and current.openingPanel == opening then
                current.openedPanel = panel
                current.openedGeneration = panelGeneration
                current.openingPanel = nil
            end
        end)
        if not ok then return end
        panel:HookScript("OnShow", function()
            local current = pending
            if not current or current.backgroundPanel ~= panel then return end
            -- Pair the new visibility with Blizzard's own result handler in this frame.
            local opening = {}
            current.openingPanel = opening
            C_Timer.After(0, function()
                if current.openingPanel == opening then current.openingPanel = nil end
            end)
        end)
        local function invalidatePanelOwnership()
            panelGeneration = panelGeneration + 1
            deferredPanelRequest = nil
            local current = pending
            if current and current.backgroundPanel == panel then
                current.openingPanel, current.openedPanel = nil, nil
            end
        end
        if list.HookScript then
            list:HookScript("OnHide", invalidatePanelOwnership)
        end
        -- Manual opens use this path. The result handler calls ShowUIPanel directly.
        if type(LFGVanilla_ShowFrame) == "function" then
            pcall(hooksecurefunc, _G, "LFGVanilla_ShowFrame", invalidatePanelOwnership)
        end
        observedWhoPanel = list
    end
    if observedWhoPanel == list then request.backgroundPanel = panel end
end

local function isNativeSearch(filter, origin, filters)
    local expectedOrigin = socialOrigin()
    if not expectedOrigin or not readable(origin, "number") or origin ~= expectedOrigin
        or not readable(filters, "table") or not validFilter(filter) then
        return false
    end
    local frame = LFGWhoListFrame
    if not isVisible(frame) or not frame.EditBox then return false end
    local ok, text = pcall(frame.EditBox.GetText, frame.EditBox)
    return ok and readable(text, "string") and text == filter
end

local function setRoute(value)
    local write = { value = value }
    routeWrite = write
    local ok = pcall(friends.SetWhoToUi, value)
    routeWrite = nil
    -- Nested post-hooks can be observed before or after the outer call.
    if write.mixed or not write.observed then lastRouteValue = nil end
    return ok and write.observed and not write.contested
end

local function releaseRoute(request)
    if routeOwner ~= request then return end
    -- The Blizzard Who panel may claim routing during this same event dispatch.
    C_Timer.After(0, function()
        if routeOwner == request then
            routeOwner = nil
            setRoute(false)
        end
    end)
end

local function hideBackgroundPanel(request)
    local panel = request.openedPanel
    request.openedPanel = nil
    if not panel or panel ~= LFGParentFrame
        or not isVisible(LFGWhoListFrame) or type(HideUIPanel) ~= "function" then return end
    local combat = inCombat()
    -- The player can claim the window during the visibility or combat check.
    if request.openedGeneration ~= panelGeneration then return end
    if combat then
        deferredPanelRequest = request
        request.openedPanel = panel
        return
    end
    return pcall(HideUIPanel, panel) and isVisible(panel) == false
end

local function describeMismatch(request, isNative)
    local mismatch = request.mismatched == "zone" and "из другой зоны" or "вне диапазона"
    return function()
        return L(isNative and "Штатный Who" or "Прямой Who") .. L(": получен список ")
            .. L(mismatch) .. L(", жду подходящий ответ.")
    end
end

local function closeMismatchedPanel(request)
    if pending ~= request or not hideBackgroundPanel(request) then return end
    -- Window hooks can send another query during HideUIPanel.
    if pending ~= request then return end
    -- Closing our own background popup can switch off Who routing
    -- before the expected reply arrives.
    if request.startedRoute and lastRouteValue == false then
        routeOwner = request
        if setRoute(true) then
            request.routeChanged = nil
        elseif routeOwner == request then
            routeOwner = nil
        end
    end
    if pending ~= request then return end
    status = describeMismatch(request, false)
end

local function finish(request, rows, reason, total, closePanel, observedAt)
    if pending ~= request then return end
    pending = nil
    if rows then
        local count = #rows
        status = function() return L("Прямой Who: получено %d из %d."):format(count, total) end
    else
        status = reason
    end
    releaseRoute(request)
    if closePanel then hideBackgroundPanel(request) end
    request.callback(rows, localized(reason), total, observedAt)
end

local function abort(request, reason)
    if invoking == request then
        request.failure = reason
    else
        finish(request, nil, reason)
    end
end

local function clearNativeResults()
    nativeRequest, latestNativeResults = nil, nil
end

local canObserveQueries = false
local canObserveRoute = false
if friends and hooksecurefunc then
    if type(friends.SendWho) == "function" then
        canObserveQueries = pcall(hooksecurefunc, friends, "SendWho", function(filter, origin, filters)
            queryGeneration = queryGeneration + 1
            local generation, previousQueryTime = queryGeneration, lastQueryTime
            local now = GetTime()
            if generation ~= queryGeneration then
                clearNativeResults()
                deferredPanelRequest = nil
                if pending then
                    abort(pending, "Другой поиск /who прервал запрос. Повтори поиск после паузы.")
                else
                    status = "Запросы Who перекрылись. Подожди и повтори штатный поиск."
                end
                return
            end
            lastQueryTime = now
            if invoking and not invoking.observed and readable(filter, "string") and filter == invoking.filter
                and not isSecret(origin) and origin == invoking.origin and not isSecret(filters) and filters == nil then
                invoking.observed = true
                return
            end

            local hadNativeSearch = nativeRequest or latestNativeResults
            clearNativeResults()
            deferredPanelRequest = nil
            if pending then
                abort(pending, "Другой поиск /who прервал запрос. Повтори поиск после паузы.")
                return
            end
            -- The result event has no query ID. Two closely spaced sends could
            -- answer out of order, even when both used the same level range.
            local native = isNativeSearch(filter, origin, filters)
            if generation ~= queryGeneration then return end
            if native then
                if nativeBlockedAt == now then return end
                if preparedNative and preparedNative.active and preparedNative.filter ~= filter then
                    status = "Штатный Who отправил прежний запрос. Подожди и повтори поиск."
                    return
                end
                if previousQueryTime and now - previousQueryTime < responseTimeout then
                    status = "Запросы Who перекрылись. Подожди и повтори штатный поиск."
                    return
                end
                local expectedZone = preparedNative and preparedNative.filter == filter and preparedNative.zone
                nativeRequest = queryContext(filter, expectedZone or nil)
                nativeRequest.expires = now + responseTimeout
                status = "Штатный Who: запрос замечен, жду WHO_LIST_UPDATE."
            elseif hadNativeSearch then
                status = "Другой запрос /who сменил список. Повтори штатный поиск."
            end
        end)
    end

    if type(friends.SetWhoToUi) == "function" then
        canObserveRoute = pcall(hooksecurefunc, friends, "SetWhoToUi", function(value)
            if readable(value, "boolean") then lastRouteValue = value else lastRouteValue = nil end
            if routeWrite then
                if lastRouteValue ~= routeWrite.value then
                    routeWrite.mixed = true
                elseif not routeWrite.observed then
                    routeWrite.observed = true
                    return
                end
                routeWrite.contested = true
            end
            routeOwner = nil
            if pending and not lastRouteValue then
                pending.routeChanged = true
                status = "Прямой Who: окно сменило маршрут результатов, жду ответ."
            end
        end)
    end

    if type(friends.SortWho) == "function" then
        pcall(hooksecurefunc, friends, "SortWho", function()
            if nativeRequest then status = "Сортировка прервала ожидание штатного Who. Повтори поиск." end
            nativeRequest = nil
            deferredPanelRequest = nil
            if pending then abort(pending, "Список /who изменился при сортировке. Повтори поиск.") end
        end)
    end
end

local function resultsSupported()
    return canObserveQueries and type(friends.GetNumWhoResults) == "function" and type(friends.GetWhoInfo) == "function"
end

local function routeResults(request)
    if lastRouteValue == true then
        -- A request can finish in a delayed frame after its cooldown has elapsed.
        -- Keep an addon-owned route until its replacement also finishes.
        if routeOwner then routeOwner = request end
        return "маршрут Who уже включён"
    end
    if lastRouteValue == nil and (isVisible(LFGWhoListFrame) or isVisible(WhoFrame)) then return "штатное окно Who" end
    if canObserveRoute and setRoute(true) then
        routeOwner = request
        return "маршрут Who включён на время запроса"
    end
end

local function snapshots(request)
    local ok, count, total = pcall(friends.GetNumWhoResults)
    local totalReadable = ok and integer(total, 0)
    if not ok or not integer(count, 0) or (not totalReadable and count < maxResults) then
        return nil, "Клиент не дал прочитать результаты /who."
    end
    -- A full page establishes the cap even if the total cannot be read.
    total = totalReadable and math.max(total, count) or count
    local rows = {}
    for index = 1, math.min(count, maxResults) do
        local read, info = pcall(friends.GetWhoInfo, index)
        if read and readable(info, "table") then
            local name, guild, level, class, area = info.fullName, info.fullGuildName, info.level, info.classStr, info.area
            local hasLevel = integer(level, 1)
            -- A mismatched range can be a late response from another query.
            -- Wait for a matching result instead of attributing part of this one.
            if request.minimum and hasLevel and (level < request.minimum or level > request.maximum) then
                return nil, nil, nil, "level"
            end
            local hasArea = readable(area, "string") and area:find("%S")
            if request.zone and hasArea and area ~= request.zone then
                return nil, nil, nil, "zone"
            end
            local readableGuild = readable(guild, "string")
            local hasGuild = readableGuild and guild:find("%S")
            if readable(name, "string") and name ~= "" then
                -- Keep each readable identity. A later alias can reveal a guild, and
                -- unknown fields must revoke any earlier guildless candidate.
                rows[#rows + 1] = {
                    name = name, level = hasLevel and level or nil,
                    guild = (hasGuild or not request.zone or hasArea) and readableGuild and guild or nil,
                    class = readable(class, "string") and class or "",
                    classFile = readable(info.filename, "string") and info.filename or nil,
                }
            end
        end
    end
    return rows, nil, total
end

local events = CreateFrame("Frame")
events:RegisterEvent("WHO_LIST_UPDATE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, blockedAddon, operation)
    local request = pending
    if event == "PLAYER_REGEN_ENABLED" then
        local deferred = deferredPanelRequest
        deferredPanelRequest = nil
        if deferred == nil then return end
        if pending == deferred then
            closeMismatchedPanel(deferred)
        else
            hideBackgroundPanel(deferred)
        end
    elseif event == "WHO_LIST_UPDATE" then
        local isNative = not request
        request = request or nativeRequest
        if not request then return end
        local queued = request.queuedResult
        if queued and queued.rows then return end
        local read = {}
        request.read = read
        local now = GetTime()
        if now > request.expires then return end
        local rows, reason, total, mismatch = snapshots(request)
        -- Reading the shared client buffer can dispatch another update.
        if request.read ~= read or (pending or nativeRequest) ~= request then return end
        -- A readable response can recover a temporary read failure in the same frame.
        if queued and not rows then return end
        if mismatch then
            request.mismatched = mismatch
            status = describeMismatch(request, isNative)
            if not isNative and request.backgroundPanel then
                C_Timer.After(0, function()
                    closeMismatchedPanel(request)
                end)
            end
            return
        end
        -- SortWho may emit before its post-hook runs. Capture the buffer now,
        -- but wait one frame for a competing send or sort to invalidate it.
        request.queuedResult = { rows = rows, reason = reason, total = total, at = now }
        if queued then return end
        C_Timer.After(0, function()
            local result = request.queuedResult
            if not isNative then
                finish(request, result.rows, result.reason, result.total, true, result.at)
            elseif nativeRequest == request then
                nativeRequest = nil
                if result.rows then
                    latestNativeResults = {
                        rows = result.rows, total = result.total, at = result.at, zone = request.zone,
                        minimum = request.minimum, maximum = request.maximum,
                    }
                    local count, total = #result.rows, result.total
                    status = function()
                        return L("Штатный Who: получено %d из %d. Можно импортировать."):format(count, total)
                    end
                else
                    status = result.reason
                end
            end
        end)
    elseif readable(operation, "string") and operation:find("SendWho", 1, true) then
        local ownBlock = readable(blockedAddon, "string") and blockedAddon == addonName
        if request and (ownBlock or invoking == request) then
            abort(request, "Клиент заблокировал /who. Попробуй «Открыть Who».")
        elseif ownBlock and isVisible(LFGWhoListFrame) then
            nativeBlockedAt = GetTime()
            clearNativeResults()
            status = "Клиент заблокировал штатный Who. Проверь, работает ли его поиск без других аддонов."
        end
    end
end)

function who:ImportLatest()
    local now = (nativeRequest or latestNativeResults) and GetTime()
    if pending then return nil, L("Дождись окончания текущего /who.") end
    if nativeRequest then
        if not nativeRequest.queuedResult and now > nativeRequest.expires then
            return nil, nativeTimeout(nativeRequest)
        end
        return nil, L("Дождись ответа штатного Who.")
    end
    if not latestNativeResults or now - latestNativeResults.at > importLifetime then
        return nil, L("Сначала обнови список в штатной вкладке Who, затем нажми «Импорт Who».")
    end
    local result = latestNativeResults
    return result.rows, nil, result.total, result.zone, result.at, result.minimum, result.maximum
end

local function checkNativePreparation(search, preparation)
    -- The combat read can reenter the search. Check ownership before clearing it.
    local enteredCombat = inCombat()
    if preparedNative ~= preparation then return nil, search:GetStatus() end
    if enteredCombat then
        preparedNative = nil
        return reject("Открой штатный Who после боя.")
    end
    return true
end

function who:OpenNative(filter, expectedZone)
    if not validFilter(filter) or not validZone(expectedZone) then return reject("Некорректный запрос /who.") end
    if pending then return nil, L("Дождись окончания текущего /who.") end
    local generation, previousPreparation = queryGeneration, preparedNative
    if inCombat() then return reject("Открой штатный Who после боя.") end
    local unavailable = nativeSearchUnavailable()
    if unavailable then return reject(unavailable) end
    if not resultsSupported() then return reject("В этом клиенте недоступен импорт из штатного Who.") end
    local wait = remaining(responseTimeout)
    if wait > 0 then
        return nil, (L("Подожди %d сек. перед новым поиском Who.")):format(wait)
    end
    if not LFGVanilla_ShowFrame and C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
    end
    -- Loading the stock addon can run other search handlers synchronously.
    local enteredCombat = inCombat()
    if pending then return nil, L("Дождись окончания текущего /who.") end
    if generation ~= queryGeneration or previousPreparation ~= preparedNative then return nil, self:GetStatus() end
    if enteredCombat then return reject("Открой штатный Who после боя.") end
    if not LFGVanilla_ShowFrame or not LFGWhoListFrame or not LFGWhoListFrame.EditBox then
        return reject("Открой вкладку Who вручную, обнови список и нажми «Импорт Who».")
    end
    local preparation = { filter = filter, zone = expectedZone, active = true }
    clearNativeResults()
    preparedNative = preparation
    local ok, visible = pcall(function()
        LFGVanilla_ShowFrame(3)
        return isVisible(LFGWhoListFrame)
    end)
    local current, reason = checkNativePreparation(self, preparation)
    if not current then return nil, reason end
    if not ok or not visible then
        clearNativeResults()
        preparedNative = nil
        return reject("Не удалось показать вкладку Who. Открой её вручную.")
    end
    local edit = LFGWhoListFrame.EditBox
    local filled, text = pcall(function()
        edit:SetText(filter)
        return edit:GetText()
    end)
    current, reason = checkNativePreparation(self, preparation)
    if not current then return nil, reason end
    if not filled or not readable(text, "string") or text ~= filter then
        preparation.active = nil
        return reject("Штатный Who открыт. Введи запрос в его поле поиска вручную.")
    end
    pcall(edit.SetFocus, edit)
    current, reason = checkNativePreparation(self, preparation)
    if not current then return nil, reason end
    preparation.active = nil
    if generation == queryGeneration then
        status = "Штатный Who открыт. Нажми Search или Enter в его окне."
    end
    return true
end

function who:Search(filter, callback, background, expectedZone)
    if not validFilter(filter) or type(callback) ~= "function" or not validZone(expectedZone) then
        return reject("Некорректный запрос /who.")
    end
    if not resultsSupported() then
        return reject("Поиск /who недоступен в этом клиенте.")
    end
    if inCombat() then return reject("Повтори поиск /who после боя.") end
    local unavailable = nativeSearchUnavailable()
    if unavailable then return reject(unavailable) end
    if pending or routeWrite then return nil, L("Поиск /who уже идёт.") end
    if background and self:IsWindowOpen() then return nil, L("Закрой окно поиска группы.") end

    local wait = self:CooldownRemaining()
    if wait > 0 then
        return nil, (L("До следующего /who: %d сек.")):format(wait)
    end

    local request = queryContext(filter, expectedZone)
    request.callback = callback
    request.filter, request.origin = filter, socialOrigin()
    local generation = queryGeneration
    if background then watchBackgroundPanel(request) end
    local route = routeResults(request)
    local startedAt, enteredCombat, windowOpened
    if route then
        startedAt = GetTime()
        windowOpened = background and self:IsWindowOpen()
        enteredCombat = inCombat()
    end
    if generation ~= queryGeneration then
        releaseRoute(request)
        return reject("Другой поиск /who прервал подготовку запроса. Повтори поиск после паузы.")
    end
    if not route then
        return reject("Прямой Who не может направить результаты в окно. Попробуй «Открыть Who».")
    end
    if enteredCombat then
        releaseRoute(request)
        return reject("Повтори поиск /who после боя.")
    end
    if windowOpened then
        releaseRoute(request)
        return nil, L("Закрой окно поиска группы.")
    end
    request.startedRoute = routeOwner == request
    clearNativeResults()
    local nativePreparation = preparedNative
    pending = request
    lastQueryTime = startedAt
    request.expires = lastQueryTime + responseTimeout

    invoking = request
    local ok = pcall(friends.SendWho, request.filter, request.origin)
    invoking = nil
    if not ok or request.failure or not request.observed then
        pending = nil
        releaseRoute(request)
        return reject(request.failure or (ok and "Не удалось подтвердить отправку /who. Попробуй «Открыть Who»."
            or "Не удалось запустить /who. Попробуй «Открыть Who»."))
    end
    if nativePreparation and nativePreparation.active and preparedNative == nativePreparation then
        preparedNative = nil
    end

    status = function()
        return L("Прямой Who: SendWho вызван, жду WHO_LIST_UPDATE (") .. L(route) .. ")."
    end
    C_Timer.After(responseTimeout, function()
        if request.queuedResult then return end
        local reason = request.mismatched == "zone" and "WoW вернул игроков из другой зоны."
            or request.mismatched and "WoW вернул игроков вне указанного диапазона."
        if not reason then
            local routeChanged = request.routeChanged
            reason = function()
                return L("Прямой Who: за %d сек. не пришло событие WHO_LIST_UPDATE."):format(responseTimeout)
                    .. (routeChanged and L(" Во время поиска изменился маршрут результатов.") or "")
            end
        end
        finish(request, nil, reason, nil, true)
    end)
    return true
end
