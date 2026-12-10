local _, addon = ...
local L = addon.Localization.Text
local Model = addon.RecruitmentModel
local Scan = {}
Scan.__index = Scan
addon.RecruitmentScan = Scan

local isSecret = issecretvalue or function() return false end
local maxWhoResults = 50
local maxLevel = 60
local defaultLifetime = 300

local function readable(value, kind)
    return not isSecret(value) and type(value) == kind
end

local function integer(value, minimum, maximum)
    return readable(value, "number") and value >= minimum and value <= maximum and value % 1 == 0
end

local function timestamp(value)
    return readable(value, "number") and value >= 0 and value < math.huge
end

local function newRange(low, high, suffix)
    return { low = low, high = high, query = ("%d-%d"):format(low, high) .. suffix }
end

function Scan.New(signature, low, high, suffix, options)
    if not readable(signature, "string") or signature == "" or
        not integer(low, 1, maxLevel) or not integer(high, low, maxLevel) or
        not readable(suffix, "string") or suffix:find("%c") then
        return nil, L("Некорректный диапазон поиска /who.")
    end
    options = readable(options, "table") and options or {}
    local pageLimit = integer(options.pageLimit, 1, maxWhoResults) and options.pageLimit or maxWhoResults
    local candidateLimit = integer(options.candidateLimit, 1, Model.CandidateLimit)
        and options.candidateLimit or Model.CandidateLimit
    local lifetime = integer(options.candidateLifetime, 1, defaultLifetime) and options.candidateLifetime or defaultLifetime
    return setmetatable({
        signature = signature, low = low, high = high, suffix = suffix, pageLimit = pageLimit, candidateLimit = candidateLimit,
        lifetime = lifetime, ranges = { newRange(low, high, suffix) }, leaves = {}, candidates = {},
        cycleTotal = 0,
    }, Scan)
end

function Scan:Matches(signature)
    return readable(signature, "string") and self.signature == signature
end

function Scan:Next()
    return self.ranges[1]
end

function Scan:Restart()
    if #self.ranges > 0 or #self.leaves == 0 then return false end
    -- Only a complete pass over the existing leaves can show that a smaller
    -- population now fits in one request.
    if not self.splitThisCycle and not self.singleLevelCapped and not self.unreadRows and self.cycleTotal < self.pageLimit then
        self.ranges[1] = newRange(self.low, self.high, self.suffix)
    else
        for index, range in ipairs(self.leaves) do
            self.ranges[index] = newRange(range.low, range.high, self.suffix)
        end
    end
    self.leaves, self.singleLevelCapped, self.unreadRows = {}, nil, nil
    self.cycleTotal, self.splitThisCycle = 0, nil
    return true
end

function Scan:IsFresh(name, now)
    if not timestamp(now) then return false end
    return self:IsFreshKey(Model.NameKey(name), now)
end

function Scan:IsFreshKey(key, now)
    if not timestamp(now) then return false end
    local entry = readable(key, "string") and self.candidates[key] or nil
    return entry ~= nil and now >= entry.at and now - entry.at < self.lifetime
end

