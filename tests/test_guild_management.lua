local root = assert(arg[1])
local addon, frames, timers, chatActions = {}, {}, {}, 0
local methods = {}
local noop = function() end
local now, timerClock = 1000000, 0
local clubId, requests = 100, 0
local locked, offline, rankAllowed = false, true, true
local combat = false
function methods:EnableKeyboard(enabled)
    assert(not combat, "keyboard capture must be configured outside combat")
    self.keyboardEnabled = enabled
end
function methods:SetPropagateKeyboardInput(propagate)
    assert(not combat, "keyboard propagation must be configured outside combat")
    self.keyboardPropagates = propagate
end
local logRequests, log = 0, {}
date = os.date
QueryGuildEventLog = function() logRequests = logRequests + 1 end
GetNumGuildEvents = function() return #log end
GetGuildEventInfo = function(index) return unpack(log[index], 1, 8) end
local secret = {}
issecretvalue = function(value) return value == secret end
GuildWelcomeForeverDB, SlashCmdList, UISpecialFrames = {}, {}, {}
function methods:SetScript(event, handler) self.scripts[event] = handler end
function methods:HookScript(event, handler)
    local previous = self.scripts[event]
    self.scripts[event] = function(...)
        if previous then previous(...) end
        handler(...)
    end
end
function methods:SetAttribute(key, value) self.attributes[key] = value end
function methods:SetFrameRef(key, value) self.frameRefs[key] = value end
function methods:GetFrameRef(key) return self.frameRefs[key] end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:SetValue(value)
    self.sliderValue = value
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function methods:SetEnabled(value) self.enabled = value end
function methods:IsEnabled() return self.enabled ~= false end
function methods:SetPoint(...) self.point = { ... } end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    return self.shown and (not self.parent or not self.parent.IsVisible or self.parent:IsVisible())
end
function methods:Show()
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide() end
end
function methods:SetShown(value) self.shown = value end
function methods:IsProtected() return self.frameName == "GuildRecruiterForeverManagement" end
function methods:SetHeight(value)
    assert(not combat or not self:IsProtected())
    self.height = value
end
function methods:SetSize(width, height) self.width = width self:SetHeight(height) end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetScale(value)
    assert(not combat or not self:IsProtected())
    self.scale, self.fits = value, (self.fits or 0) + 1
