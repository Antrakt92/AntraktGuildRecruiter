local events
local restricted = {}
function issecretvalue(value) return value == restricted end

local function equal(actual, expected, description)
    assert(actual == expected, ("%s: expected %s, got %s"):format(description, tostring(expected), tostring(actual)))
end

local function near(actual, expected, description)
    assert(math.abs(actual - expected) < 1e-6, ("%s: expected %s, got %s"):format(description, expected, actual))
end

function CreateFrame()
    events = {
        registered = {},
        RegisterEvent = function(self, event) self.registered[event] = true end,
        SetScript = function(self, script, callback) self[script] = callback end,
    }
    return events
end

UIParent = { width = 1000, height = 800, scale = 0.8 }
function UIParent:GetEffectiveScale() return self.scale end
function UIParent:GetWidth() return self.width end
function UIParent:GetHeight() return self.height end
function UIParent:GetCenter() return self.width / 2, self.height / 2 end

local function makeRegion()
    local region = { scripts = {}, mouse = false }
    function region:EnableMouse(enabled) self.mouse = enabled end
    function region:RegisterForDrag(...) self.dragButtons = { ... } end
    function region:HookScript(script, callback)
        self.scripts[script] = self.scripts[script] or {}
        table.insert(self.scripts[script], callback)
    end
    function region:Fire(script, ...)
        for _, callback in ipairs(self.scripts[script] or {}) do
            callback(self, ...)
        end
    end
    return region
end

local function makePanel()
    local panel = makeRegion()
    panel.width, panel.height, panel.scale = 400, 300, 0.4
    panel.startCount, panel.stopCount = 0, 0
    function panel:GetEffectiveScale() return self.scale end
    function panel:GetWidth() return self.width end
    function panel:GetHeight() return self.height end
    function panel:GetCenter() return self.x, self.y end
    function panel:SetMovable(enabled) self.movable = enabled end
    function panel:SetClampedToScreen(enabled) self.clamped = enabled end
    function panel:SetDontSavePosition(enabled) self.noEngineSave = enabled end
    function panel:ClearAllPoints() self.anchor = nil end
    function panel:SetPoint(point, relativeTo, relativePoint, x, y)
        equal(self.anchor, nil, "clear previous point before positioning")
        equal(point, "CENTER", "self anchor")
        equal(relativeTo, UIParent, "stable parent")
        equal(relativePoint, "CENTER", "parent anchor")
        self.anchor = { x = x, y = y }
        local screenX, screenY = UIParent:GetCenter()
        self.x = screenX * UIParent.scale / self.scale + x
        self.y = screenY * UIParent.scale / self.scale + y
    end
    function panel:SetUserPlaced(enabled)
        assert(self.anchor, "anchor is applied before marking the frame as placed")
        self.placed = enabled
    end
    function panel:StartMoving()
        self.startCount = self.startCount + 1
    end
    function panel:StopMovingOrSizing()
        self.stopCount = self.stopCount + 1
    end
    return panel
end

