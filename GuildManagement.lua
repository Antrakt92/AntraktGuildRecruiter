local _, addon = ...
local Locale = addon.Localization
local L = Locale.Text
local Model = addon.RecruitmentModel
local Window = addon.RecruitmentWindow
local isSecret = issecretvalue or function() return false end
local day, pageSize = 86400, 8
local journalReplyLifetime = 20
local surface = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
local panel, guild, profile, roster, selection
local classWindow, classFilter, renderClasses
local pendingAction, actionStatus
local activityWidth, notesWidth, maximumHeight = 748, 146, 466
local journalTop, journalRowHeight, journalFooterHeight = 128, 25, 41
local windowWidth = activityWidth + notesWidth
local noteTooltip, hoveredNote
local observations, knownIds, removedIds = {}, {}, {}
local membershipEvents = {}
local filter, offset, queued = "all", 0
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
local settingsRank, rankFilter, journalGuild, journalRequestedAt
local journalLastAttemptAt, journalFenceUntil, journalRetry, journalForceGuild, journalForceWait
local journalActivity, activityWindow, journalReadRetried, journalNeedsRoster
local badgeWantsJournal
local historyIndex = 1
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

local function hideNote(row)
    if hoveredNote and (not row or hoveredNote.row == row) then
        hoveredNote = nil
        noteTooltip:Hide()
    end
end

local function showNote(row)
    local member = row.member
    if not member or not member.note or not row:IsVisible() then return end
    if not noteTooltip then
        noteTooltip = CreateFrame("GameTooltip", "GuildRecruiterForeverNoteTooltip", UIParent, "GameTooltipTemplate")
    end
    if row.member ~= member or not row:IsVisible() then return end
    local hover = { row = row, member = member, guild = guild }
    hoveredNote = hover
    local function ownsTooltip()
        if hoveredNote ~= hover then return false end
        if row.member ~= member or not row:IsVisible() or guild ~= hover.guild then
            hideNote(row)
            return false
        end
        return true
    end
    noteTooltip:SetOwner(row, "ANCHOR_TOP")
    if not ownsTooltip() then return end
    noteTooltip:SetText(member.name)
    if not ownsTooltip() then return end
    noteTooltip:AddLine(member.note, 0.98, 0.85, 0.62, true)
    if not ownsTooltip() then return end
    for index = 1, noteTooltip:NumLines() do
        local line = _G["GuildRecruiterForeverNoteTooltipTextLeft" .. index]
        if line then Locale.Font(line, 14) end
    end
    if ownsTooltip() then noteTooltip:Show() end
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

local function playerGuid(info)
    local guid = info and readable(info.guid, "string")
    if guid and guid:match("^Player%-%d+%-%x+$") then return guid end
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

local function inCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, locked = pcall(InCombatLockdown)
    return not ok or isSecret(locked) or locked == true
end

local function inactiveHours(info)
    local presence = Enum and Enum.ClubMemberPresence
    if not presence or readable(info.presence, "number") ~= presence.Offline then return nil end
    local function part(raw, max)
        if isSecret(raw) then return nil end
        return raw == nil and 0 or integer(raw, 0, max)
    end
    local year, month = part(info.lastOnlineYear, 999), part(info.lastOnlineMonth, 12)
    local date, hour = part(info.lastOnlineDay, 31), part(info.lastOnlineHour, 24)
    if not year or not month or not date or not hour then return nil end
    -- The largest reported unit is rounded. Use its lower bound for inactivity
    -- and its exclusive upper bound when a rank requires recent activity.
    if year > 0 then return year * 360 * 24, (year + 1) * 366 * 24 end
    if month > 0 then return month * 28 * 24, (month + 1) * 31 * 24 end
    if date > 0 then return date * 24, (date + 1) * 24 end
    if hour > 0 then return hour, hour + 1 end
end

local function online(member)
    local presence = Enum and Enum.ClubMemberPresence
    return presence and (member.presence == presence.Online or member.presence == presence.Away
        or member.presence == presence.Busy)
end

local classDetails = {}
local function classInfo(id)
    if id == 0 then return end
    local details = classDetails[id]
    if details then return details end
    local info = readable(call(C_CreatureInfo and C_CreatureInfo.GetClassInfo, id), "table")
    local name = info and readable(info.className, "string")
    local token = info and readable(info.classFile, "string")
    if name and name ~= "" and token and token:match("^[A-Z]+$") then
        details = { name = name, token = token }
        classDetails[id] = details
        return details
    end
end

local function className(id, details)
    return details and details.name or (id == 0 and L("Неизвестно") or L("Класс %d"):format(id))
end

local function rankRule(rank)
    local saved = rank and profile.rules[rank]
    if type(saved) ~= "table" then saved = nil end
    return saved and integer(saved.tenure, 0, 365) or 0,
        saved and integer(saved.recent, 0, 365) or 3,
        saved and integer(saved.offline, 0, 365) or profile.inactiveDays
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

local function noteAction(action, member, now)
    local history = profile.history
    table.insert(history, 1, { name = member.name, action = action.label, at = now })
    if #history > 30 then history[31] = nil end
    historyIndex = 1
end

