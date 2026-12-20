local _, addon = ...
local isSecret = issecretvalue or function() return false end
local MAX_SAFE_INTEGER = 9007199254740991

local function clubKey(value)
    if isSecret(value) then return end
    if type(value) == "string" then
        -- Keep textual IDs lossless even when they exceed numeric precision.
        return value:match("^0*([1-9][0-9]*)$")
    end
    if type(value) == "number" and value >= 1 and value <= MAX_SAFE_INTEGER and value % 1 == 0 then
        return ("%.0f"):format(value)
    end
end

-- Preserve name-only records, but never trust a conflicting or restricted member ID.
local function checkedMember(info, requested)
    if isSecret(info) or type(info) ~= "table" or isSecret(requested) or requested == nil then return end
    local id, own = info.memberId, info.isSelf
    if isSecret(id) or (id ~= nil and id ~= requested) or isSecret(own)
        or (own ~= nil and type(own) ~= "boolean") then return end
    return info, own
end

addon.GuildIdentity = { ClubKey = clubKey, CheckedMember = checkedMember }