local function readRows(range, rows, total, pageLimit)
    if not readable(rows, "table") or not integer(total, #rows, math.huge) or #rows > maxWhoResults then
        return nil, L("Не удалось подтвердить ответ /who. Повтори этот диапазон.")
    end

    local observations, levels, keys, readableCount, conflictingLevels = {}, {}, {}, 0, false
    for index = 1, #rows do
        local row = rows[index]
        if readable(row, "table") then
            local key = Model.NameKey(row.name)
            local level, guild = row.level, row.guild
            if integer(level, 1, math.huge) and (level < range.low or level > range.high) then
                return nil, L("Ответ /who пришёл для другого диапазона. Повтори поиск.")
            end
            local hasLevel = integer(level, range.low, range.high)
            local readableGuild = readable(guild, "string")
            local hasGuild = readableGuild and guild:find("%S")
            if key then
                keys[#keys + 1] = key
                if hasLevel then
                    local previousLevel = levels[key]
                    if previousLevel and previousLevel ~= level then
                        conflictingLevels = true
                        observations[key] = false
                    end
                    levels[key] = level
                end
                local previous = observations[key]
                local knownGuild = readableGuild and (guild == "" or hasGuild)
                if hasLevel and knownGuild then readableCount = readableCount + 1 end
                -- An affiliated or unreadable observation defeats a stale guildless alias.
                if not hasLevel or not knownGuild or guild ~= "" then
                    observations[key] = false
                elseif previous ~= false then
                    if not previous then
                        previous = { name = row.name, level = level, guild = guild }
                        observations[key] = previous
                    end
                    Model.MergeCandidateClass(previous, row)
                end
            end
        end
    end
    local capped = total >= pageLimit
    local incomplete = readableCount < total or conflictingLevels
    return observations, nil, capped, incomplete, keys
end

local function byLevel(a, b)
    return Model.CandidateBefore(a.row, b.row)
end

local function candidateList(candidates, limit, canContact)
    local records = {}
    for _, entry in pairs(candidates) do records[#records + 1] = entry end
    local capped = #records > limit
    if capped then
        local eligible = {}
        if canContact then
            for _, entry in ipairs(records) do
                eligible[entry] = canContact(entry.row.name, entry.key) == true
            end
        end
        table.sort(records, function(a, b)
            if eligible[a] ~= eligible[b] then return eligible[a] end
            if a.row.level == b.row.level and a.at ~= b.at then return a.at > b.at end
            return byLevel(a, b)
        end)
        for index = #records, limit + 1, -1 do
            candidates[records[index].key] = nil
            records[index] = nil
        end
    end
    table.sort(records, byLevel)
    local result = {}
    for index, entry in ipairs(records) do result[index] = entry.row end
    return result, capped
end

function Scan:Accept(range, rows, total, now, canContact, ownsResult)
    if not range or range ~= self:Next() or not timestamp(now)
        or (self.lastAt and now < self.lastAt) then
        return nil, L("Этот ответ /who устарел. Повтори текущий диапазон.")
    end
    local previousAt, unreadableAt = self.lastAt, range.unreadableAt
    local function ownsRange()
        return range == self:Next() and self.lastAt == previousAt and range.unreadableAt == unreadableAt
    end
    local function canCommit(keys)
        return ownsRange() and (not ownsResult or ownsResult(keys)) and ownsRange()
    end
    local observations, reason, capped, incomplete, keys = readRows(range, rows, total, self.pageLimit)
    if not observations then return nil, reason end
    if total > 0 and next(observations) == nil and not capped then
        -- Retry an opaque result once. A repeatedly unreadable band must not
        -- block the rest of the search or invalidate earlier observations.
        if not unreadableAt or now <= unreadableAt then
            if canCommit() then range.unreadableAt = unreadableAt or now end
            return nil, L("Во Who есть результаты, но не удалось их прочитать. Повтори диапазон.")
        end
    end

    local complete = not capped and not incomplete
    local candidates = {}
    for key, entry in pairs(self.candidates) do
        local level = entry.row.level
        if now - entry.at < self.lifetime and observations[key] == nil
            and not (complete and level >= range.low and level <= range.high) then
            candidates[key] = entry
        end
    end
    for key, row in pairs(observations) do
        if row then
            Model.FinalizeCandidateClass(row)
            candidates[key] = { key = key, row = row, at = now }
        end
    end
    local result, listCapped = candidateList(candidates, self.candidateLimit, canContact)
    if not canCommit(keys) then return nil, L("Этот ответ /who устарел. Повтори текущий диапазон.") end
    self.candidates, self.lastAt = candidates, now

    table.remove(self.ranges, 1)
    if capped and range.low < range.high then
        self.splitThisCycle = true
        local middle = math.floor((range.low + range.high) / 2)
        table.insert(self.ranges, 1, newRange(middle + 1, range.high, self.suffix))
        table.insert(self.ranges, 1, newRange(range.low, middle, self.suffix))
    else
        self.leaves[#self.leaves + 1] = range
        self.cycleTotal = self.cycleTotal + total
        self.singleLevelCapped = self.singleLevelCapped or capped
        self.unreadRows = self.unreadRows or (incomplete and not capped)
    end

    local note, nextRange = "", self:Next()
    if nextRange then
        note = (L(" Следующий диапазон: %d–%d.")):format(nextRange.low, nextRange.high)
    elseif self.singleLevelCapped then
        note = L(" На одном или нескольких уровнях Who показал только часть списка. Сузь поиск по зоне.")
    elseif self.unreadRows then
        note = L(" Часть результатов WoW не удалось прочитать. Повтори поиск, чтобы обновить список.")
    else
        note = L(" Все диапазоны проверены.")
    end
    if listCapped then note = note .. (L(" Список содержит до %d недавно найденных игроков.")):format(self.candidateLimit) end
    return result, note
end
