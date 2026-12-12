local addon = {}
local secret = {}
function issecretvalue(value) return value == secret end
assert(loadfile(assert(arg[1], "pass the path to ChatDraft.lua")))("GuildWelcomeForever", addon)
local Draft = addon.ChatDraft

do
    local open, active, status = Draft.GetIdleChat()
    assert(not open and not active and status == "unavailable")

    local legacyOpen = function() end
    local legacyActive = function() return nil end
    ChatFrame_OpenChat, ChatEdit_GetActiveWindow = legacyOpen, legacyActive
    open, active = Draft.GetIdleChat()
    assert(open == legacyOpen and active == legacyActive)

    local modernOpen = function() end
    ChatFrameUtil = { OpenChat = modernOpen, GetActiveWindow = function() return secret end }
    open, active, status = Draft.GetIdleChat()
    assert(not open and not active and status == "busy")
    ChatFrameUtil.GetActiveWindow = function() error("chat is temporarily unreadable") end
    open, active, status = Draft.GetIdleChat()
    assert(not open and not active and status == "busy")
    ChatFrameUtil.GetActiveWindow = function() return nil end
    open, active = Draft.GetIdleChat()
    assert(open == modernOpen and active == ChatFrameUtil.GetActiveWindow)
    ChatFrameUtil, ChatFrame_OpenChat, ChatEdit_GetActiveWindow = nil, nil, nil
end

assert(not Draft.IsChatLocked())
C_ChatInfo = {}
assert(not Draft.IsChatLocked())
C_ChatInfo.InChatMessagingLockdown = function() return false end
assert(not Draft.IsChatLocked())
for _, result in ipairs({ true, secret, "unknown", 0 }) do
    C_ChatInfo.InChatMessagingLockdown = function() return result end
    assert(Draft.IsChatLocked())
end
C_ChatInfo.InChatMessagingLockdown = function() end
assert(Draft.IsChatLocked())
C_ChatInfo.InChatMessagingLockdown = function() error("chat lock temporarily unavailable") end
assert(Draft.IsChatLocked())
C_ChatInfo.InChatMessagingLockdown = nil

local function newEdit(observable)
    local edit = { text = "", hooks = {} }
    function edit:GetText() return self.text end
    function edit:GetChatType() return "GUILD" end
    function edit:SetText(text)
        self.text = text
        local changed = self.hooks.OnTextChanged
        if changed then changed(self) end
        if self.afterWrite then self:afterWrite() end
    end
    if observable then
        function edit:HookScript(event, handler) self.hooks[event] = handler end
    end
    local record = { edit = edit, kind = "GUILD" }
    local function active() return edit end
    assert(Draft.CanStage(record, active))
    return edit, record, active
end

for _, observable in ipairs({ true, false }) do
    local edit, record, active = newEdit(observable)
    Draft.Write(record, "Greeting")
    assert(not Draft.WasEdited(record))
    local readable, cleared = Draft.Clear(record, "Greeting", active)
    assert(readable and cleared and edit:GetText() == "")
end

for _, fails in ipairs({ false, true }) do
    local edit, record, active = newEdit(true)
    function edit:afterWrite()
        self.afterWrite = nil
        self:SetText("A player-owned draft")
        self:SetText("Greeting")
        if fails then error("native setter failed after a replacement") end
    end
    local ok = pcall(Draft.Write, record, "Greeting")
    assert(ok ~= fails and Draft.WasEdited(record))
    local readable, cleared = Draft.Clear(record, "Greeting", active)
    assert(readable and not cleared and edit:GetText() == "Greeting", "the player still owns the same text")
end

do
    local edit, record = newEdit(true)
    local activeEdit = edit
    local anotherEdit = { text = "Player-owned chat" }
    C_ChatInfo.InChatMessagingLockdown = function()
        activeEdit = anotherEdit
        return false
    end
    assert(not Draft.CanStage(record, function() return activeEdit end), "lockdown probing may move focus")
    assert(edit.text == "" and anotherEdit.text == "Player-owned chat")
    C_ChatInfo.InChatMessagingLockdown = nil
end

for _, observable in ipairs({ true, false }) do
    local edit, record, active = newEdit(observable)
    C_ChatInfo.InChatMessagingLockdown = function()
        edit:SetText("Player input")
        return false
    end
    assert(not Draft.CanStage(record, active), "lockdown probing may fill the current chat box")
    assert(edit.text == "Player input")
    C_ChatInfo.InChatMessagingLockdown = nil
end

do
    local edit, record, active = newEdit(true)
    local locked, reads = false, 0
    local originalGetText = edit.GetText
    function edit:GetText()
        reads = reads + 1
        if reads == 2 then locked = true end
        return originalGetText(self)
    end
    C_ChatInfo.InChatMessagingLockdown = function() return locked end
    assert(not Draft.CanStage(record, active), "an edit read can enter lockdown before staging")
    C_ChatInfo.InChatMessagingLockdown = nil
end

print("ChatDraft: synchronous write ownership and legacy fallback passed")
