local _, addon = ...
local Draft = {}
addon.ChatDraft = Draft

local isSecret = issecretvalue or function() return false end

local function cleanString(value)
    return not isSecret(value) and type(value) == "string" and value or nil
end

function Draft.GetActiveReader()
    return (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
end

local function isActive(record, getActive)
    if record.detached then return false end
    local active = getActive()
    if isSecret(active) then return nil end
    return not record.detached and active ~= nil and active == record.edit
end

-- Nil means the client has not made ownership readable yet.
function Draft.Owns(record, getActive, matchesTarget)
    local active = isActive(record, getActive)
    if not active then return active end
    local kind = cleanString(record.edit:GetChatType())
    if not kind then return nil end
    if kind ~= record.kind then return false end
    if matchesTarget then
        local matches = matchesTarget(record)
        if not matches then return matches end
    end
    return isActive(record, getActive)
end

function Draft.Clear(record, expectedText, getActive, matchesTarget)
    local owned = Draft.Owns(record, getActive, matchesTarget)
    if not owned then return owned ~= nil end
    local text = cleanString(record.edit:GetText())
    if not text then return false end
    if text ~= expectedText then return true end
    owned = Draft.Owns(record, getActive, matchesTarget)
    if not owned then return owned ~= nil end
    text = cleanString(record.edit:GetText())
    if not text then return false end
    if text ~= expectedText then return true end
    owned = Draft.Owns(record, getActive, matchesTarget)
    if not owned then return owned ~= nil end
    record.edit:SetText("")
    local remaining = cleanString(record.edit:GetText())
    return remaining ~= nil, not record.detached and remaining == ""
end
