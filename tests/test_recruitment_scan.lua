local addonPath = assert(arg[1], "pass addon directory")
local secret = {}
issecretvalue = function(value) return value == secret end
RegionalUniqueNamesEnabled = function() return true end
GetNormalizedRealmName = function() return "Forever" end

local function equal(actual, expected, message)
    assert(actual == expected, ("%s: expected %s, got %s"):format(message, tostring(expected), tostring(actual)))
end

local function row(name, level, guild)
    return { name = name, level = level, guild = guild or "", class = "Воин" }
end

local addon = {}
assert(loadfile(addonPath .. "/Localization.lua"))("GuildWelcomeForever", addon)
assert(loadfile(addonPath .. "/RecruitmentModel.lua"))("GuildWelcomeForever", addon)
assert(loadfile(addonPath .. "/RecruitmentScan.lua"))("GuildWelcomeForever", addon)
local Model, Scan = addon.RecruitmentModel, addon.RecruitmentScan

equal(Scan.New("bad", 30, 10, ""), nil, "reversed bounds")
equal(Scan.New("bad", 1, 61, ""), nil, "native level range")
equal(Scan.New("bad", 1, 60, "\n"), nil, "untrusted query suffix")
local suffix = ' z-"Западный Край"'
local scan = assert(Scan.New("1-30" .. suffix, 1, 30, suffix, { pageLimit = 5, candidateLifetime = 10 }))
equal(scan:Matches("1-30" .. suffix), true, "same scan scope")
equal(scan:Matches("1-30"), false, "new scope requires new scan")
equal(scan:Restart(), false, "cannot restart in progress")

