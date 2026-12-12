local _, addon = ...
local Draft = {}
addon.ChatDraft = Draft

local isSecret = issecretvalue or function() return false end
local editRevisions = setmetatable({}, { __mode = "k" })

local function cleanString(value)
    return not isSecret(value) and type(value) == "string" and value or nil
end

function Draft.GetActiveReader()
    return (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
end

function Draft.IsIdle(getActive)
    local ok, edit = pcall(getActive)
    return ok and not isSecret(edit) and not edit
end

function Draft.GetIdleChat()
    local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    local getActive = Draft.GetActiveReader()
    if not open or not getActive then return nil, nil, "unavailable" end
    if not Draft.IsIdle(getActive) then return nil, nil, "busy" end
    return open, getActive
end

function Draft.IsChatLocked()
    local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if check == nil then return false end
    if type(check) ~= "function" then return true end
    local ok, restricted = pcall(check)
    return not ok or isSecret(restricted) or restricted ~= false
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

local function watchEdits(edit)
    local revision = editRevisions[edit]
    if revision == nil and type(edit.HookScript) == "function" then
        revision = { value = 0 }
        local watched = revision
        local function changed()
            watched.value = watched.value + 1
        end
        if pcall(edit.HookScript, edit, "OnTextChanged", changed) then
            -- Native setters for the channel and whisper target change these attributes.
            pcall(edit.HookScript, edit, "OnAttributeChanged", function(_, name)
                if not isSecret(name) and (name == "chatType" or name == "tellTarget") then changed() end
            end)
        else
            revision = false
        end
        editRevisions[edit] = revision
    end
    return revision
end

function Draft.CanStage(record, getActive, matchesTarget)
    local edit = record.edit
    local revision = watchEdits(edit)
    local before = revision and revision.value
    if not Draft.Owns(record, getActive, matchesTarget) or cleanString(edit:GetText()) ~= ""
        or cleanString(edit:GetText()) ~= "" or Draft.IsChatLocked()
        or not Draft.Owns(record, getActive, matchesTarget) then return false end
    if revision then return revision.value == before end
    -- Without edit hooks, the lock probe can fill the same box without moving focus.
    return cleanString(edit:GetText()) == "" and Draft.Owns(record, getActive, matchesTarget)
end

function Draft.Write(record, text)
    local revision = editRevisions[record.edit]
    -- The initial write can run a text-change handler that edits the same box.
    if revision then record.writtenRevision = revision.value + 1 end
    record.edit:SetText(text)
    if revision and revision.value < record.writtenRevision then
        record.writtenRevision = revision.value
    end
end

function Draft.WasEdited(record)
    local revision = editRevisions[record.edit]
    return record.writtenRevision ~= nil and (not revision or record.writtenRevision ~= revision.value)
end

function Draft.Clear(record, expectedText, getActive, matchesTarget)
    if Draft.WasEdited(record) then return true end
    local revision = editRevisions[record.edit]
    local before = revision and revision.value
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
    if revision and revision.value ~= before then return true end
    record.edit:SetText("")
    local remaining = cleanString(record.edit:GetText())
    return remaining ~= nil, not record.detached and remaining == ""
end
