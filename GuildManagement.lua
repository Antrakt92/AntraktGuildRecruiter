local _, addon = ...
local Locale = addon.Localization
local L = Locale.Text
local Model = addon.RecruitmentModel
local Window = addon.RecruitmentWindow
local Statistics = addon.GuildStatistics
local isSecret = issecretvalue or function() return false end
local day, pageSize = 86400, 8
local journalReplyLifetime = 20
local surface = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
local panel, guild, profile, roster, selection
local nativeGuild = {}
local placeNativePanel
local classWindow, classFilter, classLevelFilter, activityFilter, renderClasses
local pendingAction, actionStatus
local windowWidth, pageTop = 956, 66
local nativeSideInset, nativeTopInset, nativeBottomInset = 5, 28, 4
local rosterListTop, rosterRowHeight, rosterFooterHeight, rosterPadding = 153, 24, 31, 9
-- Reserve space for the full class chart to keep the shared header in place.
local maximumHeight = 466
local rankSuggestionX, noteXWithSuggestion, noteDefaultWidth = 678, 774, 63
local journalTop, journalRowHeight, listFooterHeight = 77, 25, 36
local listView = { revision = 0 }
local rosterColumns = {
    { "name", 4, 161, "Участник" }, { "level", 170, 35, "Ур." },
    { "class", 229, 100, "Класс" }, { "rank", 334, 106, "Ранг" },
    { "age", 445, 139, "В гильдии" }, { "activity", 589, 84, "Активность" },
    { "suggested", rankSuggestionX, 91, "Новый ранг" }, { "note", noteXWithSuggestion, noteDefaultWidth, "Заметка" },
}
local memberTooltip, hoveredMember
local memberDetails
local tooltipFields = { "guid", "name", "note", "officerNote", "zone", "race", "profession", "professionRank",
    "secondProfession", "secondRank", "achievementPoints", "protected" }
local tooltipColumns = { "class", "level", "rank", "age", "activity" }
local observations, knownIds, removedIds = {}, {}, {}
local membershipEvents = {}
local filter, offset, queued = "all", 0
local rosterSort, rosterSortDescending
local descendingByDefault = { level = true, age = true }
local thresholds = {
    offline = { key = "inactiveDays", label = "Офлайн по умолчанию, дн." },
    new = { key = "newcomerDays", label = "Вступили менее, дн." },
}
local filterHints = {
    age = "Сначала самый большой стаж. Без даты — срок с первого наблюдения.",
    offline = "У ранга может быть свой срок офлайна.",
    new = "Только участники с известной или примерной датой вступления.",
    promote = "Настрой стаж и последний вход для каждого ранга в «Правилах».",
}
local rankFilter, journalGuild, journalRequestedAt
local journalLastAttemptAt, journalFenceUntil, journalRetry, journalForceGuild, journalWait
local journalActivity, activityWindow, journalReadRetried, journalDispatchRetried, journalNeedsRoster, renderActivity
local badgeWantsJournal
local historyOffset, historyLimit = 0, 100
local activityFilters = { "За %d дн. ×", "Неактивны %d дн. ×", "Без данных · %d дн. ×" }
local snapshotGeneration = 0

local promote = { command = "/gpromote", rankStep = -1, permission = "CanGuildPromote", label = "Повышение" }
local demote = { command = "/gdemote", rankStep = 1, permission = "CanGuildDemote", label = "Понижение" }
local remove = { command = "/gremove", permission = "CanGuildRemove", label = "Исключение" }

local function readable(value, kind)
    if not isSecret(value) and type(value) == kind then return value end
end

local function readableNote(value)
    local note = readable(value, "string")
    if not note then return end
    note = note:gsub("[%c%s]+", " "):match("^%s*(.-)%s*$")
    if note ~= "" then return (note:gsub("|", "||")) end
end

local function hideMemberTooltip(row)
    if hoveredMember and (not row or hoveredMember.row == row) then
        hoveredMember = nil
        memberTooltip:Hide()
    end
end