local addon = {}
assert(loadfile(assert(arg[1], "pass the path to RecruitmentWindow.lua")))("GuildWelcomeForever", addon)
local layout = addon.RecruitmentWindow
do
    local edit = makeRegion()
    local textures = {}
    function edit:SetFontObject(font) self.font = font end
    function edit:SetTextInsets(left, right) self.insets = { left, right } end
    function edit:CreateTexture()
        local texture = { SetPoint = function() end, SetAllPoints = function() end }
        function texture:SetColorTexture(r, g, b) self.color = { r, g, b } end
        textures[#textures + 1] = texture
        return texture
    end
    layout.StyleInput(edit)
    assert(edit.mouse and edit.insets[1] > 0 and edit.insets[2] > 0)
    local idle = textures[1].color[2]
    edit:Fire("OnEditFocusGained")
    assert(textures[1].color[2] > idle, "focused input must have a visible rim")
    edit:Fire("OnEditFocusLost")
    equal(textures[1].color[2], idle, "clearing focus restores the idle rim")
end
local settings = { welcome = { x = -0.1, y = 0.15 } }
local panel, titleBar = makePanel(), makeRegion()
local oldHideCount = 0
panel:HookScript("OnHide", function() oldHideCount = oldHideCount + 1 end)

assert(layout.Attach(panel, titleBar, settings, "welcome"))
assert(layout.Attach(panel, titleBar, settings, "welcome"))
assert(not layout.Attach(panel, makeRegion(), settings, "welcome"))
assert(panel.movable and panel.clamped and panel.noEngineSave and panel.placed)
equal(titleBar.mouse, true, "title bar is mouse-enabled")
equal(#titleBar.dragButtons, 1, "one drag button")
equal(titleBar.dragButtons[1], "LeftButton", "only left click drags")
equal(panel.dragButtons, nil, "window body has no drag listener")
near(panel.anchor.x, -200, "restored x adjusted for frame scale")
near(panel.anchor.y, 240, "restored y adjusted for frame scale")
titleBar:Fire("OnDragStart", "RightButton")
equal(panel.startCount, 0, "right button ignored")

titleBar:Fire("OnDragStart", "LeftButton")
titleBar:Fire("OnDragStart", "LeftButton")
equal(panel.startCount, 1, "one start during repeated drag")
panel.x, panel.y = 1300, 880
titleBar:Fire("OnDragStop")
equal(panel.stopCount, 1, "stop when dropping")
near(settings.welcome.x, 0.15, "persist horizontal placement")
near(settings.welcome.y, 0.05, "persist vertical placement")

local recruiter, recruiterBar = makePanel(), makeRegion()
settings.recruiter = { x = 10, y = -10 }
assert(layout.Attach(recruiter, recruiterBar, settings, "recruiter"))
near(recruiter.anchor.x, 800, "off-screen x clamped to right edge")
near(recruiter.anchor.y, -650, "off-screen y clamped to bottom edge")
near(settings.welcome.x, 0.15, "separate preference remains independent")
local recruiterPreference = settings.recruiter
recruiter.x, recruiter.y = 1300, 100
recruiter:Fire("OnHide")
equal(settings.recruiter, recruiterPreference, "ordinary hide preserves the original preference")
events:OnEvent("PLAYER_LOGOUT")
equal(settings.recruiter, recruiterPreference, "ordinary logout preserves the original preference")

UIParent.width, UIParent.height = 500, 400
panel:Fire("OnShow")
near(panel.anchor.x, 150, "reapply proportional placement after viewport shrinks")
near(panel.anchor.y, 40, "reapply proportional vertical placement")
recruiter:Fire("OnShow")
near(recruiter.anchor.x, 300, "reapply the off-screen clamp after viewport shrinks")

titleBar:Fire("OnDragStart")
panel.x, panel.y = 350, 280
panel:Fire("OnHide")
equal(panel.stopCount, 2, "hiding while dragging releases motion")
equal(oldHideCount, 1, "preserve the existing hide handler")
near(settings.welcome.x, -0.15, "hide persists current x")
near(settings.welcome.y, -0.15, "hide persists current y")

panel.x, panel.y = nil, restricted
panel:Fire("OnHide")
near(settings.welcome.x, -0.15, "unavailable geometry preserves last good position")

settings.welcome = { x = 0 / 0, y = 0 }
panel:Fire("OnShow")
near(panel.anchor.x, 0, "invalid coordinates restore centered")
near(panel.anchor.y, 0, "invalid coordinates keep both axes centered")
settings.welcome = restricted
panel:Fire("OnShow")
near(panel.anchor.x, 0, "restricted position restores centered")

assert(not layout.Reset(panel, settings, "recruiter"))
titleBar:Fire("OnDragStart", "LeftButton")
assert(layout.Reset(panel, settings, "welcome"))
equal(panel.stopCount, 3, "reset releases motion")
equal(settings.welcome, nil, "reset clears current placement")
near(panel.anchor.x, 0, "reset centers x")
near(panel.anchor.y, 0, "reset centers y")

recruiterBar:Fire("OnDragStart", "LeftButton")
recruiter.x, recruiter.y = 400, 480
assert(events.registered.PLAYER_LOGOUT, "logout registered")
events:OnEvent("PLAYER_LOGOUT")
equal(recruiter.stopCount, 1, "logout releases motion")
near(settings.recruiter.x, -0.1, "logout persists current x")
near(settings.recruiter.y, 0.1, "logout persists current y")

local management, managementBar = makePanel(), makeRegion()
function management:IsProtected() return true end
local moving, stopping = management.StartMoving, management.StopMovingOrSizing
local combat = false
InCombatLockdown = function() return combat end
function management:StartMoving() assert(not combat) moving(self) end
function management:StopMovingOrSizing() assert(not combat) stopping(self) end
assert(layout.Attach(management, managementBar, settings, "management"))
do
    local normal = InCombatLockdown
    InCombatLockdown = function() error("unavailable combat state") end
    managementBar:Fire("OnDragStart", "LeftButton")
    equal(management.startCount, 0, "an unreadable combat state cannot authorize movement")
    InCombatLockdown = normal
end
combat = true
managementBar:Fire("OnDragStart", "LeftButton")
equal(management.startCount, 0, "protected window cannot start or reset in combat")
assert(not layout.Reset(management, settings, "management"))
local beforeNormalDrag = panel.startCount
titleBar:Fire("OnDragStart", "LeftButton")
titleBar:Fire("OnDragStop")
equal(panel.startCount, beforeNormalDrag + 1, "ordinary windows keep drag behavior during combat")
combat = false
managementBar:Fire("OnDragStart", "LeftButton")
management.x, management.y = 550, 360
combat = true
managementBar:Fire("OnDragStop")
equal(management.stopCount, 0, "release defers protected window motion and reflow")
equal(settings.management, nil, "no early writes before a protected drag stops")
local fits = 0
assert(not layout.Reflow(management, function() fits = fits + 1 end))
equal(fits, 0, "resize fitting defers during lockdown")
management.x, management.y = 650, 300 -- Native motion can continue until the protected stop can run.
combat = false
assert(events.registered.PLAYER_REGEN_ENABLED, "combat exit registered")
events:OnEvent("PLAYER_REGEN_ENABLED")
equal(management.stopCount, 1, "combat exit stops exactly once")
equal(fits, 1, "deferred fit runs after combat")
near(settings.management.x, 0.05, "deferred stop saves dragged horizontal position")
near(settings.management.y, -0.05, "deferred stop saves dragged vertical position")

local clearManagementPoints = management.ClearAllPoints
function management:ClearAllPoints()
    assert(not combat, "a fitting callback may enter combat before anchoring")
    clearManagementPoints(self)
end
local combatAnchor = management.anchor
local reentrantFits = 0
assert(not layout.Reflow(management, function()
    reentrantFits = reentrantFits + 1
    combat = true
end))
equal(management.anchor, combatAnchor, "protected anchor is unchanged if the fit enters combat")
combat = false
events:OnEvent("PLAYER_REGEN_ENABLED")
assert(management.anchor ~= combatAnchor)
equal(reentrantFits, 1, "combat exit restores without reapplying the completed fit")

managementBar:Fire("OnDragStart", "LeftButton")
management.x, management.y = 620, 440
combat = true
managementBar:Fire("OnDragStop")
management.x, management.y = 720, 480
events:OnEvent("PLAYER_LOGOUT")
near(settings.management.x, 0.12, "logout saves the sampled protected drop without moving the frame")
near(settings.management.y, 0.05, "logout keeps the drop's captured vertical coordinate")
equal(management.stopCount, 1, "logout never stops a protected frame in combat")
combat = false
events:OnEvent("PLAYER_REGEN_ENABLED")
near(settings.management.x, 0.12, "later combat exit cannot replace logout placement with cursor drift")

local reloaded = {}
assert(loadfile(arg[1]))("GuildWelcomeForever", reloaded)
local restoredPanel = makePanel()
assert(reloaded.RecruitmentWindow.Attach(restoredPanel, makeRegion(), settings, "recruiter"))
near(restoredPanel.anchor.x, -100, "fresh addon load restores saved x")
near(restoredPanel.anchor.y, 80, "fresh addon load restores saved y")
local badge, badgeTitle = makePanel(), makeRegion()
assert(layout.Attach(badge, badgeTitle, settings, "badge", { x = 0.40, y = 0.26 }))
near(badge.anchor.x, 300, "default badge is clamped near the right edge")
near(badge.anchor.y, 208, "default badge is above the center")
badgeTitle:Fire("OnDragStart", "LeftButton")
badge.x, badge.y = 425, 345
badgeTitle:Fire("OnDragStop")
near(settings.badge.x, -0.075, "badge drag saves horizontal offset")
near(settings.badge.y, -0.06875, "badge drag saves vertical offset")
badge:Fire("OnShow")
near(badge.anchor.x, -75, "badge returns to its dragged location")
near(badge.anchor.y, -55, "badge retains its dragged height")
assert(layout.Reset(badge, settings, "badge"))
near(badge.anchor.x, 300, "badge reset returns to its default")

assert(not layout.Reflow(makePanel(), function() error("unattached frame cannot reflow") end))
UIParent.width, UIParent.height, UIParent.scale = 700, 600, 0.6
assert(layout.Reflow(badge))
near(badge.anchor.x, 325, "reflow clamps the default at the new viewport edge")
near(badge.anchor.y, 234, "reflow adjusts for the changed UI scale")
equal(settings.badge, nil, "reflow does not create a saved placement")
assert(layout.Reflow(badge, function(frame)
    equal(frame, badge, "reflow passes the target to the fit callback")
    frame.scale = 0.5
end))
near(badge.anchor.x, 220, "fit runs before measuring the new viewport")
near(badge.anchor.y, 187.2, "fit scale contributes to the restored offset")
badge.scale = 0.4

local placement = { x = -0.075, y = -0.06875 }
settings.badge = placement
assert(layout.Reflow(badge))
near(badge.anchor.x, -78.75, "reflow reapplies saved horizontal offset")
near(badge.anchor.y, -61.875, "reflow reapplies saved vertical offset")
equal(settings.badge, placement, "reflow preserves the saved placement identity")

badgeTitle:Fire("OnDragStart", "LeftButton")
local heldAnchor = badge.anchor
UIParent.width = 900
local fitCount = 0
assert(not layout.Reflow(badge, function() error("only the latest viewport fit should run") end))
assert(not layout.Reflow(badge, function(frame)
    equal(frame, badge, "deferred fit targets the dragged frame")
    fitCount = fitCount + 1
    frame.scale = 0.5
end))
equal(fitCount, 0, "fit is deferred until drag completion")
equal(badge.anchor, heldAnchor, "reflow does not replace an active drag anchor")
equal(badge.stopCount, 1, "reflow does not stop an active drag")
badge.x, badge.y = 810, 450
badgeTitle:Fire("OnDragStop")
equal(fitCount, 1, "fit runs once after releasing the drag")
near(settings.badge.x, 0.1, "drop position is saved at the scale used while dragging")
near(badge.anchor.x, 108, "restored position uses the new viewport scale")
assert(layout.Reflow(badge))
equal(fitCount, 1, "later reflows do not repeat the deferred fit")

do
    local window, handle = makePanel(), makeRegion()
    local positions, workspace = {}, {}
    local point = window.SetPoint
    function window:SetPoint(...)
        if self.workspace then
            self.anchor = { ... }
            self.x, self.y = 0, 0
        else
            point(self, ...)
        end
    end
    function window:SetParent(parent) self.parent = parent end
    function window:SetFrameStrata() end
    function window:SetScale(scale) self.scale = scale end
    assert(layout.Attach(window, handle, positions, "window"))
    handle:Fire("OnDragStart", "LeftButton")
    local centerX, centerY = UIParent:GetCenter()
    local ratio = UIParent.scale / window.scale
    window.x, window.y = centerX * ratio + 40, centerY * ratio - 20
    layout.Dock(window, workspace)
    equal(window.stopCount, 1, "docking stops the standalone drag before reparenting")
    near(positions.window.x, 40 / (UIParent.width * ratio), "docking saves the standalone drop position")
    handle:Fire("OnDragStop")
    handle:Fire("OnDragStart", "LeftButton")
    equal(window.startCount, 1, "a docked window cannot start a standalone drag")
    layout.Dock(window)
    assert(layout.Reflow(window))
    near(window.anchor.x, 40 * UIParent.scale / ratio, "docked anchors do not replace saved standalone placement")
    local readCombat = InCombatLockdown
    function window:IsProtected() return false end
    InCombatLockdown = function()
        InCombatLockdown = readCombat
        layout.Dock(window, workspace)
        return false
    end
    handle:Fire("OnDragStart", "LeftButton")
    equal(window.workspace, workspace, "a native read can dock the window")
    equal(window.startCount, 1, "an older mouse callback cannot start dragging after a dock")

    layout.Dock(window)
    assert(layout.Reflow(window))
    assert(not layout.Reflow(window, function() layout.Dock(window, workspace) end),
        "standalone reflow becomes stale when the fit docks the window")
    equal(window.anchor[2], workspace, "the older reflow must preserve the workspace anchor")
    equal(window.anchor[1], "TOPLEFT", "the older reflow must preserve the docked anchor point")

    local newer, setParent = {}, window.SetParent
    function window:SetParent(parent)
        setParent(self, parent)
        if parent == workspace then layout.Dock(self, newer) end
    end
    layout.Dock(window)
    layout.Dock(window, workspace)
    equal(window.parent, newer, "a reparent callback can select a newer workspace")
    equal(window.anchor[2], newer, "the older dock must not anchor to its old workspace")

    layout.Dock(window)
    local getWidth = UIParent.GetWidth
    function UIParent:GetWidth()
        self.GetWidth = getWidth
        layout.Dock(window, newer)
        return getWidth(self)
    end
    assert(not layout.Fit(window, 2500, 1700), "viewport fitting cannot resize a newly docked panel")
    equal(window.scale, 1, "the docked scale must survive the old viewport fit")
end

local lastGoodAnchor, lastGoodPosition = badge.anchor, settings.badge
local previousWidth = UIParent.width
UIParent.width = 0
assert(not layout.Reflow(badge))
equal(badge.anchor, lastGoodAnchor, "viewport without geometry preserves the last placement")
equal(settings.badge, lastGoodPosition, "temporary geometry does not rewrite the saved preference")
UIParent.width = previousWidth - 100
assert(layout.Reflow(badge))
assert(badge.anchor ~= lastGoodAnchor)
near(badge.anchor.x, 96, "valid viewport restores the normalized placement")

local dropped, dropHandle = makePanel(), makeRegion()
settings.dropped = { x = -0.2, y = 0 }
assert(layout.Attach(dropped, dropHandle, settings, "dropped"))
dropHandle:Fire("OnDragStart", "LeftButton")
dropped.x = 750
local validWidth = UIParent.width
UIParent.width = 0
dropHandle:Fire("OnDragStop")
equal(dropped.stopCount, 1, "an unreadable viewport does not prevent the drop from stopping")
near(settings.dropped.x, -0.2, "unavailable geometry preserves the old value until recovery")
UIParent.width = validWidth
assert(layout.Reflow(dropped))
near(settings.dropped.x, 0.125, "geometry recovery saves the pending drop")
near(dropped.anchor.x, 150, "reflow restores the newly saved drop")

dropHandle:Fire("OnDragStart", "LeftButton")
dropped.x = 450
UIParent.width = 0
dropHandle:Fire("OnDragStop")
assert(not layout.Reset(dropped, settings, "dropped"))
UIParent.width = validWidth
assert(layout.Reflow(dropped))
equal(settings.dropped, nil, "a reset discards an unresolved drop")
near(dropped.anchor.x, 0, "recovery honors the reset")

local readyFits = 0
local usableWidth = UIParent.width
UIParent.width = 0
assert(not layout.Reflow(badge, function(frame)
    if UIParent:GetWidth() > 0 then
        frame.scale = 0.6
        readyFits = readyFits + 1
    end
end))
UIParent.width = usableWidth
assert(layout.Reflow(badge))
equal(readyFits, 1, "temporarily invalid viewport retains its unapplied fit")
near(badge.anchor.x, 80, "the recovered fit uses the new scale and the saved normalized position")
assert(layout.Reflow(badge))
equal(readyFits, 1, "completed fit is not replayed")

local viewportWidth, viewportHeight = UIParent.width, UIParent.height
local fitted, fitCalls = nil, 0
local fitFrame = { SetScale = function(_, scale) fitted, fitCalls = scale, fitCalls + 1 end }
UIParent.width, UIParent.height = 1000, 800
assert(layout.Fit(fitFrame, 400, 300))
near(fitted, 1, "a window is never enlarged above its design size")
UIParent.width = 224
assert(layout.Fit(fitFrame, 400, 300))
near(fitted, 0.5, "narrow viewport keeps the 24-unit margin")
UIParent.width, UIParent.height = 1000, 99
assert(layout.Fit(fitFrame, 400, 300))
near(fitted, 0.25, "short viewport keeps the 24-unit margin")

for _, invalid in ipairs({ { 0 }, { -1 }, { math.huge }, { 0 / 0 }, { "1000" }, { restricted }, {} }) do
    UIParent.width, UIParent.height = invalid[1], 800
    assert(not layout.Fit(fitFrame, 400, 300))
    UIParent.width, UIParent.height = 1000, invalid[1]
    assert(not layout.Fit(fitFrame, 400, 300))
    UIParent.height = 800
    assert(not layout.Fit(fitFrame, invalid[1], 300))
    assert(not layout.Fit(fitFrame, 400, invalid[1]))
end
UIParent.width = 24
assert(not layout.Fit(fitFrame, 400, 300))
UIParent.width = 1000
fitFrame.IsProtected = function() return true end
combat = true
assert(not layout.Fit(fitFrame, 400, 300))
combat = false
local screen = UIParent
UIParent = nil
assert(not layout.Fit(fitFrame, 400, 300))
UIParent = screen
equal(fitCalls, 3, "unavailable dimensions and protected combat never change scale")
UIParent.width, UIParent.height = viewportWidth, viewportHeight

do
    local window, handle, prefs = makePanel(), makeRegion(), {}
    assert(layout.Attach(window, handle, prefs, "hideWhileMoving"))
    local start = window.StartMoving
    function window:StartMoving()
        start(self)
        self:Fire("OnHide")
    end
    handle:Fire("OnDragStart", "LeftButton")
    equal(window.stopCount, 1, "hide during StartMoving releases native drag")
    handle:Fire("OnDragStop")
    equal(window.stopCount, 1, "the already released drag is not stopped again")
end

do
    local window, handle, prefs = makePanel(), makeRegion(), { nested = { x = 0.2, y = 0.1 } }
    assert(layout.Attach(window, handle, prefs, "nested"))
    local getScale = window.GetEffectiveScale
    function window:GetEffectiveScale()
        self.GetEffectiveScale = getScale
        assert(layout.Reset(self, prefs, "nested"))
        return getScale(self)
    end
    assert(not layout.Reflow(window), "superseded viewport reflow must stop")
    near(window.anchor.x, 0, "superseded viewport reflow cannot undo nested reset")
    equal(prefs.nested, nil, "the newer reset keeps its saved setting")
end

do
    local window, handle, prefs = makePanel(), makeRegion(), { nested = { x = 0.2, y = 0.1 } }
    assert(layout.Attach(window, handle, prefs, "nested"))
    local stop = window.StopMovingOrSizing
    function window:StopMovingOrSizing()
        self.StopMovingOrSizing = stop
        stop(self)
        assert(layout.Reset(self, prefs, "nested"))
    end
    handle:Fire("OnDragStart", "LeftButton")
    handle:Fire("OnDragStop")
    equal(prefs.nested, nil, "the release cannot persist the position after a newer reset")
end

do
    local window, handle, prefs = makePanel(), makeRegion(), { nested = { x = 0.2, y = 0.1 } }
    function window:IsProtected() return true end
    assert(layout.Attach(window, handle, prefs, "nested"))
    handle:Fire("OnDragStart", "LeftButton")
    local readCombat = InCombatLockdown
    InCombatLockdown = function()
        InCombatLockdown = readCombat
        assert(layout.Reset(window, prefs, "nested"))
        return false
    end
    handle:Fire("OnDragStop")
    equal(prefs.nested, nil, "the combat check cannot supersede a newer reset")
    equal(window.stopCount, 1, "the reset stops the drag only once")
end

do
    local window, handle, prefs = makePanel(), makeRegion(), { nested = { x = 0.2, y = 0.1 } }
    function window:IsProtected() return true end
    assert(layout.Attach(window, handle, prefs, "nested"))
    handle:Fire("OnDragStart", "LeftButton")
    window.x, window.y = 680, 480
    local getCenter = window.GetCenter
    function window:GetCenter()
        local x, y = getCenter(self)
        self.GetCenter = getCenter
        combat = false
        assert(layout.Reset(self, prefs, "nested"))
        return x, y
    end
    combat = true
    handle:Fire("OnDragStop")
    equal(window.stopCount, 1, "the reset stops the locked drag only once")
    handle:Fire("OnDragStart", "LeftButton")
    window.x, window.y = UIParent.width * UIParent.scale / window.scale / 2,
        UIParent.height * UIParent.scale / window.scale / 2
    handle:Fire("OnDragStop")
    near(prefs.nested.x, 0, "an abandoned drop cannot replace the next horizontal position")
    near(prefs.nested.y, 0, "an abandoned drop cannot replace the next vertical position")
end

do
    local window, handle = makePanel(), makeRegion()
    local prefs = { roster = { x = 0.1, y = 0.15 } }
    function window:SetPoint(point, relativeTo, relativePoint, x, y)
        equal(self.anchor, nil, "clear previous point before positioning")
        equal(point, "TOP", "roster uses its top as the stable anchor")
        equal(relativeTo, UIParent, "stable parent")
        equal(relativePoint, "CENTER", "parent anchor")
        self.anchor = { x = x, y = y }
    end
    assert(layout.Attach(window, handle, prefs, "roster", nil, true))
    local screenHeight = UIParent:GetHeight() * UIParent.scale / window.scale
    local fullHeight = window.height
    near(window.anchor.y, screenHeight * 0.15 + window.height / 2, "legacy center preserves full-height placement")
    window.height = 160
    window:Fire("OnShow")
    near(window.anchor.y, screenHeight * 0.15 + fullHeight / 2, "reopen preserves the top of the resized roster")

    handle:Fire("OnDragStart", "LeftButton")
    window.x, window.y = UIParent.width * UIParent.scale / window.scale / 2, screenHeight * 0.65
    handle:Fire("OnDragStop")
    near(prefs.roster.y, 0.15, "saved center remains available")
    near(prefs.roster.top, 0.15 + window.height / 2 / screenHeight, "persist the dragged top")
    local draggedTop = window.anchor.y
    window.height = fullHeight
    window:Fire("OnShow")
    near(window.anchor.y, draggedTop, "the saved drag survives a roster height change")

    prefs.roster = { x = 0.1, y = restricted, top = 0.2 }
    assert(layout.Reflow(window))
    local screenWidth = UIParent:GetWidth() * UIParent.scale / window.scale
    near(window.anchor.x, screenWidth * 0.1, "the modern top record keeps x with an unreadable legacy y")
    near(window.anchor.y, screenHeight * 0.2, "the modern top record restores without its legacy y")
end

do
    local window, handle = makePanel(), makeRegion()
    local prefs = { recruiter = { x = 0, top = -0.5 } }
    function window:SetPoint(point, _, _, x, y)
        equal(point, "TOP", "recruiter clamps its top anchor")
        self.anchor = { x = x, y = y }
    end
    local maxHeight = 600
    local screenHeight = UIParent.height * UIParent.scale / window.scale
    assert(layout.Attach(window, handle, prefs, "recruiter", nil, maxHeight))
    local top = window.anchor.y
    near(top, maxHeight - screenHeight / 2, "short views leave space for the tallest view")
    window.height = maxHeight
    assert(layout.Reflow(window))
    near(window.anchor.y, top, "taller views restore the same top near the bottom of the screen")
end

do
    local source, target = makePanel(), makePanel()
    local sourceHandle, targetHandle = makeRegion(), makeRegion()
    local original = { x = -0.3, top = 0.1 }
    local positions = { source = { x = 0.1, top = 0.2 }, target = original }
    target.scale, target.width, target.height = 0.8, 420, 200
    for _, frame in ipairs({ source, target }) do
        function frame:SetPoint(point, _, _, x, y)
            equal(point, "TOP", "navigation preserves a top anchor")
            self.anchor = { x = x, y = y }
            local screenX, screenY = UIParent:GetCenter()
            local ratio = UIParent.scale / self.scale
            self.x = screenX * ratio + x
            self.y = screenY * ratio + y - self.height / 2
        end
    end
    assert(layout.Attach(source, sourceHandle, positions, "source", nil, true))
    assert(layout.Attach(target, targetHandle, positions, "target", nil, true))
    assert(layout.MatchPosition(target, source))
    target:Fire("OnShow")
    near(target.anchor.y * target.scale, source.anchor.y * source.scale, "different pages share a screen top")
    near(target.anchor.x * target.scale, source.anchor.x * source.scale, "different widths share a screen center")
    equal(positions.target, original, "swapping views leaves the saved position intact")
    assert(layout.MatchPosition(target))
    near(target.anchor.y, original.top * UIParent.height * UIParent.scale / target.scale, "standalone opening restores its own saved position")
end

print("RecruitmentWindow: all placement assertions passed")
