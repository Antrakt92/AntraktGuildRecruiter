local module = assert(loadfile(assert(arg[1], "pass the path to GuildIdentity.lua")))
local secretTable = {}
issecretvalue = function(value) return value == 77 or value == "00078" or value == secretTable end

local addon = {}
module("GuildWelcomeForever", addon)
local key = addon.GuildIdentity.ClubKey

assert(key(1) == "1" and key(123) == key("000123"))
assert(key(9007199254740991) == "9007199254740991")
assert(key("0009007199254740992") == "9007199254740992")
assert(key("0018446744073709551615") == "18446744073709551615")

for _, value in ipairs({ false, true, {}, secretTable, 77, "00078", 0, -1, 0.5, 1.5,
    math.huge, -math.huge, 0 / 0, 9007199254740992, "", "0", "0000", " 1", "1 ",
    "-1", "+1", "1.0", "1e1", "1\n", "1\0", "１２", "١٢" }) do
    assert(key(value) == nil, "invalid club identity: " .. tostring(value))
end
assert(key(nil) == nil)

local checked = addon.GuildIdentity.CheckedMember
local member = { memberId = 42, isSelf = false }
local result, own = checked(member, 42)
assert(result == member and own == false)
assert(checked(member, 43) == nil and checked(member, 77) == nil)
assert(checked(secretTable, 42) == nil and checked({ memberId = 77 }, 42) == nil)
assert(checked({ isSelf = secretTable }, 42) == nil and checked({ isSelf = 1 }, 42) == nil)
assert(checked({ name = "Legacy" }, 42).name == "Legacy")

issecretvalue = nil
module("GuildWelcomeForever", addon)
assert(addon.GuildIdentity.ClubKey(77) == "77", "no secret guard is required on legacy clients")

print("GuildIdentity: numeric, decimal, invalid and secret identities passed")