local function tooltipValues(row)
    local values = {}
    for _, key in ipairs(tooltipFields) do values[#values + 1] = row.member[key] or false end
    for _, key in ipairs(tooltipColumns) do values[#values + 1] = row[key]:GetText() end
    return values
end

local function showMemberTooltip(row)
    local member = row.member
    if not member or not row:IsVisible() then return end
    if not memberTooltip then
        memberTooltip = CreateFrame("GameTooltip", "GuildRecruiterForeverNoteTooltip", UIParent, "GameTooltipTemplate")
    end
    if row.member ~= member or not row:IsVisible() then return end
    local hover = { row = row, guild = guild, values = tooltipValues(row) }
    hoveredMember = hover
    local function ownsTooltip()
        if hoveredMember ~= hover then return false end
        if row.member ~= member or not row:IsVisible() or guild ~= hover.guild then
            hideMemberTooltip(row)
            return false
        end
        return true
    end
    local lines = memberDetails(row)
    if not ownsTooltip() then return end
    if #lines == 0 then hideMemberTooltip(row) return end
    memberTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if not ownsTooltip() then return end
    memberTooltip:SetText(member.name or L("Имя недоступно"))
    for _, line in ipairs(lines) do
        if not ownsTooltip() then return end
        memberTooltip:AddLine(line, 0.87, 0.82, 0.72, true)
    end
    if not ownsTooltip() then return end
    for index = 1, memberTooltip:NumLines() do
        local line = _G["GuildRecruiterForeverNoteTooltipTextLeft" .. index]
        if line then Locale.Font(line, 14, nil, "auto") end
    end
    if ownsTooltip() then memberTooltip:Show() end
end

local function integer(value, minimum, maximum)
    local number = readable(value, "number")
    if number and number >= minimum and number <= maximum and number % 1 == 0 then return number end
end

local function call(api, ...)
    if type(api) ~= "function" then return nil end
    local ok, value = pcall(api, ...)
    if ok and not isSecret(value) then return value end
    return nil
end

function listView.readDayInput(field, minimum)
    local value, blank = Window.ReadDecimal(field, 3)
    return integer(value, minimum, 365), blank
end

local function guildContext()
    if not GuildWelcomeForeverDB or not C_Club then return nil end
    local membership = call(IsInGuild)
    if membership ~= true then return nil, nil, nil, membership == false end
    local id = call(C_Club.GetGuildClubId)
    local key = addon.GuildIdentity.ClubKey(id)
    local name = call(GetGuildInfo, "player")
    if key and type(name) == "string" and name ~= "" then return key, id, name end
end

local function timestamp()
    return integer(call(GetServerTime), 1, 9007199254740991)
end

local function journalClock()
    local elapsed = call(GetTime)
    if type(elapsed) == "number" and elapsed >= 0 and elapsed < math.huge then return elapsed end
end

local function playerGuid(value)
    local guid = readable(value, "string")
    if guid and guid:match("^Player%-%d+%-%x+$") then return guid end
end

local function savedMemberKeys(members)
    local keys, aliases = {}, {}
    for guid, saved in pairs(members) do
        if playerGuid(guid) and type(saved) == "table" then
            local key = guid:lower()
            local previous = keys[key]
            local protected = saved.protected == true
            local previouslyProtected = previous and members[previous].protected == true
            if previous then
                local records = aliases[key] or { [previous] = members[previous] }
                records[guid], aliases[key] = saved, records
            end
            if not previous or (protected and not previouslyProtected) or (protected == previouslyProtected and guid < previous) then
                keys[key] = guid
            end
        end
    end
    return keys, aliases
end

local function mergeMemberTenure(saved, aliases)
    local firstSeen, joined = math.huge, 0
    for _, record in pairs(aliases) do
        local seen = integer(record.seen, 1, 9007199254740991)
        firstSeen = math.min(firstSeen, seen or math.huge)
        joined = math.max(joined, integer(record.joined, 1, 9007199254740991) or 0)
    end
    local journalJoined, journalEarliest = 0, 0
    for _, record in pairs(aliases) do
        local seen = integer(record.seen, 1, 9007199254740991)
        local estimate = integer(record.journalJoined, 1, seen or 0)
        local earliest = estimate and integer(record.journalEarliest, 1, estimate) or 0
        -- Legacy estimates have no lower date bound. Keep exact tenure if the estimates overlap.
        if estimate and (joined == 0 or earliest > joined)
            and (estimate > journalJoined or (estimate == journalJoined and earliest > journalEarliest)) then
            journalJoined, journalEarliest = estimate, earliest
        end
    end
    if journalJoined > 0 then joined = 0 end
    local boundary = math.max(joined, journalJoined)
    if firstSeen < math.huge then saved.seen = math.max(firstSeen, boundary)
    else saved.seen = boundary > 0 and boundary or nil end
    saved.joined = joined > 0 and joined or nil
    saved.journalJoined = journalJoined > 0 and journalJoined or nil
    saved.journalEarliest = journalEarliest > 0 and journalEarliest or nil
end

local function rankOrder(info, guid)
    return integer(info.guildRankOrder, 1, 100)
        or (guid and integer(call(C_GuildInfo and C_GuildInfo.GetGuildRankOrder, guid), 1, 100))
end

local function ownRankOrder()
    if type(GetGuildInfo) ~= "function" then return end
    local ok, _, _, index = pcall(GetGuildInfo, "player")
    index = ok and integer(index, 0, 99)
    if index then return index + 1 end
end

local inCombat = Window.InCombat

local function inactiveHours(info)
    local presence = Enum and Enum.ClubMemberPresence
    if not presence or readable(info.presence, "number") ~= presence.Offline then return nil end
    local function part(raw, max)
        if isSecret(raw) then return nil end
        return raw == nil and 0 or integer(raw, 0, max)
    end
    local rawYear = info.lastOnlineYear
    local year, month = part(rawYear, 999), part(info.lastOnlineMonth, 12)
    local date, hour = part(info.lastOnlineDay, 31), part(info.lastOnlineHour, 24)
    if not year or not month or not date or not hour then return nil end
    -- Retain the finer fields while bounding the unreported calendar precision.
    local remaining = date * 24 + hour
    if year > 0 then
        return (year * 360 + month * 28) * 24 + remaining,
            ((year + 1) * 366 + month * 31) * 24 + remaining
    end
    if month > 0 then return month * 28 * 24 + remaining, (month + 1) * 31 * 24 + remaining end
    -- A reported 24 hours carries into the next day. Keep the upper bound exclusive.
    if date > 0 then return remaining, math.max(remaining + 1, (date + 1) * 24) end
    if hour > 0 then return hour, hour + 1 end
    if rawYear ~= nil then return 0, 1 end
end

local function presenceOnline(value)
    local presence = Enum and Enum.ClubMemberPresence
    if not presence or value == nil then return end
    if value == presence.Online or value == presence.Away or value == presence.Busy then return true end
    if value == presence.Offline or value == presence.OnlineMobile then return false end
end

local function online(member)
    return member.isOnline == true
end

local classDetails = {}
local classLabels = { [1] = "Воин", [2] = "Паладин", [3] = "Охотник", [4] = "Разбойник", [5] = "Жрец",
    [7] = "Шаман", [8] = "Маг", [9] = "Чернокнижник", [11] = "Друид" }
local function classInfo(id)
    if id == 0 then return end
    local details = classDetails[id]
    if details then return details end
    local info = readable(call(C_CreatureInfo and C_CreatureInfo.GetClassInfo, id), "table")
    local token = info and readable(info.classFile, "string")
    if token and token:match("^[A-Z]+$") then
        details = { token = token }
        classDetails[id] = details
        return details
    end
end

local function className(id)
    return L(classLabels[id] or "Неизвестно")
end

local function rosterStatistics(current)
    if not current then return Statistics.Build() end
    if not current.statistics then
        local evidence = current
        if current.duplicateStatistics then
            local rows = {}
            for _, member in ipairs(current.rows) do rows[#rows + 1] = member end
            for _, duplicate in ipairs(current.duplicateStatistics) do rows[#rows + 1] = duplicate end
            evidence = { rows = rows, expected = current.expected, complete = current.complete }
        end
        current.statistics = Statistics.Build(evidence)
    end
    return current.statistics
end

local function onlineCount(statistics)
    if statistics.unknownPresence == statistics.loaded then return "—" end
    local partial = not statistics.complete or statistics.unknownPresence > 0
    return (partial and "≥ " or "") .. statistics.online
end

local function rankRule(rank)
    local saved = rank and profile.rules[rank]
    if type(saved) ~= "table" then saved = nil end
    local offline = saved and integer(saved.offline, 0, 365)
    return saved and integer(saved.tenure, 0, 365) or 0,
        saved and integer(saved.recent, 0, 365) or 3,
        offline or profile.inactiveDays, offline
end

local function matchesPromotion(member)
    local tenure, recent = rankRule(member.rank)
    return member.rank and tenure > 0 and member.age >= tenure and not member.protected
        and (recent == 0 or online(member) or (member.offlineUpper and member.offlineUpper <= recent * 24))
end

local function matchesInactive(member)
    local _, _, days = rankRule(member.rank)
    return days > 0 and not member.protected and member.offline and member.offline >= days * 24
end

local function noteAction(action, member, current, now)
    local history = profile.history
    table.insert(history, 1, {
        name = member.name, action = action.label, at = now,
        fromRank = member.rank, toRank = action.rankStep and current.rank or nil,
    })
    for index = #history, historyLimit + 1, -1 do history[index] = nil end
    historyOffset = 0
end

local function updateTenure(member, saved, now)
    member.joined = integer(saved.joined, 1, now)
    member.journalJoined = integer(saved.journalJoined, 1, math.min(saved.seen, now))
    member.ageSeconds = math.max(0, now - (member.joined or member.journalJoined or saved.seen))
    member.age = math.floor(member.ageSeconds / day)
end

function listView.sameMembership(current, previous)
    return current and current.id == previous.id and current.membership == previous.membership
end

function listView.unconfirmedAction(target)
    pendingAction = nil
    actionStatus = L("Игра не подтвердила действие: ") .. target.name
end

local function snapshot()
    snapshotGeneration = snapshotGeneration + 1
    local generation = snapshotGeneration
    local key, id, name, leftGuild = guildContext()
    if generation ~= snapshotGeneration then return end
    roster = nil
    if not key and not leftGuild then return end
    if key ~= guild then
        if journalLastAttemptAt then
            journalFenceUntil = math.max(journalFenceUntil or 0, journalLastAttemptAt + journalReplyLifetime)
        end
        guild, profile, selection, observations, knownIds, removedIds, offset = key, nil, nil, {}, {}, {}, 0
        membershipEvents, classFilter, classLevelFilter, activityFilter = {}, nil, nil, nil
        pendingAction, actionStatus, rankFilter, journalGuild = nil, nil, nil, nil
        journalRequestedAt, journalLastAttemptAt, historyOffset = nil, nil, 0
        journalForceGuild, journalWait = nil, nil
        journalActivity, journalReadRetried, journalDispatchRetried, journalNeedsRoster = nil, nil, nil, nil
        if key then
            local db = GuildWelcomeForeverDB
            if type(db.guildManagement) ~= "table" then db.guildManagement = {} end
            if type(db.guildManagement[key]) ~= "table" then db.guildManagement[key] = {} end
            profile = db.guildManagement[key]
            if type(profile.members) ~= "table" then profile.members = {} end
            if type(profile.rules) ~= "table" then profile.rules = {} end
            if type(profile.history) ~= "table" then profile.history = {} end
            local previousDays = integer(profile.reviewDays, 1, 365) or 7
            profile.inactiveDays = integer(profile.inactiveDays, 1, 365) or previousDays
            profile.newcomerDays = integer(profile.newcomerDays, 1, 365) or previousDays
            if panel then panel.days:ClearFocus() end
        end
    end
    local ownedProfile = profile
    local now = timestamp()
    if not key or not now then return end
    local ids = readable(call(C_Club.GetClubMembers, id), "table")
    if not ids then return end
    local savedKeys, savedAliases = savedMemberKeys(ownedProfile.members)
    local members, byGuid, byName, nextIds, ranksByOrder = {}, {}, {}, {}, {}
    local observedGuids = {}
    local mobile = Enum and Enum.ClubMemberPresence and Enum.ClubMemberPresence.OnlineMobile
    local duplicateStatistics
    local ownerRank, selfFound, validCount, removedCount = nil, false, 0, 0
    local countedRemovals = {}
    for _, memberId in ipairs(ids) do
        local removed = not isSecret(memberId) and removedIds[memberId]
        if removed and not countedRemovals[memberId] then
            removedCount = removedCount + 1
            countedRemovals[memberId] = true
        end
        local info, isSelf
        if not isSecret(memberId) and not removed then
            info, isSelf = addon.GuildIdentity.CheckedMember(call(C_Club.GetMemberInfo, id, memberId), memberId)
        end
        if info then
            local nativeGuid, memberName = playerGuid(info.guid), readable(info.name, "string")
            local rank = rankOrder(info, nativeGuid)
            if isSelf then selfFound, ownerRank = true, rank or ownRankOrder() end
            local presence = nativeGuid and readable(info.presence, "number")
            local classID = nativeGuid and Statistics.ClassID(info.classID)
            local level = nativeGuid and integer(info.level, 1, Statistics.MaxLevel)
            local guidKey = nativeGuid and nativeGuid:lower()
            local offline, offlineUpper
            if nativeGuid then offline, offlineUpper = inactiveHours(info) end
            if guidKey and not observedGuids[guidKey] then
                local guid = savedKeys[guidKey] or nativeGuid
                local nameKey = memberName and not memberName:find("[%c|]") and Model.NameKey(memberName)
                local rankName = readable(info.guildRank, "string")
                local member = {
                    id = memberId, guid = guid, nativeGuid = nativeGuid,
                    name = nameKey and memberName, nameKey = nameKey,
                    note = readableNote(info.memberNote), officerNote = readableNote(info.officerNote),
                    zone = readableNote(info.zone), race = integer(info.race, 1, 1000),
                    profession = readableNote(info.profession1Name), professionRank = integer(info.profession1Rank, 1, 1000),
                    secondProfession = readableNote(info.profession2Name), secondRank = integer(info.profession2Rank, 1, 1000),
                    achievementPoints = integer(info.achievementPoints, 1, 1000000),
                    rank = rankName ~= "" and rankName or nil, order = rank, isSelf = isSelf,
                    offline = offline, offlineUpper = offlineUpper, presence = presence, isOnline = presenceOnline(presence),
                    classID = classID, level = level,
                }
                observedGuids[guidKey] = member
                byGuid[guid], nextIds[memberId] = member, guid
                if nameKey then byName[nameKey] = byName[nameKey] == nil and member or false end
                if rank and member.rank then
                    local previous = ranksByOrder[rank]
                    ranksByOrder[rank] = (previous == nil or previous == member.rank) and member.rank or false
                end
                members[#members + 1] = member
                validCount = validCount + 1
            elseif nativeGuid then
                -- Mobile and offline both count as out of game, but only offline can establish inactivity.
                if mobile and presence == mobile then observedGuids[guidKey].presence = mobile end
                if not duplicateStatistics then duplicateStatistics = {} end
                duplicateStatistics[#duplicateStatistics + 1] = {
                    guid = nativeGuid, classID = classID, level = level, isOnline = presenceOnline(presence),
                    offline = offline, offlineUpper = offlineUpper,
                }
            end
        end
    end
    if not selfFound or guildContext() ~= key then return end

    local club = readable(call(C_Club.GetClubInfo, id), "table")
    local expected = club and integer(club.memberCount, 1, 10000)
    local rankCount = integer(call(GuildControlGetNumRanks), 1, 100)
    local nativeRanks = {}
    for order = 1, rankCount or 0 do
        local rank = readable(call(GuildControlGetRankName, order), "string")
        if rank and rank ~= "" then ranksByOrder[order], nativeRanks[order] = rank, rank end
    end
    -- API reads may cause another snapshot. Publish only to the profile that owns this one.
    if guildContext() ~= key or generation ~= snapshotGeneration or guild ~= key or profile ~= ownedProfile then return end
    local complete = expected and validCount == expected and validCount == #ids
    -- Confirmed removal events can account for entries still present in the client's cached list.
    local actionsComplete = complete or (removedCount > 0 and validCount + removedCount == #ids
        and (expected == validCount or expected == #ids))
    if complete then
        for guid in pairs(ownedProfile.members) do
            if not byGuid[guid] then ownedProfile.members[guid] = nil end
        end
        knownIds = nextIds
        removedIds = {}
    else
        for memberId, guid in pairs(nextIds) do knownIds[memberId] = guid end
    end
    for _, member in ipairs(members) do
        if not member.rank then member.rank = nativeRanks[member.order] end
        local guid = member.guid
        local saved = ownedProfile.members[guid]
        if type(saved) ~= "table" then saved = {} ownedProfile.members[guid] = saved end
        local aliases = savedAliases[guid:lower()]
        if aliases then
            mergeMemberTenure(saved, aliases)
            for alias in pairs(aliases) do
                if alias ~= guid then ownedProfile.members[alias] = nil end
            end
        end
        local joined = observations[member.id]
        if joined and joined <= now then
            saved.seen, saved.joined = joined, joined
            saved.journalJoined, saved.journalEarliest = nil, nil
            observations[member.id] = nil
        end
        saved.seen = integer(saved.seen, 1, 9007199254740991) or now
        -- A leave and rejoin replaces this record even when the character GUID stays the same.
        member.membership = saved
        member.protected = saved.protected == true
        updateTenure(member, saved, now)
    end
    local ranks, listed = {}, {}
    for order = 1, 100 do
        local rank = ranksByOrder[order]
        if rank and not listed[rank] then
            ranks[#ranks + 1], listed[rank] = rank, true
        end
    end
    if complete then
        if rankFilter and not listed[rankFilter] then rankFilter, offset = nil, 0 end
    end
    roster = { name = name, ownerRank = ownerRank, rows = members, byGuid = byGuid, byName = byName, expected = expected,
        complete = complete, actionsComplete = actionsComplete, ranks = ranks, ranksByOrder = ranksByOrder,
        duplicateStatistics = duplicateStatistics }
    if duplicateStatistics then
        if mobile then
            for _, alias in ipairs(duplicateStatistics) do
                local member = observedGuids[alias.guid:lower()]
                if member.presence == mobile then
                    member.offline, member.offlineUpper, alias.offline, alias.offlineUpper = nil, nil, nil, nil
                end
            end
        end
        -- The roster and its activity filters must use the same evidence as the statistics tab.
        local statistics = rosterStatistics(roster)
        for _, member in ipairs(members) do
            local key = member.nativeGuid:lower()
            local interval = statistics.offlineByGuid[key]
            member.isOnline = statistics.onlineByGuid[key]
            member.offline, member.offlineUpper = interval and interval.lower, interval and interval.upper
            if member.isOnline == nil then member.presence = nil end
        end
    end
    if pendingAction then
        local action, target = pendingAction.action, pendingAction.target
        local current = byGuid[target.guid]
        local confirmed = action.rankStep and current and current.order == target.order + action.rankStep
            or action == remove and not current and (complete or removedIds[target.id])
        if current and not listView.sameMembership(current, target) then
            listView.unconfirmedAction(target)
        elseif confirmed then
            noteAction(action, target, current, now)
            actionStatus = (action == remove and L("Исключение подтверждено: ") or L("Ранг обновлён: ")) .. target.name
            pendingAction = nil
        end
    end
end

local requestJournal

local function journalWindowVisible()
    return (panel and panel:IsShown()) or (activityWindow and activityWindow:IsShown())
end

local function scheduleJournal(delay)
    if journalRetry then return end
    journalRetry = true
    C_Timer.After(delay, function()
        journalRetry = nil
        if badgeWantsJournal or journalWindowVisible() then requestJournal() end
    end)
end

local function awaitJournalRefresh(now)
    if journalWait then return end
    local wait, owner, requestedAt = {}, guild, journalRequestedAt
    journalWait = wait
    C_Timer.After(requestedAt + journalReplyLifetime + 1 - now, function()
        if journalWait ~= wait then return end
        journalWait = nil
        if guild ~= owner or journalRequestedAt ~= requestedAt then return end
        local retry = journalForceGuild == owner
            or (not journalDispatchRetried and activityWindow and activityWindow:IsVisible())
        if retry and (badgeWantsJournal or journalWindowVisible()) then
            journalDispatchRetried, journalForceGuild = true, owner
            requestJournal()
            return
        end
        -- Preserve the last readable snapshot, but close admission to the expired response.
        journalRequestedAt = nil
        wait.timedOut, journalWait = true, wait
        renderActivity()
    end)
end

local function retryJournalRead(requestedAt, elapsed)
    if journalReadRetried then return end
    journalReadRetried, journalGuild = true, nil
    scheduleJournal(math.max(0, requestedAt + 3 - elapsed))
end

requestJournal = function(force)
    local owner, ownedProfile = guild, profile
    local now = journalClock()
    if not now or not owner or type(QueryGuildEventLog) ~= "function" or guildContext() ~= owner
        or guild ~= owner or profile ~= ownedProfile then return end
    if journalRequestedAt and now - journalRequestedAt > journalReplyLifetime then
        journalRequestedAt, journalWait = nil, nil
        if not journalDispatchRetried or journalForceGuild == owner then journalGuild = nil end
    end
    if force then
        journalForceGuild = owner
        if not journalRequestedAt then journalDispatchRetried = nil end
    end
    -- The result event is untagged. Reuse the in-flight request or retry once after its response window.
    if journalRequestedAt then
        if journalForceGuild == owner then awaitJournalRefresh(now) end
        return
    end
    if inCombat() or guild ~= owner or profile ~= ownedProfile then return end
    force = journalForceGuild == owner
    local retryTenure = journalNeedsRoster and roster and roster.complete
    if not force and journalGuild == guild and not retryTenure then return end
    if journalLastAttemptAt and now - journalLastAttemptAt < 3 then
        if retryTenure or force then scheduleJournal(journalLastAttemptAt + 3 - now) end
        return
    end
    if journalFenceUntil and now <= journalFenceUntil then
        -- The shared event buffer carries no guild ID. Wait for the old request's reply window to close.
        scheduleJournal(journalFenceUntil - now + 1)
        return
    end
    if force then journalReadRetried, journalForceGuild = nil, nil end
    if retryTenure then journalNeedsRoster = nil end
    journalWait = nil
    journalGuild, journalRequestedAt, journalLastAttemptAt = owner, now, now
    local dispatched = pcall(QueryGuildEventLog)
    if guild == owner and profile == ownedProfile and journalRequestedAt == now then
        -- A hook can throw after dispatch, so keep accepting a reply before retrying once.
        if not dispatched and not journalDispatchRetried then journalForceGuild = owner end
        if journalForceGuild == owner or (activityWindow and activityWindow:IsVisible()) then awaitJournalRefresh(now) end
    end
end

function addon.RequestPersonalGuildInvites()
    badgeWantsJournal = true
    requestJournal()
end

function addon.GetPersonalGuildInviteFloor(key)
    if guild and key == "club:" .. guild and profile then
        return integer(profile.inviteFloor, 1, 500)
    end
end

function addon.GetPersonalGuildInviteTargets(key)
    if guild and key == "club:" .. guild and profile and type(profile.inviteTargets) == "table" then
        return profile.inviteTargets
    end
end

local function rememberInviteTargets(ownedProfile, observed)
    local saved = type(ownedProfile.inviteTargets) == "table" and ownedProfile.inviteTargets
    local updated
    for key, count in pairs(observed) do
        if count > (saved and integer(saved[key], 1, 500) or 0) then
            if not updated then
                updated = {}
                for previous, previousCount in pairs(saved or {}) do updated[previous] = previousCount end
            end
            updated[key] = count
        end
    end
    if updated then ownedProfile.inviteTargets = updated end
end

local function setJournalJoin(saved, inferred, earliest)
    saved.journalJoined = inferred
    saved.journalEarliest = inferred and math.max(1, math.min(earliest, inferred)) or nil
end

local function importJournal()
    local owner, ownedProfile, ownedRoster, requestedAt = guild, profile, roster, journalRequestedAt
    local generation = snapshotGeneration
    local now, elapsed = timestamp(), journalClock()
    if not now or not elapsed or not requestedAt or elapsed < requestedAt or elapsed - requestedAt > journalReplyLifetime
        or journalGuild ~= owner or type(GetGuildEventInfo) ~= "function"
        or guildContext() ~= owner or guild ~= owner or profile ~= ownedProfile or roster ~= ownedRoster
        or generation ~= snapshotGeneration
        or journalRequestedAt ~= requestedAt then return end
    journalRequestedAt, journalWait = nil, nil
    local count = integer(call(GetNumGuildEvents), 0, 500)
    if not count then
        if guildContext() == owner and guild == owner and profile == ownedProfile then
            retryJournalRead(requestedAt, elapsed)
        end
        return
    end
    local entries, inviteTargets, activity = {}, {}, { rows = {}, actors = {}, unread = 0, total = count }
    local readAny = count == 0
    for _, member in ipairs(ownedRoster and ownedRoster.rows or {}) do
        if member.isSelf then activity.selfKey = Model.NameKey(member.name) break end
    end
    if not activity.selfKey then
        activity.selfKey = Model.NameKey(call(UnitName, "player") or call(UnitFullName, "player"))
    end
    if ownedRoster and ownedRoster.byName[activity.selfKey] == false then activity.selfKey = nil end
    for index = count, 1, -1 do
        local ok, kind, first, second, _, years, months, days, hours = pcall(GetGuildEventInfo, index)
        kind = ok and readable(kind, "string")
        if kind and kind ~= "" then readAny = true else activity.unread = activity.unread + 1 end
        if kind == "invite" or kind == "join" or kind == "remove" or kind == "quit" then
            first, second = readable(first, "string"), readable(second, "string")
            local firstName, secondName = Model.DisplayName(first), Model.DisplayName(second)
            local firstKey, secondKey = Model.NameKey(first), Model.NameKey(second)
            local age, ageUpper
            years, months, days, hours = integer(years, 0, 100), integer(months, 0, 12),
                integer(days, 0, 31), integer(hours, 0, 24)
            if years and months and days and hours then
                age = (years * 360 + months * 28 + days) * day + hours * 3600
                ageUpper = (years * 366 + months * 31 + days) * day + (hours + 1) * 3600
            end
            local directed = kind == "invite" or kind == "remove"
            if not firstName or not age or (directed and not secondName) then activity.unread = activity.unread + 1 end
            if kind ~= "invite" then
                activity.rows[#activity.rows + 1] = {
                    kind = kind, first = firstName, second = secondName, age = age,
                    firstKey = firstKey, secondKey = directed and secondKey or nil,
                }
            end
            if directed and firstKey then
                local actor = activity.actors[firstKey] or { name = firstName, key = firstKey, invite = 0, remove = 0 }
                actor[kind] = actor[kind] + 1
                activity.actors[firstKey] = actor
                if kind == "invite" and firstKey == activity.selfKey and secondKey then
                    inviteTargets[secondKey] = (inviteTargets[secondKey] or 0) + 1
                end
            end
            local key
            if kind == "join" or kind == "quit" then key = firstKey end
            if kind == "remove" then key = secondKey end
            if key and age then
                local previous = entries[key]
                -- The newest row was read first. Overlapping age estimates cannot reverse that order.
                if not previous or ageUpper <= previous.age then
                    entries[key] = { age = age, ageUpper = ageUpper, joined = kind == "join" }
                end
            end
        end
    end
    if guildContext() ~= owner or guild ~= owner or profile ~= ownedProfile or journalRequestedAt then return end
    if roster ~= ownedRoster or generation ~= snapshotGeneration then
        retryJournalRead(requestedAt, elapsed)
        return
    end
    if not readAny then
        retryJournalRead(requestedAt, elapsed)
        return
    end
    journalActivity, journalReadRetried, journalDispatchRetried = activity, nil, nil
    journalForceGuild, journalWait = nil, nil
    local own = activity.selfKey and activity.actors[activity.selfKey]
    if own and own.invite > (integer(ownedProfile.inviteFloor, 1, 500) or 0) then
        ownedProfile.inviteFloor = own.invite
    end
    rememberInviteTargets(ownedProfile, inviteTargets)
    journalNeedsRoster = not ownedRoster or not ownedRoster.complete
    if not ownedRoster or not ownedRoster.complete then
        -- Activity counts only need the journal; tenure also needs a complete roster.
        return
    end
    for key, entry in pairs(entries) do
        local member = ownedRoster.byName[key]
        if member then
            local saved = ownedProfile.members[member.guid]
            -- The log reports rounded elapsed time. Keep the first inferred date stable.
            local inferred = now - entry.age
            local earliest = now - entry.ageUpper
            local known = member.joined or member.journalJoined
            -- A rounded month can span 28 to 31 days. Require even the oldest
            -- plausible event date to be newer before replacing existing tenure.
            local newMembership = earliest > (known or saved.seen) and entry.age < 31 * day
            if inferred >= 1 then
                if newMembership then
                    saved.seen, saved.joined = now, nil
                    setJournalJoin(saved, entry.joined and inferred or nil, earliest)
                elseif entry.joined and not known and inferred <= saved.seen + 3600 then
                    setJournalJoin(saved, math.min(inferred, saved.seen), earliest)
                end
            end
        end
    end
end

local function whyUnavailable(action, member, permissions)
    local checkedRoster = roster
    if not member then return L("Сначала выбери участника.") end
    if not member.name then return L("Клиент сейчас не отдал имя участника.") end
    if not checkedRoster or not checkedRoster.actionsComplete then return L("Состав гильдии загружен не полностью. Обнови список.") end
    if checkedRoster.byName[member.nameKey] ~= member then return L("Имя участника неоднозначно. Обнови состав гильдии.") end
    if member.isSelf ~= false then return L("Действие доступно только для другого участника.") end
    if member.protected then return L("Участник защищён от смены ранга и исключения.") end
    if checkedRoster.ownerRank and member.order and member.order <= checkedRoster.ownerRank then return L("Участник не ниже тебя по рангу.") end
    if not checkedRoster.ownerRank or not member.order then
        return L("Клиент не отдал ранг. Попробуй обновить состав.")
    end
    local denied = permissions and permissions[action]
    if denied == nil then
        local permission = C_GuildInfo and C_GuildInfo[action.permission] or _G[action.permission]
        local allowed = call(permission)
        if allowed == false then
            denied = L("У твоего ранга нет права на это действие.")
        elseif allowed ~= true then
            denied = L("Клиент не подтвердил право на это действие.")
        end
        if permissions then permissions[action] = denied or false end
    end
    if denied then return denied end
    if action.rankStep then
        local target = member.order + action.rankStep
        local count = integer(call(GuildControlGetNumRanks), 1, 100)
        if target <= checkedRoster.ownerRank or (count and target > count) then
            return L("Такой переход между рангами недоступен.")
        end
        local check = C_GuildInfo and C_GuildInfo.IsGuildRankAssignmentAllowed
        if check then
            if call(check, member.nativeGuid, target) ~= true then return L("Клиент не разрешил назначить этот ранг.") end
        elseif not count and not checkedRoster.ranksByOrder[target] then
            return L("Клиент не отдал ранг. Попробуй обновить состав.")
        end
    end
end

function listView.matchesRosterCohort(member, statistics)
    if not classFilter and not activityFilter then return true end
    local guid = member.nativeGuid:lower()
    if classFilter and (statistics.classByGuid[guid] or member.classID) ~= classFilter then return false end
    local level = classLevelFilter and statistics.levelByGuid[guid]
    if classLevelFilter and (not level or level < classLevelFilter.min or level > classLevelFilter.max) then return false end
    return not activityFilter or Statistics.ActivityCohort(statistics, guid, activityFilter.days) == activityFilter.cohort
end

function listView.matchesNewcomer(member, days)
    return (member.joined or member.journalJoined) and member.age < days
end

local function actionMatchesView(action, member, statistics)
    if not listView.matchesRosterCohort(member, statistics) then return false end
    if filter == "new" then return listView.matchesNewcomer(member, profile.newcomerDays) end
    -- A row is eligible only while the action defining its tab is still available.
    if filter == "offline" then
        return matchesInactive(member) and (action == remove or not whyUnavailable(remove, member))
    end
    if filter == "promote" then
        return matchesPromotion(member) and (action == promote or not whyUnavailable(promote, member))
    end
    return true
end

local function rosterSortValue(member, statistics, column)
    if column == "name" then return member.nameKey end
    if column == "level" then return statistics.levelByGuid[member.nativeGuid:lower()] end
    if column == "class" then
        local id = statistics.classByGuid[member.nativeGuid:lower()]
        return id and id ~= 0 and className(id) or nil
    end
    if column == "rank" then return member.order end
    if column == "age" then return member.ageSeconds end
    if column == "activity" then
        if online(member) then return -2 end
        local presence = Enum and Enum.ClubMemberPresence
        if presence and member.presence == presence.OnlineMobile then return -1 end
        return member.offline
    end
    if column == "suggested" then return member.order and member.order > 1 and member.order - 1 or nil end
    if column == "note" then return member.note and member.note:lower() end
end

local function displayedRosterSort()
    if rosterSort then return rosterSort, rosterSortDescending end
    if filter == "age" or filter == "promote" or filter == "new" then return "age", filter ~= "new" end
    if filter == "offline" then return "activity", true end
    if not classFilter then return "name", false end
end

function listView.searchQuery(frame)
    local text = readable(call(frame.search.GetText, frame.search), "string")
    if not text then return false end
    local query = text:match("^%s*(.-)%s*$")
    return query == "" and "" or Model.NameKey(query) or false
end

local function filterRows(permissions, statistics)
    local rows, promotionCount, inactiveCount = {}, 0, 0
    local checkedRoster = roster
    if not checkedRoster then return rows, promotionCount, inactiveCount end
    local query = listView.searchQuery(panel)
    local ownedProfile, now = profile, timestamp()
    if roster ~= checkedRoster or profile ~= ownedProfile then return end
    local days = ownedProfile.newcomerDays
    local sortColumn, descending = rosterSort, rosterSortDescending
    local sortValues = sortColumn and {}
    for _, member in ipairs(checkedRoster.rows) do
        local saved = ownedProfile.members[member.guid]
        if now and saved then updateTenure(member, saved, now) end
        local key = member.nameKey
        local promotion = matchesPromotion(member) and not whyUnavailable(promote, member, permissions)
        if roster ~= checkedRoster then return end
        -- Viewing known inactivity does not require a complete roster or removal privileges.
        local inactive = matchesInactive(member)
        if promotion then promotionCount = promotionCount + 1 end
        if inactive then inactiveCount = inactiveCount + 1 end
        if (not rankFilter or member.rank == rankFilter)
            and listView.matchesRosterCohort(member, statistics)
            and (query == "" or (query and key and key:find(query, 1, true)))
            and (filter == "all" or filter == "age"
                or (filter == "new" and listView.matchesNewcomer(member, days))
                or (filter == "promote" and promotion) or (filter == "offline" and inactive)) then
            rows[#rows + 1] = member
            if sortValues then sortValues[member] = rosterSortValue(member, statistics, sortColumn) end
        end
    end
    table.sort(rows, function(a, b)
        if sortValues then
            local left, right = sortValues[a], sortValues[b]
            if left ~= right then
                if left == nil then return false end
                if right == nil then return true end
                if descending then return left > right end
                return left < right
            end
        else
            if filter == "age" and a.ageSeconds ~= b.ageSeconds then return a.ageSeconds > b.ageSeconds end
            if filter == "promote" and a.age ~= b.age then return a.age > b.age end
            if filter == "new" and a.ageSeconds ~= b.ageSeconds then return a.ageSeconds < b.ageSeconds end
            if filter == "offline" and a.offline ~= b.offline then return a.offline > b.offline end
            if filter == "all" and classFilter then
                local aOnline, bOnline = online(a), online(b)
                if aOnline ~= bOnline then return aOnline end
            end
        end
        local aName, bName = a.name or "", b.name or ""
        if aName ~= bName then return aName < bName end
        return a.guid < b.guid
    end)
    return rows, promotionCount, inactiveCount
end

local function calendarDate(at)
    return date("%d.%m.%Y", at)
end

local function sizePage(page, height)
    if panel.page ~= page or (inCombat() and not panel.readOnly) then return end
    panel.pageHeight = height
    if nativeGuild.active then placeNativePanel()
    elseif panel:GetHeight() ~= height then panel:SetHeight(height) end
end

local function layoutFooter(visibleRows)
    local listHeight = math.max(1, visibleRows) * rosterRowHeight
    if inCombat() and not panel.readOnly then return end
    panel.wheelArea:SetHeight(nativeGuild.active and panel:GetHeight() - rosterListTop - rosterFooterHeight - rosterPadding or listHeight)
    panel.footer:SetHeight(rosterFooterHeight)
    sizePage("roster", nativeGuild.active and maximumHeight or rosterListTop + listHeight + rosterFooterHeight + rosterPadding)
end

local function tenureText(member)
    local entered = member.joined or member.journalJoined
    local hours = math.floor(member.ageSeconds / 3600)
    if entered then
        local prefix = member.joined and "" or "~"
        local date = calendarDate(entered)
        if member.age > 0 then return L("%s%d дн. · %s"):format(prefix, member.age, date) end
        if hours > 0 then return L("%s%d ч. · %s"):format(prefix, hours, date) end
        return L("%sМенее часа · %s"):format(prefix, date)
    end
    if member.age > 0 then return L("Не менее %d дн."):format(member.age) end
    if hours > 0 then return L("Не менее %d ч."):format(hours) end
    return L("В учёте менее часа")
end

memberDetails = function(row)
    local member = row.member
    local lines, character = {}, {}
    local function add(value, caption)
        if value and value ~= "—" and value ~= "" then
            lines[#lines + 1] = caption and (L(caption) .. ": " .. value) or value
        end
    end
    if row.level:GetText() ~= "—" then character[#character + 1] = L("Ур.") .. " " .. row.level:GetText() end
    if row.class:GetText() ~= "—" then character[#character + 1] = row.class:GetText() end
    local race = member.race and readable(call(C_CreatureInfo and C_CreatureInfo.GetRaceInfo, member.race), "table")
    local raceName = race and readableNote(race.raceName)
    if raceName then character[#character + 1] = raceName end
    add(table.concat(character, " · "))
    add(row.rank:GetText(), "Ранг")
    if member.protected then add(L("Защищён")) end
    add(row.age:GetText(), "В гильдии")
    add(row.activity:GetText(), "Активность")
    add(member.zone, "Зона")
    local function profession(name, rank)
        if name then add(rank and (name .. " (" .. rank .. ")") or name, "Профессия") end
    end
    profession(member.profession, member.professionRank)
    profession(member.secondProfession, member.secondRank)
    if member.achievementPoints then add(tostring(member.achievementPoints), "Очки достижений") end
    add(member.note, "Заметка")
    add(member.officerNote, "Заметка офицера")
    return lines
end

local function render()
    if not panel or not panel:IsShown() then return end
    local checkedRoster = roster
    local statistics = checkedRoster and rosterStatistics(checkedRoster)
    local total = statistics and statistics.total
    local subtitle = guild and L("Ждём состав гильдии…") or L("Нет данных о текущей гильдии")
    if statistics then
        if statistics.complete and statistics.unknownPresence == 0 then
            subtitle = L("%s  ·  %d в гильдии  ·  %d онлайн"):format(checkedRoster.name, total, statistics.online)
        else
            local memberCount = statistics.total and (L("Всего") .. ": " .. statistics.total)
                or L("Загружено участников: %d"):format(statistics.loaded)
            subtitle = checkedRoster.name .. "  ·  " .. memberCount .. "  ·  " .. L("Онлайн") .. ": " .. onlineCount(statistics)
        end
    end
    if panel.readOnly then subtitle = subtitle .. "  ·  " .. L("Только просмотр") end
    panel.subtitle:SetText(subtitle)
    if panel.page == "rules" then
        listView.renderRules()
        return
    elseif panel.page == "history" then
        listView.renderHistory()
        return
    elseif panel.page ~= "roster" then return end
    local ownerPanel = panel
    ownerPanel.rankMenu:Sync(checkedRoster)
    if panel ~= ownerPanel or roster ~= checkedRoster or panel.page ~= "roster" then return end
    local permissions = {}
    local rows, promotionCount, inactiveCount = filterRows(permissions, statistics)
    if not rows or roster ~= checkedRoster or panel.page ~= "roster" then return end
    panel.promotionTab:SetText((L("К повышению (%d)")):format(promotionCount))
    panel.inactiveTab:SetText((L("Неактивные (%d)")):format(inactiveCount))
    local visibleCapacity = panel.rosterCapacity
    local maxOffset = math.max(0, #rows - visibleCapacity)
    offset = math.max(0, math.min(offset, maxOffset))
    local selected
    local presence = Enum and Enum.ClubMemberPresence
    for _, row in ipairs(rows) do
        if row.guid == selection then selected = row break end
    end
    if not selected then selection = nil end
    local combat = inCombat()
    if roster ~= checkedRoster then return end
    if not combat or panel.readOnly then
        for index = #panel.rows + 1, math.min(visibleCapacity, #rows) do panel.addRosterRow(index) end
    end
    local appearanceByClass = {}
    local showPromotion = filter == "promote"
    panel.headings.suggested:SetShown(showPromotion)
    local activeSort, descending = displayedRosterSort()
    for key, heading in pairs(panel.headings) do
        local selected = key == activeSort
        heading.arrow:SetText(selected and (descending and "↓" or "↑") or "")
        heading.caption:SetTextColor(selected and 0.96 or 0.78, selected and 0.84 or 0.74, selected and 0.63 or 0.66)
    end
    local noteX = showPromotion and noteXWithSuggestion or rankSuggestionX
    local width = panel:GetWidth()
    local extra = math.max(0, width - windowWidth)
    local nameExtra = math.floor(extra / 3)
    if (not combat or panel.readOnly) and (panel.noteX ~= noteX or panel.rosterWidth ~= width) then
        panel.noteX, panel.rosterWidth = noteX, width
        local function placeColumn(field, x, y, fieldWidth)
            field:ClearAllPoints()
            field:SetPoint("TOPLEFT", x, y)
            field:SetWidth(fieldWidth)
        end
        local columns = {}
        for index, column in ipairs(rosterColumns) do
            local key, x, fieldWidth = column[1], column[2], column[3]
            if key == "name" then
                fieldWidth = fieldWidth + nameExtra
            elseif key == "note" then
                x = noteX + nameExtra
                fieldWidth = noteXWithSuggestion + noteDefaultWidth - noteX + extra - nameExtra
                    + (panel.readOnly and 82 or 0)
            else
                x = x + nameExtra
            end
            columns[index] = { key, x, fieldWidth }
            placeColumn(panel.headings[key], x + 16, -131, fieldWidth)
        end
        for _, row in ipairs(panel.rows) do
            row:SetWidth(width - 32)
            for _, column in ipairs(columns) do
                placeColumn(row[column[1]], column[2], -2, column[3])
            end
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", 207 + nameExtra, 0)
        end
        panel.wheelArea:SetWidth(width - 32)
        panel.footer:SetWidth(width)
    end
    for index, row in ipairs(panel.rows) do
        local member = index <= visibleCapacity and rows[offset + index] or nil
        row.member = member
        if not member then hideMemberTooltip(row) end
        row:SetShown(member ~= nil)
        combat = combat or inCombat()
        if roster ~= checkedRoster then return end
        if not combat then
            row.actionGroup:SetShown(member ~= nil)
            local actionable = member ~= nil and not pendingAction
                and (filter ~= "offline" or not whyUnavailable(remove, member, permissions))
            if roster ~= checkedRoster then return end
            for _, control in ipairs(row.controls) do
                local enabled = actionable and not whyUnavailable(control.action, member, permissions)
                combat = inCombat()
                if roster ~= checkedRoster then return end
                if combat then break end
                control:SetEnabled(enabled)
            end
        end
        row.icon:SetShown(false)
        if member then
            local linked = member.guid == selection
            Window.RowTint(row.background, index, linked)
            row.name:SetText(member.name or L("Имя недоступно"))
            local key = member.nativeGuid:lower()
            local level, classID = statistics.levelByGuid[key], statistics.classByGuid[key]
            row.level:SetText(level and tostring(level) or "—")
            row.class:SetText(classID and classID ~= 0 and className(classID) or "—")
            if classID and not appearanceByClass[classID] then
                local info = classInfo(classID)
                local atlas, coords = Window.ClassIconAppearance(info and info.token)
                appearanceByClass[classID] = { atlas, coords }
            end
            if roster ~= checkedRoster or panel.page ~= "roster" then return end
            local appearance = classID and appearanceByClass[classID]
            Window.PaintClassIcon(row.icon, appearance and appearance[1], appearance and appearance[2])
            row.rank:SetText(member.rank or "—")
            row.age:SetText(tenureText(member))
            local nextRank = member.order and roster.ranksByOrder[member.order - 1]
            row.suggested:SetText(showPromotion and (nextRank or L("След. ранг")) or "")
            row.note:SetText(member.note or "—")
            local activity = "—"
            if member.offline then
                if member.offline == 0 then activity = L("Менее часа назад")
                elseif member.offline >= 24 then activity = (L("%d дн. назад")):format(math.floor(member.offline / 24))
                else activity = (L("%d ч. назад")):format(member.offline) end
            elseif online(member) then
                activity = L("В игре")
            elseif presence and member.presence == presence.OnlineMobile then
                activity = L("Мобильный чат")
            end
            row.activity:SetText(activity)
            if online(member) then
                row.activity:SetTextColor(0.53, 0.86, 0.73)
            else
                row.activity:SetTextColor(0.76, 0.72, 0.65)
            end
            if hoveredMember and hoveredMember.row == row then
                local updated = tooltipValues(row)
                for key, value in ipairs(hoveredMember.values) do
                    if updated[key] ~= value or hoveredMember.guild ~= guild then
                        hideMemberTooltip(row)
                        break
                    end
                end
            end
        end
    end
    local range = #rows > 0 and ("%d–%d / "):format(offset + 1, math.min(offset + visibleCapacity, #rows)) or ""
    local count = ""
    if total then
        count = L("%s%d  ·  В гильдии %d"):format(range, #rows, total)
    elseif statistics then
        count = range .. #rows .. "  ·  " .. L("Загружено участников: %d"):format(statistics.loaded)
    end
    panel.count:SetText(count)
    panel.previous:SetEnabled(offset > 0)
    panel.next:SetEnabled(offset < maxOffset)
    for _, button in ipairs(panel.filters) do button:SetEnabled(filter ~= button.mode) end
    panel.rankFilter:SetText(rankFilter or L("Все ранги"))
    panel.rankFilter:SetEnabled(checkedRoster ~= nil and #checkedRoster.ranks > 0 and (panel.readOnly or not combat))
    panel.activityChip:SetShown(activityFilter ~= nil)
    if activityFilter then
        panel.activityChip:SetText(L(activityFilters[activityFilter.cohort]):format(activityFilter.days))
        if activityFilter.cohort == 3 and total and total > statistics.loaded then
            panel.filterHint:SetText(L("Не загружено: %d"):format(total - statistics.loaded))
        else
            panel.filterHint:SetText("")
        end
    else
        panel.filterHint:SetText(filterHints[filter] and L(filterHints[filter]) or "")
    end
    panel.classFilter:SetShown(classFilter ~= nil)
    if classFilter then
        local id = classFilter
        local name = className(id)
        if roster ~= checkedRoster or classFilter ~= id then return end
        if classLevelFilter then
            panel.classFilter:SetText(("%s · %d–%d ×"):format(name, classLevelFilter.min, classLevelFilter.max))
        else
            panel.classFilter:SetText(L("Класс: %s ×"):format(name))
        end
    end
    panel.protection:SetEnabled(selected ~= nil and selected.isSelf == false and not pendingAction)
    panel.protection:SetText(selected and selected.protected and L("Снять защиту") or L("Защитить"))
    local threshold = thresholds[filter]
    panel.days:SetShown(threshold ~= nil)
    panel.daysLabel:SetShown(threshold ~= nil)
    if threshold then
        panel.daysLabel:SetText(L(threshold.label))
        if not panel.days:HasFocus() then
            panel.days:SetText(tostring(profile and profile[threshold.key] or 7))
        end
    end
    panel.empty:SetText(roster and #rows == 0 and L("По выбранным фильтрам участников нет.") or "")
    local status = pendingAction and (L("Ждём обновления состава: ") .. pendingAction.target.name) or actionStatus
    if not status and selected then status = whyUnavailable(remove, selected, permissions) end
    if roster ~= checkedRoster or panel.page ~= "roster" then return end
    local detail = selected and (selected.protected and L("Защищён") or selected.zone)
    panel.actionStatus:SetText(status or detail or "")
    layoutFooter(math.min(visibleCapacity, #rows))
end

local function scrollBy(rows)
    offset = offset + rows
    render()
end

local function scrollWithWheel(_, delta)
    if delta > 0 then
        scrollBy(-3)
    elseif delta < 0 then
        scrollBy(3)
    end
end

local function refresh()
    snapshot()
    render()
    renderActivity()
    if renderClasses then renderClasses() end
end

local function requestRoster()
    if guildContext() then call(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster) end
end

function listView.samePressedView(pressed)
    local owner = pressed.owner
    if panel ~= owner then return false end
    local query = listView.searchQuery(owner)
    local sort, descending = displayedRosterSort()
    return panel == owner and query == pressed.query and filter == pressed.filter and activityFilter == pressed.activity
        and classFilter == pressed.class and classLevelFilter == pressed.levels
        and rankFilter == pressed.rankFilter and sort == pressed.sort and descending == pressed.descending
end

local function prepareRowAction(button, row, mouseButton, down)
    local pressed = button.pressed
    button.pressed, button.removalTarget, button.actionGuild = nil, nil, nil
    if inCombat() then return end
    button:SetAttribute("macrotext", nil)
    if panel.page ~= "roster" or not row:IsVisible() or down or mouseButton ~= "LeftButton" or not pressed or pendingAction or guild ~= pressed.guild
        or not listView.samePressedView(pressed) then return end
    if not row.member or row.member.guid ~= pressed.guid then return end
    local revision = listView.revision
    snapshot()
    local checkedRoster = roster
    local current = checkedRoster and checkedRoster.byGuid[pressed.guid]
    local action = button.action
    if guild ~= pressed.guild or not listView.sameMembership(current, pressed)
        or current.name ~= pressed.name or current.order ~= pressed.order
        or current.note ~= pressed.note or current.officerNote ~= pressed.officerNote
        or current.rank ~= pressed.rank or not actionMatchesView(action, current, rosterStatistics(checkedRoster))
        or roster ~= checkedRoster or whyUnavailable(action, current)
        or guildContext() ~= pressed.guild or inCombat() or roster ~= checkedRoster or pendingAction
        or panel.page ~= "roster" or not listView.samePressedView(pressed)
        -- Reading the current search text can dispatch another roster update.
        or inCombat() or not row:IsVisible() or roster ~= checkedRoster or pendingAction or panel.page ~= "roster"
        or not row.member or row.member.guid ~= pressed.guid or listView.revision ~= revision then return end
    button:SetAttribute("macrotext", "/stopmacro [combat]\n" .. action.command .. " " .. current.name)
    button.removalTarget, button.actionGuild = current, pressed.guild
end

local function finishRowAction(button)
    if not inCombat() then button:SetAttribute("macrotext", nil) end
    local target, actionGuild = button.removalTarget, button.actionGuild
    button.removalTarget, button.actionGuild = nil, nil
    if not target or guildContext() ~= actionGuild or guild ~= actionGuild then render() return end
    local attempt = { action = button.action, target = target }
    pendingAction, actionStatus = attempt, nil
    render()
    requestRoster()
    C_Timer.After(5, function()
        if pendingAction ~= attempt then return end
        refresh()
        if pendingAction ~= attempt then return end
        listView.unconfirmedAction(target)
        render()
    end)
end

local function label(parent, x, y, width, text, font)
    local item = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    Locale.Font(item, font == "GameFontNormalLarge" and 19 or 14)
    if font == "GameFontNormalLarge" then item:SetTextColor(0.95, 0.91, 0.81)
    elseif font == "GameFontNormal" then item:SetTextColor(0.73, 0.69, 0.61) end
    item:SetPoint("TOPLEFT", x, y)
    item:SetSize(width, 19)
    item:SetJustifyH("LEFT")
    item:SetMaxLines(1)
    Locale.Bind(item, text or "")
    return item
end

local function button(parent, x, y, width, text, click, secureTemplate, danger)
    local template = secureTemplate and "BackdropTemplate," .. secureTemplate or "BackdropTemplate"
    local item = CreateFrame("Button", nil, parent, template)
    item:SetSize(width, 24)
    item:SetPoint("TOPLEFT", x, y)
    item:SetBackdrop(surface)
    local caption = item:CreateFontString(nil, "OVERLAY")
    Locale.Font(caption, 14)
    if text == "×" or text == "↑" or text == "↓" or text == "‹" or text == "›" then Locale.KeepReadable(caption) end
    caption:SetPoint("CENTER")
    item:SetFontString(caption)
    Locale.Bind(item, text)
    if click then item:SetScript("OnClick", click) end
    local function paint(hot)
        local enabled = item:IsEnabled()
        local style = "plain"
        if item.tab then style = enabled and "tab" or "current"
        elseif not enabled then style = "disabled" hot = false
        elseif danger then style = "danger" end
        Window.PaintControl(item, caption, style, hot and enabled)
    end
    item:SetScript("OnEnter", function() paint(true) end)
    item:SetScript("OnLeave", function() paint(false) end)
    item:SetScript("OnEnable", function() paint(false) end)
    item:SetScript("OnDisable", function() paint(false) end)
    function item:SetTab()
        self.tab = true
        Window.MarkTab(self)
        paint(false)
    end
    paint(false)
    return item
end

function listView.buildScroll(frame, top, refreshList, footerHeight)
    local function move(amount)
        local nextOffset = math.max(0, math.min(frame.offset + amount, frame.maxOffset or 0))
        if nextOffset == frame.offset then return end
        frame.offset = nextOffset
        refreshList()
    end
    frame.offset, frame.capacity = 0, pageSize
    frame.paging = label(frame, 0, 0, 98)
    Locale.KeepReadable(frame.paging)
    frame.paging:SetJustifyH("RIGHT")
    frame.paging:ClearAllPoints()
    frame.paging:SetPoint("BOTTOMRIGHT", -102, 10)
    frame.previous = button(frame, 0, 0, 37, "‹", function() move(-frame.capacity) end)
    frame.next = button(frame, 0, 0, 37, "›", function() move(frame.capacity) end)
    frame.previous:ClearAllPoints()
    frame.previous:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -59, 7)
    frame.next:ClearAllPoints()
    frame.next:SetPoint("BOTTOMRIGHT", -16, 7)
    local scroll = CreateFrame("Slider", nil, frame)
    frame.scroll = scroll
    scroll:SetOrientation("VERTICAL")
    scroll:SetWidth(8)
    scroll:SetPoint("TOPRIGHT", -5, -top)
    scroll:SetPoint("BOTTOMRIGHT", -5, footerHeight or listFooterHeight)
    scroll:SetValueStep(1)
    local track = scroll:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.25, 0.22, 0.18, 0.65)
    local thumb = scroll:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(8, 24)
    thumb:SetColorTexture(0.64, 0.51, 0.34, 1)
    scroll:SetThumbTexture(thumb)
    scroll:EnableMouse(true)
    scroll:SetScript("OnValueChanged", function(_, value)
        if not frame.syncingScroll then move(math.floor(value + 0.5) - frame.offset) end
    end)
    local function wheel(_, delta)
        if delta ~= 0 then move(delta > 0 and -3 or 3) end
    end
    for _, widget in ipairs({ frame, scroll }) do
        widget:EnableMouseWheel(true)
        widget:SetScript("OnMouseWheel", wheel)
    end
end

function listView.layoutScroll(frame, top, rowHeight, total, footerHeight, standaloneRows)
    footerHeight = footerHeight or listFooterHeight
    local available = nativeGuild.active and panel:GetHeight() - pageTop
    local capacity = available and math.max(1, math.floor((available - top - footerHeight) / rowHeight)) or (standaloneRows or pageSize)
    frame.capacity = capacity
    frame.maxOffset = math.max(0, total - capacity)
    frame.offset = math.min(frame.offset, frame.maxOffset)
    frame.paging:SetText(total > 0 and ("%d–%d / %d"):format(frame.offset + 1,
        math.min(frame.offset + capacity, total), total) or "0")
    frame.paging:SetShown(total > 0)
    frame.previous:SetShown(frame.maxOffset > 0)
    frame.next:SetShown(frame.maxOffset > 0)
    frame.previous:SetEnabled(frame.offset > 0)
    frame.next:SetEnabled(frame.offset < frame.maxOffset)
    frame.syncingScroll = true
    frame.scroll:SetMinMaxValues(0, math.max(1, frame.maxOffset))
    frame.scroll:SetValue(frame.offset)
    frame.scroll:SetShown(frame.maxOffset > 0)
    frame.syncingScroll = false
    local height = top + math.max(1, math.min(total, capacity)) * rowHeight + footerHeight
    frame:SetHeight(available or height)
    return height
end

local function configureActionButton(button, prepareClick, finishClick)
    button:RegisterForClicks("LeftButtonUp")
    button:SetAttribute("type1", "macro")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PreClick", prepareClick)
    button:HookScript("PostClick", finishClick)
    if RegisterStateDriver then RegisterStateDriver(button, "visibility", "[combat] hide; show") end
end

local function input(parent, x, y, width, limit)
    local item = CreateFrame("EditBox", nil, parent)
    Window.StyleInput(item)
    item:SetSize(width, 25)
    item:SetPoint("TOPLEFT", x, y)
    Locale.Font(item, 14)
    item:SetAutoFocus(false)
    item:SetMaxLetters(limit)
    item:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return item
end

local function fitRoster(frame)
    Window.Fit(frame, windowWidth, maximumHeight)
end

local nativeTabKeys = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }

local function closeNativePage()
    nativeGuild.pending = nil
    if nativeGuild.active and panel and panel:IsShown() and (panel.readOnly or not inCombat()) then panel:Hide() end
end

local function nativeGuildSelected(frame)
    local key = guildContext()
    if not key then return false end
    local mode = call(frame.GetDisplayMode, frame)
    local modes = COMMUNITIES_FRAME_DISPLAY_MODES
    if (not modes or mode ~= modes.MINIMIZED)
        and addon.GuildIdentity.ClubKey(call(frame.GetSelectedClubId, frame)) == key then
        return true, key, mode
    end
    return false
end

function nativeGuild.updateSelection(active)
    nativeGuild.tab:SetChecked(active)
    if active then
        if nativeGuild.dimmedChecks then return end
        local dimmed = {}
        nativeGuild.dimmedChecks = dimmed
        -- Keep Blizzard's selected page. Only suppress its checked artwork while the overlay is visible.
        for _, key in ipairs(nativeTabKeys) do
            local tab = nativeGuild.frame[key]
            local texture = tab and call(tab.GetCheckedTexture, tab)
            local alpha = texture and readable(call(texture.GetAlpha, texture), "number")
            if alpha and alpha > 0 and alpha <= 1 then
                dimmed[texture] = alpha
                texture:SetAlpha(0)
            end
        end
    elseif nativeGuild.dimmedChecks then
        local dimmed = nativeGuild.dimmedChecks
        nativeGuild.dimmedChecks = nil
        for texture, alpha in pairs(dimmed) do
            if readable(call(texture.GetAlpha, texture), "number") == 0 then texture:SetAlpha(alpha) end
        end
    end
end

local function updateNativeTab()
    local frame = nativeGuild.frame
    if not frame then return end
    local pending = nativeGuild.pending
    local available, key, mode = nativeGuildSelected(frame)
    if nativeGuild.pending ~= pending then return end
    if not available or (nativeGuild.active and mode ~= nativeGuild.mode) then
        closeNativePage()
    elseif pending and pending.guild ~= key then
        nativeGuild.pending = nil
    end
    local tab = nativeGuild.tab
    tab:SetShown(available)
    nativeGuild.updateSelection(nativeGuild.active == true and panel:IsShown() and frame:IsShown())
    tab.tooltip = L("Управление гильдией")
    if not available then return end
    -- Match the spacing of the native guild tabs, including when a tab is hidden.
    for index = #nativeTabKeys, 1, -1 do
        local anchor = frame[nativeTabKeys[index]]
        if anchor and anchor:IsShown() then
            if nativeGuild.anchor ~= anchor then
                tab:ClearAllPoints()
                tab:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -20)
                nativeGuild.anchor = anchor
            end
            break
        end
    end
end

local function arrangeManagementTabs(frame, embedded)
    local tabs = frame.tabOrder
    local width = embedded and frame:GetWidth() or windowWidth
    local gap, inset = embedded and 4 or 6, 16
    local available = width - 2 * inset - (#tabs - 1) * gap
    local minimumTotal = 0
    for _, tab in ipairs(tabs) do
        local caption = tab:GetFontString()
        Locale.Font(caption, embedded and 16 or 14)
        local measured = embedded and call(caption.GetUnboundedStringWidth, caption)
        tab.minimumWidth = readable(measured, "number") and measured > 0 and measured < math.huge
            and math.max(tab.baseWidth, measured + 14) or tab.baseWidth
        minimumTotal = minimumTotal + tab.minimumWidth
    end
    local x = inset
    for _, tab in ipairs(tabs) do
        local tabWidth = tab.baseWidth
        if embedded then
            tabWidth = available >= minimumTotal
                and tab.minimumWidth + (available - minimumTotal) * tab.baseWidth / frame.tabWidth
                or available * tab.minimumWidth / minimumTotal
        end
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -36)
        tab:SetSize(tabWidth, embedded and 27 or 24)
        local caption = tab:GetFontString()
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", tab, "LEFT", 5, 0)
        caption:SetPoint("RIGHT", tab, "RIGHT", -5, 0)
        caption:SetJustifyH("CENTER")
        caption:SetMaxLines(1)
        x = x + tabWidth + gap
    end
end

placeNativePanel = function()
    local host, frame, ownerPanel = nativeGuild.host, nativeGuild.frame, panel
    if not nativeGuild.active or not host:IsVisible() or (not ownerPanel.readOnly and inCombat()) then return false end
    if panel ~= ownerPanel or nativeGuild.frame ~= frame or not nativeGuild.active then return false end
    local revision = (nativeGuild.placementRevision or 0) + 1
    nativeGuild.placementRevision = revision
    local function ownsPlacement()
        local locked = not ownerPanel.readOnly and inCombat()
        return not locked and nativeGuild.placementRevision == revision and nativeGuild.active
            and nativeGuild.frame == frame and panel == ownerPanel
    end
    local function finiteGeometry(value)
        return readable(value, "number") and value > -math.huge and value < math.huge
    end
    local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
    if not ok then return false end
    local hostScale, rootScale = call(frame.GetEffectiveScale, frame), call(UIParent.GetEffectiveScale, UIParent)
    if not (finiteGeometry(left) and finiteGeometry(bottom) and finiteGeometry(width) and finiteGeometry(height)
        and finiteGeometry(hostScale) and finiteGeometry(rootScale))
        or width <= 2 * nativeSideInset or height <= nativeTopInset + nativeBottomInset
        or hostScale <= 0 or rootScale <= 0 then return false end
    left, bottom = left + nativeSideInset, bottom + nativeBottomInset
    width, height = width - 2 * nativeSideInset, height - nativeTopInset - nativeBottomInset
    -- Reserve the normal page height so small lists and tab changes do not move the controls.
    local fillsWorkspace = panel.page == "roster" or panel.page == "journal" or panel.page == "history" or panel.page == "rules"
    local requiredHeight = fillsWorkspace and maximumHeight or math.max(maximumHeight, panel.pageHeight)
    local widthFit = width / windowWidth
    local fit = math.min(widthFit, height / requiredHeight)
    local scale = fit * hostScale / rootScale
    local x, y = left / fit, (bottom + height) / fit
    local logicalWidth, logicalHeight = fit == widthFit and windowWidth or width / fit, height / fit
    if not (finiteGeometry(scale) and finiteGeometry(x) and finiteGeometry(y)
        and finiteGeometry(logicalWidth) and finiteGeometry(logicalHeight)) or scale <= 0 then return false end
    local capacity = math.max(pageSize, math.floor((logicalHeight - rosterListTop - rosterFooterHeight - rosterPadding) / rosterRowHeight))
    local previousWidth, previousHeight = call(ownerPanel.GetWidth, ownerPanel), call(ownerPanel.GetHeight, ownerPanel)
    if not (finiteGeometry(previousWidth) and finiteGeometry(previousHeight)) or not ownsPlacement() then return false end
    local widthChanged = math.abs(previousWidth - logicalWidth) >= 0.01
    local heightChanged = math.abs(previousHeight - logicalHeight) >= 0.01
    local rosterChanged = panel.rosterCapacity ~= capacity or widthChanged
    panel.rosterCapacity = capacity
    if previousWidth ~= logicalWidth or previousHeight ~= logicalHeight then
        ownerPanel:SetSize(logicalWidth, logicalHeight)
        if not ownsPlacement() then return false end
    end
    if widthChanged then
        arrangeManagementTabs(panel, true)
        if not ownsPlacement() then return false end
        panel.subtitle:SetWidth(logicalWidth - 172)
    end
    if panel.pageHost.contentWidth ~= logicalWidth then
        panel.pageHost.contentWidth = logicalWidth
    end
    panel.pageHost.contentHeight = logicalHeight - pageTop
    if widthChanged or heightChanged then panel.workspaceGeometryChanged = true end
    local position = nativeGuild.position
    if not position or position.scale ~= scale or position.x ~= x or position.y ~= y then
        -- Mirror the host geometry against UIParent, keeping secure controls out of Blizzard's frame hierarchy.
        panel:SetScale(scale)
        if not ownsPlacement() then return false end
        panel:ClearAllPoints()
        if not ownsPlacement() then return false end
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        if not ownsPlacement() then return false end
        nativeGuild.position = { scale = scale, x = x, y = y }
    end
    return true, rosterChanged
end

local function installNativeTab()
    if nativeGuild.frame then return true end
    local frame = CommunitiesFrame
    if not frame or not frame.ChatTab or not frame.RosterTab then return false end
    local tab = CreateFrame("CheckButton", nil, frame, "CommunitiesFrameTabTemplate")
    tab:SetPoint("TOPLEFT", frame.ChatTab, "BOTTOMLEFT", 0, -20)
    tab.Icon:SetTexture("Interface\\AddOns\\GuildWelcomeForever\\Media\\Icon")
    tab:RegisterForClicks("LeftButtonUp")
    tab:SetScript("OnClick", function(self)
        -- CheckButtons toggle on click. Selection reflects whether the panel is actually shown.
        self:SetChecked(nativeGuild.active == true and panel:IsShown())
        if not nativeGuildSelected(frame) then return end
        if (nativeGuild.active and (not inCombat() or panel.readOnly)) or nativeGuild.pending then closeNativePage()
        else addon.OpenGuildManagement(nil, nativeGuild.page or "roster", frame) end
    end)
    local host = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    host:Hide()
    host:SetPoint("TOPLEFT", frame, "TOPLEFT", nativeSideInset, -nativeTopInset)
    host:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -nativeSideInset, nativeBottomInset)
    -- Match the Group Finder overlay strata. Native chat controls can use very high frame levels.
    host:SetFrameStrata("DIALOG")
    host:EnableMouse(true)
    host:EnableMouseWheel(true)
    Window.Style(host)
    host:SetBackdropBorderColor(0, 0, 0, 0)
    host:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + elapsed
        if self.elapsed < 0.1 then return end
        self.elapsed = 0
        local placed, changed = placeNativePanel()
        if not placed then return end
        local geometryChanged = panel.workspaceGeometryChanged
        panel.workspaceGeometryChanged = false
        if panel.page == "roster" and (changed or geometryChanged) then
            render()
        elseif geometryChanged then
            if panel.page == "journal" then renderActivity()
            elseif panel.page == "statistics" then renderClasses()
            elseif panel.page == "recruitment" and addon.ReflowDockedRecruitment then addon.ReflowDockedRecruitment(panel.pageHost)
            elseif panel.page == "welcome" and addon.ReflowDockedWelcome then addon.ReflowDockedWelcome(panel.pageHost)
            elseif panel.page == "history" or panel.page == "rules" then render() end
        end
    end)
    nativeGuild.frame, nativeGuild.tab, nativeGuild.host = frame, tab, host
    frame:HookScript("OnShow", updateNativeTab)
    frame:HookScript("OnHide", closeNativePage)
    for _, key in ipairs(nativeTabKeys) do
        if frame[key] then frame[key]:HookScript("OnClick", closeNativePage) end
    end
    if type(hooksecurefunc) == "function" then
        for _, method in ipairs({ "SetDisplayMode", "SelectClub" }) do
            if type(frame[method]) == "function" then
                hooksecurefunc(frame, method, updateNativeTab)
            end
        end
    end
    updateNativeTab()
    return true
end

local function openNativeGuild()
    local key, id = guildContext()
    if not key then return end
    if not CommunitiesFrame or not CommunitiesFrame:IsShown() then
        if type(ToggleCommunitiesFrame) == "function" then call(ToggleCommunitiesFrame)
        elseif GuildMicroButton then call(GuildMicroButton.Click, GuildMicroButton) end
    end
    if not installNativeTab() then return end
    local frame = nativeGuild.frame
    if not frame:IsShown() then return end
    if addon.GuildIdentity.ClubKey(call(frame.GetSelectedClubId, frame)) ~= key then call(frame.SelectClub, frame, id) end
    if nativeGuildSelected(frame) then return frame end
end

local activityLabels = { remove = "Исключил", join = "Вступил", quit = "Вышел" }

local function journalCharacter(member, statistics, appearances)
    if not member then return end
    local key = member.nativeGuid:lower()
    local classID = statistics.classByGuid[key]
    if classID and classID ~= 0 and not appearances[classID] then
        local info = classInfo(classID)
        local atlas, coords = Window.ClassIconAppearance(info and info.token)
        appearances[classID] = { atlas, coords }
    end
    return statistics.levelByGuid[key], appearances[classID]
end

local function paintJournalCharacter(cell, level, appearance)
    local atlas, coords
    if appearance then atlas, coords = unpack(appearance, 1, 2) end
    Window.PaintClassIcon(cell.icon, atlas, coords)
    local iconWidth = (atlas or coords) and 20 or 0
    local inset = iconWidth + (level and 22 or 0)
    cell.level:SetText(level and tostring(level) or "")
    cell.level:ClearAllPoints()
    cell.level:SetPoint("TOPLEFT", cell.x + iconWidth, -3)
    cell.name:ClearAllPoints()
    cell.name:SetPoint("TOPLEFT", cell.x + inset, -3)
    cell.name:SetWidth(cell.width - inset)
end

local function arrangeJournal(frame, width, rankBy)
    if frame.layoutWidth == width and frame.layoutRank == rankBy then return end
    frame.layoutWidth, frame.layoutRank = width, rankBy
    frame:SetWidth(width)
    frame.summary:SetWidth(width - 32)
    frame.personal:SetWidth(width - 181)
    local span = width - 32
    local fractions = rankBy and { 0.48, 0.26, 0.26, 0 } or { 0.31, 0.18, 0.32, 0.19 }
    for _, row in ipairs(frame.entries) do row:SetWidth(span) end
    local x = 0
    for column, fraction in ipairs(fractions) do
        local columnWidth = span * fraction
        local heading = frame.headings[column]
        heading:ClearAllPoints()
        heading:SetPoint("TOPLEFT", 16 + x, -56)
        heading:SetWidth(math.max(1, columnWidth - 8))
        heading:SetShown(fraction > 0)
        for _, row in ipairs(frame.entries) do
            local text = row.columns[column]
            text:ClearAllPoints()
            text:SetPoint("TOPLEFT", x, -3)
            text:SetWidth(math.max(1, columnWidth - 8))
            text:SetShown(fraction > 0)
            local cell = column == 1 and row.firstCharacter or column == 3 and row.secondCharacter
            if cell then
                cell.x, cell.width = x, columnWidth - 8
                cell.icon:ClearAllPoints()
                cell.icon:SetPoint("LEFT", x, 0)
            end
        end
        x = x + columnWidth
    end
end

renderActivity = function()
    local frame = activityWindow
    if not frame or not frame:IsShown() then return end
    frame.revision = frame.revision + 1
    local revision, owner, data, currentRoster = frame.revision, guild, journalActivity, roster
    local function ownsRender()
        return frame.revision == revision and guild == owner and journalActivity == data
            and roster == currentRoster and frame:IsShown()
    end
    local current = owner and guildContext()
    if not ownsRender() then return end
    local visibleData = owner and current == owner and data
    local byName = visibleData and currentRoster and currentRoster.byName or {}
    local appearances = {}
    local list = visibleData and visibleData.rows or {}
    local rankBy = frame.rankBy
    if rankBy then
        list = {}
        for _, actor in pairs(visibleData and visibleData.actors or {}) do
            if actor[rankBy] > 0 then list[#list + 1] = actor end
        end
        local other = rankBy == "invite" and "remove" or "invite"
        table.sort(list, function(a, b)
            if a[rankBy] ~= b[rankBy] then return a[rankBy] > b[rankBy] end
            if a[other] ~= b[other] then return a[other] > b[other] end
            return a.name < b.name
        end)
    end
    if frame.owner ~= owner then frame.owner, frame.offset = owner, 0 end
    local height = listView.layoutScroll(frame, journalTop, journalRowHeight, #list)
    for index = #frame.entries + 1, math.min(frame.capacity, #list) do frame.addRow(index) end
    arrangeJournal(frame, panel:GetWidth(), rankBy ~= nil)
    local statistics = #list > 0 and currentRoster and visibleData and rosterStatistics(currentRoster)
    local timedOut = owner == current and journalWait and journalWait.timedOut
    local summary = timedOut and L("Журнал гильдии") .. L(" · часть данных недоступна")
        or L("Ждём данные журнала WoW. При необходимости нажми «Обновить».")
    if visibleData then
        summary = #list == 0 and L("В доступном журнале нет таких записей") or
            (L("%d %s · доступный журнал WoW")):format(#list, rankBy and L("участников") or L("событий"))
        if rankBy or visibleData.total ~= #list then summary = summary .. L(" · записей получено: %d"):format(visibleData.total) end
        if timedOut or visibleData.unread > 0 then summary = summary .. L(" · часть данных недоступна") end
    end
    frame.summary:SetText(summary)
    local selfActor = visibleData and visibleData.selfKey and visibleData.actors[visibleData.selfKey]
    frame.personal:SetText(visibleData and visibleData.selfKey and (L("Твои записи в журнале · приглашения %d · исключения %d"))
        :format(selfActor and selfActor.invite or 0, selfActor and selfActor.remove or 0) or "")
    frame.eventsTab:SetEnabled(not not rankBy)
    frame.invitesTab:SetEnabled(rankBy ~= "invite")
    frame.removalsTab:SetEnabled(rankBy ~= "remove")
    frame.headings[1]:SetText(rankBy and L("Участник") or L("Кто"))
    frame.headings[2]:SetText(rankBy and L("Приглашения") or L("Действие"))
    frame.headings[3]:SetText(rankBy and L("Исключения") or L("Кого"))
    frame.headings[4]:SetText(rankBy and "" or L("Когда"))
    for index, row in ipairs(frame.entries) do
        local record = index <= frame.capacity and list[frame.offset + index] or nil
        local first = record and byName[record.key or record.firstKey]
        local second = record and byName[record.secondKey]
        local firstLevel, firstAppearance = journalCharacter(first, statistics, appearances)
        local secondLevel, secondAppearance = journalCharacter(second, statistics, appearances)
        if not ownsRender() then return end
        paintJournalCharacter(row.firstCharacter, firstLevel, firstAppearance)
        paintJournalCharacter(row.secondCharacter, secondLevel, secondAppearance)
        row:SetShown(record ~= nil)
        if record then
            local age = record.age
            row.columns[1]:SetText(record.name or record.first or L("Неизвестно"))
            row.columns[2]:SetText(rankBy and tostring(record.invite) or L(activityLabels[record.kind]))
            row.columns[3]:SetText(rankBy and tostring(record.remove)
                or record.second or (record.kind == "remove" and L("Неизвестно") or ""))
            row.columns[4]:SetText(age and (age >= day and (L("~%d дн. назад")):format(math.floor(age / day))
                or (age >= 3600 and (L("~%d ч. назад")):format(math.floor(age / 3600)) or L("Менее часа назад"))) or "")
        end
    end
    sizePage("journal", nativeGuild.active and maximumHeight or pageTop + height)
end

local function buildActivity()
    if not activityWindow then
        local frame = CreateFrame("Frame", not panel.readOnly and "GuildRecruiterForeverActivity" or nil, panel)
        frame:Hide()
        frame:SetSize(windowWidth, journalTop + journalRowHeight + listFooterHeight)
        frame:SetPoint("TOPLEFT", 0, -pageTop)
        frame:EnableMouse(true)
        frame.summary = label(frame, 16, -2, windowWidth - 32)
        Locale.KeepReadable(frame.summary)
        Locale.Font(frame.summary, 16)
        local function choose(rankBy)
            frame.rankBy, frame.offset = rankBy, 0
            renderActivity()
        end
        frame.eventsTab = button(frame, 16, -26, 110, "События", function() choose(nil) end)
        frame.invitesTab = button(frame, 132, -26, 180, "Топ приглашений", function() choose("invite") end)
        frame.removalsTab = button(frame, 318, -26, 180, "Топ исключений", function() choose("remove") end)
        for _, tab in ipairs({ frame.eventsTab, frame.invitesTab, frame.removalsTab }) do
            tab:SetTab()
            Locale.Font(tab:GetFontString(), 16)
        end
        if addon.OpenRecruitment and not panel.readOnly then
            frame.personalStats = button(frame, windowWidth - 165, -26, 149, "Мои итоги", function()
                if not inCombat() then addon.OpenRecruitment("statistics", panel) end
            end)
            frame.personalStats:ClearAllPoints()
            frame.personalStats:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -26)
            Locale.Font(frame.personalStats:GetFontString(), 16)
        end
        frame.headings, frame.entries, frame.revision = {}, {}, 0
        local left = { 16, 301, 464, 762 }
        local widths = { 279, 157, 292, 165 }
        for column, x in ipairs(left) do
            frame.headings[column] = label(frame, x, -56, widths[column], "", "GameFontNormal")
            Locale.Font(frame.headings[column], 16)
        end
        frame.addRow = function(index)
            frame.layoutWidth = nil
            local row = CreateFrame("Frame", nil, frame)
            row:SetPoint("TOPLEFT", 16, -journalTop - (index - 1) * journalRowHeight)
            row:SetSize(windowWidth - 32, journalRowHeight - 1)
            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            Window.RowTint(background, index)
            row.columns = {}
            for column, x in ipairs(left) do
                row.columns[column] = label(row, x - 16, -3, widths[column])
                Locale.Font(row.columns[column], 16)
                if column == 1 or column == 3 then Locale.KeepReadable(row.columns[column]) end
            end
            for _, column in ipairs({ 1, 3 }) do
                local x = left[column] - 16
                local icon = row:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("LEFT", x, 0)
                icon:SetSize(16, 16)
                icon:Hide()
                local level = label(row, x, -3, 19, "", "GameFontNormal")
                row[column == 1 and "firstCharacter" or "secondCharacter"] = {
                    icon = icon, level = level, name = row.columns[column], x = x, width = widths[column],
                }
            end
            frame.entries[index] = row
        end
        listView.buildScroll(frame, journalTop, renderActivity)
        frame.personal = label(frame, 16, 0, 570)
        Locale.KeepReadable(frame.personal)
        frame.personal:ClearAllPoints()
        frame.personal:SetPoint("BOTTOMLEFT", 16, 10)
        Locale.Font(frame.personal, 15)
        activityWindow = frame
    end
    return activityWindow
end

do
    local historyTop, historyRowHeight = 66, 25
    local function arrangeHistoryRow(columns, width, verticalOffset)
        local left = 0
        for index, fraction in ipairs({ 0.27, 0.15, 0.20, 0.20, 0.18 }) do
            local column = columns[index]
            column:ClearAllPoints()
            column:SetPoint("TOPLEFT", left + 6, verticalOffset)
            column:SetWidth(width * fraction - 12)
            left = left + width * fraction
        end
    end

    function listView.buildHistory(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetPoint("TOPLEFT", 0, -pageTop)
        frame:SetPoint("TOPRIGHT", 0, -pageTop)
        frame:Hide()
        frame.actions = {}
        local x = 16
        for _, spec in ipairs({ { "Все", 67 }, { promote.label, 110 }, { demote.label, 110 }, { remove.label, 110 } }) do
            local action = spec[1]
            local item = button(frame, x, -5, spec[2], action, function()
                frame.action = action ~= "Все" and action or nil
                historyOffset = 0
                listView.renderHistory()
            end)
            item:SetTab()
            frame.actions[action] = item
            x = x + spec[2] + 6
        end
        label(frame, x + 12, -8, 58, "Имя")
        frame.search = input(frame, x + 73, -5, 194, 128)
        Locale.KeepReadable(frame.search)
        frame.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        frame.search:SetScript("OnTextChanged", function()
            if frame.resettingSearch then return end
            historyOffset = 0
            listView.renderHistory()
        end)
        frame:SetScript("OnHide", function() frame.search:ClearFocus() end)
        local header = CreateFrame("Frame", nil, frame)
        header:SetPoint("TOPLEFT", 16, -36)
        header:SetPoint("RIGHT", -16, 0)
        header:SetHeight(22)
        frame.headings, frame.entries = {}, {}
        for index, key in ipairs({ "Участник", "Действие", "Предыдущий ранг", "Новый ранг", "Когда" }) do
            frame.headings[index] = label(header, 0, 0, 1, key, "GameFontNormal")
            Locale.Font(frame.headings[index], 16)
        end
        frame.empty = label(frame, 22, -historyTop, 320, "Нет записей.")
        Locale.Font(frame.empty, 16)
        listView.buildScroll(frame, historyTop, function()
            historyOffset = frame.offset
            listView.renderHistory()
        end)
        return frame
    end

    function listView.renderHistory()
        local current, owner = panel, profile
        local frame = current.historyView
        if current.page ~= "history" or not frame:IsShown() then return end
        local revision = (frame.revision or 0) + 1
        frame.revision = revision
        local function ownsRender()
            return panel == current and profile == owner and current.page == "history" and frame.revision == revision
        end
        local entries = owner and owner.history or {}
        if frame.owner ~= owner then
            frame.owner, frame.action, frame.resettingSearch = owner, nil, true
            frame.search:SetText("")
            frame.resettingSearch = nil
            historyOffset = 0
        end
        for action, button in pairs(frame.actions) do button:SetEnabled(action ~= (frame.action or "Все")) end
        local query = listView.searchQuery(frame)
        if not ownsRender() then return end
        local records = {}
        for index = 1, math.min(#entries, historyLimit) do
            local entry = entries[index]
            if type(entry) == "table" and type(entry.name) == "string" and entry.name ~= ""
                and type(entry.action) == "string" and integer(entry.at, 1, 9007199254740991)
                and (not frame.action or frame.action == entry.action) then
                local nameKey = query and query ~= "" and Model.NameKey(entry.name)
                if not ownsRender() then return end
                if query == "" or (nameKey and nameKey:find(query, 1, true)) then records[#records + 1] = entry end
            end
        end
        frame.offset = historyOffset
        local height = listView.layoutScroll(frame, historyTop, historyRowHeight, #records)
        historyOffset = frame.offset
        local width = panel:GetWidth() - 32
        arrangeHistoryRow(frame.headings, width, -2)
        frame.empty:SetText(L(#entries > 0 and "По выбранным фильтрам записей нет." or "Нет записей."))
        frame.empty:SetShown(#records == 0)
        for index = #frame.entries + 1, math.min(frame.capacity, #records) do
            local row = CreateFrame("Frame", nil, frame)
            row:SetPoint("TOPLEFT", 16, -historyTop - (index - 1) * historyRowHeight)
            row:SetHeight(historyRowHeight - 1)
            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            Window.RowTint(background, index)
            row.columns = {}
            for column = 1, 5 do
                row.columns[column] = label(row, 0, 0, 1)
                Locale.Font(row.columns[column], 16)
                if column == 1 or column == 3 or column == 4 then Locale.KeepReadable(row.columns[column]) end
            end
            frame.entries[index] = row
        end
        for index, row in ipairs(frame.entries) do
            local entry = index <= frame.capacity and records[frame.offset + index] or nil
            row:SetShown(entry ~= nil)
            if entry then
                row:SetWidth(width)
                arrangeHistoryRow(row.columns, width, -3)
                row.columns[1]:SetText(readableNote(entry.name) or "—")
                row.columns[2]:SetText(L(entry.action))
                row.columns[3]:SetText(readableNote(entry.fromRank) or "—")
                row.columns[4]:SetText(readableNote(entry.toRank) or "—")
                local formatted = readable(call(date, "%d.%m.%Y  %H:%M", entry.at), "string")
                if not ownsRender() then return end
                row.columns[5]:SetText(formatted or "—")
            end
        end
        sizePage("history", nativeGuild.active and maximumHeight or pageTop + height)
    end

end

do
    local top, rowHeight, footerHeight = 87, 36, 76
    local fields = {
        { key = "tenure", label = "Мин. стаж, дн." },
        { key = "recent", label = "Вход за последние, дн." },
        { key = "offline", label = "Офлайн от, дн." },
    }
    local positions = { 0.30, 0.52, 0.77 }

    function listView.clearRuleFocus(frame)
        if frame.focused then frame.focused:ClearFocus() end
    end

    local function addRuleRow(frame, index)
        local row = CreateFrame("Frame", nil, frame)
        row:SetPoint("TOPLEFT", 16, -top - (index - 1) * rowHeight)
        row:SetHeight(rowHeight - 1)
        local fill = row:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        Window.RowTint(fill, index)
        row.name = label(row, 10, -8, 200)
        Locale.Font(row.name, 16, nil, "auto")
        row.fields = {}
        for column, spec in ipairs(fields) do
            local field
            if frame.readOnly then
                field = label(row, 0, 0, 64)
            else
                field = input(row, 0, 0, 64, 3)
                field:SetNumeric(true)
                field:SetScript("OnEditFocusGained", function(self)
                    frame.focused = self
                    self.edit = { guild = guild, profile = profile, rank = row.rank }
                end)
                field:SetScript("OnEditFocusLost", function(self)
                    local edit = self.edit
                    self.edit = nil
                    if frame.focused == self then frame.focused = false end
                    if not edit then return end
                    local value, blank = listView.readDayInput(self, 0)
                    if edit.profile and edit.rank and panel.rules == frame and panel.page == "rules"
                        and not inCombat() and (value or (spec.key == "offline" and blank))
                        and guildContext() == edit.guild and guild == edit.guild and profile == edit.profile
                        and row.rank == edit.rank and not self.edit and not inCombat() then
                        local rule = edit.profile.rules[edit.rank]
                        if type(rule) ~= "table" then rule = {} edit.profile.rules[edit.rank] = rule end
                        rule[spec.key], offset = value, 0
                    end
                    render()
                end)
                field:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
                field:SetScript("OnEscapePressed", function(self)
                    self.edit = nil
                    self:ClearFocus()
                    render()
                end)
            end
            Locale.Font(field, 16)
            row.fields[column] = field
        end
        row.inherited = label(row, 0, 0, 108, nil, "GameFontNormal")
        row.inherited:ClearAllPoints()
        row.inherited:SetPoint("LEFT", row.fields[3], "RIGHT", 8, 0)
        frame.rows[index] = row
    end

    function listView.buildRules(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetPoint("TOPLEFT", 0, -pageTop)
        frame:SetPoint("TOPRIGHT", 0, -pageTop)
        frame:Hide()
        frame.readOnly, frame.headings, frame.rows, frame.focused = parent.readOnly, {}, {}, false
        label(frame, 16, -8, 300, "Правила по рангу", "GameFontNormalLarge")
        frame.default = label(frame, 0, 0, 320, nil, "GameFontNormal")
        frame.default:ClearAllPoints()
        frame.default:SetPoint("TOPRIGHT", -16, -9)
        frame.default:SetJustifyH("RIGHT")
        Window.Rule(frame, 16, 16, -36)
        frame.promotion = label(frame, 0, 0, 120, "К повышению", "GameFontNormal")
        frame.inactive = label(frame, 0, 0, 120, "Неактивность", "GameFontNormal")
        Locale.Font(label(frame, 26, -63, 180, "Ранг", "GameFontNormal"), 16)
        for index, spec in ipairs(fields) do
            frame.headings[index] = label(frame, 0, -63, 100, spec.label, "GameFontNormal")
            Locale.Font(frame.headings[index], 16)
        end
        Window.Rule(frame, 16, 16, 4 - top)
        frame.empty = label(frame, 26, -top - 8, 480, "Ждём состав гильдии…")
        frame.hints = {
            label(frame, 0, 0, 1, "0 отключает условие. Пустой «Офлайн» использует общий срок.", "GameFontNormal"),
            label(frame, 0, 0, 1, "Изменения сохраняются при выходе из поля.", "GameFontNormal"),
        }
        for index, hint in ipairs(frame.hints) do
            hint:ClearAllPoints()
            hint:SetPoint("BOTTOMLEFT", 16, 51 - (index - 1) * 21)
        end
        listView.buildScroll(frame, top, function()
            listView.clearRuleFocus(frame)
            listView.renderRules()
        end, footerHeight)
        return frame
    end

    function listView.renderRules()
        local frame = panel.rules
        if inCombat() and not panel.readOnly then return end
        local ranks = roster and roster.ranks or {}
        if frame.owner ~= profile then frame.owner, frame.offset = profile, 0 end
        local height = listView.layoutScroll(frame, top, rowHeight, #ranks, footerHeight, 6)
        local width = panel:GetWidth() - 32
        frame.default:SetText(profile and L("Офлайн по умолчанию: %d дн."):format(profile.inactiveDays) or "")
        frame.empty:SetShown(#ranks == 0)
        frame.hints[1]:SetShown(#ranks > 0)
        frame.hints[2]:SetShown(#ranks > 0 and not frame.readOnly)
        for _, hint in ipairs(frame.hints) do hint:SetWidth(width) end
        local function place(widget, relativeX, y)
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", relativeX, y)
        end
        place(frame.promotion, 16 + width * positions[1], -42)
        place(frame.inactive, 16 + width * positions[3], -42)
        for index, caption in ipairs(frame.headings) do
            place(caption, 16 + width * positions[index], -63)
            caption:SetWidth(width * ((positions[index + 1] or 1) - positions[index]) - 8)
        end
        for index = #frame.rows + 1, math.min(frame.capacity, #ranks) do addRuleRow(frame, index) end
        for index, row in ipairs(frame.rows) do
            local rank = index <= frame.capacity and ranks[frame.offset + index] or nil
            if row.rank ~= rank or row.owner ~= profile then
                row.rank, row.owner = rank, profile
                for _, field in ipairs(row.fields) do
                    field.edit = nil
                    if frame.focused == field then field:ClearFocus() end
                end
            end
            row:SetShown(rank ~= nil)
            if rank then
                row:SetWidth(width)
                row.name:SetWidth(width * positions[1] - 20)
                row.name:SetText(rank)
                local tenure, recent, effectiveOffline, offline = rankRule(rank)
                local values = { tenure, recent, offline }
                for column, field in ipairs(row.fields) do
                    place(field, width * positions[column], frame.readOnly and -8 or -5)
                    if frame.readOnly or not field:HasFocus() then field:SetText(tostring(values[column] or "")) end
                end
                row.inherited:SetText(offline and "" or L("%d дн. · общий"):format(effectiveOffline))
            end
        end
        sizePage("rules", nativeGuild.active and maximumHeight or pageTop + height)
    end
end

local chartsTop, chartRowHeight = 77, 20
local classChartWidth, levelChartWidth = 444, 432
local chartTop, chartBottom = 86, 5
local plotBase, plotHeight, levelColumn = 106, 68, 61
local levelOnlineY, levelPercentY = -129, -148
local activityTop, activityHeight = 173, 108
local activityColors = { { 0.63, 0.80, 0.61 }, { 0.91, 0.70, 0.40 }, { 0.52, 0.49, 0.43 } }

local function rightLabel(parent, x, y, width, text, font)
    local item = label(parent, x, y, width, text, font)
    item:SetJustifyH("RIGHT")
    return item
end

local function chartSection(parent, x, y, width, height)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", x, y)
    frame:SetSize(width, height)
    return frame
end

local function paintLevelRange(control)
    local minimum, maximum = control.minimum, control.maximum
    local span = Statistics.MaxLevel - 1
    local start = control.trackWidth * (minimum - 1) / span
    local finish = control.trackWidth * (maximum - 1) / span
    control.minThumb:SetPoint("CENTER", control.track, "LEFT", start, 4)
    control.maxThumb:SetPoint("CENTER", control.track, "LEFT", finish, -4)
    control.fill:SetPoint("LEFT", control.track, "LEFT", start, 0)
    control.fill:SetWidth(math.max(1, finish - start))
    control.value:SetText(("%d–%d"):format(minimum, maximum))
end

local function createLevelRange(parent)
    local control = chartSection(parent, 105, -25, 264, 28)
    control:EnableMouse(true)
    control.minimum, control.maximum, control.trackWidth = 1, Statistics.MaxLevel, 248

    local track = control:CreateTexture(nil, "ARTWORK")
    track:SetPoint("LEFT", control, "LEFT", 8, 0)
    track:SetSize(control.trackWidth, 4)
    track:SetColorTexture(0.23, 0.21, 0.17, 1)
    control.track = track
    control.fill = control:CreateTexture(nil, "ARTWORK", nil, 1)
    control.fill:SetHeight(4)
    control.fill:SetColorTexture(0.77, 0.59, 0.36, 1)
    for _, key in ipairs({ "minThumb", "maxThumb" }) do
        local thumb = control:CreateTexture(nil, "ARTWORK", nil, 2)
        thumb:SetSize(9, 8)
        thumb:SetColorTexture(0.96, 0.79, 0.53, 1)
        control[key] = thumb
    end
    control.value = rightLabel(parent, 378, -30, 61)
    control.value:SetTextColor(0.96, 0.79, 0.53)
    paintLevelRange(control)

    local function cursor()
        local ok, x, y = pcall(GetCursorPosition)
        if not ok then return end
        local scale = readable(call(control.GetEffectiveScale, control), "number")
        local left = readable(call(control.GetLeft, control), "number")
        local bottom = readable(call(control.GetBottom, control), "number")
        x, y = readable(x, "number"), readable(y, "number")
        if not (x and y and scale and scale > 0 and left and bottom) then return end
        local position = (x / scale - left - 8) * (Statistics.MaxLevel - 1) / control.trackWidth + 1
        if not (position > -math.huge and position < math.huge) then return end
        return position, y / scale >= bottom + 14
    end

    local function update(position, drag)
        if control.dragging ~= drag then return end
        local level = math.floor(position + 0.5)
        local side = drag.side
        local value = side == "minimum" and math.max(1, math.min(level, control.maximum))
            or math.min(Statistics.MaxLevel, math.max(level, control.minimum))
        if control[side] == value then return end
        control[side] = value
        paintLevelRange(control)
        renderClasses()
    end

    local function stop(drag)
        if drag and control.dragging ~= drag then return end
        control.dragging = nil
        control:SetScript("OnUpdate", nil)
    end
    control:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton ~= "LeftButton" or control.dragging then return end
        local drag = {}
        control.dragging = drag
        local position, above = cursor()
        if control.dragging ~= drag then return end
        if not position then stop(drag) return end
        local low, high = control.minimum, control.maximum
        local middle = (low + high) / 2
        -- The two handle faces remain independently selectable when they share an x-coordinate.
        local hitRadius = 4.5 * (Statistics.MaxLevel - 1) / control.trackWidth
        if above and math.abs(position - low) <= hitRadius then
            drag.side = "minimum"
        elseif not above and math.abs(position - high) <= hitRadius then
            drag.side = "maximum"
        elseif position == middle then
            drag.side = above and "minimum" or "maximum"
        else
            drag.side = position < middle and "minimum" or "maximum"
        end
        update(position, drag)
        if control.dragging == drag then
            control:SetScript("OnUpdate", function()
                if call(IsMouseButtonDown, "LeftButton") ~= true then stop(drag) return end
                local nextPosition = cursor()
                if nextPosition then update(nextPosition, drag) end
            end)
        end
    end)
    control:SetScript("OnMouseUp", function(_, mouseButton)
        local drag = control.dragging
        if mouseButton ~= "LeftButton" or not drag or not drag.side then return end
        local position = cursor()
        if position then update(position, drag) end
        stop(drag)
    end)
    control:SetScript("OnHide", function() stop() end)
    return control
end

local function metric(parent, x, title, highlight, withNote)
    local metric = chartSection(parent, x, -17, 198, 54)
    local caption = label(metric, 0, 0, 196, title, "GameFontNormal")
    Locale.Font(caption, 16)
    metric.value = label(metric, 0, -19, 73, "", "GameFontNormalLarge")
    metric.value:SetHeight(34)
    Locale.Font(metric.value, 30)
    metric.value:SetTextColor(unpack(highlight))
    if withNote then
        metric.note = label(metric, 79, -21, 118)
        metric.note:SetHeight(30)
        metric.note:SetMaxLines(2)
        Locale.Font(metric.note, 13)
        metric.note:SetTextColor(0.71, 0.66, 0.57)
    end
    return metric
end

local function classAppearance(token)
    if not token then return end
    local atlas, coords = Window.ClassIconAppearance(token)
    local colors = readable(RAID_CLASS_COLORS, "table")
    local color = colors and readable(colors[token], "table")
    if color then
        for _, key in ipairs({ "r", "g", "b" }) do
            local value = readable(color[key], "number")
            if not value or not (value >= 0 and value <= 1) then color = nil break end
        end
    end
    return atlas, coords, color
end

local function createClassRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", 0, -chartTop - (index - 1) * chartRowHeight)
    row:SetSize(classChartWidth, chartRowHeight - 1)
    Window.Rule(row, 0, 0, -chartRowHeight)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.74, 0.57, 0.34, 0.16)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetSize(17, 17)
    row.className = label(row, 27, -1, 142)
    row.total = rightLabel(row, 296, -2, 43)
    row.online = rightLabel(row, 345, -2, 43)
    row.online:SetTextColor(0.68, 0.81, 0.67)
    row.percent = rightLabel(row, 390, -2, 54)
    row.percent:SetTextColor(0.71, 0.67, 0.60)
    for _, field in ipairs({ row.className, row.total, row.online, row.percent }) do Locale.Font(field, 16) end
    local track = row:CreateTexture(nil, "ARTWORK")
    row.track = track
    track:SetPoint("LEFT", 174, 0)
    row.barWidth = 106
    track:SetSize(row.barWidth, 4)
    track:SetColorTexture(0.17, 0.16, 0.14, 1)
    row.bar = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.bar:SetPoint("LEFT", track, "LEFT")
    row.bar:SetHeight(4)
    return row
end

local function levelCaption(parent, y)
    local item = label(parent, 0, y, levelColumn)
    item:SetJustifyH("CENTER")
    Locale.Font(item, 16)
    return item
end

local function createLevelColumn(parent, index)
    local column = CreateFrame("Button", nil, parent)
    column:SetPoint("TOPLEFT", 57 + (index - 1) * levelColumn, -26)
    column:SetSize(levelColumn, 142)
    column.selected = column:CreateTexture(nil, "BACKGROUND")
    column.selected:SetAllPoints()
    column.selected:SetColorTexture(0.73, 0.56, 0.31, 0.17)
    column.selected:Hide()
    local hover = column:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.73, 0.56, 0.31, 0.12)
    column.bar = column:CreateTexture(nil, "ARTWORK")
    column.bar:SetPoint("BOTTOM", column, "TOP", 0, 26 - plotBase)
    column.bar:SetWidth(23)
    column.bar:SetColorTexture(index == 1 and 0.85 or 0.60, index == 1 and 0.67 or 0.54, index == 1 and 0.39 or 0.43, 1)
    column.total = levelCaption(column, 0)
    column.className = levelCaption(column, 26 - plotBase - 3)
    column.online = levelCaption(column, 26 + levelOnlineY)
    column.online:SetTextColor(0.68, 0.81, 0.67)
    column.percent = levelCaption(column, 26 + levelPercentY)
    column.percent:SetTextColor(0.71, 0.67, 0.60)
    return column
end

local function paintLevelColumn(column, band, total, maximum, selected)
    column.band = band
    column.selected:SetShown(selected)
    local height = maximum > 0 and math.floor(plotHeight * band.total / maximum + 0.5) or 0
    column.bar:SetHeight(math.max(1, height))
    column.bar:SetShown(band.total > 0)
    column.total:ClearAllPoints()
    column.total:SetPoint("BOTTOM", column.bar, "TOP", 0, 2)
    column.total:SetText(tostring(band.total))
    column.className:SetText(band.min == band.max and tostring(band.min)
        or ("%d–%d"):format(band.min, band.max))
    column.online:SetText(tostring(band.online))
    column.percent:SetText(total and ("%.1f%%"):format(100 * band.total / total) or "—")
    column.percent:SetShown(total ~= nil)
end

local function selectLevelRange(frame, minimum, maximum)
    if not frame:IsVisible() or frame.roster ~= roster then return end
    local range = frame.levelRange
    if range.dragging or (range.minimum == minimum and range.maximum == maximum) then return end
    range.minimum, range.maximum = minimum, maximum
    paintLevelRange(range)
    renderClasses()
end

local function paintActivity(activity, active, inactive, unknown)
    local counts, total = { active, inactive, unknown }, active + inactive + unknown
    local width, offset = activity:GetWidth(), 0
    local interactive = panel.readOnly or not inCombat()
    for index, value in ipairs(counts) do
        local count, segment = activity.counts[index], activity.segments[index]
        local share = total > 0 and value / total or 0
        count.value:SetText(tostring(value))
        count.share:SetText(share > 0 and ("%.1f%%"):format(share * 100) or "0%")
        count:SetShown(index ~= 3 or value > 0)
        count:SetEnabled(value > 0 and interactive)
        segment:SetShown(share > 0)
        if share > 0 then
            segment:SetPoint("LEFT", activity.track, "LEFT", offset, 0)
            segment:SetWidth(width * share)
            offset = offset + width * share
        end
    end
end

local function paintChartRow(row, name, group, total, maximum, r, g, b)
    row.className:SetText(name)
    row.total:SetText(tostring(group.total))
    row.online:SetText(tostring(group.online))
    local share = total and group.total / total
    local barShare = maximum > 0 and group.total / maximum or 0
    row.percent:SetText(share and ("%.1f%%"):format(share * 100) or "—")
    row.bar:SetShown(barShare > 0)
    if barShare > 0 then row.bar:SetWidth(math.max(1, barShare * row.barWidth)) end
    row.bar:SetColorTexture(r, g, b, 1)
    row:Show()
end

local function renderClassRow(row, group, total, maximum)
    row.classID = group.id
    Window.PaintClassIcon(row.icon, group.atlas, group.coords)
    local color = group.color
    paintChartRow(row, group.name, group, total, maximum,
        color and color.r or 0.37, color and color.g or 0.67, color and color.b or 0.68)
end

local function anchorChartLeft(control, x, y)
    control:ClearAllPoints()
    control:SetPoint("TOPLEFT", x, y)
end

local function arrangeStatColumns(frame, width)
    local extra = width - windowWidth
    local leftExtra = math.floor(extra / 2)
    local rightExtra = extra - leftExtra
    if frame.layoutWidth ~= width then
        frame.layoutWidth = width
        frame:SetWidth(width)
        frame.summary:SetWidth(width - 40)
        for index, value in ipairs(frame.metrics) do
            anchorChartLeft(value, 20 + (index - 1) * (234 + extra / 3), -17)
        end
        frame.classChart:SetWidth(classChartWidth + leftExtra)
        frame.rangeSummary:SetWidth(classChartWidth + leftExtra - 5)
        frame.emptyClasses:SetWidth(classChartWidth + leftExtra - 14)
        local range = frame.levelRange
        range:SetWidth(264 + leftExtra)
        range.trackWidth = 248 + leftExtra
        range.track:SetWidth(range.trackWidth)
        anchorChartLeft(range.value, 378 + leftExtra, -30)
        anchorChartLeft(frame.resetLevels, 326 + leftExtra, 0)
        paintLevelRange(range)
        local headings = frame.classHeadings
        anchorChartLeft(headings.total, 283 + leftExtra, -68)
        anchorChartLeft(headings.online, 344 + leftExtra, -68)
        anchorChartLeft(headings.percent, 390 + leftExtra, -68)
        local rightX = 504 + leftExtra
        frame.levelChart:SetWidth(levelChartWidth + rightExtra)
        anchorChartLeft(frame.levelChart, rightX, -chartsTop)
        local activity = frame.activityPeriod
        activity:SetWidth(levelChartWidth + rightExtra)
        anchorChartLeft(activity, rightX, -chartsTop - activityTop)
        for index, count in ipairs(activity.counts) do
            anchorChartLeft(count, (index - 1) * (144 + rightExtra / 3), -54)
        end
    end
    return leftExtra, rightExtra
end

local showPage

local function openActivityRoster(frame, section, cohort)
    local ownerPanel = panel
    if not ownerPanel or (inCombat() and not ownerPanel.readOnly) or not frame:IsVisible()
        or not roster or frame.roster ~= roster then return end
    local owner, current = guild, roster
    if section.edit:HasFocus() then section.edit:ClearFocus() end
    local days = section.days
    if guildContext() ~= owner or (inCombat() and not ownerPanel.readOnly) then return end
    if panel ~= ownerPanel or guild ~= owner or roster ~= current or frame.roster ~= current
        or not frame:IsVisible() or section.days ~= days then return end
    activityFilter = { days = days, cohort = cohort }
    filter, classFilter, classLevelFilter, rankFilter, offset, selection, actionStatus = "all", nil, nil, nil, 0, nil, nil
    rosterSort, rosterSortDescending = nil, nil
    ownerPanel.search:SetText("")
    showPage("roster")
end

local function openClassRoster(frame, row)
    if (inCombat() and not panel.readOnly) or not roster or row.classID == nil or frame.roster ~= roster then return end
    local owner, current, id = guild, roster, row.classID
    local range = frame.levelRange
    local minimum, maximum = range.minimum, range.maximum
    if guildContext() ~= owner or roster ~= current then return end
    panel.days:ClearFocus()
    if roster ~= current or not frame:IsShown() or row.classID ~= id
        or range.minimum ~= minimum or range.maximum ~= maximum then return end
    filter, classFilter, rankFilter, offset, selection, actionStatus, activityFilter = "all", id, nil, 0, nil, nil, nil
    rosterSort, rosterSortDescending = nil, nil
    classLevelFilter = (minimum > 1 or maximum < Statistics.MaxLevel) and { min = minimum, max = maximum } or nil
    panel.search:SetText("")
    showPage("roster")
end

renderClasses = function()
    local frame, current = classWindow, roster
    if not frame or not frame:IsShown() then return end
    local revision = frame.revision + 1
    frame.revision, frame.roster = revision, nil
    local function ownsRender()
        return frame.revision == revision and roster == current and frame:IsShown()
    end
    local statistics = rosterStatistics(current)
    local range = frame.levelRange
    local classes, filteredTotal, filteredOnline, filteredUnknownPresence =
        Statistics.ClassesInRange(statistics, range.minimum, range.maximum)
    local classMaximum, levelMaximum = 0, 0
    for _, group in ipairs(classes) do
        classMaximum = math.max(classMaximum, group.total)
        local details = classInfo(group.id)
        group.name = className(group.id)
        group.atlas, group.coords, group.color = classAppearance(details and details.token)
        if not ownsRender() then return end
    end
    for _, band in ipairs(statistics.levels) do levelMaximum = math.max(levelMaximum, band.total) end

    local hasMembers = statistics.loaded > 0
    local hasLevels = statistics.averageLevel ~= nil
    local total = statistics.total
    local denominator = statistics.complete and total or nil
    local levelDenominator = statistics.unknownLevel == 0 and denominator or nil
    local narrowed = range.minimum > 1 or range.maximum < Statistics.MaxLevel
    frame.resetLevels:SetShown(hasMembers and narrowed)
    local classDenominator = denominator
    local rangeSummary = ""
    if narrowed then
        classDenominator = levelDenominator and filteredTotal
        local onlineText = (filteredTotal == 0 and levelDenominator) and "0" or onlineCount({
            loaded = filteredTotal, online = filteredOnline, complete = levelDenominator ~= nil,
            unknownPresence = filteredUnknownPresence,
        })
        rangeSummary = (L("В диапазоне: %d")):format(filteredTotal) .. " · " .. L("Онлайн") .. ": " .. onlineText
        if levelDenominator then
            local share = ("%.1f%%"):format(100 * filteredTotal / levelDenominator)
            rangeSummary = rangeSummary .. " · " .. (L("%s состава")):format(share)
        end
    end
    local status = ""
    if not hasMembers then
        status = L("Ждём состав гильдии…")
    elseif not total then
        status = L("Загружено участников: %d"):format(statistics.loaded)
    elseif not statistics.complete then
        status = L("Загружено: %d / %d"):format(statistics.loaded, total)
    end
    frame.summary:SetText(status)
    frame.rangeSummary:SetText(rangeSummary)
    frame.metrics[1].value:SetText(hasMembers and tostring(total or statistics.loaded) or "—")
    frame.metrics[2].value:SetText(onlineCount(statistics))
    local levelCap = "—"
    if levelDenominator then
        levelCap = tostring(statistics.atCap)
    elseif statistics.atCap > 0 then
        levelCap = "≥ " .. statistics.atCap
    end
    frame.metrics[3].value:SetText(levelCap)
    frame.metrics[4].value:SetText(hasLevels and ("%.1f"):format(statistics.averageLevel) or "—")
    frame.metrics[4].note:SetText(hasLevels and not levelDenominator and L("По доступным данным") or "")
    local activity = frame.activityPeriod
    activity:SetShown(hasMembers)
    if hasMembers then
        for days, preset in pairs(activity.presets) do preset:SetEnabled(days ~= activity.days) end
    end
    frame.classChart:SetShown(hasMembers)
    frame.emptyClasses:SetShown(hasMembers and #classes == 0)
    frame.levelChart:SetShown(hasLevels)
    frame.levelPercent:SetShown(levelDenominator ~= nil)
    if not ownsRender() then return end

    local leftExtra, rightExtra
    if panel.readOnly or not inCombat() then
        leftExtra, rightExtra = arrangeStatColumns(frame, math.max(windowWidth, panel:GetWidth()))
    end
    if hasMembers then paintActivity(activity, Statistics.ActivityInWindow(statistics, activity.days)) end
    for index, group in ipairs(classes) do
        local row = frame.entries[index]
        if not row then
            row = createClassRow(frame.classChart, index)
            row:SetScript("OnClick", function(self) openClassRoster(frame, self) end)
            frame.entries[index] = row
        end
        if row.layoutExtra ~= leftExtra and (panel.readOnly or not inCombat()) then
            row.layoutExtra = leftExtra
            row:SetWidth(classChartWidth + leftExtra)
            row.barWidth = 106 + leftExtra
            row.track:SetWidth(row.barWidth)
            anchorChartLeft(row.total, 296 + leftExtra, -2)
            anchorChartLeft(row.online, 345 + leftExtra, -2)
            anchorChartLeft(row.percent, 390 + leftExtra, -2)
        end
        row:SetEnabled(panel.readOnly or not inCombat())
        renderClassRow(row, group, classDenominator, classMaximum)
        if not ownsRender() then return end
    end
    for index = #classes + 1, #frame.entries do
        frame.entries[index].classID = nil
        frame.entries[index]:Hide()
    end
    for index, band in ipairs(hasLevels and statistics.levels or {}) do
        local column = frame.levelEntries[index]
        if not column then
            column = createLevelColumn(frame.levelChart, index)
            column:SetScript("OnClick", function(self)
                local band = self.band
                if not band then return end
                if range.minimum == band.min and range.maximum == band.max then
                    selectLevelRange(frame, 1, Statistics.MaxLevel)
                else
                    selectLevelRange(frame, band.min, band.max)
                end
            end)
            frame.levelEntries[index] = column
        end
        if column.layoutExtra ~= rightExtra and (panel.readOnly or not inCombat()) then
            column.layoutExtra = rightExtra
            local columnWidth = levelColumn + rightExtra / #statistics.levels
            anchorChartLeft(column, 57 + (index - 1) * columnWidth, -26)
            column:SetWidth(columnWidth)
            for _, caption in ipairs({ column.total, column.className, column.online, column.percent }) do
                caption:SetWidth(columnWidth)
            end
        end
        paintLevelColumn(column, band, levelDenominator, levelMaximum, range.minimum == band.min and range.maximum == band.max)
        if not ownsRender() then return end
    end
    local chartHeight = math.max(hasMembers and activityTop + activityHeight or 0,
        chartTop + #statistics.classes * chartRowHeight + chartBottom)
    frame.classChart:SetHeight(chartHeight)
    frame.levelChart:SetHeight(chartHeight)
    local height = hasMembers and (chartsTop + chartHeight + 8) or chartsTop
    frame:SetHeight(height)
    sizePage("statistics", pageTop + height)
    if ownsRender() then frame.roster = current end
end

local function buildActivityPeriod(frame)
    local section = chartSection(frame, 504, -chartsTop - activityTop, levelChartWidth, activityHeight)
    Window.Rule(section, 0, 0, 2)
    section.days, section.presets, section.counts = 7, {}, {}
    section.segments = {}
    section.track = section:CreateTexture(nil, "BACKGROUND")
    section.track:SetPoint("TOPLEFT", 0, -98)
    section.track:SetPoint("TOPRIGHT", 0, -98)
    section.track:SetHeight(6)
    section.track:SetColorTexture(0.22, 0.20, 0.17, 1)
    label(section, 0, -5, 268, "Активность", "GameFontNormalLarge")
    local edit = input(section, 258, -26, 46, 3)
    section.edit = edit
    edit:SetNumeric(true)
    Locale.Font(edit, 16)
    label(section, 311, -29, 73, "дн.", "GameFontNormal")
    local function selectDays(days)
        local changed = section.days ~= days
        section.days = days
        if readable(call(edit.GetText, edit), "string") ~= tostring(days) then edit:SetText(tostring(days)) end
        if changed then renderClasses() end
    end
    edit:SetText(tostring(section.days))
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(section.days))
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        selectDays(listView.readDayInput(self, 1) or section.days)
    end)
    section:SetScript("OnHide", function()
        if edit:HasFocus() then edit:ClearFocus() end
    end)
    for index, value in ipairs({ 1, 2, 7, 30 }) do
        local days = value
        local preset = button(section, (index - 1) * 59, -26, 52, tostring(days), function()
            selectDays(days)
            if edit:HasFocus() then edit:ClearFocus() end
        end)
        preset:SetTab()
        Locale.Font(preset:GetFontString(), 16)
        section.presets[days] = preset
    end
    for index, caption in ipairs({ "За период", "Неактивные", "Без данных" }) do
        local cohort = index
        local count = CreateFrame("Button", nil, section)
        count:SetSize(138, 42)
        count:SetPoint("TOPLEFT", (index - 1) * 144, -54)
        local hover = count:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(0.82, 0.70, 0.49, 0.12)
        count:SetScript("OnClick", function(self)
            if self:IsEnabled() then openActivityRoster(frame, section, cohort) end
        end)
        local heading = label(count, 0, -1, 138, caption, "GameFontNormal")
        Locale.Font(heading, 15)
        count.value = label(count, 0, -16, 126, "", "GameFontNormalLarge")
        count.value:SetHeight(26)
        Locale.Font(count.value, 22)
        count.share = label(count, 67, -21, 65)
        local color = activityColors[index]
        count.value:SetTextColor(unpack(color))
        count.share:SetTextColor(unpack(color))
        local segment = section:CreateTexture(nil, "ARTWORK")
        segment:SetHeight(6)
        segment:SetColorTexture(color[1], color[2], color[3], 1)
        section.segments[index] = segment
        section.counts[index] = count
    end
    return section
end

local function buildClasses()
    if not classWindow then
        local frame = CreateFrame("Frame", not panel.readOnly and "GuildRecruiterForeverClasses" or nil, panel)
        frame:Hide()
        frame:SetSize(windowWidth, chartsTop)
        frame:SetPoint("TOPLEFT", 0, -pageTop)
        frame:EnableMouse(true)
        frame.summary = label(frame, 20, -1, windowWidth - 40)
        frame.summary:SetTextColor(0.73, 0.69, 0.61)
        frame.metrics = {
            metric(frame, 20, "Всего", { 0.95, 0.91, 0.82 }),
            metric(frame, 254, "Онлайн", { 0.72, 0.83, 0.69 }),
            metric(frame, 488, "На 60-м уровне", { 0.92, 0.77, 0.52 }),
            metric(frame, 722, "Средний уровень", { 0.95, 0.91, 0.82 }, true),
        }
        Window.Rule(frame, 20, 20, -70)
        frame.activityPeriod = buildActivityPeriod(frame)
        frame.classChart = chartSection(frame, 20, -chartsTop, classChartWidth, 100)
        frame.levelChart = chartSection(frame, 504, -chartsTop, levelChartWidth, 100)
        label(frame.classChart, 0, -1, 287, "Состав по классам", "GameFontNormalLarge")
        label(frame.classChart, 0, -30, 105, "Уровни")
        frame.levelRange = createLevelRange(frame.classChart)
        frame.resetLevels = button(frame.classChart, 326, 0, 118, "Все уровни", function()
            selectLevelRange(frame, 1, Statistics.MaxLevel)
        end)
        frame.resetLevels:Hide()
        frame.rangeSummary = label(frame.classChart, 0, -50, classChartWidth - 5, nil, "GameFontNormal")
        Locale.Font(frame.rangeSummary, 15)
        Locale.KeepReadable(frame.rangeSummary)
        frame.classHeadings = {
            total = rightLabel(frame.classChart, 283, -68, 56, "Всего", "GameFontNormal"),
            online = rightLabel(frame.classChart, 344, -68, 44, "Онлайн", "GameFontNormal"),
            percent = rightLabel(frame.classChart, 390, -68, 54, "%", "GameFontNormal"),
        }
        Window.Rule(frame.classChart, 0, 0, -84)
        frame.emptyClasses = label(frame.classChart, 4, -chartTop - 2, 430, "По выбранным фильтрам участников нет.")

        label(frame.levelChart, 0, -1, 300, "Уровни персонажей", "GameFontNormalLarge")
        for _, y in ipairs({ -40, -73, -plotBase }) do Window.Rule(frame.levelChart, 57, 4, y) end
        Window.Rule(frame.levelChart, 0, 4, -123)
        label(frame.levelChart, 0, levelOnlineY, 59, "Онлайн", "GameFontNormal")
        frame.levelPercent = label(frame.levelChart, 0, levelPercentY, 59, "%", "GameFontNormal")
        frame.entries, frame.levelEntries, frame.revision = {}, {}, 0
        classWindow = frame
    end
    return classWindow
end

showPage = function(page, view)
    if not panel:IsShown() or (inCombat() and not panel.readOnly) then return false end
    if panel.page ~= page then
        hideMemberTooltip()
        panel.search:ClearFocus()
        panel.days:ClearFocus()
        listView.clearRuleFocus(panel.rules)
    end
    if inCombat() and not panel.readOnly then return false end
    if page == "journal" then buildActivity()
    elseif page == "statistics" then buildClasses() end
    if not panel:IsShown() or (inCombat() and not panel.readOnly) then return false end
    if page == "recruitment" and not addon.OpenRecruitment(view, nil, panel.pageHost) then return false end
    if page == "welcome" and not addon.OpenWelcome(panel.pageHost) then return false end
    if page ~= "recruitment" and addon.HideEmbeddedRecruitment then addon.HideEmbeddedRecruitment(panel.pageHost) end
    if page ~= "welcome" and addon.HideEmbeddedWelcome then addon.HideEmbeddedWelcome(panel.pageHost) end
    panel.page = page
    panel.rankMenu.cover:Hide()
    if page ~= "history" then panel.historyView.search:ClearFocus() end
    if nativeGuild.active and page == "roster" then placeNativePanel() end
    panel.refresh:SetShown(not panel.readOnly and (not nativeGuild.active or page == "roster" or page == "statistics" or page == "journal"))
    panel.rosterView:SetShown(page == "roster")
    panel.rules:SetShown(page == "rules")
    panel.historyView:SetShown(page == "history")
    if activityWindow then
        if page == "journal" then activityWindow:Show() else activityWindow:Hide() end
    end
    if classWindow then
        if page == "statistics" then classWindow:Show() else classWindow:Hide() end
    end
    for name, tab in pairs(panel.tabs) do tab:SetEnabled(name ~= page) end
    render()
    renderActivity()
    renderClasses()
    if page == "recruitment" or page == "welcome" then
        local content = page == "recruitment" and panel.pageHost.recruitment or panel.pageHost.welcome
        sizePage(page, pageTop + (content.minimumWorkspaceHeight or content:GetHeight()))
    end
    return true
end

function addon.ResizeGuildWorkspace(workspace, page, content)
    if nativeGuild.active and panel.pageHost == workspace and panel:IsShown() and panel.page == page then
        sizePage(page, pageTop + (content.minimumWorkspaceHeight or content:GetHeight()))
    end
end
function listView.buildRankMenu(frame, parent)
    local cover = CreateFrame("Frame", nil, parent)
    cover:SetPoint("TOPLEFT", 0, -pageTop)
    cover:SetPoint("BOTTOMRIGHT")
    cover:SetFrameLevel(parent:GetFrameLevel() + 8)
    cover:EnableMouse(true)
    cover:SetScript("OnMouseDown", function(self) self:Hide() end)
    cover:Hide()

    local menu = CreateFrame("Frame", nil, cover, "BackdropTemplate")
    menu:SetFrameLevel(cover:GetFrameLevel() + 1)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:SetPoint("TOPLEFT", frame.rankFilter, "BOTTOMLEFT", 0, -3)
    Window.Style(menu)

    local shown, first, cursor, options = 8, 1, 1, {}
    local rows = {}
    menu.cover, menu.rows = cover, rows
    local function selectRank(option)
        if not option or panel ~= frame or not cover:IsVisible() or frame.page ~= "roster"
            or (not frame.readOnly and inCombat()) then return end
        local owner, current = menu.owner, roster
        if not current or guild ~= owner or guildContext() ~= owner or current ~= roster then cover:Hide() return end
        cover:Hide()
        if (not frame.readOnly and inCombat()) or panel ~= frame or frame.page ~= "roster"
            or guild ~= owner or current ~= roster then return end
        if option.rank then
            local found
            for _, rank in ipairs(current.ranks) do if rank == option.rank then found = true break end end
            if not found then return end
        end
        rankFilter, offset, selection, actionStatus = option.rank, 0, nil, nil
        render()
    end
    local function paint()
        for index, row in ipairs(rows) do
            local position = first + index - 1
            local option = options[position]
            row.option = option
            row:SetShown(option ~= nil)
            if option then
                row:SetText((position == cursor and "> " or "") .. (option.rank or L("Все ранги")))
            end
        end
    end
    local function move(amount, scroll)
        if scroll then
            first = math.max(1, math.min(first + amount, #options - shown + 1))
            cursor = math.max(first, math.min(cursor, first + shown - 1))
        else
            cursor = math.max(1, math.min(cursor + amount, #options))
            first = math.min(first, math.max(1, cursor))
            first = math.max(first, cursor - shown + 1)
        end
        paint()
    end
    local function wheel(_, delta) move(delta > 0 and -1 or 1, true) end
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", wheel)
    for index = 1, shown do
        local row = button(menu, 4, -4 - (index - 1) * 25, 207, "", function(self) selectRank(self.option) end)
        row:GetFontString():SetWidth(199)
        row:GetFontString():SetMaxLines(1)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", wheel)
        Locale.Font(row:GetFontString(), 14, nil, "auto")
        rows[index] = row
    end
    cover:SetScript("OnHide", function()
        if not inCombat() then menu:EnableKeyboard(false) end
    end)
    menu:SetScript("OnKeyDown", function(self, key)
        if inCombat() then return end
        local handles = key == "UP" or key == "DOWN" or key == "ENTER" or key == "ESCAPE"
        if not pcall(self.SetPropagateKeyboardInput, self, not handles) then return end
        if key == "UP" then move(-1)
        elseif key == "DOWN" then move(1)
        elseif key == "ENTER" then selectRank(options[cursor])
        elseif key == "ESCAPE" then cover:Hide() end
    end)
    function menu:Sync(current)
        if not cover:IsShown() then return end
        local ranks = current and current.ranks
        if self.owner ~= guild or not ranks or #ranks + 1 ~= #options then
            cover:Hide()
            return
        end
        for index, rank in ipairs(ranks) do
            if options[index + 1].rank ~= rank then cover:Hide() return end
        end
    end
    function menu:Toggle()
        if cover:IsShown() then cover:Hide() return end
        if panel ~= frame or not roster or #roster.ranks == 0 or (not frame.readOnly and inCombat()) then return end
        local owner, current = guild, roster
        frame.search:ClearFocus()
        frame.days:ClearFocus()
        if (not frame.readOnly and inCombat()) or panel ~= frame or frame.page ~= "roster"
            or guild ~= owner or roster ~= current then return end
        options, cursor = { {} }, 1
        for _, rank in ipairs(roster.ranks) do
            options[#options + 1] = { rank = rank }
            if rank == rankFilter then cursor = #options end
        end
        self.owner = guild
        first = math.max(1, cursor - shown + 1)
        self:SetSize(215, 8 + math.min(#options, shown) * 25)
        paint()
        cover:Show()
        if not inCombat() and pcall(self.SetPropagateKeyboardInput, self, true) then self:EnableKeyboard(true) end
    end
    return menu
end

local function buildRosterControls(frame, rosterView)
    frame.filters = {}
    local x = 16
    for index, choice in ipairs({ { "all", "Все", 60 }, { "age", "Стаж", 72 }, { "offline", "Неактивные", 133 },
        { "new", "Новички", 97 }, { "promote", "К повышению", 150 } }) do
        local mode = choice[1]
        local control = button(rosterView, x, -67, choice[3], choice[2], function()
            frame.days:ClearFocus()
            filter, offset, actionStatus, activityFilter = mode, 0, nil, nil
            rosterSort, rosterSortDescending = nil, nil
            render()
        end)
        control.mode = mode
        Locale.Font(control:GetFontString(), 16)
        control:SetTab()
        frame.filters[index] = control
        x = x + choice[3] + 6
    end
    frame.inactiveTab, frame.promotionTab = frame.filters[3], frame.filters[5]
    frame.filterHint = label(rosterView, x + 4, -68, windowWidth - x - 20, nil, "GameFontDisableSmall")
    frame.filterHint:SetHeight(28)
    frame.filterHint:SetMaxLines(2)
    frame.headings = {}
    for _, column in ipairs(rosterColumns) do
        local key = column[1]
        local heading = CreateFrame("Button", nil, rosterView)
        heading:SetPoint("TOPLEFT", column[2] + 16, -132)
        heading:SetSize(column[3], 21)
        heading.caption = label(heading, 0, -1, column[3] - 12, column[4], "GameFontNormal")
        heading.caption:SetPoint("RIGHT", heading, "RIGHT", -12, 0)
        heading.arrow = label(heading, 0, -1, 12, "", "GameFontNormal")
        Locale.KeepReadable(heading.arrow)
        heading.arrow:ClearAllPoints()
        heading.arrow:SetPoint("RIGHT", heading, "RIGHT", 0, 0)
        heading.arrow:SetTextColor(0.96, 0.84, 0.63)
        Locale.Font(heading.caption, 15)
        local hover = heading:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(0.74, 0.57, 0.34, 0.15)
        heading:SetScript("OnClick", function()
            local active, descending = displayedRosterSort()
            rosterSort = key
            if active == key then rosterSortDescending = not descending
            else rosterSortDescending = descendingByDefault[key] == true end
            offset = 0
            render()
        end)
        frame.headings[key] = heading
    end
end

local function build(readOnly)
    local name = readOnly and "GuildRecruiterForeverCombatView" or "GuildRecruiterForeverManagement"
    local frame = CreateFrame("Frame", name, UIParent, readOnly and "BackdropTemplate" or "BackdropTemplate,SecureHandlerStateTemplate")
    frame.readOnly = readOnly == true
    frame.savedActivity, frame.savedClasses = false, false
    frame:Hide()
    frame:SetSize(windowWidth, 466)
    frame.pageHeight, frame.rosterCapacity = maximumHeight, pageSize
    frame.page = "roster"
    local rosterView = CreateFrame("Frame", nil, frame)
    rosterView:SetAllPoints()
    frame.rosterView = rosterView
    frame.pageHost = CreateFrame("Frame", nil, frame)
    frame.pageHost.contentWidth = windowWidth
    frame.workspaceGeometryChanged = false
    frame.pageHost:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -pageTop)
    frame.pageHost:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    Window.Style(frame, 62)
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetSize(windowWidth - 54, 35)
    frame.title = label(header, 16, -10, 300, "Управление гильдией", "GameFontNormalLarge")
    frame.subtitle = label(header, 318, -11, windowWidth - 375)
    Locale.KeepReadable(frame.subtitle)
    frame.subtitle:SetTextColor(0.73, 0.69, 0.61)
    frame.dragHeader = header
    if readOnly then
        frame.close = button(frame, windowWidth - 44, -9, 28, "×", function() frame:Hide() end)
    else
        frame.close = button(frame, windowWidth - 44, -9, 28, "×", nil, "SecureHandlerClickTemplate")
        frame.close:RegisterForClicks("LeftButtonUp")
        frame.close:SetFrameRef("window", frame)
        frame.close:SetAttribute("_onclick", [[ self:GetFrameRef("window"):Hide(true) ]])
    end
    frame.refresh = button(frame, windowWidth - 116, -36, 100, "Обновить", function()
        if not inCombat() then
            requestRoster()
            refresh()
        end
        requestJournal(true)
        renderActivity()
    end)
    frame.tabs, frame.tabOrder, frame.tabWidth = {}, {}, 0
    local tabX = 16
    for _, spec in ipairs({
        { "recruitment", "Рекрутинг", 100, addon.OpenRecruitment }, { "welcome", "Приветствия", 106, addon.OpenWelcome },
        { "roster", "Состав гильдии", 120 }, { "statistics", "Статистика гильдии", 142 },
        { "journal", "Журнал гильдии", 128 }, { "history", "История", 82 }, { "rules", "Правила", 78 },
    }) do
        local page = spec[1]
        if (not readOnly or (not spec[4] and page ~= "rules")) and ((page ~= "recruitment" and page ~= "welcome") or spec[4]) then
            local tab = button(frame, tabX, -36, spec[3], spec[2], function()
                if inCombat() and not frame.readOnly then return end
                if page == "statistics" then snapshot() end
                if not nativeGuild.active and spec[4] then spec[4]() return end
                if not showPage(page) then return end
                if page == "journal" then requestJournal(true)
                elseif page == "statistics" and not inCombat() then requestRoster() end
            end)
            tab:SetTab()
            tab.baseWidth = spec[3]
            frame.tabs[page] = tab
            frame.tabOrder[#frame.tabOrder + 1] = tab
            frame.tabWidth = frame.tabWidth + tab.baseWidth
            tabX = tabX + spec[3] + 6
        end
    end
    buildRosterControls(frame, rosterView)
    frame.days = input(rosterView, 602, -99, 40, 3)
    Locale.Font(frame.days, 16)
    frame.days:SetNumeric(true)
    frame.days:SetText("7")
    frame.daysLabel = label(rosterView, 421, -102, 175)
    frame.days:SetScript("OnEditFocusGained", function(self)
        if readOnly then return end
        self.thresholdEdit = { guild = guild, profile = profile, mode = filter }
    end)
    frame.days:SetScript("OnEditFocusLost", function(self)
        local edit = self.thresholdEdit
        self.thresholdEdit = nil
        if edit and edit.guild and edit.profile and thresholds[edit.mode] then
            local days = listView.readDayInput(self, 1)
            if days and guildContext() == edit.guild and guild == edit.guild and profile == edit.profile
                and filter == edit.mode and not self.thresholdEdit then
                edit.profile[thresholds[edit.mode].key], offset = days, 0
            end
        end
        render()
    end)
    frame.days:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.days:SetScript("OnEscapePressed", function(self)
        self.thresholdEdit = nil
        self:ClearFocus()
    end)
    frame.rankFilter = button(rosterView, 16, -99, 171, "Все ранги", function() frame.rankMenu:Toggle() end)
    Locale.Font(frame.rankFilter:GetFontString(), 14, nil, "auto")
    local rankArrow = frame.rankFilter:CreateTexture(nil, "ARTWORK")
    rankArrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    rankArrow:SetSize(14, 14)
    rankArrow:SetPoint("RIGHT", -4, 0)
    frame.rankFilter:GetFontString():SetWidth(138)
    frame.rankFilter:GetFontString():SetMaxLines(1)
    frame.classFilter = button(rosterView, 650, -99, 151, "", function()
        classFilter, classLevelFilter, offset, selection, actionStatus = nil, nil, 0, nil, nil
        render()
    end)
    frame.classFilter:Hide()
    Locale.Font(frame.classFilter:GetFontString(), 16, nil, "auto")
    frame.activityChip = button(rosterView, 421, -99, 210, "", function()
        activityFilter, offset, selection, actionStatus = nil, 0, nil, nil
        render()
    end)
    frame.activityChip:Hide()
    Locale.Font(frame.activityChip:GetFontString(), 16, nil, "auto")
    local searchLabel = label(rosterView, 198, -102, 44, "Имя")
    Locale.Font(searchLabel, 15)
    frame.search = input(rosterView, 247, -99, 162, 128)
    Locale.KeepReadable(frame.search)
    Locale.Font(frame.search, 16)
    frame.search:SetScript("OnTextChanged", function() offset = 0 render() end)
    frame.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.protection = button(rosterView, windowWidth - 140, -99, 124, "Защитить", function()
        local key, ownedProfile, target = guild, profile, selection
        local selected = roster and roster.byGuid[target]
        snapshot()
        local member = roster and roster.byGuid[target]
        if key == guild and profile == ownedProfile and selection == target
            and selected and listView.sameMembership(member, selected)
            and member.protected == selected.protected and member.isSelf == false and not pendingAction then
            ownedProfile.members[target].protected = not member.protected or nil
            member.protected = not member.protected
            actionStatus = nil
        end
        render()
    end)
    if readOnly then
        frame.protection:Hide()
        frame.days:EnableMouse(false)
    end
    frame.protection:ClearAllPoints()
    frame.protection:SetPoint("TOPRIGHT", rosterView, "TOPRIGHT", -16, -99)
    for _, control in ipairs({ frame.rankFilter, frame.classFilter, frame.activityChip, frame.protection }) do
        Locale.Font(control:GetFontString(), 15)
    end
    frame.empty = label(rosterView, 20, -156, 625)
    local wheelArea = CreateFrame("Frame", nil, rosterView)
    wheelArea:SetPoint("TOPLEFT", 16, -rosterListTop)
    wheelArea:SetSize(windowWidth - 32, pageSize * rosterRowHeight)
    wheelArea:SetFrameLevel(frame:GetFrameLevel())
    wheelArea:EnableMouseWheel(true)
    wheelArea:SetScript("OnMouseWheel", scrollWithWheel)
    frame.wheelArea = wheelArea
    frame.rows = {}
    frame.addRosterRow = function(index)
        frame.rosterWidth = nil
        local row = CreateFrame("Button", nil, rosterView)
        local y = -rosterListTop - (index - 1) * rosterRowHeight
        row:SetSize(windowWidth - 32, rosterRowHeight - 1)
        row:SetPoint("TOPLEFT", 16, y)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", scrollWithWheel)
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints()
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.44, 0.75, 0.66, 0.11)
        for _, column in ipairs(rosterColumns) do
            local field = label(row, column[2], -2, column[3])
            Locale.Font(field, 16)
            row[column[1]] = field
        end
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT", 207, 0)
        row.icon:SetSize(18, 18)
        Locale.KeepReadable(row.name)
        Locale.KeepReadable(row.rank)
        Locale.KeepReadable(row.suggested)
        Locale.KeepReadable(row.note)
        row.note:SetTextColor(0.82, 0.73, 0.60)
        row:SetScript("OnEnter", showMemberTooltip)
        row:SetScript("OnLeave", hideMemberTooltip)
        -- The secure visibility driver can show buttons independently of the
        -- roster. Keep their parent hidden whenever this row has no member.
        row.actionGroup = CreateFrame("Frame", nil, rosterView)
        row.actionGroup:SetPoint("TOPRIGHT", rosterView, "TOPRIGHT", -16, y)
        row.actionGroup:SetSize(82, 24)
        row.actionGroup:Hide()
        row.controls = {}
        for actionIndex, spec in ipairs(not readOnly and { { promote, "↑" }, { demote, "↓" }, { remove, "×" } } or {}) do
            local control = button(row.actionGroup, (actionIndex - 1) * 28, 0, 26, spec[2], nil,
                "SecureActionButtonTemplate", spec[1] == remove)
            control.action = spec[1]
            control:EnableMouseWheel(true)
            control:SetScript("OnMouseWheel", scrollWithWheel)
            control:HookScript("OnMouseDown", function(self, mouseButton)
                self.pressed = nil
                local member = row.member
                if mouseButton ~= "LeftButton" or not member or frame ~= panel then return end
                local query = listView.searchQuery(frame)
                if not query or frame ~= panel or row.member ~= member then return end
                local sort, descending = displayedRosterSort()
                self.pressed = {
                    guild = guild, owner = frame, filter = filter, activity = activityFilter,
                    class = classFilter, levels = classLevelFilter, query = query,
                    rankFilter = rankFilter, sort = sort, descending = descending,
                    membership = member.membership, id = member.id,
                    guid = member.guid, name = member.name, order = member.order, rank = member.rank,
                    note = member.note, officerNote = member.officerNote,
                }
            end)
            configureActionButton(control, function(self, mouseButton, down)
                prepareRowAction(self, row, mouseButton, down)
            end, finishRowAction)
            row.controls[actionIndex] = control
        end
        row.promote, row.demote, row.remove = row.controls[1], row.controls[2], row.controls[3]
        row:SetScript("OnClick", function(self)
            local member = self.member
            listView.clearRuleFocus(frame.rules)
            selection = member and member.guid
            actionStatus = nil
            render()
        end)
        frame.rows[index] = row
    end
    for index = 1, pageSize do frame.addRosterRow(index) end
    local footer = CreateFrame("Frame", nil, rosterView)
    footer:SetPoint("BOTTOMLEFT", 0, 5)
    footer:SetWidth(windowWidth)
    frame.footer = footer
    frame.count = label(footer, 16, -3, 224)
    Locale.KeepReadable(frame.count)
    frame.actionStatus = label(footer, 247, -3, windowWidth - 360)
    Locale.KeepReadable(frame.actionStatus)
    frame.previous = button(footer, 0, 0, 37, "‹", function() scrollBy(-frame.rosterCapacity) end)
    frame.next = button(footer, 0, 0, 37, "›", function() scrollBy(frame.rosterCapacity) end)
    frame.previous:ClearAllPoints()
    frame.previous:SetPoint("TOPRIGHT", footer, "TOPRIGHT", -59, 0)
    frame.next:ClearAllPoints()
    frame.next:SetPoint("TOPRIGHT", footer, "TOPRIGHT", -16, 0)
    frame.historyView = listView.buildHistory(frame)
    frame.rankMenu = listView.buildRankMenu(frame, rosterView)
    frame.rules = listView.buildRules(frame)
    frame:SetScript("OnHide", function()
        if addon.HideEmbeddedRecruitment then addon.HideEmbeddedRecruitment(frame.pageHost) end
        if addon.HideEmbeddedWelcome then addon.HideEmbeddedWelcome(frame.pageHost) end
        if panel == frame and nativeGuild.active then
            nativeGuild.page, nativeGuild.active, nativeGuild.position = frame.page, nil, nil
            nativeGuild.host:Hide()
            updateNativeTab()
        end
        hideMemberTooltip()
        local activity = panel == frame and activityWindow or frame.savedActivity
        local classes = panel == frame and classWindow or frame.savedClasses
        if activity then activity:Hide() end
        if classes then classes:Hide() end
        if panel == frame then selection = nil end
        frame.search:ClearFocus()
        frame.days:ClearFocus()
        frame.rankMenu.cover:Hide()
        listView.clearRuleFocus(frame.rules)
    end)
    fitRoster(frame)
    Window.Attach(frame, header, GuildWelcomeForeverDB,
        readOnly and "guildCombatPosition" or "guildManagementPosition", nil, maximumHeight)
    UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()
    return frame
end

local function arrangeManagementHeader(embedded)
    panel.title:SetShown(not embedded)
    panel.close:SetShown(not embedded)
    panel.subtitle:ClearAllPoints()
    panel.subtitle:SetPoint("TOPLEFT", panel.dragHeader, "TOPLEFT", embedded and 16 or 318, -11)
    panel.subtitle:SetWidth(embedded and panel:GetWidth() - 172 or windowWidth - 375)
    Locale.Font(panel.subtitle, embedded and 16 or 14)
    panel.refresh:ClearAllPoints()
    panel.refresh:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, embedded and -7 or -36)
    panel.refresh:SetWidth(embedded and 128 or 100)
    Locale.Font(panel.refresh:GetFontString(), embedded and 16 or 14)
    arrangeManagementTabs(panel, embedded)
end

function addon.OpenGuildManagement(fromFrame, page, nativeFrame, view)
    if not GuildWelcomeForeverDB then return false end
    local combat = inCombat()
    if combat then
        if not guildContext() then return false end
        if not nativeFrame and installNativeTab() and nativeGuild.frame:IsShown() and nativeGuildSelected(nativeGuild.frame) then
            nativeFrame = nativeGuild.frame
        end
        if panel and not panel.readOnly and panel:IsShown() then
            -- The protected panel cannot be closed here. Replacing it would leave two workspaces open.
            return not nativeFrame and not nativeGuild.active
        end
    else
        nativeFrame = nativeFrame or openNativeGuild()
        if inCombat() then return false end
    end
    local slot = combat and "combatPanel" or "normalPanel"
    if not nativeGuild[slot] then nativeGuild[slot] = build(combat) end
    if panel ~= nativeGuild[slot] then
        local previous = panel
        if previous then
            if previous:IsShown() then
                previous:Hide()
                if panel ~= previous or previous:IsShown() then return false end
            end
            previous.savedActivity, previous.savedClasses = activityWindow or false, classWindow or false
        end
        panel = nativeGuild[slot]
        activityWindow, classWindow = panel.savedActivity, panel.savedClasses
    end
    local wasShown = panel:IsShown()
    local target = page and panel.tabs[page] and page or "roster"
    local dockedPage = target == "recruitment" or target == "welcome"
    if nativeFrame and not combat and not nativeGuild.driver then
        panel:SetAttribute("_onstate-guildbridge", [[
            if newstate == "combat" and self:GetAttribute("guildrecruiterembedded") then self:Hide() end
        ]])
        nativeGuild.driver = type(RegisterStateDriver) == "function"
            and pcall(RegisterStateDriver, panel, "guildbridge", "[combat] combat; idle")
    end
    if nativeFrame and (combat or nativeGuild.driver) then
        if not combat then panel:SetAttribute("guildrecruiterembedded", true) end
        panel.dragHeader:EnableMouse(false)
        -- The native cover belongs to a different frame tree, whose dialog can be raised independently.
        panel:SetFrameStrata("FULLSCREEN")
        panel:SetFrameLevel(nativeGuild.host:GetFrameLevel() + (combat and 15 or 5))
        panel:SetBackdropBorderColor(0, 0, 0, 0)
        nativeGuild.active, nativeGuild.position = true, nil
        nativeGuild.mode = call(nativeFrame.GetDisplayMode, nativeFrame)
        nativeGuild.host:Show()
        panel:Show()
        if placeNativePanel() then updateNativeTab()
        else panel:Hide() end
    elseif nativeGuild.active then
        panel:Hide()
    end
    if not nativeGuild.active then
        -- Embedded-only pages have their own standalone windows if the native host is unavailable.
        if dockedPage then return end
        panel.rosterCapacity = pageSize
        panel:SetSize(windowWidth, panel.pageHeight)
        panel.pageHost.contentWidth = windowWidth
        panel.workspaceGeometryChanged = false
        if not combat then panel:SetAttribute("guildrecruiterembedded", nil) end
        panel.dragHeader:EnableMouse(true)
        panel:SetFrameStrata("DIALOG")
        panel:SetFrameLevel(1)
        panel:SetBackdropBorderColor(0.30, 0.28, 0.24, 1)
        Window.Reflow(panel, fitRoster)
        Window.MatchPosition(panel, fromFrame)
        panel:Show()
    end
    arrangeManagementHeader(nativeGuild.active == true)
    if not showPage(target, view) then
        if not wasShown and (panel.readOnly or not inCombat()) then panel:Hide() end
        return false
    end
    refresh()
    if not panel:IsShown() then return false end
    if target ~= "welcome" and addon.HideWelcome then addon.HideWelcome() end
    if target ~= "recruitment" and addon.HideRecruitment then addon.HideRecruitment() end
    if not combat then
        requestRoster()
        requestJournal(page == "journal")
    end
    return true
end

function addon.OpenGuildWorkspace(page, view)
    if not CommunitiesFrame and type(ToggleCommunitiesFrame) ~= "function" and not GuildMicroButton then return end
    local previous = nativeGuild.pending
    local key = guildContext()
    if not key then return end
    if inCombat() then
        if nativeGuild.frame and nativeGuild.frame:IsShown() then
            local available, owner = nativeGuildSelected(nativeGuild.frame)
            if available and owner == key and nativeGuild.pending == previous then
                nativeGuild.pending = { guild = key, page = page, view = view }
            end
        end
        return false
    end
    local nativeFrame = openNativeGuild()
    if nativeFrame then return addon.OpenGuildManagement(nil, page, nativeFrame, view) end
end

function addon.HideGuildManagement()
    if not panel or not panel:IsShown() then return true end
    if inCombat() and not panel.readOnly then return false end
    local hidden = pcall(panel.Hide, panel)
    return hidden and not panel:IsShown()
end

local function updateMembership(event, eventClub, memberId)
    local group = membershipEvents[eventClub]
    if not group then group = {} membershipEvents[eventClub] = group end
    local ticket = {}
    group[memberId] = ticket
    local function ownsEvent()
        return membershipEvents[eventClub] == group and group[memberId] == ticket
    end

    local key = guildContext()
    if not ownsEvent() then return end
    if key == eventClub and key == guild and profile then
        snapshotGeneration = snapshotGeneration + 1
        if event == "CLUB_MEMBER_ADDED" then
            -- A second departure can arrive before the queued refresh sees the rejoin.
            if removedIds[memberId] and pendingAction and pendingAction.target.id == memberId then
                listView.unconfirmedAction(pendingAction.target)
            end
            if removedIds[memberId] or (roster and roster.complete and not knownIds[memberId]) then
                local joined = timestamp()
                if not ownsEvent() then return end
                observations[memberId] = joined
            end
            removedIds[memberId] = nil
        else
            removedIds[memberId] = true
            local guid = knownIds[memberId]
            if guid then
                profile.members[guid], knownIds[memberId] = nil, nil
                if roster then roster.byGuid[guid] = nil end
                if selection == guid then selection = nil end
            end
            observations[memberId] = nil
        end
    end
    group[memberId] = nil
    if not next(group) then membershipEvents[eventClub] = nil end
    return key == eventClub
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "INITIAL_CLUBS_LOADED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "CLUB_MEMBERS_UPDATED",
    "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_ROLE_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED",
    "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "GUILD_EVENT_LOG_UPDATE", "GUILD_RANKS_UPDATE", "ADDON_LOADED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, clubId, memberId)
    if event == "ADDON_LOADED" then
        if clubId == "Blizzard_Communities" then installNativeTab() end
        return
    end
    if event == "GUILD_EVENT_LOG_UPDATE" then
        snapshot()
        importJournal()
        refresh()
        return
    end
    if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if nativeGuild.active then
            local placed, changed = placeNativePanel()
            if placed and changed and panel.page == "roster" then render() end
        elseif panel and panel:IsShown() then Window.Reflow(panel, fitRoster) end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        if event == "PLAYER_REGEN_ENABLED" then installNativeTab() end
        if event == "PLAYER_REGEN_DISABLED" and panel then panel.rankMenu.cover:Hide() end
        updateNativeTab()
        if event == "PLAYER_REGEN_ENABLED" and panel and panel.readOnly and panel:IsShown() then
            local page, nativeFrame = panel.page, nativeGuild.active and nativeGuild.frame
            panel:Hide()
            addon.OpenGuildManagement(nil, page, nativeFrame or nil)
        end
        if event == "PLAYER_REGEN_ENABLED" and nativeGuild.pending then
            local pending = nativeGuild.pending
            local available, owner = nativeGuildSelected(nativeGuild.frame)
            if nativeGuild.pending == pending then
                nativeGuild.pending = nil
                if available and owner == pending.guild and nativeGuild.frame:IsShown() then
                    addon.OpenGuildManagement(nil, pending.page, nativeGuild.frame, pending.view)
                end
            end
        end
        render()
        renderActivity()
        renderClasses()
        if event == "PLAYER_REGEN_ENABLED" and (badgeWantsJournal or journalWindowVisible()) then requestJournal() end
        return
    end
    if roster and (not panel or not panel:IsShown()) and (event == "CLUB_MEMBER_UPDATED"
        or event == "CLUB_MEMBER_ROLE_UPDATED" or event == "CLUB_MEMBER_PRESENCE_UPDATED" or event == "GUILD_ROSTER_UPDATE") then return end
    if event:sub(1, 5) == "CLUB_" then
        local eventClub = addon.GuildIdentity.ClubKey(clubId)
        if not eventClub then return end
        if (event == "CLUB_MEMBER_ADDED" or event == "CLUB_MEMBER_REMOVED") and not isSecret(memberId) and memberId then
            if not updateMembership(event, eventClub, memberId) then return end
        elseif guildContext() ~= eventClub then return end
    elseif event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "INITIAL_CLUBS_LOADED" then
        installNativeTab()
        updateNativeTab()
        refresh()
        if event ~= "PLAYER_GUILD_UPDATE" then requestRoster() end
    end
    -- A membership or rank change can arrive during a click, before the deferred roster redraw.
    listView.revision = listView.revision + 1
    if not queued then
        queued = true
        C_Timer.After(0.2, function()
            queued = false
            refresh()
            if (badgeWantsJournal and not journalActivity) or journalWindowVisible() then requestJournal() end
        end)
    end
end)

SLASH_GUILDRECRUITERFOREVER_MANAGE1 = "/gmanage"
SlashCmdList.GUILDRECRUITERFOREVER_MANAGE = function() addon.OpenGuildManagement() end

Locale.Observe(function()
    actionStatus = nil
    if nativeGuild.active and panel:IsShown() and (panel.readOnly or not inCombat()) then
        arrangeManagementTabs(panel, true)
    end
    render()
    renderActivity()
    renderClasses()
end)