local function updateTenure(member, saved, now)
    member.joined = integer(saved.joined, 1, now)
    member.journalJoined = integer(saved.journalJoined, 1, math.min(saved.seen, now))
    member.ageSeconds = math.max(0, now - (member.joined or member.journalJoined or saved.seen))
    member.age = math.floor(member.ageSeconds / day)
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
        membershipEvents, classFilter = {}, nil
        pendingAction, actionStatus, settingsRank, rankFilter, journalGuild = nil, nil, nil, nil, nil
        journalRequestedAt, journalLastAttemptAt, historyIndex = nil, nil, 1
        journalForceGuild, journalForceWait = nil, nil
        journalActivity, journalReadRetried, journalNeedsRoster = nil, nil, nil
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
    local members, byGuid, byName, nextIds, ranksByOrder = {}, {}, {}, {}, {}
    local ownerRank, selfFound, validCount, removedCount = nil, false, 0, 0
    local countedRemovals = {}
    for _, memberId in ipairs(ids) do
        local removed = not isSecret(memberId) and removedIds[memberId]
        if removed and not countedRemovals[memberId] then
            removedCount = removedCount + 1
            countedRemovals[memberId] = true
        end
        local info = not isSecret(memberId) and not removed and readable(call(C_Club.GetMemberInfo, id, memberId), "table")
        if info then
            local guid, memberName = playerGuid(info), readable(info.name, "string")
            local rank = rankOrder(info, guid)
            local isSelf = readable(info.isSelf, "boolean")
            if isSelf then selfFound, ownerRank = true, rank or ownRankOrder() end
            if guid and not byGuid[guid] then
                local nameKey = memberName and not memberName:find("[%c|]") and Model.NameKey(memberName)
                local offline, offlineUpper = inactiveHours(info)
                local member = {
                    id = memberId, guid = guid,
                    name = nameKey and memberName, nameKey = nameKey,
                    note = nameKey and readableNote(info.memberNote),
                    rank = readable(info.guildRank, "string"), order = rank, isSelf = isSelf,
                    offline = offline, offlineUpper = offlineUpper, presence = readable(info.presence, "number"),
                    classID = integer(info.classID, 1, 255) or 0,
                }
                byGuid[guid], nextIds[memberId] = member, guid
                if nameKey then byName[nameKey] = byName[nameKey] == nil and member or false end
                if rank and member.rank then
                    local previous = ranksByOrder[rank]
                    ranksByOrder[rank] = (previous == nil or previous == member.rank) and member.rank or false
                end
                members[#members + 1] = member
                validCount = validCount + 1
            end
        end
    end
    if not selfFound or guildContext() ~= key then return end

    local club = readable(call(C_Club.GetClubInfo, id), "table")
    local expected = club and integer(club.memberCount, 1, 10000)
    local rankCount = integer(call(GuildControlGetNumRanks), 1, 100)
    for order = 1, rankCount or 0 do
        local rank = readable(call(GuildControlGetRankName, order), "string")
        if rank and rank ~= "" then ranksByOrder[order] = rank end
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
        local guid = member.guid
        local saved = ownedProfile.members[guid]
        if type(saved) ~= "table" then saved = {} ownedProfile.members[guid] = saved end
        local joined = observations[member.id]
        if joined and joined <= now then
            saved.seen, saved.joined = joined, joined
            saved.journalJoined = nil
            observations[member.id] = nil
        end
        saved.seen = integer(saved.seen, 1, 9007199254740991) or now
        member.protected = saved.protected == true
        updateTenure(member, saved, now)
    end
    local ranks, listed = {}, {}
    for _, rank in pairs(ranksByOrder) do
        if rank and not listed[rank] then
            ranks[#ranks + 1], listed[rank] = rank, true
        end
    end
    table.sort(ranks)
    if complete then
        if settingsRank and not listed[settingsRank] then settingsRank = nil end
        if rankFilter and not listed[rankFilter] then rankFilter, offset = nil, 0 end
    end
    roster = { name = name, ownerRank = ownerRank, rows = members, byGuid = byGuid, byName = byName, expected = expected,
        complete = complete, actionsComplete = actionsComplete, ranks = ranks, ranksByOrder = ranksByOrder }
    if pendingAction then
        local action, target = pendingAction.action, pendingAction.target
        local current = byGuid[target.guid]
        local confirmed = action.rankStep and current and current.order == target.order + action.rankStep
            or action == remove and not current and (complete or removedIds[target.id])
        if confirmed then
            noteAction(action, target, now)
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
    if journalForceWait then return end
    local wait = {}
    journalForceWait = wait
    C_Timer.After(journalRequestedAt + journalReplyLifetime + 1 - now, function()
        if journalForceWait ~= wait then return end
        journalForceWait = nil
        if badgeWantsJournal or journalWindowVisible() then requestJournal() end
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
    if force then journalForceGuild = owner end
    if journalRequestedAt and now - journalRequestedAt > journalReplyLifetime then
        journalRequestedAt, journalGuild = nil, nil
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
    if force then journalReadRetried, journalForceGuild, journalForceWait = nil, nil, nil end
    if retryTenure then journalNeedsRoster = nil end
    journalGuild, journalRequestedAt, journalLastAttemptAt = guild, now, now
    if not pcall(QueryGuildEventLog) then journalGuild, journalRequestedAt = nil, nil end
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

local function importJournal()
    local owner, ownedProfile, ownedRoster, requestedAt = guild, profile, roster, journalRequestedAt
    local generation = snapshotGeneration
    local now, elapsed = timestamp(), journalClock()
    if not now or not elapsed or not requestedAt or elapsed < requestedAt or elapsed - requestedAt > journalReplyLifetime
        or journalGuild ~= owner or type(GetGuildEventInfo) ~= "function"
        or guildContext() ~= owner or guild ~= owner or profile ~= ownedProfile or roster ~= ownedRoster
        or generation ~= snapshotGeneration
        or journalRequestedAt ~= requestedAt then return end
    journalRequestedAt = nil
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
            local firstName = Model.DisplayName(readable(first, "string"))
            local secondName = Model.DisplayName(readable(second, "string"))
            local age
            years, months, days, hours = integer(years, 0, 100), integer(months, 0, 12),
                integer(days, 0, 31), integer(hours, 0, 24)
            if years and months and days and hours then
                age = (years * 360 + months * 28 + days) * day + hours * 3600
            end
            local directed = kind == "invite" or kind == "remove"
            if not firstName or not age or (directed and not secondName) then activity.unread = activity.unread + 1 end
            activity.rows[#activity.rows + 1] = { kind = kind, first = firstName, second = secondName, age = age }
            if directed then
                local actorKey = Model.NameKey(readable(first, "string"))
                if actorKey then
                    local actor = activity.actors[actorKey] or { name = firstName, invite = 0, remove = 0 }
                    actor[kind] = actor[kind] + 1
                    activity.actors[actorKey] = actor
                    if kind == "invite" and actorKey == activity.selfKey then
                        local targetKey = Model.NameKey(readable(second, "string"))
                        if targetKey then inviteTargets[targetKey] = (inviteTargets[targetKey] or 0) + 1 end
                    end
                end
            end
            local key
            if kind == "join" or kind == "quit" then key = Model.NameKey(readable(first, "string")) end
            if kind == "remove" then key = Model.NameKey(readable(second, "string")) end
            if key and age then
                local previous = entries[key]
                if not previous or age < previous.age or (age == previous.age and kind ~= "join") then
                    entries[key] = { age = age, joined = kind == "join" }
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
    journalActivity, journalReadRetried = activity, nil
    journalForceGuild, journalForceWait = nil, nil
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
            local known = member.joined or member.journalJoined
            -- Repeated imports can round the same event differently. Only a later membership
            -- event outside that rounding interval supersedes a recorded join.
            local newMembership = inferred > (known or saved.seen) + 3600 and entry.age < 31 * day
            if inferred >= 1 then
                if newMembership then
                    saved.seen, saved.joined, saved.journalJoined = now, nil, entry.joined and inferred or nil
                elseif entry.joined and not known and inferred <= saved.seen + 3600 then
                    saved.journalJoined = math.min(inferred, saved.seen)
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
        local count = call(GuildControlGetNumRanks)
        if target <= checkedRoster.ownerRank or (type(count) == "number" and count > 0 and target > count) then
            return L("Такой переход между рангами недоступен.")
        end
        local check = C_GuildInfo and C_GuildInfo.IsGuildRankAssignmentAllowed
        if check and call(check, member.guid, target) ~= true then return L("Клиент не разрешил назначить этот ранг.") end
    end
end

local function actionMatchesView(action, member)
    if action == remove and filter == "offline" then return matchesInactive(member) end
    if action == promote and filter == "promote" then return matchesPromotion(member) end
    return true
end

local function filterRows(permissions)
    local rows, active, promotionCount, inactiveCount = {}, 0, 0, 0
    local checkedRoster = roster
    if not checkedRoster then return rows, active, promotionCount, inactiveCount end
    local query = panel.search:GetText():gsub("^%s+", ""):gsub("%s+$", "")
    local queryKey = Model.NameKey(query)
    local ownedProfile, now = profile, timestamp()
    if roster ~= checkedRoster or profile ~= ownedProfile then return end
    local days = ownedProfile.newcomerDays
    for _, member in ipairs(checkedRoster.rows) do
        local saved = ownedProfile.members[member.guid]
        if now and saved then updateTenure(member, saved, now) end
        local key = member.nameKey
        local promotion = matchesPromotion(member) and not whyUnavailable(promote, member, permissions)
        if roster ~= checkedRoster then return end
        local inactive = matchesInactive(member) and not whyUnavailable(remove, member, permissions)
        if roster ~= checkedRoster then return end
        if online(member) then active = active + 1 end
        if promotion then promotionCount = promotionCount + 1 end
        if inactive then inactiveCount = inactiveCount + 1 end
        if (not rankFilter or member.rank == rankFilter) and (not classFilter or member.classID == classFilter)
            and (query == "" or (queryKey and key and key:find(queryKey, 1, true)))
            and (filter == "all" or filter == "age"
                or (filter == "new" and (member.joined or member.journalJoined) and member.age < days)
                or (filter == "promote" and promotion) or (filter == "offline" and inactive)) then
            rows[#rows + 1] = member
        end
    end
    table.sort(rows, function(a, b)
        if filter == "age" and a.ageSeconds ~= b.ageSeconds then return a.ageSeconds > b.ageSeconds end
        if filter == "promote" and a.age ~= b.age then return a.age > b.age end
        if filter == "new" and a.ageSeconds ~= b.ageSeconds then return a.ageSeconds < b.ageSeconds end
        if filter == "offline" and a.offline ~= b.offline then return a.offline > b.offline end
        if filter == "all" and classFilter then
            local aOnline, bOnline = online(a), online(b)
            if aOnline ~= bOnline then return aOnline end
        end
        local aName, bName = a.name or "", b.name or ""
        if aName ~= bName then return aName < bName end
        return a.guid < b.guid
    end)
    return rows, active, promotionCount, inactiveCount
end

local function calendarDate(at)
    return date("%d.%m.%Y", at)
end

local function setRuleFields()
    local rank = settingsRank or (roster and roster.ranks[1])
    settingsRank = rank
    panel.ruleRank:SetText(rank or L("Выбери ранг"))
    if not profile or not rank then
        for _, field in ipairs(panel.ruleFields) do field:SetText("") field:Hide() end
        return
    end
    local tenure, recent = rankRule(rank)
    local saved = profile.rules[rank]
    local offlineOverride = type(saved) == "table" and integer(saved.offline, 0, 365)
    local values = { tostring(tenure), tostring(recent), offlineOverride and tostring(offlineOverride) or "" }
    for index, field in ipairs(panel.ruleFields) do
        field:Show()
        if not field:HasFocus() then field:SetText(values[index]) end
    end
end

local function layoutFooter(visibleRows, showDetails)
    local footerHeight = 32 + (showDetails and 24 or 0) + (panel.rulesOpen and 55 or 0)
    local listHeight = math.max(1, visibleRows) * 24
    if inCombat() then return end
    panel.wheelArea:SetHeight(listHeight)
    panel.footer:SetHeight(footerHeight)
    panel:SetHeight(153 + listHeight + 4 + footerHeight + 5)
    panel.details:SetShown(showDetails)
    panel.rules:SetShown(panel.rulesOpen)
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

local function render()
    if not panel or not panel:IsShown() then return end
    local checkedRoster = roster
    local permissions = {}
    local rows, active, promotionCount, inactiveCount = filterRows(permissions)
    if not rows or roster ~= checkedRoster then return end
    local total = roster and math.max(roster.expected or 0, #roster.rows)
    panel.subtitle:SetText(roster and (L("%s  ·  %d в гильдии  ·  %d онлайн")):format(
        roster.name, total, active)
        or (guild and L("Ждём состав гильдии…") or L("Нет данных о текущей гильдии")))
    panel.promotionTab:SetText((L("К повышению (%d)")):format(promotionCount))
    panel.inactiveTab:SetText((L("Неактивные (%d)")):format(inactiveCount))
    local maxOffset = math.max(0, #rows - pageSize)
    offset = math.max(0, math.min(offset, maxOffset))
    local selected
    local presence = Enum and Enum.ClubMemberPresence
    for _, row in ipairs(rows) do
        if row.guid == selection then selected = row break end
    end
    if not selected then selection = nil end
    local combat = inCombat()
    if roster ~= checkedRoster then return end
    for index, row in ipairs(panel.rows) do
        local member = rows[offset + index]
        if hoveredNote and hoveredNote.row == row then
            local previous = hoveredNote.member
            if not member or hoveredNote.guild ~= guild or previous.guid ~= member.guid
                or previous.name ~= member.name or previous.note ~= member.note then hideNote(row) end
        end
        row.member = member
        row:SetShown(member ~= nil)
        combat = combat or inCombat()
        if roster ~= checkedRoster then return end
        if not combat then
            row.actionGroup:SetShown(member ~= nil)
            for _, control in ipairs(row.controls) do
                local enabled = member ~= nil and not pendingAction and actionMatchesView(control.action, member)
                    and not whyUnavailable(control.action, member, permissions)
                combat = inCombat()
                if roster ~= checkedRoster then return end
                if combat then break end
                control:SetEnabled(enabled)
            end
        end
        if member then
            local linked = member.guid == selection
            Window.RowTint(row.background, index, linked)
            row.name:SetText(member.name or L("Имя недоступно"))
            row.rank:SetText(member.rank or "—")
            row.age:SetText(tenureText(member))
            local nextRank = member.order and roster.ranksByOrder[member.order - 1]
            row.suggested:SetText(member.protected and L("Защищён") or (filter == "promote" and (nextRank or L("След. ранг")) or ""))
            row.note:SetText(member.note or "—")
            local activity, online = "—", false
            if member.offline then
                activity = member.offline >= 24 and (L("%d дн. назад")):format(math.floor(member.offline / 24))
                    or (L("%d ч. назад")):format(member.offline)
            elseif presence and (member.presence == presence.Online or member.presence == presence.Away
                or member.presence == presence.Busy) then
                activity, online = L("В игре"), true
            elseif presence and member.presence == presence.OnlineMobile then
                activity = L("Мобильный чат")
            end
            row.activity:SetText(activity)
            if online then
                row.activity:SetTextColor(0.53, 0.86, 0.73)
            else
                row.activity:SetTextColor(0.74, 0.81, 0.86)
            end
        end
    end
    local range = #rows > 0 and ("%d–%d / "):format(offset + 1, math.min(offset + pageSize, #rows)) or ""
    panel.count:SetText(roster and (L("%s%d  ·  В гильдии %d")):format(range, #rows, total) or "")
    panel.previous:SetEnabled(offset > 0)
    panel.next:SetEnabled(offset < maxOffset)
    for _, button in ipairs(panel.filters) do button:SetEnabled(filter ~= button.mode) end
    panel.rankFilter:SetText(rankFilter or L("Все ранги"))
    panel.classFilter:SetShown(classFilter ~= nil)
    if classFilter then
        local id = classFilter
        local name = className(id, classInfo(id))
        if roster ~= checkedRoster or classFilter ~= id then return end
        panel.classFilter:SetText(L("Класс: %s ×"):format(name))
    end
    panel.protection:SetEnabled(selected ~= nil and selected.isSelf == false and not pendingAction)
    panel.protection:SetText(selected and selected.protected and L("Снять защиту") or L("Защитить"))
    panel.selected:SetText(selected and ((selected.name or L("Имя недоступно")) .. "  ·  " .. (selected.rank or "—")) or "")
    local threshold = thresholds[filter]
    panel.days:SetShown(threshold ~= nil)
    panel.daysLabel:SetShown(threshold ~= nil)
    panel.filterHint:SetText(filterHints[filter] and L(filterHints[filter]) or "")
    if threshold then
        panel.daysLabel:SetText(L(threshold.label))
        if not panel.days:HasFocus() then
            panel.days:SetText(tostring(profile and profile[threshold.key] or 7))
        end
    end
    panel.empty:SetText(roster and #rows == 0 and L("По выбранным фильтрам участников нет.") or "")
    local status = pendingAction and (L("Ждём обновления состава: ") .. pendingAction.target.name) or actionStatus
    if not status and selected then status = whyUnavailable(remove, selected, permissions) end
    if roster ~= checkedRoster then return end
    panel.actionStatus:SetText(status or "")
    local historyCount = profile and math.min(#profile.history, 30) or 0
    if historyCount == 0 then panel.historyOpen = false end
    local last = profile and profile.history[historyIndex]
    panel.history:SetText(type(last) == "table" and type(last.name) == "string" and type(last.action) == "string"
        and integer(last.at, 1, timestamp() or 0)
        and (("%d/%d · %s · %s · %s"):format(historyIndex, historyCount, calendarDate(last.at), L(last.action), last.name)) or "")
    panel.historyNext:SetEnabled(historyCount > 1)
    panel.historyToggle:SetEnabled(historyCount > 0)
    panel.historyToggle:SetSectionOpen(panel.historyOpen)
    panel.rulesToggle:SetSectionOpen(panel.rulesOpen)
    panel.historyToggle:SetText(panel.historyOpen and L("Скрыть историю") or L("История"))
    panel.rulesToggle:SetText(panel.rulesOpen and L("Скрыть правила") or L("Правила"))
    panel.history:SetShown(panel.historyOpen)
    panel.historyNext:SetShown(panel.historyOpen and historyCount > 1)
    panel.actionStatus:SetShown(not panel.historyOpen and status ~= nil)
    panel.selected:SetShown(not panel.historyOpen and not status and selected ~= nil)
    layoutFooter(math.min(pageSize, #rows), panel.historyOpen or status ~= nil or selected ~= nil)
    setRuleFields()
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
    if renderClasses then renderClasses() end
end

local function requestRoster()
    if guildContext() then call(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster) end
end

local function prepareRowAction(button, row, mouseButton, down)
    local pressed = button.pressed
    button.pressed, button.removalTarget, button.actionGuild = nil, nil, nil
    if inCombat() then return end
    button:SetAttribute("macrotext", nil)
    if down or mouseButton ~= "LeftButton" or not pressed or pendingAction or guild ~= pressed.guild
        or filter ~= pressed.filter then return end
    if not row.member or row.member.guid ~= pressed.guid then return end
    snapshot()
    local checkedRoster = roster
    local current = checkedRoster and checkedRoster.byGuid[pressed.guid]
    local action = button.action
    if guild ~= pressed.guild or not current or current.name ~= pressed.name or current.order ~= pressed.order
        or current.rank ~= pressed.rank or not actionMatchesView(action, current) or whyUnavailable(action, current)
        or guildContext() ~= pressed.guild or inCombat() or roster ~= checkedRoster or pendingAction
        or filter ~= pressed.filter or not row.member or row.member.guid ~= pressed.guid then return end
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
        pendingAction = nil
        actionStatus = L("Игра не подтвердила действие: ") .. target.name
        render()
    end)
end

local function label(parent, x, y, width, text, font)
    local item = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    Locale.Font(item, font == "GameFontNormalLarge" and 19 or 14)
    item:SetPoint("TOPLEFT", x, y)
    item:SetSize(width, 19)
    item:SetJustifyH("LEFT")
    item:SetMaxLines(1)
    Locale.Bind(item, text or "")
    return item
end

local function button(parent, x, y, width, text, click, secure, danger)
    local item = CreateFrame("Button", nil, parent, secure and "BackdropTemplate,SecureActionButtonTemplate" or "BackdropTemplate")
    item:SetSize(width, 24)
    item:SetPoint("TOPLEFT", x, y)
    item:SetBackdrop(surface)
    local caption = item:CreateFontString(nil, "OVERLAY")
    Locale.Font(caption, 14)
    caption:SetPoint("CENTER")
    item:SetFontString(caption)
    Locale.Bind(item, text)
    if click then item:SetScript("OnClick", click) end
    local function paint(hot)
        local enabled = item:IsEnabled()
        if (item.tab and not enabled) or (enabled and item.sectionOpen) then
            item:SetBackdropColor(0.14, 0.26, 0.25, 1)
            item:SetBackdropBorderColor(0.32, 0.56, 0.51, 1)
            caption:SetTextColor(0.84, 0.98, 0.93)
        elseif enabled and danger then
            item:SetBackdropColor(hot and 0.36 or 0.20, 0.13, 0.16, 1)
            item:SetBackdropBorderColor(0.49, 0.29, 0.33, 1)
            caption:SetTextColor(1, 0.77, 0.76)
        else
            item:SetBackdropColor(hot and enabled and 0.14 or 0.092, hot and enabled and 0.22 or 0.13,
                hot and enabled and 0.26 or 0.17, 1)
            item:SetBackdropBorderColor(0.25, 0.35, 0.42, 1)
            caption:SetTextColor(enabled and 0.92 or 0.52, enabled and 0.94 or 0.57, enabled and 0.97 or 0.61)
        end
    end
    item:SetScript("OnEnter", function() paint(true) end)
    item:SetScript("OnLeave", function() paint(false) end)
    item:SetScript("OnEnable", function() paint(false) end)
    item:SetScript("OnDisable", function() paint(false) end)
    function item:SetSectionOpen(open)
        if self.sectionOpen == open then return end
        self.sectionOpen = open
        paint(false)
    end
    paint(false)
    return item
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

local function fitActivity(frame)
    Window.Fit(frame, activityWidth, frame.contentHeight or journalTop + journalRowHeight + journalFooterHeight)
end

local function nextRank(current, includeAll)
    if not roster then return end
    local ranks = roster.ranks
    for index, rank in ipairs(ranks) do
        if current == rank then return ranks[index + 1] or (not includeAll and ranks[1] or nil) end
    end
    return ranks[1]
end

local activityLabels = { invite = "Пригласил", remove = "Исключил", join = "Вступил", quit = "Вышел" }

local function renderActivity()
    local frame = activityWindow
    if not frame or not frame:IsShown() then return end
    local owner, data = guild, journalActivity
    local current = owner and guildContext()
    if guild ~= owner or journalActivity ~= data or not frame:IsShown() then return end
    if not owner or current ~= owner then data = nil end
    local list = data and data.rows or {}
    local rankBy = frame.rankBy
    if rankBy then
        list = {}
        for _, actor in pairs(data and data.actors or {}) do
            if actor[rankBy] > 0 then list[#list + 1] = actor end
        end
        local other = rankBy == "invite" and "remove" or "invite"
        table.sort(list, function(a, b)
            if a[rankBy] ~= b[rankBy] then return a[rankBy] > b[rankBy] end
            if a[other] ~= b[other] then return a[other] > b[other] end
            return a.name < b.name
        end)
    end
    local pages = math.max(1, math.ceil(#list / pageSize))
    frame.page = math.max(1, math.min(frame.page, pages))
    local summary = L("Ждём данные журнала WoW. При необходимости нажми «Обновить».")
    if data then
        summary = #list == 0 and L("В доступном журнале нет таких записей") or
            (L("%d %s · доступный журнал WoW")):format(#list, rankBy and L("участников") or L("событий"))
        if rankBy or data.total ~= #list then summary = summary .. L(" · записей получено: %d"):format(data.total) end
        if data.unread > 0 then summary = summary .. L(" · часть данных недоступна") end
    end
    frame.summary:SetText(summary)
    local selfActor = data and data.selfKey and data.actors[data.selfKey]
    frame.personal:SetText(data and data.selfKey and (L("Твои записи в журнале · приглашения %d · исключения %d"))
        :format(selfActor and selfActor.invite or 0, selfActor and selfActor.remove or 0) or "")
    frame.eventsTab:SetEnabled(not not rankBy)
    frame.invitesTab:SetEnabled(rankBy ~= "invite")
    frame.removalsTab:SetEnabled(rankBy ~= "remove")
    frame.headings[1]:SetText(rankBy and L("Участник") or L("Кто"))
    frame.headings[2]:SetText(rankBy and L("Приглашения") or L("Действие"))
    frame.headings[3]:SetText(rankBy and L("Исключения") or L("Кого"))
    frame.headings[4]:SetText(rankBy and "" or L("Когда"))
    local visible = 0
    for index, row in ipairs(frame.entries) do
        local record = list[(frame.page - 1) * pageSize + index]
        row:SetShown(record ~= nil)
        if record then
            visible = visible + 1
            local age = record.age
            row.columns[1]:SetText(record.name or record.first or L("Неизвестно"))
            row.columns[2]:SetText(rankBy and tostring(record.invite) or L(activityLabels[record.kind]))
            row.columns[3]:SetText(rankBy and tostring(record.remove)
                or record.second or ((record.kind == "invite" or record.kind == "remove") and L("Неизвестно") or ""))
            row.columns[4]:SetText(age and (age >= day and (L("~%d дн. назад")):format(math.floor(age / day))
                or (age >= 3600 and (L("~%d ч. назад")):format(math.floor(age / 3600)) or L("Менее часа назад"))) or "")
        end
    end
    frame.paging:SetText(("%d / %d"):format(frame.page, pages))
    frame.previous:SetEnabled(frame.page > 1)
    frame.next:SetEnabled(frame.page < pages)
    local height = journalTop + math.max(1, visible) * journalRowHeight + journalFooterHeight
    if frame.contentHeight ~= height then
        frame.contentHeight = height
        frame:SetHeight(height)
        fitActivity(frame)
    end
end

local function openActivity()
    if classWindow then classWindow:Hide() end
    if not activityWindow then
        local frame = CreateFrame("Frame", "GuildRecruiterForeverActivity", UIParent, "BackdropTemplate")
        frame:Hide()
        frame:SetSize(activityWidth, journalTop + journalRowHeight + journalFooterHeight)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetFrameLevel(panel:GetFrameLevel() + 5)
        frame:EnableMouse(true)
        Window.Style(frame, 59)
        label(frame, 16, -10, 540, "Журнал гильдии", "GameFontNormalLarge")
        frame.summary = label(frame, 16, -39, 716)
        button(frame, 704, -9, 28, "×", function() frame:Hide() end)
        button(frame, 632, -68, 100, "Обновить", function() refresh() requestJournal(true) renderActivity() end)
        local function choose(rankBy)
            frame.rankBy, frame.page = rankBy, 1
            renderActivity()
        end
        frame.eventsTab = button(frame, 16, -68, 110, "События", function() choose(nil) end)
        frame.invitesTab = button(frame, 132, -68, 155, "Топ приглашений", function() choose("invite") end)
        frame.removalsTab = button(frame, 293, -68, 155, "Топ исключений", function() choose("remove") end)
        frame.eventsTab.tab, frame.invitesTab.tab, frame.removalsTab.tab = true, true, true
        frame.headings, frame.entries, frame.page = {}, {}, 1
        local left = { 16, 246, 389, 607 }
        local widths = { 224, 139, 212, 125 }
        for column, x in ipairs(left) do frame.headings[column] = label(frame, x, -108, widths[column], "", "GameFontNormal") end
        for index = 1, pageSize do
            local row = CreateFrame("Frame", nil, frame)
            row:SetPoint("TOPLEFT", 16, -journalTop - (index - 1) * journalRowHeight)
            row:SetSize(activityWidth - 32, journalRowHeight - 1)
            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            Window.RowTint(background, index)
            row.columns = {}
            for column, x in ipairs(left) do row.columns[column] = label(row, x - 16, -3, widths[column]) end
            frame.entries[index] = row
        end
        frame.paging = label(frame, 592, 0, 50)
        frame.previous = button(frame, 652, 0, 37, "‹", function() frame.page = frame.page - 1 renderActivity() end)
        frame.next = button(frame, 695, 0, 37, "›", function() frame.page = frame.page + 1 renderActivity() end)
        frame.previous:ClearAllPoints()
        frame.previous:SetPoint("BOTTOMLEFT", 652, 10)
        frame.next:ClearAllPoints()
        frame.next:SetPoint("BOTTOMLEFT", 695, 10)
        frame.paging:ClearAllPoints()
        frame.paging:SetPoint("BOTTOMLEFT", 592, 14)
        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel", function(_, delta)
            if delta ~= 0 then
                frame.page = frame.page + (delta < 0 and 1 or -1)
                renderActivity()
            end
        end)
        frame.personal = label(frame, 16, 0, 570)
        frame.personal:ClearAllPoints()
        frame.personal:SetPoint("BOTTOMLEFT", 16, 14)
        UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()
        activityWindow = frame
    end
    fitActivity(activityWindow)
    activityWindow:Show()
    renderActivity()
    requestJournal(true)
end

local classWidth, classTop, classRowHeight = 520, 108, 27

local function fitClasses(frame)
    Window.Fit(frame, classWidth, frame:GetHeight())
end

local function createClassRow(frame, index)
    local row = CreateFrame("Button", nil, frame)
    row:SetPoint("TOPLEFT", 16, -classTop - (index - 1) * classRowHeight)
    row:SetSize(classWidth - 32, classRowHeight - 1)
    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    Window.RowTint(background, index)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.44, 0.75, 0.66, 0.14)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetSize(19, 19)
    row.className = label(row, 34, -4, 146)
    row.total = label(row, 183, -4, 62)
    row.online = label(row, 252, -4, 68)
    row.online:SetTextColor(0.62, 0.90, 0.77)
    row.percent = label(row, 431, -4, 48)
    row.percent:SetJustifyH("RIGHT")
    local track = row:CreateTexture(nil, "ARTWORK")
    track:SetPoint("LEFT", 331, 0)
    track:SetSize(90, 4)
    track:SetColorTexture(0.19, 0.24, 0.28, 1)
    row.bar = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.bar:SetPoint("LEFT", track, "LEFT")
    row.bar:SetHeight(4)
    row:SetScript("OnClick", function(self)
        if inCombat() or not roster or self.classID == nil or frame.roster ~= roster then return end
        local owner, current, id = guild, roster, self.classID
        if guildContext() ~= owner or roster ~= current then return end
        panel.days:ClearFocus()
        if roster ~= current or not frame:IsShown() or self.classID ~= id then return end
        filter, classFilter, rankFilter, offset, selection, actionStatus = "all", id, nil, 0, nil, nil
        panel.search:SetText("")
        frame:Hide()
        render()
    end)
    return row
end

renderClasses = function()
    local frame, current = classWindow, roster
    if not frame or not frame:IsShown() then return end
    local groups, byClass, active = {}, {}, 0
    for _, member in ipairs(current and current.rows or {}) do
        local id = member.classID
        local group = byClass[id]
        if not group then
            local details = classInfo(id)
            group = { id = id, name = className(id, details), token = details and details.token, total = 0, online = 0 }
            byClass[id], groups[#groups + 1] = group, group
        end
        group.total = group.total + 1
        if online(member) then group.online, active = group.online + 1, active + 1 end
    end
    if roster ~= current or not frame:IsShown() then return end
    table.sort(groups, function(a, b)
        if (a.id == 0) ~= (b.id == 0) then return b.id == 0 end
        if a.total ~= b.total then return a.total > b.total end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    local loaded = current and #current.rows or 0
    local expected = current and current.expected
    local total = expected and expected >= loaded and expected or nil
    if current and current.complete then
        frame.summary:SetText(L("%s  ·  %d в гильдии  ·  %d онлайн"):format(current.name, loaded, active))
    elseif current and total then
        frame.summary:SetText(L("Загружено: %d / %d · онлайн: %d"):format(loaded, total, active))
    else
        frame.summary:SetText(L("Ждём состав гильдии…"))
    end
    for index, group in ipairs(groups) do
        local row = frame.entries[index] or createClassRow(frame, index)
        frame.entries[index], row.classID = row, group.id
        row.className:SetText(group.name)
        row.total:SetText(tostring(group.total))
        row.online:SetText(tostring(group.online))
        local share = total and group.total / total
        row.percent:SetText(share and ("%.1f%%"):format(share * 100) or "—")
        row.bar:SetShown(share ~= nil)
        if share then row.bar:SetWidth(math.max(1, share * 90)) end
        local token = group.token
        local coords = readable(CLASS_ICON_TCOORDS, "table")
        coords = token and coords and readable(coords[token], "table")
        row.icon:SetShown(coords ~= nil)
        if coords then
            row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
            row.icon:SetTexCoord(unpack(coords, 1, 4))
        end
        local colors = readable(RAID_CLASS_COLORS, "table")
        local color = token and colors and readable(colors[token], "table")
        local red, green, blue
        if color then red, green, blue = readable(color.r, "number"), readable(color.g, "number"), readable(color.b, "number") end
        row.bar:SetColorTexture(red or 0.36, green or 0.75, blue or 0.65, 1)
        row:Show()
    end
    for index = #groups + 1, #frame.entries do
        frame.entries[index].classID = nil
        frame.entries[index]:Hide()
    end
    frame.roster = current
    frame.hint:SetShown(#groups > 0)
    local height = classTop + math.max(1, #groups) * classRowHeight + 34
    if frame:GetHeight() ~= height then frame:SetHeight(height) fitClasses(frame) end
end

local function openClasses()
    if activityWindow then activityWindow:Hide() end
    if not classWindow then
        local frame = CreateFrame("Frame", "GuildRecruiterForeverClasses", UIParent, "BackdropTemplate")
        frame:Hide()
        frame:SetSize(classWidth, classTop + classRowHeight + 34)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetFrameLevel(panel:GetFrameLevel() + 5)
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        Window.Style(frame, 65)
        label(frame, 20, -13, 420, "Состав по классам", "GameFontNormalLarge")
        frame.summary = label(frame, 20, -42, 480)
        button(frame, classWidth - 44, -10, 28, "×", function() frame:Hide() end)
        label(frame, 49, -82, 145, "Класс", "GameFontNormal")
        label(frame, 199, -82, 62, "Всего", "GameFontNormal")
        label(frame, 268, -82, 68, "Онлайн", "GameFontNormal")
        label(frame, 347, -82, 149, "Доля состава", "GameFontNormal")
        frame.hint = label(frame, 20, 0, 480, "Нажми на класс, чтобы открыть список.", "GameFontDisableSmall")
        frame.hint:ClearAllPoints()
        frame.hint:SetPoint("BOTTOMLEFT", 20, 8)
        frame.entries = {}
        UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()
        classWindow = frame
    end
    fitClasses(classWindow)
    classWindow:Show()
    refresh()
    if not inCombat() then requestRoster() end
end

local function build()
    local frame = CreateFrame("Frame", "GuildRecruiterForeverManagement", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(windowWidth, maximumHeight)
    frame.rulesOpen, frame.historyOpen = false, false
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    Window.Style(frame, 62)
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetSize(700 + notesWidth, 38)
    label(header, 16, -10, 410, "Управление гильдией", "GameFontNormalLarge")
    frame.subtitle = label(frame, 16, -39, 490)
    button(frame, 704 + notesWidth, -9, 28, "×", function() if not inCombat() then frame:Hide() end end)
    button(frame, 632 + notesWidth, -37, 100, "Обновить", function() requestRoster() refresh() requestJournal(true) end)
    frame.activity = button(frame, 504 + notesWidth, -37, 122, "Журнал гильдии", openActivity)
    frame.classes = button(frame, 382 + notesWidth, -37, 116, "По классам", openClasses)
    frame.filters = {}
    local x = 16
    for index, choice in ipairs({ { "all", "Все", 52 }, { "age", "Стаж", 59 }, { "offline", "Неактивные", 119 },
        { "new", "Новички", 77 }, { "promote", "К повышению", 128 } }) do
        local mode = choice[1]
        local control = button(frame, x, -67, choice[3], choice[2], function()
            frame.days:ClearFocus()
            filter, offset, actionStatus = mode, 0, nil
            render()
        end)
        control.mode, control.tab = mode, true
        frame.filters[index] = control
        x = x + choice[3] + 6
    end
    frame.inactiveTab, frame.promotionTab = frame.filters[3], frame.filters[5]
    frame.filterHint = label(frame, x + 4, -68, windowWidth - x - 20, nil, "GameFontDisableSmall")
    frame.filterHint:SetHeight(28)
    frame.filterHint:SetMaxLines(2)
    frame.days = input(frame, 552, -99, 38, 3)
    frame.days:SetNumeric(true)
    frame.days:SetText("7")
    frame.daysLabel = label(frame, 360, -102, 186)
    frame.days:SetScript("OnEditFocusGained", function(self)
        self.thresholdEdit = { guild = guild, profile = profile, mode = filter }
    end)
    frame.days:SetScript("OnEditFocusLost", function(self)
        local edit = self.thresholdEdit
        self.thresholdEdit = nil
        if edit and edit.guild and edit.profile and thresholds[edit.mode] then
            local text = readable(call(self.GetText, self), "string")
            local days = integer(tonumber(text), 1, 365)
            if days and guildContext() == edit.guild and guild == edit.guild and profile == edit.profile
                and filter == edit.mode and not self.thresholdEdit then
                edit.profile[thresholds[edit.mode].key], offset = days, 0
            end
        end
        render()
    end)
    frame.days:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.rankFilter = button(frame, 16, -99, 151, "Все ранги", function()
        rankFilter, offset = nextRank(rankFilter, true), 0
        render()
    end)
    frame.classFilter = button(frame, 600, -99, 147, "", function()
        classFilter, offset, selection, actionStatus = nil, 0, nil, nil
        render()
    end)
    frame.classFilter:Hide()
    label(frame, 183, -102, 39, "Имя")
    frame.search = input(frame, 221, -99, 129, 128)
    frame.search:SetScript("OnTextChanged", function() offset = 0 render() end)
    frame.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.protection = button(frame, 608 + notesWidth, -99, 124, "Защитить", function()
        local key = guild
        snapshot()
        local member = roster and roster.byGuid[selection]
        if key == guild and member and member.isSelf == false and not pendingAction then
            profile.members[member.guid].protected = not member.protected or nil
            member.protected = not member.protected
            actionStatus = nil
        end
        render()
    end)
    label(frame, 20, -132, 170, "Участник", "GameFontNormal")
    label(frame, 194, -132, 109, "Ранг", "GameFontNormal")
    label(frame, 307, -132, 144, "В гильдии", "GameFontNormal")
    label(frame, 456, -132, 94, "Активность", "GameFontNormal")
    label(frame, 554, -132, 91, "Новый ранг", "GameFontNormal")
    label(frame, 650, -132, notesWidth - 8, "Заметка", "GameFontNormal")
    frame.empty = label(frame, 20, -156, 625)
    local wheelArea = CreateFrame("Frame", nil, frame)
    wheelArea:SetPoint("TOPLEFT", 16, -153)
    wheelArea:SetSize(windowWidth - 32, pageSize * 24)
    wheelArea:SetFrameLevel(frame:GetFrameLevel())
    wheelArea:EnableMouseWheel(true)
    wheelArea:SetScript("OnMouseWheel", scrollWithWheel)
    frame.wheelArea = wheelArea
    frame.rows = {}
    for index = 1, pageSize do
        local row = CreateFrame("Button", nil, frame)
        local y = -153 - (index - 1) * 24
        row:SetSize(windowWidth - 32, 23)
        row:SetPoint("TOPLEFT", 16, y)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", scrollWithWheel)
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints()
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.44, 0.75, 0.66, 0.11)
        row.name = label(row, 4, -2, 170)
        row.rank = label(row, 178, -2, 109)
        row.age = label(row, 291, -2, 144)
        row.activity = label(row, 440, -2, 94)
        row.suggested = label(row, 538, -2, 91)
        row.note = label(row, 634, -2, notesWidth - 8)
        row.note:SetTextColor(0.98, 0.85, 0.62)
        row:SetScript("OnEnter", showNote)
        row:SetScript("OnLeave", hideNote)
        -- The secure visibility driver can show buttons independently of the
        -- roster. Keep their parent hidden whenever this row has no member.
        row.actionGroup = CreateFrame("Frame", nil, frame)
        row.actionGroup:SetPoint("TOPLEFT", 650 + notesWidth, y)
        row.actionGroup:SetSize(82, 24)
        row.actionGroup:Hide()
        row.controls = {}
        for actionIndex, spec in ipairs({ { promote, "↑" }, { demote, "↓" }, { remove, "×" } }) do
            local control = button(row.actionGroup, (actionIndex - 1) * 28, 0, 26, spec[2], nil, true, spec[1] == remove)
            control.action = spec[1]
            control:EnableMouseWheel(true)
            control:SetScript("OnMouseWheel", scrollWithWheel)
            control:HookScript("OnMouseDown", function(self, mouseButton)
                local member = row.member
                self.pressed = mouseButton == "LeftButton" and member and {
                    guild = guild, filter = filter, guid = member.guid, name = member.name, order = member.order, rank = member.rank,
                } or nil
            end)
            configureActionButton(control, function(self, mouseButton, down)
                prepareRowAction(self, row, mouseButton, down)
            end, finishRowAction)
            row.controls[actionIndex] = control
        end
        row.promote, row.demote, row.remove = row.controls[1], row.controls[2], row.controls[3]
        row:SetScript("OnClick", function(self)
            local member = self.member
            for _, field in ipairs(frame.ruleFields) do field:ClearFocus() end
            selection = member and member.guid
            if member and member.rank then settingsRank = member.rank end
            actionStatus = nil
            render()
        end)
        frame.rows[index] = row
    end
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 5)
    footer:SetWidth(windowWidth)
    frame.footer = footer
    frame.count = label(footer, 16, -3, 370)
    frame.previous = button(footer, 652 + notesWidth, 0, 37, "‹", function() scrollBy(-pageSize) end)
    frame.next = button(footer, 695 + notesWidth, 0, 37, "›", function() scrollBy(pageSize) end)
    frame.historyToggle = button(footer, 394 + notesWidth, 0, 120, "История", function()
        if inCombat() then return end
        frame.historyOpen = not frame.historyOpen
        render()
    end)
    frame.rulesToggle = button(footer, 520 + notesWidth, 0, 125, "Правила", function()
        if inCombat() then return end
        if frame.rulesOpen then
            for _, field in ipairs(frame.ruleFields) do field:ClearFocus() end
        end
        frame.rulesOpen = not frame.rulesOpen
        render()
    end)
    local details = CreateFrame("Frame", nil, footer)
    details:SetSize(windowWidth, 24)
    details:SetPoint("TOPLEFT", 0, -30)
    frame.details = details
    frame.selected = label(details, 16, -2, 716)
    frame.actionStatus = label(details, 16, -2, 716)
    frame.history = label(details, 16, -2, 582)
    frame.historyNext = button(details, 608, 0, 124, "Следующая ›", function()
        local count = profile and math.min(#profile.history, 30) or 0
        if count > 1 then historyIndex = historyIndex % count + 1 render() end
    end)
    local rules = CreateFrame("Frame", nil, footer)
    rules:SetSize(windowWidth, 55)
    rules:SetPoint("BOTTOMLEFT")
    frame.rules = rules
    label(rules, 16, -7, 126, "Правила по рангу", "GameFontNormal")
    frame.ruleRank = button(rules, 142, -4, 137, "Выбери ранг", function()
        for _, field in ipairs(frame.ruleFields) do field:ClearFocus() end
        settingsRank = nextRank(settingsRank, false)
        setRuleFields()
    end)
    frame.ruleFields = {}
    for index, spec in ipairs({ { "Стаж ≥", "tenure", 293 }, { "Вход <", "recent", 414 }, { "Офлайн ≥", "offline", 535 } }) do
        label(rules, spec[3], -7, 68, spec[1])
        local field = input(rules, spec[3] + 69, -4, 35, 3)
        field:SetNumeric(true)
        field:SetScript("OnEditFocusGained", function(self)
            self.editGuild, self.editProfile, self.editRank = guild, profile, settingsRank
        end)
        field:SetScript("OnEditFocusLost", function(self)
            local owner, ownedProfile, rank = self.editGuild, self.editProfile, self.editRank
            self.editGuild, self.editProfile, self.editRank = nil, nil, nil
            local text = self:GetText()
            local value = integer(tonumber(text), 0, 365)
            if (value or (spec[2] == "offline" and text == "")) and ownedProfile and rank and guildContext() == owner
                and guild == owner and profile == ownedProfile and settingsRank == rank then
                local rule = ownedProfile.rules[rank]
                if type(rule) ~= "table" then rule = {} ownedProfile.rules[rank] = rule end
                rule[spec[2]], offset = value, 0
            end
            render()
        end)
        field:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        frame.ruleFields[index] = field
    end
    label(rules, 654, -7, 65, "дн.")
    label(rules, 16, -33, 716, "Пустой «Офлайн» — срок по умолчанию. 0 отключает порог.", "GameFontDisableSmall")
    frame:SetScript("OnHide", function()
        hideNote()
        if activityWindow then activityWindow:Hide() end
        if classWindow then classWindow:Hide() end
        selection = nil
        frame.search:ClearFocus()
        frame.days:ClearFocus()
        for _, field in ipairs(frame.ruleFields) do field:ClearFocus() end
    end)
    fitRoster(frame)
    Window.Attach(frame, header, GuildWelcomeForeverDB, "guildManagementPosition")
    UISpecialFrames[#UISpecialFrames + 1] = frame:GetName()
    return frame
end

function addon.OpenGuildManagement()
    if not GuildWelcomeForeverDB then return end
    if inCombat() then return end
    if not panel then
        panel = build()
    elseif not panel:IsShown() then
        Window.Reflow(panel, fitRoster)
    end
    if addon.HideWelcome then addon.HideWelcome() end
    if addon.HideRecruitment then addon.HideRecruitment() end
    panel:Show()
    refresh()
    requestRoster()
    requestJournal()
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
    "GUILD_EVENT_LOG_UPDATE", "GUILD_RANKS_UPDATE" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, clubId, memberId)
    if event == "GUILD_EVENT_LOG_UPDATE" then
        snapshot()
        importJournal()
        refresh()
        renderActivity()
        return
    end
    if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if activityWindow and activityWindow:IsShown() then fitActivity(activityWindow) end
        if classWindow and classWindow:IsShown() then fitClasses(classWindow) end
        if panel and panel:IsShown() then Window.Reflow(panel, fitRoster) end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        render()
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
        refresh()
        renderActivity()
        if event ~= "PLAYER_GUILD_UPDATE" then requestRoster() end
    end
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
SlashCmdList.GUILDRECRUITERFOREVER_MANAGE = addon.OpenGuildManagement

Locale.Observe(function()
    actionStatus = nil
    render()
    renderActivity()
    renderClasses()
end)