local parent = scan:Next()
equal(parent.query, "1-30" .. suffix, "query includes own search scope")
equal(scan:Accept({}, {}, 0, 100), nil, "unrelated descriptor cannot advance")
equal(scan:Accept(parent, nil, nil, 100), nil, "failure leaves active descriptor")
equal(scan:Next(), parent, "still retry same range")
local candidates, note = scan:Accept(parent, {
    row("Том Длинный", 19), row("Джо Короткий", 10), row("Мия Быстрая", 8),
    row("Пропавший Новичок", 11), row("Ана Лесная", 20, "Guild"),
}, 7, 100)
equal(#candidates, 4, "capped result still offers positively verified candidates")
assert(note:find("1–15", 1, true))
equal(scan:Accept(parent, {}, 0, 101), nil, "completed parent response cannot be applied twice")
equal(scan:IsFreshKey(Model.NameKey("Мия-Быстрая"), 105), true, "alias lookup has per-candidate timestamp")
equal(scan:IsFreshKey(Model.NameKey("Мия-Быстрая"), 99), false, "clock rollback must not extend freshness")

local lower = scan:Next()
equal(lower.query, "1-15" .. suffix, "lower child query")
equal(scan:Accept(lower, { row("Том Длинный", 19) }, 1, 101), nil, "cross-range result rejected transactionally")
equal(scan:Accept(lower, {}, 3, 101), nil, "unread nonempty result cannot masquerade as an empty answer")
equal(scan:Next(), lower, "lower range remains after malformed replies")
local afterLower = assert(scan:Accept(lower, {
    row("Джо Короткий-Forever", 10), row("Мия-Быстрая", 8, "Guild"), row("Новая Друидка", 12),
}, 3, 101))
equal(#afterLower, 3, "complete answer replaces only the covered subrange")
equal(scan:IsFreshKey(Model.NameKey("Мия Быстрая"), 102), false, "guild change removes stale alias")
equal(scan:IsFreshKey(Model.NameKey("Пропавший Новичок"), 102), false, "missing covered candidate removed")
equal(scan:IsFreshKey(Model.NameKey("Том Длинный"), 102), true, "candidate in untouched sibling range kept")
equal(scan:IsFreshKey(Model.NameKey("Том Длинный"), 110), false, "other rows do not inherit newer timestamp")
equal(scan:IsFreshKey(Model.NameKey("Джо Короткий"), 110), true, "seen row did refresh")

local upper = scan:Next()
equal(upper.query, "16-30" .. suffix, "upper child query")
equal(scan:Accept(upper, {}, 0, 100), nil, "out-of-order timestamp cannot advance")
local afterUpper, coverage = scan:Accept(upper, {}, 0, 102)
equal(#afterUpper, 2, "confirmed empty scan clears its own subrange and retains sibling")
equal(scan:Next(), nil, "range walk complete")
assert(coverage:find("Все диапазоны проверены", 1, true))
equal(scan:Restart(), true, "steady refresh uses terminal partition")
local refreshed = scan:Next()
equal(refreshed.query, lower.query, "refresh starts at prior leaf, not parent")
assert(refreshed ~= lower)
equal(scan:Accept(lower, {}, 0, 103), nil, "old cycle cannot update restarted band")
equal(scan:IsFreshKey(Model.NameKey("Джо Короткий"), 103), true, "restart alone does not invalidate fresh candidates")
local partial = assert(scan:Accept(refreshed, { row("Ещё Новичок", 9) }, 2, 103))
equal(#partial, 3, "partially unread lower band does not falsely evict absent candidates")
local afterExpiry, partialNotice = scan:Accept(scan:Next(), {}, 0, 111)
equal(#afterExpiry, 1, "old candidates age out when another range responds")
assert(partialNotice:find("не удалось прочитать", 1, true))

local aliasScan = assert(Scan.New("30-30", 30, 30, "", { pageLimit = 2 }))
local aliases, aliasNote = aliasScan:Accept(aliasScan:Next(), {
    row("Алекс-Лесной", 30), row("Алекс Лесной", 30, "Guild"),
}, 2, 100)
equal(#aliases, 0, "guild evidence wins over a duplicate guildless alias")
assert(aliasNote:find("только часть списка", 1, true))
equal(aliasScan:Next(), nil, "single-level cap terminates")

do
    local mage = { name = "Class Alias", level = 30, guild = "", class = "Mage", classFile = "MAGE" }
    local warrior = { name = "Class-Alias", level = 30, guild = "", class = "Warrior", classFile = "WARRIOR" }
    for _, rows in ipairs({ { mage, warrior, mage }, { warrior, mage, warrior } }) do
        local scan = assert(Scan.New("30-30", 30, 30, ""))
        local result = assert(scan:Accept(scan:Next(), rows, #rows, 100))
        equal(#result, 1, "disagreement on class must not change known eligibility")
        equal(result[1].class, nil, "conflicting class names do not depend on result order")
        equal(result[1].classFile, nil, "conflicting class icons do not depend on result order")
        assert(scan:Restart())
        local refreshed = assert(scan:Accept(scan:Next(), { mage }, 1, 101))
        equal(refreshed[1].classFile, "MAGE", "a later coherent search restores the icon")
    end
    local scan = assert(Scan.New("30-30", 30, 30, ""))
    local localized = { name = mage.name, level = 30, guild = "", class = "Маг", classFile = "MAGE" }
    local result = assert(scan:Accept(scan:Next(), { mage, localized }, 2, 100))
    equal(result[1].class, nil, "inconsistent labels are omitted")
    equal(result[1].classFile, "MAGE", "matching icons need not be omitted")
    local icon = { name = mage.name, level = 30, guild = "", classFile = "MAGE" }
    local label = { name = warrior.name, level = 30, guild = "", class = "Warrior" }
    for _, rows in ipairs({ { icon, label }, { label, icon } }) do
        local scan = assert(Scan.New("30-30", 30, 30, ""))
        local result = assert(scan:Accept(scan:Next(), rows, #rows, 100))
        equal(result[1].class, nil, "a separate label cannot be paired with an icon without evidence")
        equal(result[1].classFile, "MAGE", "the icon remains available")
    end
end

local cappedUnread = assert(Scan.New("20-21", 20, 21, "", { pageLimit = 5 }))
assert(cappedUnread:Accept(cappedUnread:Next(), { row("Проверенный Игрок", 20) }, 1, 100))
assert(cappedUnread:Restart())
local carried = assert(cappedUnread:Accept(cappedUnread:Next(), {}, 5, 101))
equal(#carried, 1, "capped unreadable response does not remove a verified candidate")
equal(cappedUnread:Next().query, "20-20", "capped unreadable response splits instead of looping")
assert(cappedUnread:Accept(cappedUnread:Next(), {}, 9, 102))
equal(cappedUnread:Next().query, "21-21", "unreadable terminal cap advances to the other level")
local terminal, capNote = cappedUnread:Accept(cappedUnread:Next(), {}, 5, 103)
equal(#terminal, 1, "unreadable terminal replies are still incomplete")
equal(cappedUnread:Next(), nil, "all capped terminal bands are visited")
assert(capNote:find("только часть списка", 1, true))
assert(cappedUnread:Restart())
equal(cappedUnread:Next().query, "20-20", "unreadable capped pass retains the split")

local opaqueBand = assert(Scan.New("20-21", 20, 21, "", { pageLimit = 5 }))
assert(opaqueBand:Accept(opaqueBand:Next(), { row("Нижний Кандидат", 20) }, 5, 100))
local opaqueLower = opaqueBand:Next()
equal(opaqueLower.query, "20-20", "retry is scoped to the unreadable lower band")
equal(opaqueBand:Accept(opaqueLower, {}, 2, 101), nil, "first opaque response is retried")
equal(opaqueBand:Accept(opaqueLower, {}, 2, 101), nil, "replayed timestamp is not an independent retry")
local afterOpaque = assert(opaqueBand:Accept(opaqueLower, {}, 2, 113))
equal(#afterOpaque, 1, "the opaque retry preserves known candidates")
equal(opaqueBand:Next().query, "21-21", "a second opaque response cannot starve the next band")
local afterOpaqueSibling, opaqueNote = opaqueBand:Accept(opaqueBand:Next(), { row("Верхний Кандидат", 21) }, 1, 125)
equal(#afterOpaqueSibling, 2, "the sibling band adds its readable candidate")
assert(opaqueNote:find("не удалось прочитать", 1, true))
assert(opaqueBand:Restart())
equal(opaqueBand:Next().query, "20-20", "opaque coverage keeps the existing partition")

local uncertainty = assert(Scan.New("1-30", 1, 30, ""))
assert(uncertainty:Accept(uncertainty:Next(), {
    row("Алекс Лесной", 20), row("Первый Игрок", 23),
}, 2, 100))
assert(uncertainty:Restart())
local latestPositive = assert(uncertainty:Accept(uncertainty:Next(), {
    row("Алекс-Лесной", 20, secret),
}, 2, 101))
equal(#latestPositive, 1, "unreadable guild on the same identity revokes its stale candidate")
equal(uncertainty:IsFreshKey(Model.NameKey("Алекс Лесной"), 101), false, "revoked alias cannot be contacted")
equal(uncertainty:IsFreshKey(Model.NameKey("Первый Игрок"), 101), true, "partial result keeps other unmatched observations")
assert(uncertainty:Restart())
local competing = assert(uncertainty:Accept(uncertainty:Next(), {
    row("Алекс-Лесной", secret, "Guild"), row("Алекс-Лесной", 20),
    row("Первый Игрок", 23), row("Первый Игрок", 23, " "),
}, 4, 102))
equal(#competing, 0, "raw duplicates cannot discard either positive guild or unknown affiliation")

assert(uncertainty:Restart())
assert(uncertainty:Accept(uncertainty:Next(), { row("Алекс Лесной", 20), row("Мия Быстрая", 24) }, 2, 103))
assert(uncertainty:Restart())
local current = assert(uncertainty:Accept(uncertainty:Next(), { row("Алекс-Лесной", nil, "Guild") }, 1, 104))
equal(#current, 1, "unknown level revokes that identity without making the range complete")
equal(current[1].name, "Мия Быстрая", "an unrelated candidate survives incomplete coverage")

assert(uncertainty:Restart())
assert(uncertainty:Accept(uncertainty:Next(), {
    row("Алекс Лесной", 20), row("Мия Быстрая", 24), row("Первый Игрок", 29),
}, 3, 105))
assert(uncertainty:Restart())
local unreadable = assert(uncertainty:Accept(uncertainty:Next(), {
    row("Алекс-Лесной", nil, secret), row("Первый Игрок", 29), row("Первый Игрок", secret),
}, 3, 106))
equal(#unreadable, 1, "an identifiable result with incomplete fields revokes previous and same-result candidates")
equal(unreadable[1].name, "Мия Быстрая", "unreadable fields do not make the band complete")

local lowerAlias = row("Два Уровня", 20)
local upperAlias = row("Два-Уровня", 21)
local affiliatedAlias = row("Два Уровня", 20, "Guild")
for _, rows in ipairs({ { lowerAlias, upperAlias, affiliatedAlias }, { affiliatedAlias, lowerAlias, upperAlias } }) do
    local levels = assert(Scan.New("20-30", 20, 30, ""))
    assert(levels:Accept(levels:Next(), { row("Другой Кандидат", 22) }, 1, 100))
    assert(levels:Restart())
    local remaining, note = levels:Accept(levels:Next(), rows, #rows, 101)
    equal(#remaining, 1, "conflicting levels make a snapshot incomplete in either order")
    equal(remaining[1].name, "Другой Кандидат", "unrelated candidate survives a conflicting snapshot")
    assert(note:find("не удалось прочитать", 1, true))
end

local capScan = assert(Scan.New("1-2", 1, 2, "", { pageLimit = 2, candidateLimit = 2 }))
assert(capScan:Accept(capScan:Next(), { row("Первый Ранний", 1), row("Второй Ранний", 1) }, 5, 1.1))
assert(capScan:Accept(capScan:Next(), { row("Первый Ранний", 1), row("Второй Ранний", 1) }, 3, 2.2))
local latest, latestNote = capScan:Accept(capScan:Next(), { row("Третий Поздний", 2), row("Четвёртый Поздний", 2) }, 3, 3.3)
equal(#latest, 2, "candidate cap enforced")
equal(latest[1].level, 2, "higher-level results remain discoverable when list is full")
equal(latest[2].level, 2, "most recent observations retained")
equal(capScan:IsFreshKey(Model.NameKey("Первый Ранний"), 3.3), false, "evicted rows no longer actionable")
assert(latestNote:find("до 2", 1, true))

local priorityCap = assert(Scan.New("1-2", 1, 2, "", { pageLimit = 2, candidateLimit = 2 }))
assert(priorityCap:Accept(priorityCap:Next(), { row("High One", 2), row("High Two", 2) }, 3, 10))
local prioritized = assert(priorityCap:Accept(priorityCap:Next(), { row("Low One", 1), row("Low Two", 1) }, 3, 11))
equal(#prioritized, 2, "capped scan keeps two fresh candidates")
equal(prioritized[1].level, 2, "a newer low-level result cannot push out a fresh high-level candidate")
equal(prioritized[2].level, 2, "both known high-level candidates keep priority")

local eligibleCap = assert(Scan.New("1-2", 1, 2, "", { pageLimit = 3, candidateLimit = 2 }))
local eligibilityReads = {}
local function canContact(name)
    eligibilityReads[name] = (eligibilityReads[name] or 0) + 1
    return name ~= "Recently Contacted"
end
assert(eligibleCap:Accept(eligibleCap:Next(), { row("Uncontacted High", 2), row("Recently Contacted", 2) }, 3, 10, canContact))
equal(next(eligibilityReads), nil, "normal retention does not consult the cap preference")
local stillAvailable = assert(eligibleCap:Accept(eligibleCap:Next(), { row("Uncontacted Low", 1) }, 1, 11, canContact))
equal(stillAvailable[1].name, "Uncontacted High", "eligible candidates keep high-level priority")
equal(stillAvailable[2].name, "Uncontacted Low", "an eligible low-level result survives a busy scan")
equal(eligibilityReads["Recently Contacted"], 1, "read eligibility once instead of calling it from the comparator")
equal(eligibleCap:IsFreshKey(Model.NameKey("Recently Contacted"), 11), false, "evicted cooldown player cannot be contacted")

local worst = assert(Scan.New("1-60", 1, 60, "", { pageLimit = 4 }))
local count, leafCount = 0, 0
while worst:Next() do
    local current = worst:Next()
    count = count + 1
    assert(count <= 119, "partition is bounded")
    if current.low == current.high then leafCount = leafCount + 1 end
    assert(worst:Accept(current, { row("One Candidate", current.low) }, 4, count))
end
equal(count, 119, "bounded full indented tree")
equal(leafCount, 60, "visits all supported levels")

for _, scenario in ipairs({ "at-cap", "unreadable", "sparse" }) do
    assert(worst:Restart())
    for level = 1, 60 do
        local current = worst:Next()
        equal(current.low, level, "complete refresh keeps the current lower bound until it finishes")
        equal(current.high, level, "complete refresh keeps the current upper bound until it finishes")
        local rows = {}
        if scenario == "at-cap" and level <= 4 then
            rows = { row("Crowded Player " .. level, level) }
        elseif scenario == "unreadable" and level == 60 then
            rows = { row("Unreadable Candidate", level, secret) }
        elseif scenario == "sparse" and level == 60 then
            rows = { row("Sparse Candidate", level) }
        end
        count = count + 1
        assert(worst:Accept(current, rows, #rows, count))
    end
    equal(worst:Next(), nil, "every leaf was visited")
end

assert(worst:Restart())
equal(worst:Next().query, "1-60", "complete sparse cycle restores one broad query")
equal(worst:IsFreshKey(Model.NameKey("Sparse Candidate"), count + 1), true, "coalescing preserves existing fresh candidates")
assert(worst:Accept(worst:Next(), { row("Sparse Candidate", 60) }, 1, count + 1))
equal(worst:Next(), nil, "the next sparse sweep takes one query")
assert(worst:Restart())
equal(worst:Next().query, "1-60", "steady sparse scans stay coalesced")
do
    local owned = assert(Scan.New("1-30", 1, 30, "", { pageLimit = 3, candidateLimit = 1 }))
    local range = owned:Next()
    local rows = { row("Taller One", 22), row("Shorter-Two", 14) }
    equal(owned:Accept(range, rows, 3, 10, nil, function() return false end), nil,
        "lost ownership must not commit an otherwise valid split")
    equal(owned:Next(), range, "lost split keeps the exact current range")
    equal(owned:IsFreshKey(Model.NameKey("Taller One"), 10), false, "lost search does not stage a fresh candidate")
    equal(owned:Accept(range, {}, 1, 11, nil, function() return false end), nil, "lost opaque result cannot add a retry")
    equal(range.unreadableAt, nil, "lost search leaves the opaque retry counter unchanged")
    local result = assert(owned:Accept(range, rows, 3, 12, function(_, key)
        return key == "shorter two"
    end, function() return true end))
    equal(result[1].name, "Shorter-Two", "cap uses the exact normalized key of each staged candidate")
    equal(owned:IsFreshKey("shorter two", 12), true, "freshness can use a validated key without resolving it again")
end

do
    local scan = assert(Scan.New("1-30", 1, 30, "", { candidateLimit = 1 }))
    local range = scan:Next()
    local entered = false
    local newer = function()
        if not entered then
            entered = true
            assert(scan:Accept(range, { row("Newer Search", 27) }, 1, 20))
        end
        return true
    end
    local older = { row("Older Search", 10), row("Another Old", 15) }
    equal(scan:Accept(range, older, #older, 19, newer), nil, "nested newer observation cannot be replaced by older results")
    equal(scan:IsFreshKey(Model.NameKey("Newer Search"), 20), true, "keep only the latest committed observation")
    equal(scan:IsFreshKey(Model.NameKey("Another Old"), 20), false, "nested result invalidates the stage")
end

do
    local scan = assert(Scan.New("1-30", 1, 30, ""))
    local range = scan:Next()
    local model = addon.RecruitmentModel.New({})
    local accepted = scan:Accept(range, { row("Readable Candidate", 20) }, 1, 21, nil, function(keys)
        -- A nested opaque response only updates the retry marker; it does not replace a confirmed observation.
        equal(scan:Accept(range, {}, 1, 21), nil, "nested unreadable result waits for its retry")
        return model:RecordScanKeys(keys, 21)
    end)
    equal(accepted and accepted[1].name, "Readable Candidate", "counted valid result still commits after an opaque retry")
    equal(model:GetStatistics(21).searches, 1, "one accepted search is counted exactly once")
    equal(scan:Next(), nil, "confirmed result completes the original scan partition")
end

print("RecruitmentScan: bounded partitions, scoped replacement, freshness, cooldown-safe retry and cap assertions passed")
