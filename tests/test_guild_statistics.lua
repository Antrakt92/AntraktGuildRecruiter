local secret = {}
issecretvalue = function(value) return value == secret end
local addon = {}
assert(loadfile(assert(arg[1], "pass the path to GuildStatistics.lua")))("GuildWelcomeForever", addon)
local Statistics = addon.GuildStatistics

local function row(id, classID, level, isOnline)
    return { guid = ("Player-1-%08x"):format(id), classID = classID, level = level, isOnline = isOnline }
end

local function classCounts(stats)
    local totals = {}
    for _, group in ipairs(stats.classes) do totals[group.id] = group.total end
    return totals
end

local empty = Statistics.Build(nil)
assert(empty.loaded == 0 and not empty.total and not empty.complete)
assert(empty.averageLevel == nil)
assert(Statistics.Build({ rows = { row(1, 3, secret, false), row(2, 8, 61, true) } }).averageLevel == nil)
assert(empty.online == 0 and empty.unknownPresence == 0 and empty.unknownLevel == 0 and empty.atCap == 0)
assert(#empty.classes == 0 and #empty.levels == 6 and empty.levels[6].min == 1)
assert(Statistics.Build(secret).loaded == 0 and Statistics.Build({ rows = secret }).loaded == 0)

local complete = Statistics.Build({
    rows = { row(1, 3, 60, true), row(2, 8, 59, false), row(3, 3, 50, true), row(4, 0, nil, nil) },
    expected = 4, complete = true,
})
assert(complete.loaded == 4 and complete.total == 4 and complete.complete)
assert(complete.online == 2 and complete.unknownPresence == 1 and complete.unknownLevel == 1)
assert(complete.atCap == 1)
assert(complete.averageLevel == 169 / 3)
assert(complete.classes[1].id == 3 and complete.classes[1].total == 2 and complete.classes[1].online == 2)
assert(complete.classes[2].id == 8 and complete.classes[3].id == 0 and complete.classes[3].online == 0)
assert(complete.levels[1].min == 60 and complete.levels[1].max == 60 and complete.levels[1].total == 1)
assert(complete.levels[2].min == 50 and complete.levels[2].max == 59 and complete.levels[2].total == 2)
assert(complete.levels[2].online == 1 and #complete.levels == 6)

local all, allTotal, allOnline, allUnknown = Statistics.ClassesInRange(complete, 1, 60)
assert(all == complete.classes and allTotal == 4, "full range includes members without a readable level")
assert(allOnline == 2 and allUnknown == 1)
local narrowed, narrowedTotal, narrowedOnline, narrowedUnknown = Statistics.ClassesInRange(complete, 50, 59)
assert(narrowedTotal == 2 and #narrowed == 2)
assert(narrowedOnline == 1 and narrowedUnknown == 0, "offline is distinct from unknown presence")
assert(narrowed[1].id == 3 and narrowed[1].total == 1 and narrowed[1].online == 1)
assert(narrowed[2].id == 8 and narrowed[2].total == 1 and narrowed[2].online == 0)
local capOnly, capTotal = Statistics.ClassesInRange(complete, 60, 60)
assert(capTotal == 1 and #capOnly == 1 and capOnly[1].id == 3)
local none, noneTotal = Statistics.ClassesInRange(complete, 1, 19)
assert(noneTotal == 0 and #none == 0)
local restrictedPresence = Statistics.Build({ rows = { row(1, 3, 40, secret), row(2, 8, 41, false) } })
local _, presentTotal, presentOnline, presentUnknown = Statistics.ClassesInRange(restrictedPresence, 40, 41)
assert(presentTotal == 2 and presentOnline == 0 and presentUnknown == 1)

local activityRoster = Statistics.Build({
    rows = {
        row(1, 3, 60, true),
        { guid = "Player-1-00000002", isOnline = false, offline = 23, offlineUpper = 24 },
        { guid = "Player-1-00000003", isOnline = false, offline = 24, offlineUpper = 48 },
        { guid = "Player-1-00000004", isOnline = false, offline = 48, offlineUpper = 72 },
        { guid = "Player-1-00000005", isOnline = false, offline = 672, offlineUpper = 1488 },
        { guid = "Player-1-00000006", isOnline = false, offline = secret, offlineUpper = 48 },
        { guid = "Player-1-00000007", isOnline = false, offline = 1, offlineUpper = 2 },
        { guid = "Player-1-00000007", isOnline = true },
    },
    expected = 8,
})
local active, inactive, unknown, missing = Statistics.ActivityInWindow(activityRoster, 1)
assert(active == 2 and inactive == 3 and unknown == 3 and missing == 1, "the exact day boundary counts as inactive")
assert(Statistics.ActivityCohort(activityRoster, "player-1-00000002", 1) == 1)
assert(Statistics.ActivityCohort(activityRoster, "player-1-00000003", 1) == 2)
assert(Statistics.ActivityCohort(activityRoster, "player-1-00000003", 2) == 1)
assert(Statistics.ActivityCohort(activityRoster, "player-1-00000007", 2) == 3, "duplicate presence conflicts remain unknown")
active, inactive, unknown = Statistics.ActivityInWindow(activityRoster, 2)
assert(active == 3 and inactive == 2 and unknown == 3)
active, inactive, unknown = Statistics.ActivityInWindow(activityRoster, 30)
assert(active == 4 and inactive == 0 and unknown == 4, "a rounded month straddling day 30 stays unclassified")
assert(Statistics.ActivityCohort(activityRoster, "player-1-00000005", 30) == 3)

local rows = {}
for index, level in ipairs({ 1, 19, 20, 29, 30, 39, 40, 49, 50, 59, 60 }) do
    rows[index] = row(index, 1, level, false)
end
for index, level in ipairs({ 0, 61, 58.5, "60", secret, math.huge, 0 / 0 }) do
    rows[#rows + 1] = row(30 + index, 6, level, secret)
end
local partial = Statistics.Build({ rows = rows, expected = 25, complete = true })
assert(partial.loaded == 18 and partial.total == 25 and not partial.complete)
assert(partial.unknownLevel == 7 and partial.unknownPresence == 7 and partial.online == 0 and partial.atCap == 1)
for index = 2, 6 do assert(partial.levels[index].total == 2) end
assert(partial.levels[1].total == 1 and #partial.levels == 6)
assert(partial.classes[1].id == 1 and partial.classes[2].id == 0)
assert(Statistics.Build({ rows = rows, expected = 17, complete = true }).total == nil)
assert(Statistics.Build({ rows = rows, expected = secret, complete = true }).total == nil)
assert(Statistics.Build({ rows = rows, expected = 18, complete = false }).complete == false)

local original = row(10, 4, 57, true)
local unknownCopy = row(10, secret, secret, secret)
unknownCopy.guid = "Player-1-0000000A"
local conflictingClass = row(20, 7, 45, false)
local conflictingPresenceAndLevel = row(20, 5, 40, true)
local badGuid = { guid = secret, classID = 1, level = 60, isOnline = true }
local duplicateRows = { original, unknownCopy, conflictingClass, conflictingPresenceAndLevel, row(20, 7, 45, false), badGuid }
local reversed = {}
for index = #duplicateRows, 1, -1 do reversed[#reversed + 1] = duplicateRows[index] end
for _, source in ipairs({ duplicateRows, reversed }) do
    local dedup = Statistics.Build({ rows = source, expected = 4 })
    local classes = classCounts(dedup)
    assert(dedup.loaded == 2 and dedup.online == 1 and dedup.unknownPresence == 1)
    assert(dedup.atCap == 0 and dedup.unknownLevel == 1)
    assert(dedup.averageLevel == 57)
    assert(classes[4] == 1 and classes[0] == 1 and not classes[1] and not classes[7])
    assert(dedup.classByGuid["player-1-0000000a"] == 4 and dedup.classByGuid["player-1-00000014"] == 0)
end
assert(original.classID == 4 and original.level == 57 and original.isOnline == true, "Build does not modify inputs")

local allClasses = {}
for id = 1, 255 do allClasses[id] = row(id, id, nil, nil) end
local bounded = Statistics.Build({ rows = allClasses, expected = 255, complete = true })
assert(bounded.complete and #bounded.classes == 10 and bounded.classes[10].id == 0 and bounded.classes[10].total == 246)
for index, id in ipairs({ 1, 2, 3, 4, 5, 7, 8, 9, 11 }) do
    assert(Statistics.ClassID(id) == id and bounded.classes[index].id == id)
end
for _, bad in ipairs({ -1, 0, 6, 10, 12, 255, 1.5, "8", secret, math.huge, 0 / 0 }) do
    assert(Statistics.ClassID(bad) == 0)
end

print("GuildStatistics: class, level, presence, identity deduplication and partial snapshots passed")