end
function methods:GetEffectiveScale() return self.scale or 1 end
function methods:SetText(text) self.text = text end
function methods:SetFontString(caption) self.caption = caption end
function methods:GetFontString() return self.caption end
function methods:SetFont(path, size) self.fontPath, self.fontSize = path, size return true end
function methods:GetFont() return self.fontPath, self.fontSize end
function methods:SetTexture(texture) self.texture, self.atlas = texture, nil end
function methods:SetAtlas(atlas) self.atlas, self.texture = atlas, nil end
function methods:SetTexCoord(...) self.coords = { ... } end
function methods:SetWidth(value) self.width = value end
function methods:SetOwner(owner) self.owner, self.tooltipLines = owner, {} end
function methods:AddLine(text, _, _, _, wrap)
    self.tooltipLines[#self.tooltipLines + 1], self.tooltipWrap = text, wrap
end
function methods:NumLines() return 2 end
function methods:GetText() return self.text or "" end
function methods:SetFocus() self.focus = true end
function methods:ClearFocus() self.focus = false end
function methods:HasFocus() return self.focus end
function methods:HighlightText() self.highlight = true end
function methods:GetName() return self.frameName end
function methods:GetFrameLevel() return 1 end
function methods:SetFrameStrata(value) self.strata = value end
function methods:SetChecked(value) self.checked = value end
function methods:GetAlpha() return self.alpha or 1 end
function methods:SetAlpha(value) self.alpha = value end
function methods:GetCheckedTexture() return self.checkedTexture end

function CreateFrame(kind, name, parent, template)
    local frame = setmetatable({ kind = kind, frameName = name, parent = parent, template = template, shown = true,
        scripts = {}, events = {}, attributes = {}, frameRefs = {} },
        { __index = function(_, key) return methods[key] or (key:match("^%u") and noop or nil) end })
    frame.CreateFontString = function() return CreateFrame("FontString") end
    frame.CreateTexture = function() return CreateFrame("Texture") end
    if template == "CommunitiesFrameTabTemplate" then frame.Icon = frame:CreateTexture() end
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end

local drivers, bridge = {}
RegisterStateDriver = function(frame, attribute, condition)
    if attribute == "guildbridge" then
        assert(condition == "[combat] combat; idle")
        assert(frame.template:find("SecureHandlerStateTemplate", 1, true))
        bridge = frame
        return
    end
    assert(attribute == "visibility" and condition == "[combat] hide; show")
    drivers[#drivers + 1] = frame
end

local function driveVisibility()
    for _, frame in ipairs(drivers) do frame:SetShown(not combat) end
    if bridge and combat and bridge.attributes.guildrecruiterembedded then bridge:Hide() end
end

local viewportWidth = 1280
UIParent = {
    GetWidth = function() return viewportWidth end,
    GetHeight = function() return 800 end,
    GetEffectiveScale = function() return 1 end,
}
C_Timer = { After = function(delay, action) timers[#timers + 1] = { at = timerClock + delay, action = action } end }
GetServerTime = function() return now end
GetTime = function() return timerClock end
InCombatLockdown = function() return combat end
IsInGuild = function() return clubId ~= nil end
GetGuildInfo = function() return clubId and "Одинаковое имя гильдии" end
GuildControlGetNumRanks = function() return 4 end
GuildControlGetRankName = function(order) return ({ "Глава", "Офицер", "Участник", "Новобранец" })[order] end
CanGuildRemove = function() return true end
CanGuildPromote = function() return true end
CanGuildDemote = function() return true end
Enum = { ClubMemberPresence = { Unknown = 0, Online = 1, OnlineMobile = 2, Offline = 3, Away = 4, Busy = 5 } }
C_GuildInfo = {
    GuildRoster = function() requests = requests + 1 end,
    IsGuildRankAssignmentAllowed = function() return rankAllowed end,
    Promote = function() chatActions = chatActions + 1 end,
    Demote = function() chatActions = chatActions + 1 end,
    RemoveFromGuild = function() chatActions = chatActions + 1 end,
}
ChatFrameUtil = { OpenChat = function() chatActions = chatActions + 1 end }

local self = { isSelf = true, guid = "Player-1-00000001", name = "Мой Персонаж", guildRank = "Глава", guildRankOrder = 1, presence = 1 }
local member = {
    isSelf = false, guid = "Player-1-00000002", name = "Старый Участник", guildRank = "Участник", guildRankOrder = 3,
    presence = 3, lastOnlineYear = 0, lastOnlineMonth = 0, lastOnlineDay = 8, lastOnlineHour = 2,
    memberNote = "  В отпуске до 18 декабря.  ",
}
local unreadable = { isSelf = false, guid = "Player-1-00000003", name = secret, guildRankOrder = 4, presence = 3, lastOnlineDay = secret }
local newcomer = { isSelf = false, guid = "Player-1-00000004", name = "Новый Участник", guildRank = "Новобранец", guildRankOrder = 4, presence = 1 }
local members = { self, member, unreadable }
C_Club = {
    GetGuildClubId = function() return clubId end,
    GetClubInfo = function() return { memberCount = #members } end,
    GetClubMembers = function()
        if locked then return secret end
        local ids = {}
        for i = 1, #members do ids[i] = i end
        return ids
    end,
    GetMemberInfo = function(_, id)
        if id == 2 then member.presence = offline and 3 or 1 end
        return members[id]
    end,
}
assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
assert(loadfile(root .. "/GuildIdentity.lua"))("GuildWelcomeForever", addon)
assert(loadfile(root .. "/RecruitmentWindow.lua"))("GuildWelcomeForever", addon)
assert(loadfile(root .. "/RecruitmentModel.lua"))("GuildWelcomeForever", addon)
assert(loadfile(root .. "/GuildStatistics.lua"))("GuildWelcomeForever", addon)
assert(loadfile(root .. "/GuildManagement.lua"))("GuildWelcomeForever", addon)

local function advance(seconds)
    timerClock = timerClock + seconds
    local pending = timers
    timers = {}
    for _, timer in ipairs(pending) do
        if timer.at <= timerClock then timer.action() else timers[#timers + 1] = timer end
    end
end

local function dispatch(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local function emit(event, ...)
    dispatch(event, ...)
    advance(0.25)
end

local function click(control) control.scripts.OnClick(control, "LeftButton") end
local function editThreshold(field, text)
    field:SetFocus()
    field.scripts.OnEditFocusGained(field)
    field:SetText(text)
    field:ClearFocus()
    field.scripts.OnEditFocusLost(field)
end
local function rowFor(panel, name)
    for _, row in ipairs(panel.rows) do
        if row.shown and row.name.text == name then return row end
    end
end

emit("PLAYER_ENTERING_WORLD")
assert(requests == 1 and GuildRecruiterForeverManagement == nil)
SlashCmdList.GUILDRECRUITERFOREVER_MANAGE()
local panel = assert(GuildRecruiterForeverManagement)
assert(panel:IsShown() and requests == 2)
driveVisibility()
assert(rowFor(panel, member.name).remove:IsVisible())
do
    local row = assert(rowFor(panel, member.name))
    assert(row.name.fontSize == 16 and row.rank.fontSize == 16 and panel.headings.name.caption.fontSize == 15)
    assert(row.level.point[2] + row.level.width <= row.icon.point[2])
    assert(row.icon.point[2] + row.icon.width <= row.class.point[2])
    assert(row.note.point[2] + row.note.width <= row.width - row.actionGroup.width)
end
local compactHeight = panel.height
assert(not panel.rules.shown and compactHeight < 300)
click(panel.tabs.rules)
assert(panel.rules.shown and panel.height <= 466 and not panel.rosterView.shown)
click(panel.tabs.roster)
assert(not panel.rules.shown and panel.height == compactHeight and panel.rosterView.shown)
assert(not panel.command and not panel.startReview and not panel.executeReview)
assert(rowFor(panel, member.name).age.text == "В учёте менее часа")
assert(rowFor(panel, member.name).note.text == "В отпуске до 18 декабря.")
assert(rowFor(panel, self.name).note.text == "—")
assert(rowFor(panel, "Имя недоступно"))
click(panel.filters[3])
local noteRow = assert(rowFor(panel, member.name))
assert(noteRow.note.text == "В отпуске до 18 декабря.")
noteRow.scripts.OnEnter(noteRow)
local tooltip = assert(GuildRecruiterForeverNoteTooltip)
assert(tooltip.shown and tooltip.owner == noteRow and tooltip.text == member.name)
assert(tooltip.tooltipWrap and table.concat(tooltip.tooltipLines, "\n"):find("В отпуске до 18 декабря.", 1, true))
emit("CLUB_MEMBER_UPDATED", clubId, 2)
assert(tooltip.shown, "an unchanged roster refresh must leave the hovered member details visible")
member.memberNote = "  До понедельника\n|cffff0000в отпуске|r  "
emit("CLUB_MEMBER_UPDATED", clubId, 2)
assert(not tooltip.shown, "a stale note must disappear when a roster row is updated")
noteRow = assert(rowFor(panel, member.name))
assert(noteRow.note.text == "До понедельника ||cffff0000в отпуске||r")
noteRow.scripts.OnEnter(noteRow)
noteRow.scripts.OnLeave(noteRow)
assert(not tooltip.shown)
member.memberNote = secret
emit("GUILD_ROSTER_UPDATE")
noteRow = assert(rowFor(panel, member.name))
assert(noteRow.note.text == "—")
noteRow.scripts.OnEnter(noteRow)
assert(tooltip.shown and not table.concat(tooltip.tooltipLines, "\n"):find("Заметка", 1, true))
noteRow.scripts.OnLeave(noteRow)
assert(not rowFor(panel, "Имя недоступно") and not rowFor(panel, self.name))
click(rowFor(panel, member.name))
assert(rowFor(panel, member.name).promote.enabled and rowFor(panel, member.name).demote.enabled)
rankAllowed = false
emit("GUILD_ROSTER_UPDATE")
assert(not rowFor(panel, member.name).promote.enabled and not rowFor(panel, member.name).demote.enabled)
assert(rowFor(panel, member.name).remove.enabled, "rank assignment failure must not block removal")
rankAllowed = true
emit("GUILD_ROSTER_UPDATE")
local readRemovePermission = CanGuildRemove
local removeWithPermission = rowFor(panel, member.name).remove
CanGuildRemove = nil
removeWithPermission.scripts.OnMouseDown(removeWithPermission, "LeftButton")
removeWithPermission.scripts.PreClick(removeWithPermission, "LeftButton", false)
assert(not removeWithPermission.attributes.macrotext, "unknown remove permission cannot arm a secure guild command")
emit("GUILD_ROSTER_UPDATE")
do
    local visible = assert(rowFor(panel, member.name), "missing permissions must not hide offline members")
    assert(panel.inactiveTab:GetText() == "Неактивные (1)")
    assert(not visible.remove.enabled and not visible.promote.enabled and not visible.demote.enabled)
end
CanGuildRemove = readRemovePermission
emit("GUILD_ROSTER_UPDATE")
assert(rowFor(panel, member.name).remove.enabled, "the supported legacy global can confirm permission again")
offline = false
emit("CLUB_MEMBER_PRESENCE_UPDATED", 100, 2)
assert(not rowFor(panel, member.name))
assert(chatActions == 0)

click(panel.filters[1])
members[4] = newcomer
emit("CLUB_MEMBER_ADDED", 999, 4) -- A community cannot create a guild join.
emit("CLUB_MEMBER_ADDED", 100, 4)
assert(rowFor(panel, newcomer.name).age.text == "Менее часа · " .. date("%d.%m.%Y", now))
now = now + 7 * 86400
emit("GUILD_ROSTER_UPDATE")
click(panel.filters[2])
assert(rowFor(panel, newcomer.name).age.text:find("7 дн. · ", 1, true))
assert(rowFor(panel, member.name).age.text == "Не менее 7 дн.")
assert(panel.empty.text == "")
click(panel.filters[4])
assert(not rowFor(panel, newcomer.name), "an exact seven-day tenure reaches the newcomer limit")
editThreshold(panel.days, "8")
assert(rowFor(panel, newcomer.name), "raising the newcomer limit includes a seven-day member")
assert(not rowFor(panel, member.name), "first observation does not establish a recent join")
click(panel.filters[3])
assert(panel.days:GetText() == "7", "the inactive threshold is independent")
editThreshold(panel.days, "9")
click(panel.filters[4])
assert(panel.days:GetText() == "8", "inactivity cannot change the newcomer threshold")
click(panel.filters[5])
assert(not panel.days:IsShown() and not panel.daysLabel:IsShown())
click(panel.filters[2])
assert(rowFor(panel, newcomer.name), "tenure sorting must include members under the threshold")
assert(not panel.days:IsShown() and not panel.daysLabel:IsShown())
panel.search:SetText("Нет такого игрока")
panel.search.scripts.OnTextChanged()
assert(panel.empty.text == "По выбранным фильтрам участников нет.")
assert(panel.height < compactHeight, "the empty list must shrink the window")
driveVisibility()
for _, row in ipairs(panel.rows) do
    for _, control in ipairs(row.controls) do
        assert(not control:IsVisible(), "the secure visibility driver must not reveal controls in empty rows")
    end
end
assert(GuildWelcomeForeverDB.guildManagement["100"].newcomerDays == 8)
assert(GuildWelcomeForeverDB.guildManagement["100"].inactiveDays == 9)
click(panel.filters[3])
panel.days:SetFocus()
panel.days.scripts.OnEditFocusGained(panel.days)
for _, text in ipairs({ "", "4", "40", "400" }) do
    panel.days:SetText(text)
    assert(GuildWelcomeForeverDB.guildManagement["100"].inactiveDays == 9)
end
panel.days:ClearFocus()
panel.days.scripts.OnEditFocusLost(panel.days)
assert(panel.days:GetText() == "9" and GuildWelcomeForeverDB.guildManagement["100"].inactiveDays == 9,
    "an out-of-range edit cannot silently save an intermediate prefix")
editThreshold(panel.days, "")
assert(panel.days:GetText() == "9", "a blank threshold cannot overwrite valid settings")

panel.search:SetText("")
panel.search.scripts.OnTextChanged()
click(panel.filters[1])
assert(rowFor(panel, member.name).remove:IsVisible(), "controls must return when the list has members")
panel.search:SetText("старый")
panel.search.scripts.OnTextChanged()
assert(rowFor(panel, member.name) and not rowFor(panel, self.name))
click(rowFor(panel, member.name))
locked = true
emit("GUILD_ROSTER_UPDATE")
assert(not rowFor(panel, member.name))
assert(GuildWelcomeForeverDB.guildManagement["100"].members[member.guid])
locked = false
clubId = 200
emit("PLAYER_GUILD_UPDATE")
assert(GuildWelcomeForeverDB.guildManagement["200"].inactiveDays == 7)
assert(GuildWelcomeForeverDB.guildManagement["200"].newcomerDays == 7)
assert(rowFor(panel, member.name).age.text == "В учёте менее часа")
emit("CLUB_MEMBER_REMOVED", "200", 2)
assert(not rowFor(panel, member.name), "a stale roster result must not resurrect a removed member")
assert(not GuildWelcomeForeverDB.guildManagement["200"].members[member.guid])
emit("CLUB_MEMBER_ADDED", 200, 2)
assert(rowFor(panel, member.name).age.text:find("Менее часа · ", 1, true))
assert(chatActions == 0)

do
    click(panel.filters[4])
    local action = assert(rowFor(panel, member.name)).remove
    assert(action.enabled)
    action.scripts.OnMouseDown(action, "LeftButton")
    now = now + 7 * 86400
    action.scripts.PreClick(action, "LeftButton", false)
    assert(not action.attributes.macrotext, "an expired newcomer must not be removed from a stale row")
    now = now - 7 * 86400
    click(panel.filters[1])
end

member.guildRankOrder = nil
emit("GUILD_ROSTER_UPDATE")
click(rowFor(panel, member.name))
assert(not rowFor(panel, member.name).remove.enabled, "a missing numeric rank must block direct removal")
member.guildRankOrder = 3
C_GuildInfo.CanGuildRemove = function() return false end
emit("GUILD_ROSTER_UPDATE")
assert(not rowFor(panel, member.name).remove.enabled and panel.actionStatus.text:find("нет права", 1, true))
C_GuildInfo.CanGuildRemove = nil

self.guildRankOrder = nil
GetGuildInfo = function() return "Одинаковое имя гильдии", "Глава", 0 end
offline = true
newcomer.presence, newcomer.lastOnlineDay = 3, 9
panel.search:SetText("")
panel.search.scripts.OnTextChanged()
emit("GUILD_ROSTER_UPDATE")
click(panel.filters[3])
local row = assert(rowFor(panel, member.name))
assert(row.activity.text == "8 дн. назад" and row.remove.enabled)
local remove = row.remove
combat = true
emit("PLAYER_REGEN_DISABLED")
driveVisibility()
assert(not remove:IsVisible())
remove.scripts.OnMouseDown(remove, "LeftButton")
remove.scripts.PreClick(remove, "LeftButton", false)
assert(not remove.attributes.macrotext, "combat must block direct removal")
combat = false
emit("PLAYER_REGEN_ENABLED")
driveVisibility()
assert(remove:IsVisible())
click(panel.filters[1])
assert(not rowFor(panel, self.name).remove.enabled)
assert(not rowFor(panel, "Имя недоступно").remove.enabled)
remove = assert(rowFor(panel, member.name)).remove
assert(remove.enabled)
remove.scripts.OnMouseDown(remove, "LeftButton")
panel.search:SetText(self.name)
panel.search.scripts.OnTextChanged()
remove.scripts.PreClick(remove, "LeftButton", false)
assert(not remove.attributes.macrotext, "a row change between mouse-down and release cancels the action")
do
    panel.search:SetText("Старый")
    panel.search.scripts.OnTextChanged()
    local sameRow = assert(rowFor(panel, member.name)).remove
    assert(sameRow.enabled)
    sameRow.scripts.OnMouseDown(sameRow, "LeftButton")
    panel.search:SetText(member.name)
    panel.search.scripts.OnTextChanged()
    assert(rowFor(panel, member.name).remove == sameRow)
    sameRow.scripts.PreClick(sameRow, "LeftButton", false)
    assert(not sameRow.attributes.macrotext, "a changed query cancels the action even if the same row stays visible")

    sameRow.scripts.OnMouseDown(sameRow, "LeftButton")
    panel.search:SetText("  СТАРЫЙ УЧАСТНИК  ")
    panel.search.scripts.OnTextChanged()
    sameRow.scripts.PreClick(sameRow, "LeftButton", false)
    assert(sameRow.attributes.macrotext, "case and whitespace changes do not change the search intent")
    sameRow.scripts.PreClick(sameRow, "LeftButton", false)

    sameRow.scripts.OnMouseDown(sameRow, "LeftButton")
    click(panel.headings.level)
    assert(rowFor(panel, member.name).remove == sameRow)
    sameRow.scripts.PreClick(sameRow, "LeftButton", false)
    assert(not sameRow.attributes.macrotext, "a different roster sort invalidates an already pressed action")
end
panel.search:SetText("")
panel.search.scripts.OnTextChanged()
click(panel.filters[3])
remove = assert(rowFor(panel, member.name)).remove
do
    local promotion = assert(rowFor(panel, member.name)).promote
    assert(promotion.enabled)
    promotion.scripts.OnMouseDown(promotion, "LeftButton")
    C_GuildInfo.CanGuildRemove = function() return false end
    promotion.scripts.PreClick(promotion, "LeftButton", false)
    assert(not promotion.attributes.macrotext, "losing removal permission invalidates the inactive view")
    C_GuildInfo.CanGuildRemove = nil
    promotion.scripts.OnMouseDown(promotion, "LeftButton")
    offline = false
    promotion.scripts.PreClick(promotion, "LeftButton", false)
    assert(not promotion.attributes.macrotext, "a returning player no longer belongs in the inactive view")
    offline = true
    emit("GUILD_ROSTER_UPDATE")
    remove.scripts.OnMouseDown(remove, "LeftButton")
    member.memberNote = "On leave until next month"
    remove.scripts.PreClick(remove, "LeftButton", false)
    assert(not remove.attributes.macrotext, "a newly added absence note must cancel a stale removal")
    remove.scripts.PostClick(remove)
    assert(rowFor(panel, member.name).note.text == member.memberNote)
    remove.scripts.OnMouseDown(remove, "LeftButton")
    member.officerNote = "Leave approved"
    remove.scripts.PreClick(remove, "LeftButton", false)
    assert(not remove.attributes.macrotext, "a changed officer note also invalidates the pressed row")
    remove.scripts.PostClick(remove)
    member.memberNote, member.officerNote = secret, nil
    emit("GUILD_ROSTER_UPDATE")
end
remove.scripts.OnMouseDown(remove, "LeftButton")
remove.scripts.PreClick(remove, "LeftButton", false)
assert(remove.attributes.macrotext == "/stopmacro [combat]\n/gremove " .. member.name)
remove.scripts.PostClick(remove)
assert(not remove.attributes.macrotext and not remove.enabled)
assert(rowFor(panel, member.name), "the row remains until the roster confirms removal")
remove.scripts.OnMouseDown(remove, "LeftButton")
remove.scripts.PreClick(remove, "LeftButton", false)
assert(not remove.attributes.macrotext, "a second click must not repeat a pending removal")
local function removeButtonY(row)
    local height = panel:GetHeight()
    local frameTop = UIParent:GetHeight() / 2 + (panel.point[5] or 0) * panel:GetEffectiveScale()
    if panel.point[1] == "CENTER" then frameTop = frameTop + height * panel:GetEffectiveScale() / 2 end
    return frameTop + (row.actionGroup.point[5] + row.remove.point[3]) * panel:GetEffectiveScale()
end

local firstRow = panel.rows[1]
local previousHeight, buttonY = panel:GetHeight(), removeButtonY(firstRow)
emit("CLUB_MEMBER_REMOVED", 200, 2)
assert(not rowFor(panel, member.name) and panel.actionStatus.text:find("подтверждено", 1, true))
assert(panel:GetHeight() < previousHeight, "confirmed removal can shrink the window")
assert(removeButtonY(firstRow) == buttonY, "shrinking the roster must preserve the screen position of the row controls")
local nextRemoval = assert(rowFor(panel, newcomer.name)).remove
assert(nextRemoval.enabled and not nextRemoval.attributes.macrotext, "another participant requires another click")
emit("CLUB_MEMBER_ADDED", 200, 2)
remove = assert(rowFor(panel, member.name)).remove
remove.scripts.OnMouseDown(remove, "LeftButton")
remove.scripts.PreClick(remove, "LeftButton", false)
remove.scripts.PostClick(remove)
advance(5)
assert(rowFor(panel, member.name) and panel.actionStatus.text:find("не подтвердила", 1, true))

local function ruleRow(rank)
    for _, row in ipairs(panel.rules.rows) do
        if row.rank == rank and row:IsShown() then return row end
    end
end

local function setRule(index, value)
    local field = assert(ruleRow("Участник")).fields[index]
    field.scripts.OnEditFocusGained(field)
    field:SetText(tostring(value))
    field.scripts.OnEditFocusLost(field)
end

click(panel.filters[1])
click(assert(rowFor(panel, member.name)))
click(panel.tabs.rules)
assert(ruleRow("Глава") and ruleRow("Участник"), "all available ranks are editable in the same list")
setRule(1, 7)
setRule(2, 3)
setRule(3, "365")
assert(GuildWelcomeForeverDB.guildManagement["200"].rules["Участник"].offline == 365)
setRule(3, 12)
for _, value in ipairs({ "1e2", "0xA", "1.0", "366", "-1" }) do
    setRule(3, value)
    assert(ruleRow("Участник").fields[3]:GetText() == "12", "invalid rule: " .. value)
end
do
    local field = ruleRow("Участник").fields[3]
    field.GetText = function() return secret end
    setRule(3, "")
    field.GetText = nil
    assert(GuildWelcomeForeverDB.guildManagement["200"].rules["Участник"].offline == 12,
        "an unreadable rule must not reset an override to the default")
end
setRule(3, "")
assert(ruleRow("Участник").fields[3]:GetText() == "")
assert(GuildWelcomeForeverDB.guildManagement["200"].rules["Участник"].offline == nil)
assert(ruleRow("Участник").inherited:GetText():find("общий", 1, true))
local cancelField = ruleRow("Участник").fields[1]
cancelField.scripts.OnEditFocusGained(cancelField)
cancelField:SetText("123")
cancelField.scripts.OnEscapePressed(cancelField)
assert(cancelField:GetText() == "7" and GuildWelcomeForeverDB.guildManagement["200"].rules["Участник"].tenure == 7)
setRule(3, 0)
click(panel.tabs.roster)
click(panel.filters[3])
assert(not rowFor(panel, member.name) and rowFor(panel, newcomer.name), "rank-specific offline threshold of zero disables only that rank")
click(panel.filters[5])
assert(not rowFor(panel, member.name))
offline = false
now = now + 7 * 86400
emit("CLUB_MEMBER_PRESENCE_UPDATED", 200, 2)
local eligible = assert(rowFor(panel, member.name))
assert(eligible.suggested.text == "Офицер" and eligible.promote.enabled)
assert(eligible.remove.enabled)
eligible.remove.scripts.OnMouseDown(eligible.remove, "LeftButton")
C_GuildInfo.CanGuildPromote = function() return false end
eligible.remove.scripts.PreClick(eligible.remove, "LeftButton", false)
assert(not eligible.remove.attributes.macrotext, "losing promotion permission invalidates the promotion view")
C_GuildInfo.CanGuildPromote = nil
eligible.remove.scripts.OnMouseDown(eligible.remove, "LeftButton")
offline = true
eligible.remove.scripts.PreClick(eligible.remove, "LeftButton", false)
assert(not eligible.remove.attributes.macrotext, "removal must also recheck the promotion filter")
offline = false
emit("GUILD_ROSTER_UPDATE")
eligible.promote.scripts.OnMouseDown(eligible.promote, "LeftButton")
offline = true
eligible.promote.scripts.PreClick(eligible.promote, "LeftButton", false)
assert(not eligible.promote.attributes.macrotext, "click must recheck the active filter against fresh presence")
offline = false
emit("CLUB_MEMBER_PRESENCE_UPDATED", 200, 2)
eligible = assert(rowFor(panel, member.name))
eligible.promote.scripts.OnMouseDown(eligible.promote, "LeftButton")
eligible.promote.scripts.PreClick(eligible.promote, "LeftButton", false)
assert(eligible.promote.attributes.macrotext == "/stopmacro [combat]\n/gpromote " .. member.name)
eligible.promote.scripts.PostClick(eligible.promote)
assert(not eligible.promote.enabled)
member.guildRankOrder, member.guildRank = 2, "Офицер"
emit("CLUB_MEMBER_ROLE_UPDATED", 200, 2)
assert(not rowFor(panel, member.name) and panel.actionStatus.text:find("Ранг обновлён", 1, true))
assert(#GuildWelcomeForeverDB.guildManagement["200"].history == 2)
assert(not panel.historyView.shown)
click(panel.tabs.history)
assert(panel.historyView.shown and not panel.rosterView.shown)
assert(panel.historyView.entries[1].columns[2].text == "Повышение")
assert(panel.historyView.entries[2].columns[2].text == "Исключение")
assert(panel.historyView.entries[1].columns[3].text == "Участник" and panel.historyView.entries[1].columns[4].text == "Офицер")
assert(panel.historyView.entries[2].columns[4].text == "—")
assert(panel.historyView.paging.text == "1–2 / 2" and not panel.historyView.scroll.shown)
do
    local clock = GetServerTime
    local originalDate = panel.historyView.entries[1].columns[5].text
    for _, time in ipairs({ secret, now - 60 }) do
        GetServerTime = function() return time end
        panel.historyView.search.scripts.OnTextChanged()
        assert(panel.historyView.paging.text == "1–2 / 2" and panel.historyView.entries[1].columns[5].text == originalDate,
            "confirmed history must survive unavailable or corrected server time")
    end
    GetServerTime = clock
end
click(panel.historyView.actions["Повышение"])
assert(panel.historyView.paging.text == "1–1 / 1" and not panel.historyView.entries[2]:IsShown())
panel.historyView.search:SetText("неизвестный")
panel.historyView.search.scripts.OnTextChanged()
assert(panel.historyView.empty:IsShown() and not panel.historyView.entries[1]:IsShown())
do
    local search = panel.historyView.search
    for _, read in ipairs({ function() return secret end, function() error("unknown query") end }) do
        search.GetText = read
        search.scripts.OnTextChanged()
        assert(not panel.historyView.entries[1]:IsShown(), "an unreadable query must not match unrelated history rows")
    end
    search.GetText = nil
    search.scripts.OnTextChanged()
    assert(panel.historyView.empty:IsShown())
end
panel.historyView.search:SetText("СТАРЫЙ")
panel.historyView.search.scripts.OnTextChanged()
assert(panel.historyView.entries[1].columns[1].text == member.name)
click(panel.historyView.actions["Все"])
panel.historyView.search:SetText("")
panel.historyView.search.scripts.OnTextChanged()
click(panel.tabs.roster)
assert(not panel.historyView.shown and panel.rosterView.shown)

do
    local rankName = GuildControlGetRankName
    click(panel.rankFilter)
    assert(panel.rankMenu.cover:IsShown() and panel.rankMenu.rows[4]:GetText() == "Участник")
    emit("GUILD_ROSTER_UPDATE")
    assert(panel.rankMenu.cover:IsShown(), "an ordinary roster refresh keeps the rank picker open")
    GuildControlGetRankName = function(order) return order == 3 and "Новый ранг" or rankName(order) end
    emit("GUILD_RANKS_UPDATE")
    assert(not panel.rankMenu.cover:IsShown(), "a rank rename closes the old menu")
    click(panel.rankFilter)
    assert(panel.rankMenu.rows[4]:GetText() == "Новый ранг")
    panel.rankMenu.cover.scripts.OnMouseDown(panel.rankMenu.cover)
    GuildControlGetRankName = rankName
    emit("GUILD_RANKS_UPDATE")

    local originalRank = member.guildRank
    member.guildRank = secret
    click(panel.filters[1])
    emit("CLUB_MEMBER_ROLE_UPDATED", clubId, 2)
    click(panel.rankFilter)
    click(panel.rankMenu.rows[3])
    local ranked = rowFor(panel, member.name)
    assert(ranked and ranked.rank:GetText() == "Офицер",
        "a readable rank order and native rank name must still place the member in their rank filter")
    click(panel.rankFilter)
    click(panel.rankMenu.rows[1])
    member.guildRank = originalRank
    emit("CLUB_MEMBER_ROLE_UPDATED", clubId, 2)
end

click(panel.filters[1])
click(assert(rowFor(panel, member.name)))
click(panel.protection)
assert(not rowFor(panel, member.name).remove.enabled)
assert(GuildWelcomeForeverDB.guildManagement["200"].members[member.guid].protected)
click(panel.protection)
assert(rowFor(panel, member.name).remove.enabled)

now = now + 21
advance(21)
clubId = 300
log = {
    { "join", member.name, nil, nil, 0, 0, 9, 0 },
    { "quit", member.name, nil, nil, 0, 0, 12, 0 },
    { "join", newcomer.name, nil, nil, 0, 0, 16, 0 },
    { "remove", self.name, newcomer.name, nil, 0, 0, 2, 0 },
}
emit("PLAYER_GUILD_UPDATE")
advance(21)
assert(logRequests >= 2)
emit("GUILD_EVENT_LOG_UPDATE")
assert(rowFor(panel, member.name).age.text:find("~9 дн. · ", 1, true))
assert(rowFor(panel, newcomer.name).age.text == "В учёте менее часа", "older joins followed by removal must not seed tenure")

for index = 5, 20 do
    members[index] = { isSelf = false, guid = ("Player-1-%08x"):format(index), name = "Игрок" .. string.char(60 + index),
        guildRank = "Участник", guildRankOrder = 3, presence = 1 }
end
emit("GUILD_ROSTER_UPDATE")
local firstRow = panel.rows[1]
local firstName, fourthName = firstRow.name.text, panel.rows[4].name.text
assert(panel.count.text:find("1–8 / 20", 1, true))
assert(panel.height < 400 and panel.wheelArea.height == 8 * 24)
firstRow.remove.scripts.OnMouseDown(firstRow.remove, "LeftButton")
firstRow.scripts.OnMouseWheel(firstRow, -1)
assert(firstRow.name.text == fourthName and panel.count.text:find("4–11 / 20", 1, true))
firstRow.remove.scripts.PreClick(firstRow.remove, "LeftButton", false)
assert(not firstRow.remove.attributes.macrotext, "scrolling between press and release must cancel a recycled row action")
firstRow.remove.scripts.OnMouseWheel(firstRow.remove, 1)
assert(firstRow.name.text == firstName)
click(panel.next)
assert(panel.count.text:find("9–16 / 20", 1, true))
click(panel.next)
assert(panel.count.text:find("13–20 / 20", 1, true) and not panel.next.enabled)
firstRow.scripts.OnMouseWheel(firstRow, -1)
assert(panel.count.text:find("13–20 / 20", 1, true))
panel.search:SetText("игрок")
panel.search.scripts.OnTextChanged()
assert(panel.count.text:find("1–8 / 16", 1, true) and not panel.previous.enabled)

panel.search:SetText("")
panel.search.scripts.OnTextChanged()
local originalName = newcomer.name
newcomer.name = "СТАРЫЙ  УЧАСТНИК"
emit("GUILD_ROSTER_UPDATE")
panel.search:SetText("Старый Участник")
panel.search.scripts.OnTextChanged()
local firstAlias, secondAlias = assert(rowFor(panel, member.name)), assert(rowFor(panel, newcomer.name))
assert(firstAlias.member.guid ~= secondAlias.member.guid)
for _, target in ipairs({ firstAlias, secondAlias }) do
    assert(not target.remove.enabled and not target.demote.enabled and not target.promote.enabled)
    target.remove.scripts.OnMouseDown(target.remove, "LeftButton")
    target.remove.scripts.PreClick(target.remove, "LeftButton", false)
    assert(not target.remove.attributes.macrotext, "a name alias cannot resolve two GUIDs for a slash action")
end
local getMember = C_Club.GetMemberInfo
C_Club.GetMemberInfo = function(club, id)
    if id ~= 4 then return getMember(club, id) end
end
emit("GUILD_ROSTER_UPDATE")
firstAlias = assert(rowFor(panel, member.name))
assert(not firstAlias.remove.enabled, "missing roster entries can conceal an ambiguous name")
firstAlias.remove.scripts.OnMouseDown(firstAlias.remove, "LeftButton")
firstAlias.remove.scripts.PreClick(firstAlias.remove, "LeftButton", false)
assert(not firstAlias.remove.attributes.macrotext, "an incomplete roster cannot arm a slash action")
C_Club.GetMemberInfo = getMember
newcomer.name = originalName
emit("GUILD_ROSTER_UPDATE")
assert(rowFor(panel, member.name).remove.enabled)

local beforeTemporaryLoss = #GuildWelcomeForeverDB.guildManagement["300"].history
local pendingRemoval = rowFor(panel, member.name).remove
pendingRemoval.scripts.OnMouseDown(pendingRemoval, "LeftButton")
pendingRemoval.scripts.PreClick(pendingRemoval, "LeftButton", false)
assert(pendingRemoval.attributes.macrotext)
pendingRemoval.scripts.PostClick(pendingRemoval)
local readClub = C_Club.GetGuildClubId
C_Club.GetGuildClubId = function() return nil end
emit("GUILD_ROSTER_UPDATE")
assert(not rowFor(panel, member.name), "unavailable guild identity must prevent further actions")
C_Club.GetGuildClubId = readClub
emit("CLUB_MEMBER_REMOVED", 300, 2)
assert(not rowFor(panel, member.name), "the restored context must still apply a removal event")
assert(#GuildWelcomeForeverDB.guildManagement["300"].history == beforeTemporaryLoss + 1)

now = now + 30
advance(30)
clubId, log = 401, {}
emit("PLAYER_GUILD_UPDATE")
local duringOldJournal = logRequests
clubId = 402
emit("PLAYER_GUILD_UPDATE")
assert(logRequests == duringOldJournal, "the next guild must wait for the old reply window")
log = { { "join", newcomer.name, nil, nil, 0, 0, 10, 0 } }
emit("GUILD_EVENT_LOG_UPDATE")
assert(not GuildWelcomeForeverDB.guildManagement["402"].members[newcomer.guid].journalJoined)
now = now + 21
advance(21)
assert(logRequests == duringOldJournal + 1, "the current guild must request its own journal after the fence")
log = {
    { "quit", newcomer.name, nil, nil, 0, 0, 2, 0 },
    { "join", newcomer.name, nil, nil, 0, 0, 2, 0 },
}
emit("GUILD_EVENT_LOG_UPDATE")
assert(GuildWelcomeForeverDB.guildManagement["402"].members[newcomer.guid].journalJoined == now - 2 * 86400,
    "the newest journal row wins when membership events share a rounded age")

local fitsBeforeCombat = panel.fits
combat = true
viewportWidth = 520
emit("DISPLAY_SIZE_CHANGED")
viewportWidth = 400
emit("UI_SCALE_CHANGED")
assert(panel.fits == fitsBeforeCombat, "protected window cannot rescale during combat")
combat = false
emit("PLAYER_REGEN_ENABLED")
assert(panel.fits == fitsBeforeCombat + 1 and panel.scale == (400 - 24) / panel:GetWidth())
emit("PLAYER_REGEN_ENABLED")
assert(panel.fits == fitsBeforeCombat + 1, "the deferred fit must run once")

panel:Hide()
combat = true
viewportWidth = 490
emit("DISPLAY_SIZE_CHANGED")
combat = false
emit("PLAYER_REGEN_ENABLED")
assert(panel.fits == fitsBeforeCombat + 1, "a hidden window fits on opening")
SlashCmdList.GUILDRECRUITERFOREVER_MANAGE()
assert(panel.fits == fitsBeforeCombat + 2 and panel.scale == (490 - 24) / panel:GetWidth())

now = now + 30
advance(30)
combat = true
clubId = 403
local beforeCombatJournal = logRequests
emit("PLAYER_GUILD_UPDATE")
assert(logRequests == beforeCombatJournal, "a guild discovered in combat cannot query the log yet")
combat = false
emit("PLAYER_REGEN_ENABLED")
assert(logRequests == beforeCombatJournal + 1, "an open window resumes its deferred journal query")
emit("PLAYER_REGEN_ENABLED")
assert(logRequests == beforeCombatJournal + 1, "a pending journal query cannot restart on each combat exit")

local refreshButton
for _, frame in ipairs(frames) do
    if frame.parent == panel and frame.text == "Обновить" then refreshButton = frame break end
end
assert(refreshButton)
now = now + 4
advance(4)
click(refreshButton)
assert(logRequests == beforeCombatJournal + 1, "a manual refresh must not overlap a pending reply")
log = {}
emit("GUILD_EVENT_LOG_UPDATE")
click(refreshButton)
assert(logRequests == beforeCombatJournal + 2, "manual refresh can request the journal after the last reply")
log = { { "join", newcomer.name, nil, nil, 0, 0, 7, 0 } }
emit("GUILD_EVENT_LOG_UPDATE")
assert(GuildWelcomeForeverDB.guildManagement["403"].members[newcomer.guid].journalJoined == now - 7 * 86400)

local lastClub = clubId
local secureRemoval = assert(rowFor(panel, member.name)).remove
assert(secureRemoval.enabled)
secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
local getClubInfo = C_Club.GetClubInfo
C_Club.GetClubInfo = function(id)
    local result = getClubInfo(id)
    clubId = 404
    return result
end
secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
assert(not secureRemoval.attributes.macrotext, "a guild change during roster verification must cancel the action")
clubId, C_Club.GetClubInfo = lastClub, getClubInfo

secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
C_GuildInfo.CanGuildRemove = function()
    clubId = 405
    return true
end
secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
assert(not secureRemoval.attributes.macrotext, "a guild change during permission verification must cancel the action")
clubId, C_GuildInfo.CanGuildRemove = lastClub, nil

secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
C_GuildInfo.CanGuildRemove = function()
    C_GuildInfo.CanGuildRemove = function() return true end
    emit("GUILD_ROSTER_UPDATE")
    return true
end
secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
assert(not secureRemoval.attributes.macrotext, "a nested same-guild roster refresh invalidates the checked snapshot")
C_GuildInfo.CanGuildRemove = nil

do
    local getText = panel.search.GetText
    for _, read in ipairs({ function() return secret end, function() error("unavailable search") end }) do
        panel.search.GetText = read
        secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
        secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
        assert(not secureRemoval.attributes.macrotext, "an unreadable query cannot authorize a removal")
    end
    panel.search.GetText = getText
end

do
    for _, alreadyPressed in ipairs({ true, false }) do
        if alreadyPressed then secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton") end
        dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
        dispatch("CLUB_MEMBER_ADDED", clubId, 2)
        if not alreadyPressed then secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton") end
        secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
        assert(not secureRemoval.attributes.macrotext, "a click on the previous membership cannot remove a rejoined player")
        advance(0.25)
    end
    secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
    secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
    assert(secureRemoval.attributes.macrotext, "a fresh click after the redraw can act on the new membership")
    secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
end

do
    local demotion = assert(rowFor(panel, member.name)).demote
    local history = GuildWelcomeForeverDB.guildManagement[tostring(clubId)].history
    local count, rank, order = #history, member.guildRank, member.guildRankOrder
    demotion.scripts.OnMouseDown(demotion, "LeftButton")
    demotion.scripts.PreClick(demotion, "LeftButton", false)
    assert(demotion.attributes.macrotext)
    demotion.scripts.PostClick(demotion)
    dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
    dispatch("CLUB_MEMBER_ADDED", clubId, 2)
    member.guildRankOrder, member.guildRank = order + 1, "Участник"
    advance(0.25)
    assert(#history == count, "a different membership cannot confirm a pending demotion")
    member.guildRankOrder, member.guildRank = order, rank
    advance(5)
    emit("GUILD_ROSTER_UPDATE")
end

for _, notify in ipairs({ emit, dispatch }) do
    local history = GuildWelcomeForeverDB.guildManagement[tostring(clubId)].history
    local count = #history
    secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
    secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
    assert(secureRemoval.attributes.macrotext)
    secureRemoval.scripts.PostClick(secureRemoval)
    dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
    notify("CLUB_MEMBER_ADDED", clubId, 2)
    notify("CLUB_MEMBER_REMOVED", clubId, 2)
    advance(0.25)
    assert(#history == count, "a later departure cannot confirm a removal from the previous membership")
    emit("CLUB_MEMBER_ADDED", clubId, 2)
end

do
    local owner = GuildWelcomeForeverDB.guildManagement[tostring(clubId)]
    for _, reselect in ipairs({ false, true }) do
        local oldRow = assert(rowFor(panel, member.name))
        click(oldRow)
        click(panel.protection)
        assert(owner.members[member.guid].protected)
        dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
        dispatch("CLUB_MEMBER_ADDED", clubId, 2)
        if reselect then click(oldRow) end
        click(panel.protection)
        assert(not owner.members[member.guid].protected, "the previous row cannot change protection for a new membership")
        advance(0.25)
    end
end

do
    for _, stale in ipairs({ 999, secret }) do
        secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
        member.memberId = stale
        secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
        assert(not secureRemoval.attributes.macrotext, "a missing identity match must prevent removal")
        member.memberId = nil
        emit("GUILD_ROSTER_UPDATE")
    end
end

do
    local previousNote = member.memberNote
    secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
    C_GuildInfo.CanGuildRemove = function()
        C_GuildInfo.CanGuildRemove = nil
        member.memberNote = "On leave"
        dispatch("CLUB_MEMBER_UPDATED", clubId, 2)
        return true
    end
    secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
    assert(not secureRemoval.attributes.macrotext, "a queued member update must invalidate a pending removal before redraw")
    member.memberNote = previousNote
    advance(0.25)
end

for _, hide in ipairs({ false, true }) do
    local getText, previousNote = panel.search.GetText, member.memberNote
    secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
    C_GuildInfo.CanGuildRemove = function()
        C_GuildInfo.CanGuildRemove = nil
        panel.search.GetText = function(field)
            field.GetText = getText
            if hide then
                panel:Hide()
            else
                member.memberNote = "On leave"
                emit("GUILD_ROSTER_UPDATE")
            end
            return getText(field)
        end
        return true
    end
    secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
    assert(not secureRemoval.attributes.macrotext, "hiding or refreshing the roster must cancel removal")
    if hide then panel:Show() end
    member.memberNote = previousNote
    emit("GUILD_ROSTER_UPDATE")
end

advance(25)
clubId = 406
local beforeWallClockChange = logRequests
emit("PLAYER_GUILD_UPDATE")
assert(logRequests == beforeWallClockChange + 1)
now = now - 600
advance(1)
log = { { "join", newcomer.name, nil, nil, 0, 0, 4, 0 } }
emit("GUILD_EVENT_LOG_UPDATE")
assert(GuildWelcomeForeverDB.guildManagement["406"].members[newcomer.guid].journalJoined == now - 4 * 86400,
    "server-time corrections cannot invalidate an in-flight journal response")

advance(25)
clubId = 407
emit("PLAYER_GUILD_UPDATE")
local oldJournalRead = GetGuildEventInfo
GetGuildEventInfo = function(index)
    clubId = 408
    emit("PLAYER_GUILD_UPDATE")
    return oldJournalRead(index)
end
log = { { "join", newcomer.name, nil, nil, 0, 0, 11, 0 } }
emit("GUILD_EVENT_LOG_UPDATE")
GetGuildEventInfo = oldJournalRead
assert(not GuildWelcomeForeverDB.guildManagement["408"].members[newcomer.guid].journalJoined,
    "switching guilds during journal reads cannot modify the new profile")

advance(25)
local originalMembers = members
panel.search:SetText("")
panel.search.scripts.OnTextChanged()
clubId, members = 409, { self, member }
GuildWelcomeForeverDB.guildManagement["410"] = {
    members = { [newcomer.guid] = { seen = now - 86400, protected = true } },
}
C_Club.GetClubInfo = function(id)
    local info = getClubInfo(id)
    if id == 409 then
        clubId, members = 410, { self, newcomer }
        emit("PLAYER_GUILD_UPDATE")
    end
    return info
end
emit("PLAYER_GUILD_UPDATE")
C_Club.GetClubInfo, members = getClubInfo, originalMembers
assert(GuildWelcomeForeverDB.guildManagement["410"].members[newcomer.guid].protected,
    "switching guilds during roster reads cannot prune the new profile")
assert(rowFor(panel, newcomer.name) and not rowFor(panel, member.name),
    "the stale roster cannot replace the newer guild's roster")

advance(30)
clubId = 415
emit("PLAYER_GUILD_UPDATE")
advance(22)
local beforeRosterRecovery = logRequests
locked = true
log = { { "join", newcomer.name, nil, nil, 0, 0, 8, 0 } }
emit("GUILD_EVENT_LOG_UPDATE")
locked = false
emit("GUILD_ROSTER_UPDATE")
assert(logRequests == beforeRosterRecovery, "roster recovery must respect the request cooldown")
assert(not GuildWelcomeForeverDB.guildManagement["415"].members[newcomer.guid].journalJoined)
advance(3)
assert(logRequests == beforeRosterRecovery + 1, "the recovered roster must request a fresh response")
log = { { "join", newcomer.name, nil, nil, 0, 0, 2, 0 } }
emit("GUILD_EVENT_LOG_UPDATE")
assert(GuildWelcomeForeverDB.guildManagement["415"].members[newcomer.guid].journalJoined == now - 2 * 86400)

panel.search:SetText(newcomer.name)
panel.search.scripts.OnTextChanged()
secureRemoval = assert(rowFor(panel, newcomer.name)).remove
secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
C_GuildInfo.CanGuildRemove = function() return secret end
secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
assert(not secureRemoval.attributes.macrotext, "unreadable permissions cannot authorize a command")

secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
C_GuildInfo.CanGuildRemove = function()
    combat = true
    return true
end
secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
assert(not secureRemoval.attributes.macrotext, "combat beginning during permission verification must cancel the action")
combat, C_GuildInfo.CanGuildRemove = false, nil

secureRemoval.scripts.OnMouseDown(secureRemoval, "LeftButton")
secureRemoval.scripts.PreClick(secureRemoval, "LeftButton", false)
assert(secureRemoval.attributes.macrotext)
clubId = 416
emit("PLAYER_GUILD_UPDATE")
secureRemoval.scripts.PostClick(secureRemoval)
assert(#GuildWelcomeForeverDB.guildManagement["416"].history == 0)
assert(not panel.actionStatus.text:find("Ждём обновления", 1, true))
clubId = 415
emit("PLAYER_GUILD_UPDATE")

C_GuildInfo.CanGuildRemove = function()
    C_GuildInfo.CanGuildRemove = function() return true end
    locked = true
    emit("GUILD_ROSTER_UPDATE")
    return true
end
click(panel.filters[1])
assert(not panel.rows[1]:IsShown(), "a nested refresh must not publish rows from the invalidated snapshot")
locked, C_GuildInfo.CanGuildRemove = false, nil
emit("GUILD_ROSTER_UPDATE")

offline = false
newcomer.presence = Enum.ClubMemberPresence.Online
emit("GUILD_ROSTER_UPDATE")
local setEnabled = methods.SetEnabled
methods.SetEnabled = function(self, value)
    assert(not combat or not self.action, "protected action state cannot change during combat")
    return setEnabled(self, value)
end
local checkedWhileRendering
C_GuildInfo.CanGuildRemove = function()
    checkedWhileRendering, combat = true, true
    return true
end
click(panel.filters[1])
assert(checkedWhileRendering and combat, "the test must enter combat during permission verification")
combat, C_GuildInfo.CanGuildRemove = false, nil
emit("PLAYER_REGEN_ENABLED")
assert(rowFor(panel, newcomer.name).remove.enabled)
methods.SetEnabled = setEnabled

panel.search:SetText(self.name)
panel.search.scripts.OnTextChanged()
click(assert(rowFor(panel, self.name)))
click(panel.tabs.rules)
local tenureField = assert(ruleRow("Глава")).fields[1]
tenureField.scripts.OnEditFocusGained(tenureField)
tenureField:SetText("123")
local canReadMembership = IsInGuild
IsInGuild = function()
    IsInGuild = canReadMembership
    clubId = 9943
    emit("PLAYER_GUILD_UPDATE")
    return true
end
tenureField.scripts.OnEditFocusLost(tenureField)
assert(not GuildWelcomeForeverDB.guildManagement["9943"].rules["Глава"],
    "a focused rank rule edit cannot escape its owning guild")
click(panel.tabs.roster)

clubId = 9981
panel.search:SetText(newcomer.name)
panel.search.scripts.OnTextChanged()
emit("PLAYER_GUILD_UPDATE")
local firstSeen = now
local newcomerRecord = GuildWelcomeForeverDB.guildManagement["9981"].members[newcomer.guid]
assert(newcomerRecord.seen == firstSeen)
now = firstSeen - 600
emit("GUILD_ROSTER_UPDATE")
assert(newcomerRecord.seen == firstSeen, "a clock correction cannot backdate first observation")
assert(rowFor(panel, newcomer.name).age.text == "В учёте менее часа")
now = firstSeen + 86400 - 300
emit("GUILD_ROSTER_UPDATE")
click(panel.filters[4])
editThreshold(panel.days, "1")
click(panel.filters[2])
assert(rowFor(panel, newcomer.name).age.text == "Не менее 23 ч.",
    "short tenure remains visible without claiming a full observed day")
panel.search:SetText("")
panel.search.scripts.OnTextChanged()
members = { self, member, newcomer }
local otherRecord = GuildWelcomeForeverDB.guildManagement["9981"].members[member.guid]
otherRecord.seen, otherRecord.joined, otherRecord.journalJoined = now - 2 * 3600, nil, nil
emit("GUILD_ROSTER_UPDATE")
assert(rowFor(panel, member.name).age.text == "Не менее 2 ч.")
local previousAge = math.huge
for _, row in ipairs(panel.rows) do
    if row.member then
        assert(row.member.ageSeconds <= previousAge, "sorting uses hours within the same day")
        previousAge = row.member.ageSeconds
    end
end
now = firstSeen + 86400
emit("GUILD_ROSTER_UPDATE")
assert(rowFor(panel, newcomer.name).age.text == "Не менее 1 дн.")

assert(chatActions == 0, "the addon never invokes an administrative API on its own")
do
    clubId, members = 701, { self, member, newcomer }
    self.level, self.classID = 60, 3
    member.level, member.classID = 58, 3
    newcomer.level, newcomer.classID = 28, 8
    C_CreatureInfo = { GetClassInfo = function(id)
        return { classFile = id == 3 and "HUNTER" or "MAGE" }
    end }
    CLASS_ICON_TCOORDS = { HUNTER = { 0, 0.25, 0.25, 0.5 } }
    C_Texture = { GetAtlasInfo = function(atlas) if atlas == "classicon-mage" then return {} end end }
    log = {
        { "invite", self.name, member.name, nil, 0, 0, 2, 0 },
        { "invite", self.name, newcomer.name, nil, 0, 0, 2, 0 },
        { "join", newcomer.name, nil, nil, 0, 0, 2, 0 },
        { "invite", member.name, "Другой Игрок", nil, 0, 0, 1, 0 },
        { "remove", member.name, "Удалённый Игрок", nil, 0, 0, 0, 2 },
    }
    emit("PLAYER_GUILD_UPDATE")
    advance(25)
    addon.OpenGuildManagement()
    click(panel.tabs.journal)
    local activity = assert(GuildRecruiterForeverActivity)
    assert(activity:IsShown())
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(activity.summary.text:find("2 событий", 1, true))
    assert(activity.entries[1].columns[1].text == member.name)
    assert(activity.entries[1].columns[2].text == "Исключил")
    assert(activity.entries[1].columns[3].text == "Удалённый Игрок")
    local event = activity.entries[1]
    assert(event.firstCharacter.level.text == "58" and event.firstCharacter.icon.shown)
    assert(event.firstCharacter.icon.texture:find("UI%-CharacterCreate%-Classes"))
    assert(event.secondCharacter.level.text == "" and not event.secondCharacter.icon.shown,
        "a former member without roster data keeps their name only")
    local join = activity.entries[2]
    assert(join.columns[2].text == "Вступил")
    assert(not activity.entries[3] or not activity.entries[3].shown, "invitation events stay off the event list")
    assert(join.firstCharacter.level.text == "28" and join.firstCharacter.icon.atlas == "classicon-mage")
    newcomer.level = 29
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(join.firstCharacter.level.text == "29", "character details refresh without a fresh journal reply")
    members[4] = { guid = "Player-1-00000005", name = newcomer.name, classID = 3, level = 50 }
    emit("GUILD_ROSTER_UPDATE")
    assert(join.columns[1].text == newcomer.name and not join.firstCharacter.icon.shown
        and join.firstCharacter.level.text == "", "ambiguous names cannot borrow character details")
    members[4].guid = newcomer.guid
    emit("GUILD_ROSTER_UPDATE")
    assert(not join.firstCharacter.icon.shown and join.firstCharacter.level.text == "",
        "conflicting roster details for the same GUID are unknown")
    members[4], newcomer.level = nil, secret
    emit("GUILD_ROSTER_UPDATE")
    assert(join.firstCharacter.level.text == "" and join.firstCharacter.icon.shown,
        "an unreadable level does not suppress a known class")
    newcomer.level, newcomer.classID = 29, secret
    emit("GUILD_ROSTER_UPDATE")
    assert(join.firstCharacter.level.text == "29" and not join.firstCharacter.icon.shown,
        "an unreadable class does not suppress a known level")
    assert(activity.personal.text:find("приглашения 2", 1, true))
    local firstTargets = assert(addon.GetPersonalGuildInviteTargets("club:701"))
    local memberKey, newcomerKey = addon.RecruitmentModel.NameKey(member.name), addon.RecruitmentModel.NameKey(newcomer.name)
    assert(firstTargets[memberKey] == 1 and firstTargets[newcomerKey] == 1)
    assert(not firstTargets[addon.RecruitmentModel.NameKey("Другой Игрок")])
    assert(addon.GetPersonalGuildInviteFloor("club:701") == 2)
    click(activity.invitesTab)
    assert(activity.entries[1].columns[1].text == self.name)
    assert(activity.entries[1].columns[2].text == "2")
    assert(activity.entries[1].columns[3].text == "0")
    assert(activity.entries[2].columns[2].text == "1")
    assert(activity.entries[1].firstCharacter.level.text == "60")
    assert(join.secondCharacter.level.text == "" and not join.secondCharacter.icon.shown)
    assert(activity:GetHeight() == 163, "two leaderboard rows should fit without empty space")
    click(activity.removalsTab)
    assert(activity.entries[1].columns[1].text == member.name)
    assert(activity.entries[1].columns[3].text == "1")
    assert(not activity.entries[2].shown)
    assert(activity:GetHeight() == 138, "the journal should shrink for a one-row leaderboard")
    assert(activity.previous.point[1] == "BOTTOMRIGHT" and activity.previous.point[2] == activity
        and activity.previous.point[4] == -59 and activity.personal.point[1] == "BOTTOMLEFT",
        "pagination and personal totals must follow the bottom of the journal")
    for index = 6, 13 do
        log[index] = { "quit", "Участник " .. index, nil, nil, 0, 0, 0, 1 }
    end
    advance(3)
    click(panel.tabs.journal)
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(activity.entries[1].columns[3].text == "1", "replayed snapshot cannot double counts")
    assert(addon.GetPersonalGuildInviteTargets("club:701") == firstTargets, "unchanged counts keep the cached map")
    click(activity.eventsTab)
    assert(activity.paging.text == "1–8 / 10")
    assert(activity:GetHeight() == 313, "eight rows fit on a full journal page")
    activity.scripts.OnMouseWheel(activity, -1)
    assert(activity.paging.text == "3–10 / 10")
    assert(activity:GetHeight() == 313, "scrolling keeps the viewport and footer stable")
    log = {
        { "invite", self.name, member.name, nil, 0, 0, 1, 0 },
        { "invite", self.name, member.name, nil, 0, 0, 0, 4 },
        { "invite", self.name, secret, nil, 0, 0, 0, 1 },
    }
    advance(3)
    click(panel.tabs.journal)
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(activity.paging.text == "0" and not activity.entries[1].shown,
        "an invitation-only journal has an empty event list")
    local rotated = addon.GetPersonalGuildInviteTargets("club:701")
    assert(rotated ~= firstTargets and firstTargets[memberKey] == 1)
    assert(rotated[memberKey] == 2 and rotated[newcomerKey] == 1, "rotation preserves per-target historical max")
    assert(addon.GetPersonalGuildInviteFloor("club:701") == 3, "an unnamed target can still contribute to the total floor")
    clubId = 702
    emit("PLAYER_GUILD_UPDATE")
    assert(not activity.entries[1].shown)
    assert(activity.personal.text == "", "another guild must not inherit earlier log counts")
    assert(not addon.GetPersonalGuildInviteTargets("club:702") and not addon.GetPersonalGuildInviteTargets("club:701"))
    self.level, self.classID, member.level, member.classID, newcomer.level, newcomer.classID = nil, nil, nil, nil, nil, nil
    C_CreatureInfo, C_Texture, CLASS_ICON_TCOORDS = nil, nil, nil
end

panel:Hide()
GuildRecruiterForeverActivity:Hide()
addon.RequestPersonalGuildInvites()
advance(30)
clubId = 801
local beforeReadStart = logRequests
emit("PLAYER_GUILD_UPDATE")
if logRequests == beforeReadStart then advance(22) end
assert(logRequests == beforeReadStart + 1)
local beforeReadRecovery = logRequests
local getNumGuildEvents = GetNumGuildEvents
GetNumGuildEvents = function() return secret end
emit("GUILD_EVENT_LOG_UPDATE")
GetNumGuildEvents = getNumGuildEvents
log = { { "invite", self.name, member.name, nil, 0, 0, 0, 1 } }
advance(3)
assert(logRequests == beforeReadRecovery + 1, "an unreadable count permits a bounded retry for the compact badge")
emit("GUILD_EVENT_LOG_UPDATE")
assert(addon.GetPersonalGuildInviteFloor("club:801") == 1)

advance(30)
clubId = 802
beforeReadStart = logRequests
emit("PLAYER_GUILD_UPDATE")
if logRequests == beforeReadStart then advance(22) end
assert(logRequests == beforeReadStart + 1)
local beforeRepeatedRead = logRequests
GetNumGuildEvents = function() return secret end
emit("GUILD_EVENT_LOG_UPDATE")
advance(3)
assert(logRequests == beforeRepeatedRead + 1)
emit("GUILD_EVENT_LOG_UPDATE")
advance(30)
emit("PLAYER_REGEN_ENABLED")
assert(logRequests == beforeRepeatedRead + 1, "a repeated unreadable count must not create a retry loop")
GetNumGuildEvents = getNumGuildEvents

advance(30)
clubId = 803
beforeReadStart = logRequests
emit("PLAYER_GUILD_UPDATE")
if logRequests == beforeReadStart then advance(22) end
assert(logRequests == beforeReadStart + 1)
local getGuildEventInfo = GetGuildEventInfo
log = {
    { "invite", self.name, member.name, nil, 0, 0, 0, 1 },
    { "invite", self.name, newcomer.name, nil, 0, 0, 0, 1 },
}
GetGuildEventInfo = function() return secret end
emit("GUILD_EVENT_LOG_UPDATE")
assert(not addon.GetPersonalGuildInviteTargets("club:803"))
advance(3)
assert(logRequests == beforeReadStart + 2, "an entirely unreadable row snapshot gets one retry")
GetGuildEventInfo = function(index)
    if index ~= 2 then return getGuildEventInfo(index) end
end
emit("GUILD_EVENT_LOG_UPDATE")
local partialCounts = assert(addon.GetPersonalGuildInviteTargets("club:803"))
assert(partialCounts[addon.RecruitmentModel.NameKey(member.name)] == 1)
advance(10)
emit("PLAYER_REGEN_ENABLED")
assert(logRequests == beforeReadStart + 2, "a readable partial snapshot must not loop")
GetGuildEventInfo = getGuildEventInfo

advance(30)
clubId = 804
local getUnitName = UnitName
UnitName = function() return self.name end
beforeReadStart = logRequests
emit("PLAYER_GUILD_UPDATE")
if logRequests == beforeReadStart then advance(22) end
assert(logRequests == beforeReadStart + 1)
addon.OpenGuildManagement()
locked = true
log = {
    { "invite", self.name, member.name, nil, 0, 0, 0, 1 },
    { "join", newcomer.name, nil, nil, 0, 0, 2, 0 },
}
emit("GUILD_EVENT_LOG_UPDATE")
assert(addon.GetPersonalGuildInviteFloor("club:804") == 1)
advance(10)
emit("GUILD_ROSTER_UPDATE")
advance(10)
assert(logRequests == beforeReadStart + 1, "a persistently unreadable roster cannot start a periodic journal query")
locked = false
emit("GUILD_ROSTER_UPDATE")
assert(logRequests == beforeReadStart + 2, "recovered roster needs one new journal for tenure")
emit("GUILD_EVENT_LOG_UPDATE")
assert(GuildWelcomeForeverDB.guildManagement["804"].members[newcomer.guid].journalJoined == now - 2 * 86400)
emit("GUILD_ROSTER_UPDATE")
assert(logRequests == beforeReadStart + 2, "the completed roster and journal are latched")
UnitName = getUnitName

clubId, members = 9901, { self, member, newcomer }
addon.OpenGuildManagement()
panel.search:SetText("Старый Участник")
panel.search.scripts.OnTextChanged()
click(panel.filters[1])
member.memberNote = "В отпуске."
emit("CLUB_MEMBER_UPDATED", clubId, 2)
noteRow = assert(rowFor(panel, member.name))
noteRow.scripts.OnEnter(noteRow)
assert(tooltip.shown)
member.name = "Старый Участник Переименован"
emit("GUILD_ROSTER_UPDATE")
assert(noteRow == rowFor(panel, member.name), "the rename reuses the same row")
assert(not tooltip.shown, "a renamed member cannot retain the previous tooltip title")

local setTooltipText = tooltip.SetText
tooltip.SetText = function(tip, value)
    tooltip.SetText = setTooltipText
    member.memberNote = secret
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    return setTooltipText(tip, value)
end
noteRow.scripts.OnEnter(noteRow)
assert(noteRow.note.text == "—")
assert(not tooltip.shown, "an invalidated hover cannot republish an unreadable note")

advance(30)
click(panel.tabs.journal)
local activeJournal = GuildRecruiterForeverActivity
log = { { "remove", self.name, "Старый Адресат Журнала", nil, 0, 0, 0, 1 } }
emit("GUILD_EVENT_LOG_UPDATE")
assert(activeJournal.entries[1]:IsShown())
local readGuildMembership = IsInGuild
IsInGuild = function()
    IsInGuild = readGuildMembership
    clubId = 9902
    emit("PLAYER_GUILD_UPDATE")
    advance(25)
    log = { { "remove", self.name, "Новый Адресат Журнала", nil, 0, 0, 0, 1 } }
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(activeJournal.entries[1].columns[3].text == "Новый Адресат Журнала")
    return true
end
activeJournal.eventsTab.scripts.OnClick(activeJournal.eventsTab)
assert(activeJournal.entries[1]:IsShown(), "an older journal render cannot erase the new guild's visible result")
assert(activeJournal.entries[1].columns[3].text == "Новый Адресат Журнала")
click(panel.tabs.roster)

clubId = 9971
panel.search:SetText(member.name)
panel.search.scripts.OnTextChanged()
emit("PLAYER_GUILD_UPDATE")
assert(rowFor(panel, member.name).age.text == "В учёте менее часа")
now = now + 3 * 3600
click(panel.filters[2])
assert(rowFor(panel, member.name).age.text == "Не менее 3 ч.",
    "changing tabs must refresh tenure without another roster request")

local originalClubReader = C_Club.GetClubInfo
C_Club.GetClubInfo = function(id)
    C_Club.GetClubInfo = originalClubReader
    dispatch("CLUB_MEMBER_REMOVED", id, 2)
    return originalClubReader(id)
end
emit("GUILD_ROSTER_UPDATE")
advance(1)
assert(not rowFor(panel, member.name), "an in-flight snapshot cannot discard a synchronous removal")
assert(not GuildWelcomeForeverDB.guildManagement["9971"].members[member.guid])

advance(30)
clubId = 9972
local beforeJournalRemoval = logRequests
emit("PLAYER_GUILD_UPDATE")
if logRequests == beforeJournalRemoval then advance(22) end
assert(logRequests == beforeJournalRemoval + 1, "the regression needs a journal request in flight")
log = { { "join", member.name, nil, nil, 0, 0, 1, 0 } }
local originalEventReader = GetGuildEventInfo
local removedDuringRead
GetGuildEventInfo = function(index)
    GetGuildEventInfo = originalEventReader
    removedDuringRead = true
    dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
    return originalEventReader(index)
end
emit("GUILD_EVENT_LOG_UPDATE")
assert(removedDuringRead)
advance(1)
assert(not rowFor(panel, member.name), "a journal read invalidated by a removal must not commit old tenure")
assert(not GuildWelcomeForeverDB.guildManagement["9972"].members[member.guid])

local clockBeforeJoin = GetServerTime
GetServerTime = function()
    GetServerTime = clockBeforeJoin
    dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
    return clockBeforeJoin()
end
emit("CLUB_MEMBER_ADDED", clubId, 2)
advance(1)
assert(not rowFor(panel, member.name), "an older join timestamp cannot erase a newer removal")
emit("CLUB_MEMBER_ADDED", clubId, 2)
assert(rowFor(panel, member.name), "a later real rejoin can clear the removal")

emit("CLUB_MEMBER_REMOVED", clubId, 2)
emit("CLUB_MEMBER_REMOVED", clubId, 3)
GetServerTime = function()
    GetServerTime = clockBeforeJoin
    dispatch("CLUB_MEMBER_ADDED", clubId, 3)
    return clockBeforeJoin()
end
emit("CLUB_MEMBER_ADDED", clubId, 2)
advance(1)
local rejoinedMembers = GuildWelcomeForeverDB.guildManagement[tostring(clubId)].members
assert(rejoinedMembers[member.guid].joined == now, "another member cannot supersede this rejoin")
assert(rejoinedMembers[newcomer.guid].joined == now, "both members keep their own join evidence")

local membershipClubRead = C_Club.GetGuildClubId
C_Club.GetGuildClubId = function()
    C_Club.GetGuildClubId = membershipClubRead
    dispatch("CLUB_MEMBER_REMOVED", clubId, 2)
    return membershipClubRead()
end
emit("CLUB_MEMBER_ADDED", clubId, 2)
advance(1)
assert(not rowFor(panel, member.name) and not rejoinedMembers[member.guid],
    "a removal during the guild lookup supersedes the earlier add")

clubId = 9988
GuildWelcomeForeverDB.guildManagement["9988"] = { reviewDays = 6, newcomerDays = 4 }
emit("PLAYER_GUILD_UPDATE")
click(panel.filters[3])
assert(panel.days:GetText() == "6", "the earlier common value seeds inactivity")
assert(GuildWelcomeForeverDB.guildManagement["9988"].newcomerDays == 4, "migration preserves independent values")
local readDays = panel.days.GetText
panel.days.GetText = function(field)
    field.GetText = readDays
    local value = readDays(field)
    clubId = 9989
    emit("PLAYER_GUILD_UPDATE")
    return value
end
editThreshold(panel.days, "122")
assert(GuildWelcomeForeverDB.guildManagement["9988"].inactiveDays == 6)
assert(GuildWelcomeForeverDB.guildManagement["9989"].inactiveDays == 7,
    "the old field value cannot write to a newly active guild profile")
editThreshold(panel.days, "12")
for _, value in ipairs({ "1e2", "1.0", "0xA", "0", "366", "-1", "" }) do
    editThreshold(panel.days, value)
    assert(GuildWelcomeForeverDB.guildManagement["9989"].inactiveDays == 12, "invalid roster period: " .. value)
end
assert(GuildWelcomeForeverDB.guildManagement["9989"].inactiveDays == 12)
assert(GuildWelcomeForeverDB.guildManagement["9989"].newcomerDays == 7)
for _, choice in ipairs({ { tab = 3, field = "inactiveDays", previous = 12 },
    { tab = 4, field = "newcomerDays", previous = 7 } }) do
    click(panel.filters[choice.tab])
    panel.days:SetFocus()
    panel.days.scripts.OnEditFocusGained(panel.days)
    panel.days:SetText("122")
    panel.days.scripts.OnEscapePressed(panel.days)
    panel.days.scripts.OnEditFocusLost(panel.days)
    assert(GuildWelcomeForeverDB.guildManagement["9989"][choice.field] == choice.previous
        and panel.days:GetText() == tostring(choice.previous), "Escape discards the edited roster threshold")
end

clubId, members = 9908, { self, member, newcomer }
member.guildRank, member.guildRankOrder = "Участник", 3
panel.search:SetText(member.name)
panel.search.scripts.OnTextChanged()
emit("PLAYER_GUILD_UPDATE")
local recencyProfile = GuildWelcomeForeverDB.guildManagement["9908"]
recencyProfile.members[member.guid].seen = now - 5 * 86400
recencyProfile.rules[member.guildRank] = { tenure = 1, recent = 365 }
offline = true
member.lastOnlineYear, member.lastOnlineMonth, member.lastOnlineDay, member.lastOnlineHour = 1, 9, 0, 0
emit("GUILD_ROSTER_UPDATE")
click(panel.filters[5])
assert(not rowFor(panel, member.name), "the one-year lower estimate cannot prove login within 365 days")

member.lastOnlineYear, member.lastOnlineMonth = 0, 1
recencyProfile.rules[member.guildRank].recent = 30
emit("GUILD_ROSTER_UPDATE")
assert(not rowFor(panel, member.name), "the lower estimate for a month cannot prove login within 30 days")
recencyProfile.rules[member.guildRank].recent = 65
emit("GUILD_ROSTER_UPDATE")
assert(rowFor(panel, member.name), "the entire month bucket fits inside 65 days")
click(panel.filters[3])
assert(rowFor(panel, member.name), "inactivity uses the lower estimate")

clubId, members = 9910, { self }
for index = 2, 451 do
    members[index] = {
        isSelf = false, guid = ("Player-1-%08x"):format(index + 1000), name = ("Member %03d"):format(index),
        guildRank = "Участник", guildRankOrder = 3, presence = Enum.ClubMemberPresence.Offline, lastOnlineDay = 8,
    }
end
members[451].lastOnlineDay = secret
emit("PLAYER_GUILD_UPDATE")
panel.search:SetText("")
panel.search.scripts.OnTextChanged()
click(panel.filters[1])
do
    local getInfo = C_Club.GetClubInfo
    C_Club.GetClubInfo = function() return { memberCount = #members + 1 } end
    members[2].lastOnlineDay, members[3].lastOnlineDay = 1, 0
    members[3].lastOnlineHour = 23
    emit("GUILD_ROSTER_UPDATE")
    click(panel.filters[3])
    editThreshold(panel.days, "1")
    assert(panel.inactiveTab:GetText() == "Неактивные (448)", "show known activity even with a partial roster")
    assert(panel.count.text:find("1–8 / 448", 1, true))
    local button = panel.rows[1].remove
    assert(not button.enabled)
    button.scripts.OnMouseDown(button, "LeftButton")
    button.scripts.PreClick(button, "LeftButton", false)
    assert(not button.attributes.macrotext, "a partial roster must stay read-only")
    members[2].lastOnlineDay, members[3].lastOnlineDay, members[3].lastOnlineHour = 8, 8, nil
    C_Club.GetClubInfo = getInfo
    emit("GUILD_ROSTER_UPDATE")
    editThreshold(panel.days, "7")
    click(panel.filters[1])
end
local permissionReads = 0
C_GuildInfo.CanGuildRemove = function() permissionReads = permissionReads + 1 return true end
click(panel.filters[3])
assert(panel.count.text:find("1–8 / 449", 1, true), "a large roster cannot treat unreadable activity as inactivity")
assert(permissionReads == 1, "rendering a large roster must not repeat an identical guild-wide permission read")
local largeRosterRemove = panel.rows[1].remove
assert(largeRosterRemove.enabled)
C_GuildInfo.CanGuildRemove = function() permissionReads = permissionReads + 1 return false end
largeRosterRemove.scripts.OnMouseDown(largeRosterRemove, "LeftButton")
largeRosterRemove.scripts.PreClick(largeRosterRemove, "LeftButton", false)
assert(permissionReads == 2 and not largeRosterRemove.attributes.macrotext,
    "a secure click must recheck permission after a cached render")
C_GuildInfo.CanGuildRemove = nil

UIParent.GetWidth = function() return 1000 end
UIParent.GetHeight = function() return 440 end
emit("DISPLAY_SIZE_CHANGED")
local fixedAnchor, fixedScale = panel.point, panel.scale
click(panel.tabs.journal)
assert(GuildRecruiterForeverActivity.parent == panel and panel.point == fixedAnchor and panel.scale == fixedScale,
    "the journal uses the same window and stable scale as the roster")
assert(not panel.rosterView.shown and not largeRosterRemove:IsVisible())

do
    advance(30)
    clubId, members = 9911, { self, member, newcomer }
    log = {}
    for index = 1, 50 do
        local actor = index <= 25 and self.name or (index <= 47 and member.name
            or (index <= 49 and newcomer.name or "Fourth Recruiter"))
        log[index] = { "invite", actor, "Recruit " .. index, nil, 0, 0, 0, 1 }
    end
    log[2] = { "invite", self.name, "Recruit 1", nil, 0, 0, 0, 1 }
    emit("PLAYER_GUILD_UPDATE")
    advance(30)
    click(panel.tabs.journal)
    local activity = GuildRecruiterForeverActivity
    emit("GUILD_EVENT_LOG_UPDATE")
    click(activity.invitesTab)
    for index, expected in ipairs({ "25", "22", "2", "1" }) do
        assert(activity.entries[index].columns[2].text == expected)
        assert(activity.entries[index].columns[3].text == "0")
    end
    assert(activity.summary.text:find("записей получено: 50", 1, true))
    local requests = logRequests
    click(panel.refresh)
    click(panel.refresh)
    assert(logRequests == requests, "refresh must respect the journal cooldown")
    advance(3)
    assert(logRequests == requests + 1, "refresh during cooldown must request one new snapshot")
    log[50] = { "remove", self.name, "Removed Recruit", nil, 0, 0, 0, 0 }
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(activity.entries[1].columns[2].text == "25")
    assert(activity.entries[1].columns[3].text == "1")

    requests = logRequests
    click(panel.refresh)
    combat = true
    advance(3)
    assert(logRequests == requests, "a deferred journal refresh must not query in combat")
    combat = false
    emit("PLAYER_REGEN_ENABLED")
    assert(logRequests == requests + 1, "a pending user refresh must resume after combat despite prior cached rows")
    emit("GUILD_EVENT_LOG_UPDATE")

    advance(3)
    click(panel.refresh)
    log = {
        { "invite", self.name, secret, nil, 0, 0, 0, 1 },
        { "join", newcomer.name, nil, nil, 0, 0, 0, secret },
    }
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(activity.entries[1].columns[2].text == "1", "a clean actor still contributes to the invitations count")
    assert(activity.summary.text:find("записей получено: 2", 1, true))
    assert(activity.summary.text:find("часть данных недоступна", 1, true),
        "unavailable targets or dates must mark the journal as partial")

    advance(3)
    requests = logRequests
    click(panel.refresh)
    combat = true
    click(panel.refresh)
    combat = false
    emit("PLAYER_REGEN_ENABLED")
    assert(logRequests == requests + 1, "the in-flight request owns the untagged response window")
    advance(20)
    assert(logRequests == requests + 1, "an unresolved refresh cannot start before the response window closes")
    advance(1)
    assert(logRequests == requests + 2, "the second refresh gets a bounded retry when the first request never replies")
    advance(25)
    assert(logRequests == requests + 2, "a single repeat request must not become periodic polling")

    click(panel.refresh)
    click(panel.refresh)
    assert(logRequests == requests + 3)
    emit("GUILD_EVENT_LOG_UPDATE")
    advance(25)
    assert(logRequests == requests + 3, "a readable in-flight response coalesces the second user refresh")
end

do
    clubId, locked, combat, offline, members = 1401, false, false, true, { self, member, unreadable, newcomer }
    self.classID, member.classID, unreadable.classID, newcomer.classID = 3, 3, secret, 8
    self.level, member.level, unreadable.level, newcomer.level = 60, 58, secret, 28
    self.presence, newcomer.presence = Enum.ClubMemberPresence.Online, Enum.ClubMemberPresence.Away
    unreadable.presence = Enum.ClubMemberPresence.OnlineMobile
    C_CreatureInfo = {
        GetClassInfo = function(id)
            return ({
                [3] = { className = "Охотник", classFile = "HUNTER" },
                [8] = { className = "Маг", classFile = "MAGE" },
            })[id]
        end,
    }
    CLASS_ICON_TCOORDS = { HUNTER = { 0, 0.25, 0.25, 0.5 }, MAGE = { 0.25, 0.5, 0, 0.25 } }
    C_Texture = { GetAtlasInfo = function(atlas) if atlas == "classicon-mage" then return {} end end }
    addon.OpenGuildManagement()
    click(panel.filters[1])
    member.zone, member.race = "Стальгорн", 1
    member.profession1Name, member.profession1Rank, member.officerNote = "Инженерное дело", 230, "До вторника"
    member.profession2Name, member.achievementPoints = secret, 400
    C_CreatureInfo.GetRaceInfo = function() return { raceName = "Человек" } end
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    local recruit = assert(rowFor(panel, member.name))
    local top, height = panel.point, panel.height
    assert(recruit.level.text == "58" and recruit.class.text == "Охотник" and recruit.icon.shown)
    local restricted = assert(rowFor(panel, "Имя недоступно"))
    assert(restricted.level.text == "—" and restricted.class.text == "—" and not restricted.icon.shown)
    recruit.scripts.OnEnter(recruit)
    local details = table.concat(tooltip.tooltipLines, "\n")
    for _, line in ipairs({ "Ур. 58 · Охотник · Человек", "Стальгорн", "Инженерное дело (230)", "До вторника", "400" }) do
        assert(details:find(line, 1, true), line)
    end
    click(recruit)
    assert(panel.height == height and panel.point == top, "selection should not add space below the roster")
    assert(panel.tabs.statistics.text == "Статистика гильдии")
    click(panel.tabs.statistics)
    local stats = assert(GuildRecruiterForeverClasses)
    assert(stats:IsShown() and not tooltip.shown and panel.point == top and not recruit.remove:IsVisible())
    member.zone, member.race, member.profession1Name, member.profession1Rank = nil, nil, nil, nil
    member.officerNote, member.profession2Name, member.achievementPoints = nil, nil, nil
    assert(stats.parent == panel and panel.subtitle.text:find(GetGuildInfo("player"), 1, true) and stats.summary.text == "")
    assert(stats.metrics[1].value.text == "4" and stats.metrics[2].value.text == "2")
    assert(stats.metrics[3].value.text == "≥ 1")
    assert(stats.metrics[4].value.text == "48.7" and stats.metrics[4].note.text == "По доступным данным")
    local hunter, mage, unknown = unpack(stats.entries)
    assert(hunter.className.fontSize == 16 and hunter.total.fontSize == 16)
    assert(stats.rangeSummary.width >= stats.classChart.width - 5 and stats.metrics[1].value.fontSize == 30)
    assert(hunter.className.text == "Охотник" and hunter.total.text == "2" and hunter.online.text == "1")
    assert(hunter.percent.text == "50.0%" and hunter.icon.shown and hunter.icon.coords[2] == 0.25)
    assert(hunter.icon.texture == "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes",
        "fallback class icons use a valid texture path")
    assert(mage.className.text == "Маг" and mage.percent.text == "25.0%" and mage.online.text == "1"
        and mage.icon.atlas == "classicon-mage")
    assert(unknown.className.text == "Неизвестно" and unknown.total.text == "1" and not unknown.icon.shown)
    local cap, experienced = unpack(stats.levelEntries)
    assert(cap.className.text == "60" and cap.total.text == "1" and cap.online.text == "1"
        and not cap.percent.shown and cap.bar.height > 0 and cap.bar.shown)
    assert(experienced.className.text == "50–59" and experienced.total.text == "1" and experienced.online.text == "0")
    assert(#stats.levelEntries == 6 and not stats.levelPercent.shown)
    assert(addon.Localization.Set("enUS"))
    assert(hunter.className.text == "Hunter" and mage.className.text == "Mage",
        "class labels follow the addon language instead of the native API returned names")
    assert(addon.Localization.Set("ruRU"))
    unreadable.level = 1
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(stats.metrics[3].value.text == "1" and stats.metrics[4].note.text == "")
    assert(cap.percent.shown and cap.percent.text == "25.0%" and stats.levelPercent.shown)
    unreadable.level = secret
    emit("CLUB_MEMBER_UPDATED", clubId, 3)

    local getWidth, getHeight = UIParent.GetWidth, UIParent.GetHeight
    UIParent.GetWidth, UIParent.GetHeight = function() return 480 end, function() return 800 end
    emit("UI_SCALE_CHANGED")
    assert(panel.scale == (480 - 24) / panel.width)
    UIParent.GetWidth = function() return 1280 end
    emit("DISPLAY_SIZE_CHANGED")
    assert(panel.scale == 1)
    UIParent.GetWidth, UIParent.GetHeight = getWidth, getHeight

    click(hunter)
    assert(not stats:IsShown() and panel.classFilter:IsShown())
    assert(rowFor(panel, self.name) and rowFor(panel, member.name) and not rowFor(panel, newcomer.name))
    assert(panel.rows[1].member.name == self.name, "online hunters are listed first")
    click(panel.classFilter)
    assert(not panel.classFilter:IsShown() and rowFor(panel, newcomer.name))

    local getClubInfo = C_Club.GetClubInfo
    C_Club.GetClubInfo = function() return { memberCount = 5 } end
    click(panel.tabs.statistics)
    assert(stats.summary.text == "Загружено: 4 / 5")
    assert(stats.metrics[1].value.text == "5" and stats.metrics[2].value.text == "≥ 2")
    assert(panel.subtitle.text:find("Онлайн: ≥ 2", 1, true), "the roster also reports partial online counts as a lower bound")
    assert(hunter.percent.text == "—" and cap.percent.text == "—",
        "no unproven composition shares are displayed for partial rosters")
    assert(hunter.bar.shown and hunter.bar.width == hunter.barWidth and cap.bar.shown,
        "partial rosters retain the observed bar shape")
    offline = false
    dispatch("CLUB_MEMBER_PRESENCE_UPDATED", clubId, 2)
    advance(0.25)
    assert(hunter.online.text == "2" and stats.summary.text == "Загружено: 4 / 5")
    assert(stats.metrics[2].value.text == "≥ 3" and stats.levelEntries[1] == cap)
    member.level = 60
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    assert(cap.total.text == "2" and stats.metrics[3].value.text == "≥ 2")
    assert(stats.metrics[4].value.text == "49.3", "level changes refresh the average even for a partial roster")
    C_Club.GetClubInfo = function() return { memberCount = 3 } end
    click(panel.tabs.roster)
    emit("GUILD_ROSTER_UPDATE")
    assert(panel.subtitle.text:find("Загружено участников: 4", 1, true)
        and panel.count.text:find("Загружено участников: 4", 1, true),
        "a stale native count cannot turn the loaded member count into an exact guild total")
    assert(not rowFor(panel, member.name).remove.enabled, "a count mismatch must still disable secure roster actions")
    click(panel.tabs.statistics)
    assert(hunter.percent.text == "—" and hunter.bar.shown and stats.metrics[1].value.text == "4",
        "a stale count cannot produce an exact composition percentage")
    C_Club.GetClubInfo = function() return { memberCount = secret } end
    click(panel.tabs.statistics)
    assert(hunter.percent.text == "—" and hunter.bar.shown)
    locked = true
    click(panel.tabs.statistics)
    assert(stats.summary.text == "Ждём состав гильдии…" and not hunter.shown and not stats.levelChart.shown)
    assert(stats.metrics[1].value.text == "—" and stats.metrics[3].value.text == "—")
    assert(stats.metrics[4].value.text == "—" and stats.metrics[4].note.text == "")
    C_Club.GetClubInfo = getClubInfo
    C_Texture = nil
end

do
    clubId, locked, combat, offline = 1454, false, false, true
    self.classID, self.level, member.classID, member.level = 3, 60, 3, 20
    newcomer.classID, newcomer.level, unreadable.classID, unreadable.level = 8, 10, 8, 1
    members = { self, member, newcomer, unreadable }
    assert(addon.OpenGuildManagement())
    click(panel.tabs.statistics)
    local stats = GuildRecruiterForeverClasses
    local range = assert(stats.levelRange)
    local first, second = unpack(stats.entries)
    local activity = assert(stats.activityPeriod)
    local previousDay, previousHour, previousYear, previousMonth =
        member.lastOnlineDay, member.lastOnlineHour, member.lastOnlineYear, member.lastOnlineMonth
    local previousPresence = newcomer.presence
    newcomer.presence = Enum.ClubMemberPresence.Online
    member.lastOnlineYear, member.lastOnlineMonth, member.lastOnlineDay, member.lastOnlineHour = 0, 0, 1, 0
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    assert(activity.days == 7 and not activity.presets[7]:IsEnabled())
    click(activity.presets[1])
    assert(activity.counts[1].value.text == "2" and activity.counts[2].value.text == "1"
        and activity.counts[3].value.text == "1")
    member.lastOnlineHour = 24
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    assert(activity.counts[2].value.text == "1", "one day and 24 hours must not fall into unknown activity")
    click(activity.presets[2])
    assert(activity.counts[2].value.text == "1", "day carry remains inactive at exactly two days")
    member.lastOnlineHour = 0
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    click(activity.presets[1])
    assert(activity.counts[1].share.text == "50.0%" and activity.counts[2].share.text == "25.0%"
        and activity.counts[3].share.text == "25.0%")
    assert(activity.segments[1].width + activity.segments[2].width + activity.segments[3].width == activity.width)
    click(activity.counts[2])
    assert(panel.rosterView:IsShown() and panel.activityChip:GetText() == "Неактивны 1 дн. ×")
    assert(rowFor(panel, member.name) and not rowFor(panel, newcomer.name) and not rowFor(panel, self.name),
        "activity inspection uses the selected one-day period instead of the roster's seven-day removal policy")
    assert(GuildWelcomeForeverDB.guildManagement[tostring(clubId)].inactiveDays == 7)
    local remove = assert(rowFor(panel, member.name).remove)
    remove.scripts.OnMouseDown(remove, "LeftButton")
    member.lastOnlineDay = 0
    remove.scripts.PreClick(remove, "LeftButton", false)
    assert(not remove.attributes.macrotext, "a member no longer in the clicked cohort cannot be affected from its old row")
    member.lastOnlineDay = 1
    click(panel.activityChip)
    assert(rowFor(panel, newcomer.name))
    click(panel.tabs.statistics)
    click(activity.counts[1])
    assert(rowFor(panel, newcomer.name) and rowFor(panel, self.name) and not rowFor(panel, member.name))
    local getClubInfo = C_Club.GetClubInfo
    C_Club.GetClubInfo = function() return { memberCount = #members + 2 } end
    click(panel.tabs.statistics)
    assert(activity.counts[3].value.text == "3")
    click(activity.counts[3])
    local visible = 0
    for _, row in ipairs(panel.rows) do
        if row:IsShown() then
            visible = visible + 1
            assert(row.member.nativeGuid == unreadable.guid and not row.remove.enabled)
        end
    end
    assert(visible == 1 and panel.filterHint.text == "Не загружено: 2",
        "partial roster totals account for the difference between the unknown count and the rows available to inspect")
    C_Club.GetClubInfo = getClubInfo
    click(panel.activityChip)
    click(panel.tabs.statistics)
    click(activity.presets[2])
    assert(activity.counts[1].value.text == "3" and activity.counts[2].value.text == "0")
    assert(not activity.segments[2]:IsShown() and activity.segments[3]:IsShown())
    activity.edit:SetText("015")
    activity.edit.scripts.OnEditFocusLost(activity.edit)
    assert(activity.days == 15 and activity.edit.text == "15" and activity.presets[2]:IsEnabled())
    for _, value in ipairs({ "0", "1e2", "-1", "1.0", "", "3650", "0xA" }) do
        activity.edit:SetText(value)
        activity.edit.scripts.OnEditFocusLost(activity.edit)
        assert(activity.days == 15 and activity.edit.text == "15", "invalid activity period: " .. value)
    end
    activity.edit.GetText = function() error("unavailable activity text") end
    activity.edit.scripts.OnEditFocusLost(activity.edit)
    activity.edit.GetText = nil
    assert(activity.days == 15 and activity.edit.text == "15")
    activity.edit:SetText("366")
    activity.edit.scripts.OnEditFocusLost(activity.edit)
    assert(activity.days == 15 and activity.edit.text == "15")
    member.lastOnlineDay = 0
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    click(activity.presets[1])
    assert(activity.counts[1].value.text == "3", "a reported zero age means within the past hour")
    member.lastOnlineMonth, member.lastOnlineDay = 1, 10
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    click(activity.presets[30])
    assert(activity.counts[1].value.text == "2" and activity.counts[2].value.text == "1"
        and activity.counts[3].value.text == "1", "month and day components both count toward inactivity")
    combat = true
    emit("PLAYER_REGEN_DISABLED")
    assert(not first:IsEnabled(), "class rows cannot open the roster while the management window is protected")
    combat = false
    emit("PLAYER_REGEN_ENABLED")
    assert(first:IsEnabled())
    member.lastOnlineDay, member.lastOnlineHour, member.lastOnlineYear, member.lastOnlineMonth =
        previousDay, previousHour, previousYear, previousMonth
    newcomer.presence = previousPresence
    emit("CLUB_MEMBER_UPDATED", clubId, 2)
    local previousCursor, previousMouse = GetCursorPosition, IsMouseButtonDown
    local x, y, down
    range.GetLeft = function() return 100 end
    range.GetBottom = function() return 200 end
    range.scale = 0.5
    GetCursorPosition = function() return x, y end
    IsMouseButtonDown = function(button)
        assert(button == "LeftButton")
        return down
    end
    local function cursor(level, above)
        x = (108 + range.trackWidth * (level - 1) / 59) * range.scale
        y = (above and 220 or 208) * range.scale
    end
    local function drag(firstLevel, lastLevel, above)
        cursor(firstLevel, above)
        down = true
        range.scripts.OnMouseDown(range, "LeftButton")
        cursor(lastLevel, above)
        range.scripts.OnUpdate()
    end
    local function release()
        down = false
        range.scripts.OnMouseUp(range, "LeftButton")
        assert(not range.scripts.OnUpdate)
    end

    do
        click(stats.levelEntries[1])
        local levels = {}
        for i, row in ipairs(members) do levels[i], row.level = row.level, secret end
        emit("GUILD_ROSTER_UPDATE")
        assert(stats.emptyClasses:IsShown() and stats.resetLevels:IsShown(), "a narrowed range can be reset if all levels become unknown")
        click(stats.resetLevels)
        assert(first.total.text == "2" and second.total.text == "2")
        for i, row in ipairs(members) do row.level = levels[i] end
        emit("GUILD_ROSTER_UPDATE")
    end

    local height, rosterRequests = stats.height, requests
    assert(range.value.text == "1–60" and stats.rangeSummary.text == "")
    local band = stats.levelEntries[5]
    click(band)
    assert(range.value.text == "20–29" and band.selected:IsShown() and stats.resetLevels:IsShown())
    assert(first.total.text == "1" and not second.shown and requests == rosterRequests)
    click(band)
    assert(range.value.text == "1–60" and not band.selected:IsShown() and not stats.resetLevels:IsShown())
    click(stats.levelEntries[1])
    assert(range.value.text == "60–60" and stats.levelEntries[1].selected:IsShown())
    click(stats.resetLevels)
    assert(range.value.text == "1–60" and not stats.levelEntries[1].selected:IsShown())
    drag(1, 20, true)
    assert(range.value.text == "20–60" and first.total.text == "2" and first.percent.text == "100.0%")
    assert(first.online.text == "1" and not second.shown and requests == rosterRequests)
    assert(stats.rangeSummary.text == "В диапазоне: 2 · Онлайн: 1 · 50.0% состава")
    assert(addon.Localization.Set("enUS"))
    assert(stats.rangeSummary.text == "In range: 2 · Online: 1 · 50.0% of roster")
    assert(addon.Localization.Set("ruRU"))
    unreadable.level = secret
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(stats.rangeSummary.text == "В диапазоне: 2 · Онлайн: ≥ 1",
        "unknown levels remove the share of the full guild")
    unreadable.level = 1
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(stats.metrics[1].value.text == "4" and stats.levelEntries[1].total.text == "1" and stats.height == height)
    cursor(60, true)
    range.scripts.OnUpdate()
    assert(range.value.text == "60–60" and first.total.text == "1")
    assert(stats.rangeSummary.text == "В диапазоне: 1 · Онлайн: 1 · 25.0% состава")
    release()

    click(first)
    assert(panel.classFilter.text:find("60–60", 1, true) and rowFor(panel, self.name) and not rowFor(panel, member.name))
    click(panel.classFilter)
    assert(rowFor(panel, member.name))
    click(panel.tabs.statistics)
    assert(range.value.text == "60–60")
    click(stats.levelEntries[5])
    click(first)
    local remove = assert(rowFor(panel, member.name).remove)
    assert(remove:IsEnabled())
    remove.scripts.OnMouseDown(remove, "LeftButton")
    member.level = 30
    remove.scripts.PreClick(remove, "LeftButton", false)
    assert(not remove.attributes.macrotext, "a member outside the selected class level range cannot be affected from its old row")
    member.level = 20
    click(panel.classFilter)
    click(panel.tabs.statistics)
    click(stats.levelEntries[1])
    drag(60, 10, true)
    release()
    drag(60, 20, false)
    assert(range.value.text == "10–20" and first.total.text == "1" and second.total.text == "1")
    assert(first.percent.text == "50.0%" and second.percent.text == "50.0%")
    down = false
    range.scripts.OnUpdate()
    assert(not range.dragging and not range.scripts.OnUpdate)

    drag(10, 11, true)
    release()
    drag(20, 19, false)
    assert(range.value.text == "11–19" and stats.emptyClasses.shown and not first.shown)
    assert(stats.rangeSummary.text == "В диапазоне: 0 · Онлайн: 0 · 0.0% состава")
    release()
    drag(11, 1, true)
    release()
    drag(19, 60, false)
    release()
    assert(range.value.text == "1–60" and not stats.emptyClasses.shown and first.shown and second.shown)

    local clear = panel.days.ClearFocus
    panel.days.ClearFocus = function(self)
        self.ClearFocus = clear
        clear(self)
        drag(1, 20, true)
        release()
    end
    click(first)
    assert(range.value.text == "20–60" and stats:IsShown() and not panel.classFilter:IsShown(),
        "a new range invalidates a class click from the previous range")
    drag(20, 1, true)
    release()

    local position = GetCursorPosition
    GetCursorPosition = function() error("cursor coordinates temporarily unavailable") end
    range.scripts.OnMouseDown(range, "LeftButton")
    assert(not range.dragging and not range.scripts.OnUpdate)
    GetCursorPosition = position

    cursor(1, true)
    down = true
    range.scripts.OnMouseDown(range, "LeftButton")
    cursor(12, true)
    GetCursorPosition = function()
        -- Native child OnHide also fires when the dashboard closes.
        stats:Hide()
        range.scripts.OnHide()
        return position()
    end
    range.scripts.OnMouseUp(range, "LeftButton")
    assert(range.value.text == "1–60" and not range.dragging and not range.scripts.OnUpdate,
        "a hidden slider cannot apply the abandoned drag position")
    range.scale = nil
    GetCursorPosition, IsMouseButtonDown = previousCursor, previousMouse
end

do
    clubId, locked, combat, offline = 1450, false, false, true
    self.classID, self.level, member.classID, member.level = 3, 40, 3, 50
    local originalGuid = member.guid
    member.guid = "Player-1-0000000a"
    local duplicate = { guid = "Player-1-0000000A", name = "Псевдоним со спорными данными", classID = 6, level = secret,
        presence = Enum.ClubMemberPresence.Offline, isSelf = false }
    members = { self, member, duplicate }
    addon.OpenGuildManagement()
    click(panel.tabs.statistics)
    local stats = GuildRecruiterForeverClasses
    assert(stats.entries[1].classID == 3 and stats.entries[1].total.text == "2",
        "an unsupported alias cannot erase readable class evidence")
    assert(stats.metrics[4].value.text == "45.0" and stats.metrics[3].value.text == "—")
    duplicate.classID, duplicate.level, duplicate.presence = 8, 60, Enum.ClubMemberPresence.Online
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    local unknown = stats.entries[2]
    assert(stats.entries[1].total.text == "1" and unknown.classID == 0 and unknown.total.text == "1")
    assert(stats.levelEntries[3].total.text == "1" and stats.metrics[4].value.text == "40.0")
    assert(stats.metrics[1].value.text == "3" and stats.metrics[2].value.text == "≥ 1")
    click(unknown)
    assert(rowFor(panel, member.name) and not rowFor(panel, self.name) and not rowFor(panel, duplicate.name),
        "clicking the unknown group uses aggregate identity without duplicates")
    assert(not rowFor(panel, member.name).remove.enabled, "the incomplete roster remains unactionable")
    assert(GuildWelcomeForeverDB.guildManagement["1450"].members[member.guid],
        "deduplicating observations preserves the original roster GUID for storage")
    assert(rowFor(panel, member.name).activity.text == "—", "conflicting presence cannot show a stale offline time")
    click(panel.filters[3])
    assert(not rowFor(panel, member.name), "conflicting presence is not evidence of inactivity")
    duplicate.presence, duplicate.lastOnlineDay = Enum.ClubMemberPresence.Offline, 1
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(not rowFor(panel, member.name), "conflicting offline intervals cannot qualify a member as inactive")
    duplicate.lastOnlineDay = nil
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(rowFor(panel, member.name), "an alias without activity must not erase known inactivity")
    duplicate.presence = Enum.ClubMemberPresence.OnlineMobile
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(not rowFor(panel, member.name), "a mobile alias conflicts with stale offline evidence")
    members = { self, duplicate, member }
    emit("CLUB_MEMBER_UPDATED", clubId, 3)
    assert(not rowFor(panel, duplicate.name), "a stale alias cannot override mobile presence")
    members = { self, member, duplicate }
    click(panel.filters[1])
    member.guid = originalGuid
end

do
    clubId, locked, combat, members = 1453, false, false, { self, unreadable }
    local selfPresence, otherPresence = self.presence, unreadable.presence
    self.presence, unreadable.presence = nil, secret
    assert(addon.OpenGuildManagement())
    click(panel.tabs.statistics)
    local stats = GuildRecruiterForeverClasses
    assert(panel.subtitle.text:find("Онлайн: —", 1, true) and stats.metrics[2].value.text == "—",
        "a complete roster with unknown presence does not claim that nobody is online")
    self.presence, unreadable.presence = selfPresence, otherPresence
end

do
    locked, clubId, members, self.classID = false, 1451, { self }, 4
    local stats = GuildRecruiterForeverClasses
    local getClass, reads = C_CreatureInfo.GetClassInfo, 0
    C_CreatureInfo.GetClassInfo = function(id)
        if id ~= 4 then return getClass(id) end
        reads = reads + 1
        if reads == 2 then
            clubId, self.classID = 1452, 8
            emit("PLAYER_GUILD_UPDATE")
        end
    end
    click(panel.tabs.statistics)
    local entry = stats.entries[1]
    assert(entry:IsShown())
    C_CreatureInfo.GetClassInfo = getClass
    click(entry)
    assert(not stats:IsShown() and panel.classFilter:IsShown(),
        "the visible class row must remain actionable when class metadata is not hydrated")
    assert(reads == 1, "an unhydrated class is read only once per breakdown render")
end

do
    click(panel.tabs.statistics)
    local stats = GuildRecruiterForeverClasses
    assert(panel:IsShown() and stats:IsShown())
    combat = true
    assert(not addon.HideGuildManagement())
    assert(panel:IsShown() and stats:IsShown(), "a blocked transition keeps the current windows open")
    local close = assert(panel.close)
    assert(close.template:find("SecureHandlerClickTemplate", 1, true))
    assert(panel.template:find("SecureHandlerStateTemplate", 1, true))
    assert(not close.scripts.OnClick and close:GetFrameRef("window") == panel)
    local clickSnippet = assert(loadstring(assert(close.attributes._onclick)))
    setfenv(clickSnippet, { self = close })
    for _, page in ipairs({ "statistics", "journal", "roster" }) do
        combat = false
        click(panel.tabs[page])
        assert(panel:IsShown())
        combat = true
        driveVisibility()
        clickSnippet()
        assert(not panel:IsShown() and not stats:IsShown() and not GuildRecruiterForeverActivity:IsShown(),
            "the secure close click hides guild management in combat on the " .. page .. " page")
        for _, row in ipairs(panel.rows) do
            for _, control in ipairs(row.controls) do
                assert(not control:IsVisible(), "closing never reveals a protected action")
            end
        end
        combat = false
        driveVisibility()
        assert(addon.OpenGuildManagement() and panel:IsShown(), "closing in combat allows reopening after combat")
    end
    click(panel.tabs.statistics)
    local hide = panel.Hide
    panel.Hide = function() end
    assert(not addon.HideGuildManagement() and panel:IsShown(), "the transition requires a successful hide")
    panel.Hide = hide
    assert(addon.HideGuildManagement())
    assert(not panel:IsShown() and not stats:IsShown(), "leaving guild management closes its dashboard")
    assert(addon.HideGuildManagement())
    local show, otherWindowClosed = panel.Show, false
    panel.Show = function() error("guild management failed to open") end
    addon.HideWelcome = function() otherWindowClosed = true end
    assert(not pcall(addon.OpenGuildManagement) and not otherWindowClosed)
    panel.Show, addon.HideWelcome = show, nil
end

do
    locked, combat, clubId, members = false, false, 19821, { self, member, newcomer }
    assert(addon.OpenGuildManagement())
    click(panel.filters[1])
    panel.search:SetText("")
    panel.search.scripts.OnTextChanged()
    local original, replacement = rowFor(panel, member.name), rowFor(panel, newcomer.name)
    assert(original and replacement)
    click(original)
    local read = C_Club.GetGuildClubId
    C_Club.GetGuildClubId = function()
        C_Club.GetGuildClubId = read
        click(replacement)
        return read()
    end
    click(panel.protection)
    local stored = GuildWelcomeForeverDB.guildManagement["19821"].members
    assert(not stored[member.guid].protected and not stored[newcomer.guid].protected,
        "selection changes during a protection click must not affect either member")
    click(panel.protection)
    assert(stored[newcomer.guid].protected and not stored[member.guid].protected,
        "a new protection click still affects the current selection")
end

do
    clubId = 19823
    newcomer.guildRankOrder = 4
    local getCount, check = GuildControlGetNumRanks, C_GuildInfo.IsGuildRankAssignmentAllowed
    GuildControlGetNumRanks = function() return nil end
    C_GuildInfo.IsGuildRankAssignmentAllowed = nil
    assert(addon.OpenGuildManagement())
    local missing = assert(rowFor(panel, newcomer.name)).demote
    missing.scripts.OnMouseDown(missing, "LeftButton")
    missing.scripts.PreClick(missing, "LeftButton", false)
    assert(not missing.attributes.macrotext, "an unknown adjacent rank cannot arm a secure action")
    local observed = assert(rowFor(panel, member.name)).demote
    observed.scripts.OnMouseDown(observed, "LeftButton")
    observed.scripts.PreClick(observed, "LeftButton", false)
    assert(observed.attributes.macrotext, "an adjacent rank observed in the roster still supports the existing action")
    GuildControlGetNumRanks, C_GuildInfo.IsGuildRankAssignmentAllowed = getCount, check
end

do
    clubId = 19824
    local originalGuid = member.guid
    member.guid = "Player-1-000000ab"
    members = { self, member }
    assert(addon.OpenGuildManagement())
    click(assert(rowFor(panel, member.name)))
    click(panel.protection)
    local stored = GuildWelcomeForeverDB.guildManagement["19824"].members
    local saved = assert(stored[member.guid])
    assert(saved.protected)
    local firstSeen = saved.seen
    now = now + 86400
    member.guid = "Player-1-000000AB"
    emit("GUILD_ROSTER_UPDATE")
    local current = assert(rowFor(panel, member.name))
    assert(stored["Player-1-000000ab"] == saved and saved.seen == firstSeen and not current.remove.enabled,
        "letter-case changes must preserve protection and tenure under the original stored GUID")
    stored[member.guid] = { seen = now }
    emit("GUILD_ROSTER_UPDATE")
    assert(stored[member.guid] == nil and saved.protected and not current.remove.enabled,
        "a legacy unprotected alias cannot override an existing protected record")
    click(current)
    click(panel.protection)
    local check = C_GuildInfo.IsGuildRankAssignmentAllowed
    local checkedGuid
    C_GuildInfo.IsGuildRankAssignmentAllowed = function(guid)
        checkedGuid = guid
        return true
    end
    local promote = current.promote
    promote.scripts.OnMouseDown(promote, "LeftButton")
    promote.scripts.PreClick(promote, "LeftButton", false)
    assert(promote.attributes.macrotext and checkedGuid == member.guid, "rank checks must use the current native spelling")
    C_GuildInfo.IsGuildRankAssignmentAllowed = check
    member.guid = originalGuid
end

do
    local originalGuid = member.guid
    local day = 86400
    now = now + 35 * day
    member.guid = "Player-1-000000ab"
    members = { self, member }
    for index, explicitRejoin in ipairs({ false, true }) do
        clubId = 19845 + index
        local oldSeen, recentSeen = now - 30 * day, now - 2 * day
        local protected = { seen = recentSeen, protected = true, joined = explicitRejoin and recentSeen or nil }
        local saved = { ["Player-1-000000AB"] = { seen = oldSeen }, [member.guid] = protected }
        GuildWelcomeForeverDB.guildManagement[tostring(clubId)] = { members = saved }
        assert(addon.OpenGuildManagement())
        assert(saved[member.guid] == protected and protected.protected and not saved["Player-1-000000AB"])
        assert(protected.seen == (explicitRejoin and recentSeen or oldSeen),
            "preserve compatible observed tenure without crossing a confirmed rejoin")
        assert(protected.joined == (explicitRejoin and recentSeen or nil))
    end
    member.guid = originalGuid
end

do
    clubId = 19848
    local originalGuid = member.guid
    member.guid = "Player-1-000000ab"
    local unobserved = "Player-1-000000cc"
    local saved = {
        ["Player-1-000000AB"] = { seen = now - 86400, protected = true },
        [member.guid] = { seen = now, protected = true },
        [unobserved] = { seen = now - 86400, protected = true },
    }
    GuildWelcomeForeverDB.guildManagement["19848"] = { members = saved }
    local clubInfo = C_Club.GetClubInfo
    C_Club.GetClubInfo = function() return { memberCount = 3 } end
    assert(addon.OpenGuildManagement())
    local current = assert(rowFor(panel, member.name))
    assert(current.member.protected and not current.remove.enabled)
    click(current)
    click(panel.protection)
    emit("GUILD_ROSTER_UPDATE")
    current = assert(rowFor(panel, member.name))
    assert(not current.member.protected, "a merged alias must not restore protection in a partial roster")
    assert(saved[unobserved] and saved[unobserved].protected, "the partial snapshot must keep unobserved saved records")
    C_Club.GetClubInfo, member.guid = clubInfo, originalGuid
end

do
    clubId, locked, combat, members = 19910, false, false, { self, member }
    assert(addon.OpenGuildManagement())
    click(panel.filters[1])
    local originalHeight = panel.height
    local setHeight = panel.wheelArea.SetHeight
    panel.wheelArea.SetHeight = function(self, height)
        self.SetHeight = setHeight
        setHeight(self, height)
        combat = true
    end
    click(panel.filters[4])
    assert(panel.height == originalHeight, "combat that begins during child sizing must defer the parent resize")
    combat = false
    emit("PLAYER_REGEN_ENABLED")
    assert(panel.height < originalHeight, "the current roster filter must be resized after combat")
end

do
    local day = 86400
    locked, combat, members = false, false, { self, member, newcomer }
    for index, variant in ipairs({
        { since = 30, months = 1, days = 0, keepExact = true },
        { since = 35, months = 1, days = 0 },
        { since = 2, months = 0, days = 1 },
    }) do
        clubId = 19935 + index
        local exact = now - variant.since * day
        local saved = { seen = exact, joined = exact }
        local observed = { seen = now }
        GuildWelcomeForeverDB.guildManagement[tostring(clubId)] = {
            members = { [member.guid] = saved, [newcomer.guid] = observed },
        }
        log = {
            { "join", member.name, nil, nil, 0, variant.months, variant.days, 0 },
            { "join", newcomer.name, nil, nil, 0, variant.months, variant.days, 0 },
        }
        local queries = logRequests
        assert(addon.OpenGuildManagement(nil, "journal"))
        advance(25)
        click(panel.tabs.journal)
        assert(logRequests > queries, "the tenure regression needs a live journal request")
        emit("GUILD_EVENT_LOG_UPDATE")
        local inferred = now - (variant.months * 28 + variant.days) * day
        local earliest = now - (variant.months * 31 + variant.days) * day - 3600
        assert(saved.joined == (variant.keepExact and exact or nil), "a rounded month must not erase a compatible exact join")
        assert(saved.journalJoined == (not variant.keepExact and inferred or nil), "a demonstrably newer membership still updates tenure")
        assert(saved.journalEarliest == (not variant.keepExact and earliest or nil), "store the lower date bound when inferring a rejoin")
        assert(observed.journalJoined == inferred, "an older journal event still seeds an estimated join")
        assert(observed.journalEarliest == earliest, "store the lower date bound on first import as well")
    end
end

do
    clubId, locked, combat, members = 19939, false, false, { self, member }
    local saved = { seen = now }
    GuildWelcomeForeverDB.guildManagement[tostring(clubId)] = { members = { [member.guid] = saved } }
    log = {
        { "join", member.name, nil, nil, 0, 1, 0, 0 },
        { "quit", member.name, nil, nil, 0, 0, 29, 0 },
    }
    local queries = logRequests
    assert(addon.OpenGuildManagement(nil, "journal"))
    advance(25)
    click(panel.tabs.journal)
    assert(logRequests > queries, "the ambiguous date regression needs a live journal request")
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(saved.journalJoined == nil, "an older monthly join cannot outrank the newer quit")
end

do
    local originalGuid = member.guid
    local day = 86400
    locked, combat, members = false, false, { self, member }
    member.guid = "Player-1-000000ab"
    local exact, inferred = now - 30 * day, now - 28 * day
    for index, variant in ipairs({
        { exact = exact },
        { exact = exact, earliest = now - 31 * day },
        { exact = exact, earliest = now - 29 * day, useJournal = true },
        { exact = exact, earliest = inferred + 1 },
        { useJournal = true },
    }) do
        clubId = 19940 + index
        local saved = { seen = now, protected = true, journalJoined = inferred, journalEarliest = variant.earliest }
        local records = { ["Player-1-000000AB"] = { seen = exact, joined = variant.exact }, [member.guid] = saved }
        GuildWelcomeForeverDB.guildManagement[tostring(clubId)] = { members = records }
        assert(addon.OpenGuildManagement())
        assert(records[member.guid] == saved and saved.protected and not records["Player-1-000000AB"])
        assert(saved.joined == (not variant.useJournal and exact or nil), "an exact date wins unless the estimated join is demonstrably newer")
        assert(saved.journalJoined == (variant.useJournal and inferred or nil))
        assert(saved.journalEarliest == (variant.useJournal and variant.earliest or nil))
    end
    member.guid = originalGuid
end

do
    clubId, locked, combat, members = 21103, false, false, { self, member }
    log = { { "join", member.name, nil, nil, 0, 0, 8, 0 } }
    assert(addon.OpenGuildManagement(nil, "journal"))
    local journal = GuildRecruiterForeverActivity
    click(journal.eventsTab)
    advance(25)
    click(panel.tabs.journal)
    emit("GUILD_EVENT_LOG_UPDATE")
    advance(4)
    local attempts, query = 0, QueryGuildEventLog
    QueryGuildEventLog = function()
        attempts = attempts + 1
        if attempts == 1 then error("temporarily unavailable") end
        query()
    end
    click(panel.refresh)
    assert(attempts == 1)
    advance(20)
    assert(attempts == 1, "an uncertain dispatch must preserve the outgoing reply window")
    advance(1)
    assert(attempts == 2, "one authorized refresh can recover after a transient client failure")
    emit("GUILD_EVENT_LOG_UPDATE")
    advance(4)

    attempts = 0
    QueryGuildEventLog = function()
        attempts = attempts + 1
        error("throws after dispatch")
    end
    click(panel.refresh)
    log = { { "quit", member.name, nil, nil, 0, 0, 0, 2 } }
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(journal.entries[1].columns[2].text == "Вышел")
    advance(25)
    assert(attempts == 1, "the reply to a failed call suppresses its retry")

    attempts = 0
    click(panel.refresh)
    click(panel.refresh)
    advance(22)
    assert(attempts == 2, "a persistently failing dispatch receives one retry")
    advance(22)
    emit("GUILD_ROSTER_UPDATE")
    assert(attempts == 2, "the dispatch retry cannot turn into periodic polling")
    QueryGuildEventLog = query
end

do
    combat, clubId = false, 100
    local idle, minimized = {}, {}
    COMMUNITIES_FRAME_DISPLAY_MODES = { MINIMIZED = minimized }
    local native = CreateFrame("Frame", nil, UIParent)
    CommunitiesFrame = native
    native.ChatTab, native.RosterTab = CreateFrame("Button", nil, native), CreateFrame("Button", nil, native)
    native.GuildBenefitsTab, native.GuildInfoTab = false, false
    native.GuildPreferredPlaySettingsTab = CreateFrame("Button", nil, native)
    for _, nativeTab in ipairs({ native.ChatTab, native.RosterTab, native.GuildPreferredPlaySettingsTab }) do
        nativeTab.checkedTexture = nativeTab:CreateTexture()
    end
    local previousTab = native.GuildPreferredPlaySettingsTab
    previousTab:SetChecked(true)
    previousTab.checkedTexture:SetAlpha(0.65)
    native.ChatTab:SetScript("OnClick", function(self)
        previousTab:SetChecked(false)
        self:SetChecked(true)
    end)
    local selected, mode = clubId, idle
    native.GetSelectedClubId = function() return selected end
    native.GetDisplayMode = function() return mode end
    native.SelectClub = function(_, value) selected = value end
    native.SetDisplayMode = function(_, value) mode = value end
    hooksecurefunc = function(frame, method, handler)
        local api = frame[method]
        frame[method] = function(...) api(...) handler(...) end
    end
    local x, nativeWidth, nativeHeight = 70, 814, 426
    native.GetRect = function() return x, 130, nativeWidth, nativeHeight end
    emit("ADDON_LOADED", "Blizzard_Communities")
    local tab, host
    for _, frame in ipairs(frames) do
        if frame.parent == native then
            if frame.template == "CommunitiesFrameTabTemplate" then tab = frame end
            if frame.scripts.OnUpdate then host = frame end
        end
    end
    assert(tab and host and tab.point[1] == "TOPLEFT" and tab.point[2] == native.GuildPreferredPlaySettingsTab)
    assert(host.point[1] == "BOTTOMRIGHT" and host.point[5] == 4)
    assert(tab.kind == "CheckButton" and tab.point[3] == "BOTTOMLEFT" and tab.point[5] == -20)
    assert(tab.Icon.texture:find("Media\\Icon", 1, true))
    local function clickTab()
        tab.checked = not tab.checked
        click(tab)
    end
    assert(not tab.checked)
    clickTab()
    assert(panel:IsShown() and host:IsShown() and tab.checked)
    assert(previousTab.checked and previousTab.checkedTexture:GetAlpha() == 0,
        "the native selection is retained while its artwork is hidden")
    assert(native.ChatTab.checkedTexture:GetAlpha() == 0)
    clickTab()
    assert(previousTab.checked and previousTab.checkedTexture:GetAlpha() == 0.65,
        "closing the addon restores the previous native highlight and its alpha")
    clickTab()
    assert(panel.strata == "FULLSCREEN" and host.strata == "DIALOG")
    assert(panel.parent == UIParent and panel.point[1] == "TOPLEFT" and panel.point[2] == UIParent)
    local function near(actual, expected) assert(math.abs(actual - expected) < 0.001) end
    local function occupiesWorkspace()
        near(panel.scale * panel.width, nativeWidth - 10)
        near(panel.scale * panel.height, nativeHeight - 32)
        near(panel.scale * panel.point[4], x + 5)
        near(panel.scale * panel.point[5], 130 + nativeHeight - 28)
        local right = 12
        for _, button in ipairs(panel.tabOrder) do
            near(button.point[4], right + 4)
            assert(button.caption.fontSize == 16)
            right = button.point[4] + button.width
        end
        near(right, panel.width - 16)
    end
    local rosterScale = panel.scale
    occupiesWorkspace()
    local statsCaption = panel.tabs.statistics.caption
    statsCaption.GetUnboundedStringWidth = function() return 188 end
    panel.tabs.rules.caption.GetUnboundedStringWidth = function() return secret end
    assert(addon.Localization.Set("enUS"))
    assert(panel.tabs.statistics.width >= 202)
    assert(addon.Localization.Set("ruRU"))
    statsCaption.GetUnboundedStringWidth = nil
    occupiesWorkspace()
    local originalX = panel.point[4]
    x = x + 24
    host.scripts.OnUpdate(host, 0.1)
    near((panel.point[4] - originalX) * panel.scale, 24)
    do
        local getRect = native.GetRect
        local oldPoint, oldScale = panel.point, panel.scale
        native.GetRect = function()
            native.GetRect = getRect
            combat = true
            return x + 50, 130, 1050, 340
        end
        emit("DISPLAY_SIZE_CHANGED")
        assert(panel.point == oldPoint and panel.scale == oldScale,
            "combat starting during native geometry capture must leave the protected window alone")
        combat = false
        local oldX = x
        native.GetRect = function()
            native.GetRect = getRect
            x = oldX + 30
            host.scripts.OnUpdate(host, 0.1)
            return oldX, 130, nativeWidth, nativeHeight
        end
        emit("DISPLAY_SIZE_CHANGED")
        near(panel.scale * panel.point[4], x + 5)

        local getWidth, getScale = panel.GetWidth, native.GetEffectiveScale
        oldPoint, oldScale = panel.point, panel.scale
        x = x + 18
        for _, invalid in ipairs({
            function() return nil end,
            function() return secret end,
            function() error("geometry is temporarily unreadable") end,
        }) do
            panel.GetWidth = invalid
            host.scripts.OnUpdate(host, 0.1)
            assert(panel.point == oldPoint and panel.scale == oldScale,
                "reflow may not mutate the native host when the current panel width is unavailable")
        end
        panel.GetWidth = getWidth
        native.GetEffectiveScale = function() error("scale temporarily unavailable") end
        host.scripts.OnUpdate(host, 0.1)
        assert(panel.point == oldPoint and panel.scale == oldScale)
        native.GetEffectiveScale = getScale
        host.scripts.OnUpdate(host, 0.1)
        near(panel.scale * panel.point[4], x + 5)
    end
    members = { self }
    self.classID, self.level = 1, 60
    for index, classID in ipairs({ 2, 3, 4, 5, 7, 8, 9, 11, 0 }) do
        members[#members + 1] = {
            guid = ("Player-1-%08x"):format(200 + index), name = "Участник " .. string.char(64 + index),
            classID = classID, level = index * 6, presence = 1,
        }
    end
    emit("GUILD_ROSTER_UPDATE")
    click(panel.tabs.statistics)
    assert(panel.page == "statistics")
    local stats = GuildRecruiterForeverClasses
    assert(stats.entries[10] and stats.entries[10]:IsShown())
    near(panel.scale, rosterScale)
    occupiesWorkspace()
    local classWidth, levelWidth, rangeWidth = stats.classChart.width, stats.levelChart.width, stats.levelRange.trackWidth
    nativeWidth, nativeHeight = 1050, 340
    host.scripts.OnUpdate(host, 0.1)
    occupiesWorkspace()
    assert(stats.classChart.width > classWidth and stats.levelChart.width > levelWidth)
    assert(stats.levelRange.trackWidth > rangeWidth and stats.entries[10].width == stats.classChart.width)
    assert(stats.levelChart.point[2] + stats.levelChart.width <= panel.width - 19)
    nativeWidth, nativeHeight = 814, 426
    host.scripts.OnUpdate(host, 0.1)
    assert(stats.classChart.width == classWidth and stats.levelChart.width == levelWidth)
    near(panel.scale * panel.point[4], x + 5)
    click(panel.tabs.roster)
    occupiesWorkspace()
    near(panel.scale, rosterScale)
    click(panel.filters[1])
    panel.search:SetText("")
    panel.search.scripts.OnTextChanged()
    assert(panel.rows[10]:IsShown() and panel.count.text:find("1–10", 1, true))
    local missing = members[#members]
    missing.level = nil
    members[2].memberNote, members[3].memberNote = "Alpha", "Zulu"
    members[3].presence = Enum.ClubMemberPresence.Offline
    members[3].lastOnlineYear, members[3].lastOnlineMonth = 0, 0
    members[3].lastOnlineDay, members[3].lastOnlineHour = 2, 0
    emit("GUILD_ROSTER_UPDATE")
    click(panel.headings.level)
    assert(panel.rows[1].member.guid == self.guid and panel.headings.level.arrow.text == "↓")
    assert(panel.rows[10].member.guid == missing.guid)
    click(panel.headings.level)
    assert(panel.rows[1].member.guid == members[2].guid and panel.headings.level.arrow.text == "↑")
    assert(panel.rows[10].member.guid == missing.guid)
    click(panel.headings.note)
    assert(panel.rows[1].member.guid == members[2].guid and panel.rows[2].member.guid == members[3].guid)
    click(panel.headings.note)
    assert(panel.rows[1].member.guid == members[3].guid and panel.rows[2].member.guid == members[2].guid)
    click(panel.headings.activity)
    assert(panel.rows[1].member.isOnline and panel.headings.activity.arrow.text == "↑")
    click(panel.headings.activity)
    assert(panel.rows[1].member.guid == members[3].guid and panel.headings.activity.arrow.text == "↓")
    click(panel.filters[1])
    assert(panel.headings.name.arrow.text == "↑" and panel.headings.activity.arrow.text == "")
    nativeWidth, nativeHeight = 920, 510
    emit("DISPLAY_SIZE_CHANGED")
    occupiesWorkspace()
    assert(panel.rosterCapacity > 8)
    nativeWidth, nativeHeight = 720, 340
    emit("UI_SCALE_CHANGED")
    occupiesWorkspace()
    assert(panel.rows[10]:IsShown())
    nativeWidth, nativeHeight = 1100, 360
    emit("DISPLAY_SIZE_CHANGED")
    occupiesWorkspace()
    near(panel.pageHost.contentWidth, panel.width)
    nativeWidth, nativeHeight = 814, 426
    emit("DISPLAY_SIZE_CHANGED")
    click(panel.tabs.journal)
    assert(panel.page == "journal" and host:IsShown())
    log = {}
    for index = 1, 22 do
        log[index] = { "quit", ("Участник %s"):format(string.char(64 + index)), nil, nil, 0, 0, 0, index }
    end
    emit("GUILD_EVENT_LOG_UPDATE")
    local journal = GuildRecruiterForeverActivity
    click(journal.eventsTab)
    assert(journal.capacity > 8 and journal.entries[9]:IsShown())
    near(journal.entries[1].width, panel.width - 32)
    near(journal.height, panel.height - 66)
    local firstEvent = journal.entries[1].columns[1].text
    journal.scripts.OnMouseWheel(journal, -1)
    assert(journal.offset == 3 and journal.entries[1].columns[1].text ~= firstEvent)
    assert(journal.scroll.sliderValue == 3, "the vertical slider increases down the list")
    journal.scroll:SetValue(0)
    assert(journal.offset == 0 and journal.entries[1].columns[1].text == firstEvent)
    journal.scroll:SetValue(journal.maxOffset)
    assert(journal.offset == journal.maxOffset, "dragging the scrollbar reaches the last row")
    journal.scripts.OnMouseWheel(journal, 1)
    assert(journal.offset == journal.maxOffset - 3)
    click(journal.previous)
    assert(journal.offset == 0)
    nativeHeight = 600
    emit("DISPLAY_SIZE_CHANGED")
    host.scripts.OnUpdate(host, 0.1)
    assert(journal.capacity > 12 and journal.entries[13]:IsShown(), "tall windows gain rows")
    near(journal.height, panel.height - 66)
    local history = GuildWelcomeForeverDB.guildManagement[tostring(clubId)].history
    for index = 1, 105 do
        history[index] = { name = "History " .. index, action = "Исключение", at = now - index }
    end
    click(panel.tabs.history)
    local historyView = panel.historyView
    assert(historyView.capacity > 12 and historyView.entries[13]:IsShown() and historyView.scroll.shown)
    near(historyView.height, panel.height - 66)
    historyView.scripts.OnMouseWheel(historyView, -1)
    assert(historyView.entries[1].columns[1].text == "History 4")
    click(historyView.next)
    assert(historyView.scroll.sliderValue == historyView.offset)
    historyView.scroll:SetValue(0)
    assert(historyView.entries[1].columns[1].text == "History 1")
    historyView.scroll:SetValue(historyView.maxOffset)
    assert(historyView.offset == historyView.maxOffset and historyView.paging.text:find("/ 100", 1, true))
    assert(historyView.entries[historyView.capacity].columns[1].text == "History 100")
    assert(historyView.entries[1].columns[3].text == "—", "legacy records don't acquire inferred ranks")
    local nameKey = addon.RecruitmentModel.NameKey
    addon.RecruitmentModel.NameKey = function(value)
        if value == "History 1" then
            addon.RecruitmentModel.NameKey = nameKey
            historyView.search:SetText("History 44")
            historyView.search.scripts.OnTextChanged()
        end
        return nameKey(value)
    end
    historyView.search:SetText("History 1")
    historyView.search.scripts.OnTextChanged()
    assert(historyView.entries[1].columns[1].text == "History 44" and not historyView.entries[2]:IsShown(),
        "a history render superseded during name normalization cannot overwrite the latest result")
    click(panel.tabs.journal)
    nativeWidth, nativeHeight = 1100, 360
    emit("DISPLAY_SIZE_CHANGED")
    host.scripts.OnUpdate(host, 0.1)
    near(journal.entries[1].width, panel.width - 32)
    click(panel.tabs.rules)
    near(panel.rules:GetHeight(), panel.height - 66)
    assert(panel.rules.headings[2].width > 174)
    local firstRule = panel.rules.rows[1]
    near(panel.rules.headings[2].point[2], 16 + firstRule.fields[2].point[2])
    assert(firstRule.name:GetText() == "Глава", "rules follow the in-game rank order")
    local getCount, getRank = GuildControlGetNumRanks, GuildControlGetRankName
    GuildControlGetNumRanks = function() return 12 end
    GuildControlGetRankName = function(order) return order <= 4 and getRank(order) or "Rank " .. order end
    emit("GUILD_ROSTER_UPDATE")
    click(panel.tabs.roster)
    click(panel.rankFilter)
    local menu = panel.rankMenu
    assert(menu.cover:IsShown() and menu.keyboardEnabled and menu.keyboardPropagates and menu.rows[1]:GetText() == "> Все ранги")
    assert(menu.rows[2]:GetText() == "Глава" and menu.rows[3]:GetText() == "Офицер")
    click(menu.rows[3])
    assert(not menu.cover:IsShown() and not menu.keyboardEnabled and panel.rankFilter:GetText() == "Офицер")
    click(panel.rankFilter)
    menu.scripts.OnKeyDown(menu, "UP")
    menu.scripts.OnKeyDown(menu, "UP")
    menu.scripts.OnKeyDown(menu, "ENTER")
    assert(not menu.cover:IsShown() and panel.rankFilter:GetText() == "Все ранги")
    click(panel.rankFilter)
    for _ = 1, 5 do menu.scripts.OnMouseWheel(menu, -1) end
    assert(menu.rows[8]:GetText() == "Rank 12")
    menu.cover.scripts.OnMouseDown(menu.cover)
    assert(not menu.cover:IsShown())
    click(panel.tabs.rules)
    assert(panel.rules.scroll.shown and panel.rules.rows[1].rank == "Глава")
    panel.rules.scripts.OnMouseWheel(panel.rules, -1)
    assert(panel.rules.rows[1].rank == "Новобранец")
    click(panel.rules.next)
    assert(panel.rules.rows[panel.rules.capacity].rank == "Rank 12")
    local lastField = panel.rules.rows[panel.rules.capacity].fields[3]
    lastField.scripts.OnEditFocusGained(lastField)
    lastField:SetText("18")
    lastField.scripts.OnEditFocusLost(lastField)
    assert(GuildWelcomeForeverDB.guildManagement[tostring(clubId)].rules["Rank 12"].offline == 18)
    GuildControlGetNumRanks, GuildControlGetRankName = getCount, getRank
    emit("GUILD_ROSTER_UPDATE")
    assert(panel.rules.rows[1].rank == "Глава" and not panel.rules.scroll.shown)

    nativeWidth, nativeHeight = 814, 426
    emit("DISPLAY_SIZE_CHANGED")
    click(panel.tabs.journal)
    native:SetDisplayMode(idle)
    native:SelectClub(clubId)
    assert(panel:IsShown(), "refreshing the same native view must preserve the addon tab")
    click(native.ChatTab)
    assert(native:IsShown() and not panel:IsShown() and not host:IsShown() and not tab.checked)
    assert(native.ChatTab.checked and not previousTab.checked and native.ChatTab.checkedTexture:GetAlpha() == 1)
    clickTab()
    assert(panel.page == "journal" and panel:IsShown())
    clickTab()
    assert(not panel:IsShown() and not tab.checked)
    clickTab()
    combat = true
    driveVisibility()
    emit("PLAYER_REGEN_DISABLED")
    assert(native:IsShown() and not panel:IsShown() and not host:IsShown() and not tab.checked)
    clickTab()
    local combatView = assert(GuildRecruiterForeverCombatView)
    assert(combatView:IsShown() and tab.checked and not panel:IsShown())
    assert(native.ChatTab.checked and native.ChatTab.checkedTexture:GetAlpha() == 0)
    assert(combatView.template == "BackdropTemplate" and #combatView.rows[1].controls == 0)
    click(combatView.tabs.roster)
    assert(combatView.page == "roster" and not combatView.refresh:IsShown() and not combatView.protection:IsShown())
    click(combatView.tabs.statistics)
    assert(combatView.page == "statistics")
    local combatActivity
    for _, child in ipairs(frames) do
        if child.parent == combatView and child.activityPeriod then combatActivity = child end
    end
    assert(combatActivity and combatActivity.activityPeriod.counts[1]:IsEnabled())
    click(combatActivity.activityPeriod.counts[1])
    assert(combatView.page == "roster" and combatView.activityChip:IsShown() and #combatView.rows[1].controls == 0)
    click(combatView.rankFilter)
    assert(combatView.rankMenu.cover:IsShown() and not combatView.rankMenu.keyboardEnabled)
    click(combatView.rankMenu.rows[1])
    assert(not combatView.rankMenu.cover:IsShown() and #combatView.rows[1].controls == 0)
    click(combatView.tabs.statistics)
    click(native.ChatTab)
    assert(not combatView:IsShown() and not tab.checked)
    assert(native.ChatTab.checkedTexture:GetAlpha() == 1)
    combat = false
    emit("PLAYER_REGEN_ENABLED")
    assert(not panel:IsShown(), "choosing a native tab closes the combat view")
    combat = true
    clickTab()
    assert(not panel:IsShown() and combatView:IsShown() and tab.checked)
    combat = false
    emit("PLAYER_REGEN_ENABLED")
    assert(panel:IsShown() and panel.page == combatView.page and not combatView:IsShown() and tab.checked)
    native:SetDisplayMode(minimized)
    assert(not panel:IsShown() and not tab:IsShown())
    assert(native.ChatTab.checkedTexture:GetAlpha() == 1, "minimizing restores the native highlight")
    native:SetDisplayMode(idle)
    assert(tab:IsShown())
    native:SetDisplayMode(minimized)
    assert(addon.OpenGuildManagement(nil, "roster"))
    assert(panel:IsShown() and not host:IsShown(), "a minimized native host produces the standalone normal panel")
    combat = true
    driveVisibility()
    emit("PLAYER_REGEN_DISABLED")
    native:SetDisplayMode(idle)
    clickTab()
    assert(panel:IsShown() and not combatView:IsShown() and not host:IsShown() and not tab.checked,
        "a protected standalone workspace must remain the only one while it cannot be closed in combat")
    combat = false
    driveVisibility()
    emit("PLAYER_REGEN_ENABLED")
    assert(panel:IsShown() and addon.HideGuildManagement())
    combat = true
    assert(not addon.OpenGuildWorkspace("recruitment", "general"))
    clubId = 20850
    native:SelectClub(clubId)
    emit("PLAYER_GUILD_UPDATE")
    combat = false
    driveVisibility()
    emit("PLAYER_REGEN_ENABLED")
    assert(not panel:IsShown(), "a deferred workspace request must not open another guild's views")
    combat = true
    assert(not addon.OpenGuildWorkspace("roster"))
    combat = false
    driveVisibility()
    emit("PLAYER_REGEN_ENABLED")
    assert(panel:IsShown() and panel.page == "roster" and addon.HideGuildManagement(),
        "deferred navigation still opens when the guild is unchanged")
    combat = true
    local getSelected = native.GetSelectedClubId
    native.GetSelectedClubId = function(self)
        native.GetSelectedClubId = getSelected
        assert(not addon.OpenGuildWorkspace("statistics"))
        return getSelected(self)
    end
    assert(not addon.OpenGuildWorkspace("history"))
    combat = false
    driveVisibility()
    emit("PLAYER_REGEN_ENABLED")
    assert(panel:IsShown() and panel.page == "statistics", "a newer deferred page wins a reentrant native selection read")
    assert(addon.HideGuildManagement())
    local rect = native.GetRect
    native.GetRect = function() return nil end
    for _, page in ipairs({ "recruitment", "welcome" }) do
        panel.tabs[page] = panel.tabs.roster
        local fallback = addon.OpenGuildWorkspace(page, "general")
        panel.tabs[page] = nil
        assert(fallback == nil, "an unopened native workspace must let the caller use a standalone page")
        assert(not panel:IsShown() and not host:IsShown() and not tab.checked)
    end
    native.GetRect = rect
    native.GuildPreferredPlaySettingsTab:Hide()
    native:SetDisplayMode(idle)
    assert(tab.point[2] == native.RosterTab)
    clickTab()
    native:Hide()
    assert(not panel:IsShown() and not host:IsShown())
end

do
    combat = false
    clubId, members, log = 99913, { self, member, newcomer }, {}
    advance(300)
    emit("PLAYER_GUILD_UPDATE")
    advance(30)
    assert(addon.OpenGuildManagement(nil, "journal"))
    local started = logRequests
    advance(20)
    assert(logRequests == started, "a visible journal must keep the original reply window open")
    advance(1)
    assert(logRequests == started + 1, "a visible journal retries once after a successful dispatch never replies")
    advance(25)
    emit("PLAYER_REGEN_ENABLED")
    assert(logRequests == started + 1, "an unanswered automatic retry cannot become polling")
    local activity = assert(GuildRecruiterForeverActivity)
    assert(activity.summary.text:find("часть данных недоступна", 1, true)
        and not activity.summary.text:find("Ждём", 1, true), "the second timeout stops displaying a waiting state")

    log = { { "invite", self.name, member.name, nil, 0, 0, 0, 1 } }
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(not addon.GetPersonalGuildInviteFloor("club:99913"), "a reply after both deadlines stays discarded")
    click(panel.refresh)
    assert(logRequests == started + 2, "manual refresh remains available after the bounded retry")
    emit("GUILD_EVENT_LOG_UPDATE")
    assert(addon.GetPersonalGuildInviteFloor("club:99913") == 1)
    assert(not activity.summary.text:find("часть данных недоступна", 1, true), "a readable manual reply clears timeout state")
end

io.write("GuildManagement: roster, tenure, journal, leaderboard, guild statistics, rank rules, protection, scrolling, direct actions and native guild tab passed\n")
