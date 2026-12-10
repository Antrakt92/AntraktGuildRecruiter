local _, addon = ...
local Statistics = {}
addon.GuildStatistics = Statistics

local isSecret = issecretvalue or function() return false end
local maxLevel = 60
Statistics.MaxLevel = maxLevel
local classIDs = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true,
    [7] = true, [8] = true, [9] = true, [11] = true }
local levelRanges = { { 60, 60 }, { 50, 59 }, { 40, 49 }, { 30, 39 }, { 20, 29 }, { 1, 19 } }
local conflicting = {}

local function clean(value, kind)
    if not isSecret(value) and type(value) == kind then return value end
end

local function integer(value, minimum, maximum)
    value = clean(value, "number")
    if value and value >= minimum and value <= maximum and value % 1 == 0 then return value end
end

local function merge(previous, observed)
    if previous == nil then return observed end
    if observed == nil or observed == previous then return previous end
    return conflicting
end

function Statistics.ClassID(value)
    local id = integer(value, 1, 11)
    return classIDs[id] and id or 0
end

local function levelGroup(groups, level)
    if level then
        for _, group in ipairs(groups) do
            if level >= group.min and level <= group.max then return group end
        end
    end
end

local function newResult()
    local result = { loaded = 0, complete = false, online = 0, unknownPresence = 0,
        atCap = 0, unknownLevel = 0, classes = {}, levels = {}, classByGuid = {}, levelByGuid = {}, onlineByGuid = {}, offlineByGuid = {} }
    for index, range in ipairs(levelRanges) do
        result.levels[index] = { min = range[1], max = range[2], total = 0, online = 0 }
    end
    return result
end

local function countClass(classes, groups, classID, online)
    local group = groups[classID]
    if not group then
        group = { id = classID, total = 0, online = 0 }
        groups[classID] = group
        classes[#classes + 1] = group
    end
    group.total = group.total + 1
    if online then group.online = group.online + 1 end
end

local function sortClasses(classes)
    table.sort(classes, function(a, b)
        if (a.id == 0) ~= (b.id == 0) then return b.id == 0 end
        if a.total ~= b.total then return a.total > b.total end
        return a.id < b.id
    end)
end

function Statistics.ClassesInRange(statistics, minimum, maximum)
    if minimum == 1 and maximum == maxLevel then
        return statistics.classes, statistics.loaded, statistics.online, statistics.unknownPresence
    end
    local classes, groups = {}, {}
    local total, online, unknownPresence = 0, 0, 0
    for key, level in pairs(statistics.levelByGuid) do
        if level >= minimum and level <= maximum then
            local presence = statistics.onlineByGuid[key]
            countClass(classes, groups, statistics.classByGuid[key], presence)
            total = total + 1
            if presence == true then online = online + 1
            elseif presence == nil then unknownPresence = unknownPresence + 1 end
        end
    end
    sortClasses(classes)
    return classes, total, online, unknownPresence
end

function Statistics.ActivityCohort(statistics, key, days)
    if statistics.onlineByGuid[key] == true then return 1 end
    local interval = statistics.offlineByGuid[key]
    if interval then
        local threshold = days * 24
        if interval.upper <= threshold then return 1 end
        if interval.lower >= threshold then return 2 end
    end
    return 3
end

function Statistics.ActivityInWindow(statistics, days)
    local missing = (statistics.total or statistics.loaded) - statistics.loaded
    local counts = { 0, 0, missing }
    for key in pairs(statistics.classByGuid) do
        local cohort = Statistics.ActivityCohort(statistics, key, days)
        counts[cohort] = counts[cohort] + 1
    end
    return counts[1], counts[2], counts[3], missing
end

function Statistics.Build(roster)
    local result = newResult()
    roster = clean(roster, "table")
    local rows = roster and clean(roster.rows, "table")
    if not rows then return result end

    local members = {}
    for _, row in ipairs(rows) do
        row = clean(row, "table")
        local guid = row and clean(row.guid, "string")
        if guid and guid:match("^Player%-%d+%-%x+$") then
            local key = guid:lower()
            local member = members[key]
            if not member then member = {} members[key] = member end
            local classID = Statistics.ClassID(row.classID)
            member.classID = merge(member.classID, classID ~= 0 and classID or nil)
            member.level = merge(member.level, integer(row.level, 1, maxLevel))
            member.isOnline = merge(member.isOnline, clean(row.isOnline, "boolean"))
            local lower = integer(row.offline, 0, math.huge)
            local upper = lower and integer(row.offlineUpper, lower + 1, math.huge)
            if upper then
                member.offline = merge(member.offline, lower)
                member.offlineUpper = merge(member.offlineUpper, upper)
            end
        end
    end

    local classes, levelSum = {}, 0
    for key, member in pairs(members) do
        local classID = member.classID ~= conflicting and member.classID or nil
        classID = classID or 0
        result.classByGuid[key] = classID
        local level = member.level ~= conflicting and member.level or nil
        local online = member.isOnline == true
        result.levelByGuid[key] = level
        result.onlineByGuid[key] = clean(member.isOnline, "boolean")
        if member.isOnline == false and member.offline and member.offline ~= conflicting
            and member.offlineUpper ~= conflicting then
            result.offlineByGuid[key] = {
                lower = member.offline, upper = member.offlineUpper,
            }
        end
        countClass(result.classes, classes, classID, online)
        local bucket = levelGroup(result.levels, level)
        result.loaded = result.loaded + 1
        if online then
            result.online = result.online + 1
            if bucket then bucket.online = bucket.online + 1 end
        elseif member.isOnline ~= false then
            result.unknownPresence = result.unknownPresence + 1
        end
        if level then
            bucket.total = bucket.total + 1
            levelSum = levelSum + level
            if level == maxLevel then result.atCap = result.atCap + 1 end
        else
            result.unknownLevel = result.unknownLevel + 1
        end
    end
    local knownLevels = result.loaded - result.unknownLevel
    if knownLevels > 0 then result.averageLevel = levelSum / knownLevels end
    sortClasses(result.classes)
    local expected = integer(roster.expected, 1, 10000)
    if expected and expected >= result.loaded then
        result.total = expected
        result.complete = clean(roster.complete, "boolean") == true and expected == result.loaded
    end
    return result
end
