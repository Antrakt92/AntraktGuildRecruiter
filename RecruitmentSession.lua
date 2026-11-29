local _, addon = ...
local Session = {}
Session.__index = Session
addon.RecruitmentSession = Session

local function boundedInteger(value, minimum, maximum, default)
    if type(value) == "number" and value >= minimum and value <= maximum and value % 1 == 0 then
        return value
    end
    return default
end

function Session.Pacing(perRound, delay)
    return boundedInteger(perRound, 1, 5, 5), boundedInteger(delay, 5, 60, 5)
end

function Session.New()
    return setmetatable({ running = false, searched = 0, sent = 0, invited = 0, inRound = 0, skipped = {} }, Session)
end

function Session:SetRunning(running)
    self.running = running == true
end

function Session:RecordSearch()
    if not self.running then return end
    self.searched = self.searched + 1
    self.inRound = 0
end

function Session:RecordContactAttempt()
    if self.running then self.inRound = self.inRound + 1 end
end

function Session:RecordInvite()
    if self.running then self.invited = self.invited + 1 end
end

function Session:RecordContact(at, inFlight)
    if not self.running and not inFlight then return end
    self.sent = self.sent + 1
    if not inFlight then self:RecordContactAttempt() end
    self.lastContactAt = at
end

function Session:Skip(key, at)
    if not key then return end
    for savedKey, timestamp in pairs(self.skipped) do
        if at - timestamp >= 300 then self.skipped[savedKey] = nil end
    end
    self.skipped[key] = at
end

function Session:IsSkipped(key, at)
    local skippedAt = key and self.skipped[key]
    return skippedAt ~= nil and at - skippedAt < 300
end

function Session:Next(input)
    if not self.running then return "paused" end
    if input.inPvP then return "pvp" end
    if input.locationChanging then return "locationChanging" end
    if input.chatActive then return "chat" end
    if input.searchPending then return "waiting" end
    if input.contactPending then return "confirming" end
    if input.invite and not input.inCombat then return "invite", input.invite end
    if input.announcementChannel and not input.chatLocked then return "announce", input.announcementChannel end

    local perRound, delay = Session.Pacing(input.perRound, input.delay)
    local preferSearch = not input.candidate or self.inRound >= perRound
    if preferSearch then
        if input.inCombat then return "combat" end
        if input.whoWindowOpen then return "whoWindow" end
        if input.searchCooldown > 0 then return "searchCooldown", input.searchCooldown end
        return "search"
    end

    if input.chatLocked then return "chatLocked" end
    local lastContactAt = input.lastContactAt or self.lastContactAt
    local remaining = lastContactAt and math.ceil(lastContactAt + delay - (input.pacingNow or input.now)) or 0
    remaining = math.max(remaining, input.contactBackoff or 0)
    if remaining > 0 then return "contactCooldown", remaining end
    return "whisper", input.candidate
end
