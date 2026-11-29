local addon = {}
assert(loadfile(arg[1]))("GuildWelcomeForever", addon)
local session = addon.RecruitmentSession.New()
local input = { searchCooldown = 0, now = 100 }
assert(session:Next(input) == "paused")
session:RecordInvite()
assert(session.invited == 0)
session:SetRunning(true)
session:RecordInvite()
assert(session.invited == 1 and session.sent == 0)
assert(session:Next(input) == "search")
input.whoWindowOpen = true
assert(session:Next(input) == "whoWindow")
input.whoWindowOpen = false
input.inCombat = true
assert(session:Next(input) == "combat")
input.inCombat = false
input.searchPending = true
assert(session:Next(input) == "waiting")
input.searchPending = false
input.contactPending = true
assert(session:Next(input) == "confirming")
input.contactPending = false
input.announcementChannel = 7
local broadcast, channel = session:Next(input)
assert(broadcast == "announce" and channel == 7)
input.locationChanging = true
assert(session:Next(input) == "locationChanging")
input.locationChanging = false
input.inCombat = true
assert(session:Next(input) == "announce")
input.inPvP = true
assert(session:Next(input) == "pvp")
input.inPvP = false
input.inCombat = false
input.chatLocked = true
assert(session:Next(input) ~= "announce")
input.chatLocked = false
input.announcementChannel = nil
input.invite = "Player Reply"
local invite, target = session:Next(input)
assert(invite == "invite" and target == "Player Reply")
input.invite = nil
session:RecordSearch()
input.candidate = "Lana Longname"
assert(session:Next(input) == "whisper")
input.inCombat = true
input.invite = "Player Reply"
assert(session:Next(input) == "whisper")
input.invite = nil
input.inCombat = false
input.chatActive = true
assert(session:Next(input) == "chat")
input.chatActive = false
input.chatLocked = true
assert(session:Next(input) == "chatLocked")
input.chatLocked = false
for _ = 1, 5 do session:RecordContact(100) end
assert(session.sent == 5 and session.searched == 1)
input.searchCooldown = 6
local action, delay = session:Next(input)
assert(action == "searchCooldown" and delay == 6)
input.searchCooldown = 0
assert(session:Next(input) == "search")
session:RecordSearch()
action, delay = session:Next(input)
assert(action == "contactCooldown" and delay == 5)
input.delay = 12
action, delay = session:Next(input)
assert(action == "contactCooldown" and delay == 12)
input.delay = nil
input.now = 105
assert(session:Next(input) == "whisper")
session:Skip("lana longname", 102)
assert(session:IsSkipped("lana longname", 401))
assert(not session:IsSkipped("lana longname", 402))
session:SetRunning(false)
session:RecordContact(500)
assert(session.sent == 5 and session:Next(input) == "paused")
session:SetRunning(true)
assert(session:Next(input) == "whisper")
input.perRound = 1
session:RecordContact(105)
assert(session:Next(input) == "search")

local attempts = addon.RecruitmentSession.New()
local nextInput = { candidate = "Next Player", perRound = 1, searchCooldown = 0, now = 200 }
attempts:RecordContactAttempt()
assert(attempts.inRound == 0 and attempts.sent == 0)
attempts:SetRunning(true)
assert(attempts:Next(nextInput) == "whisper")
attempts:RecordContactAttempt()
assert(attempts.sent == 0 and attempts.inRound == 1 and attempts:Next(nextInput) == "search")
attempts:RecordContact(200, true)
assert(attempts.sent == 1 and attempts.inRound == 1)
attempts:RecordSearch()
attempts:RecordContact(201, true)
assert(attempts.sent == 2 and attempts.inRound == 0)
attempts:SetRunning(false)
attempts:RecordContact(202, true)
assert(attempts.sent == 3 and attempts.inRound == 0)
print("RecruitmentSession: state transitions, pacing, and skip expiry passed")
