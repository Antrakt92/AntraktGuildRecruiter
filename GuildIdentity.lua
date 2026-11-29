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

addon.GuildIdentity = { ClubKey = clubKey }
