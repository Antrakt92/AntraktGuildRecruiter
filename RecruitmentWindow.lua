local _, addon = ...
local layout = {}
addon.RecruitmentWindow = layout

local surface = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

function layout.Style(frame, headerHeight)
    frame:SetBackdrop(surface)
    frame:SetBackdropColor(0.040, 0.055, 0.073, 0.99)
    frame:SetBackdropBorderColor(0.22, 0.32, 0.37, 1)
    if not headerHeight then return end
    local header = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(headerHeight)
    header:SetColorTexture(0.064, 0.090, 0.113, 1)
    local edge = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("TOPRIGHT", -1, -1)
    edge:SetHeight(1)
    edge:SetColorTexture(0.33, 0.51, 0.49, 1)
end

function layout.RowTint(texture, index, selected)
    if selected then
        texture:SetColorTexture(0.14, 0.26, 0.25, 1)
    elseif index % 2 == 0 then
        texture:SetColorTexture(0.078, 0.108, 0.14, 1)
    else
        texture:SetColorTexture(0.092, 0.128, 0.16, 1)
    end
end

function layout.StyleInput(edit)
    edit:EnableMouse(true)
    edit:SetFontObject(GameFontHighlight)
    edit:SetTextInsets(7, 7, 0, 0)
    local rim = edit:CreateTexture(nil, "BACKGROUND", nil, 1)
    rim:SetAllPoints()
    rim:SetColorTexture(0.26, 0.35, 0.42, 1)
    local fill = edit:CreateTexture(nil, "BACKGROUND", nil, 2)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.029, 0.046, 0.063, 1)
    edit:HookScript("OnEditFocusGained", function()
        rim:SetColorTexture(0.44, 0.74, 0.65, 1)
    end)
    edit:HookScript("OnEditFocusLost", function()
        rim:SetColorTexture(0.26, 0.35, 0.42, 1)
    end)
end

local attached = {}
local isSecret = issecretvalue or function() return false end
local viewportMargin = 24

local function finite(value)
    return not isSecret(value) and type(value) == "number" and value > -math.huge and value < math.huge
end

local function clamp(value, maximum)
    return math.max(-maximum, math.min(maximum, value))
end

local function locked(frame)
    if type(frame.IsProtected) ~= "function" or type(InCombatLockdown) ~= "function" then return false end
    local combat = InCombatLockdown()
    if not isSecret(combat) and not combat then return false end
    local ok, protected = pcall(frame.IsProtected, frame)
    return not ok or isSecret(protected) or protected == true
end

function layout.Fit(frame, width, height)
    if not UIParent or not finite(width) or not finite(height) or width <= 0 or height <= 0 then return false end
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    if not finite(screenWidth) or not finite(screenHeight)
        or screenWidth <= viewportMargin or screenHeight <= viewportMargin or locked(frame) then return false end
    frame:SetScale(math.min(1, (screenWidth - viewportMargin) / width, (screenHeight - viewportMargin) / height))
    return true
end

local function screenSizeInFrameUnits(frame)
    local frameScale, screenScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not finite(frameScale) or not finite(screenScale) or frameScale <= 0 or screenScale <= 0
        or not finite(width) or not finite(height) or width <= 0 or height <= 0 then
        return nil
    end
    local ratio = screenScale / frameScale
    local scaledWidth, scaledHeight = width * ratio, height * ratio
    if finite(scaledWidth) and finite(scaledHeight) and scaledWidth > 0 and scaledHeight > 0 then
        return scaledWidth, scaledHeight, ratio
    end
end

local function restore(frame, position, placed)
    local x, y = 0, 0
    local width, height = screenSizeInFrameUnits(frame)
    local frameWidth, frameHeight = frame:GetWidth(), frame:GetHeight()
    local geometry = width ~= nil and finite(frameWidth) and finite(frameHeight) and frameWidth > 0 and frameHeight > 0
    if not geometry and placed then return false end
    if geometry and not isSecret(position) and type(position) == "table"
        and finite(position.x) and finite(position.y) then
        x = clamp(clamp(position.x, 0.5) * width, math.max(0, (width - frameWidth) / 2))
        y = clamp(clamp(position.y, 0.5) * height, math.max(0, (height - frameHeight) / 2))
    end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    frame:SetUserPlaced(true)
    return true
end

local function readPosition(frame)
    local x, y = frame:GetCenter()
    local screenX, screenY = UIParent:GetCenter()
    local width, height, ratio = screenSizeInFrameUnits(frame)
    if width and finite(x) and finite(y) and finite(screenX) and finite(screenY) then
        -- Save the center as a fraction of the UI viewport, independently of frame scale.
        return {
            x = clamp((x - screenX * ratio) / width, 0.5),
            y = clamp((y - screenY * ratio) / height, 0.5),
        }
    end
end

local function save(frame, state)
    local position = state.dropPosition or readPosition(frame)
    if position then
        state.settings[state.key] = position
        state.dropPosition = nil
        state.pendingSave = nil
        return true
    end
    state.pendingSave = true
end

local function stop(frame, state)
    if not state.dragging then return end
    state.dragging, state.deferredStop = false, nil
    frame:StopMovingOrSizing()
end

local function stopAndSave(frame, state)
    if not state.dragging then return end
    if locked(frame) then
        if not state.deferredStop then state.dropPosition = readPosition(frame) end
        state.deferredStop = true
        return
    end
    stop(frame, state)
    save(frame, state)
end

function layout.Reflow(frame, beforeRestore)
    local state = attached[frame]
    if not state then return false end
    if state.dragging or locked(frame) or (state.pendingSave and not save(frame, state)) then
        state.deferredReflow = true
        if beforeRestore then state.deferredFit = beforeRestore end
        return false
    end
    beforeRestore = beforeRestore or state.deferredFit
    state.deferredFit, state.deferredReflow = nil, nil
    if beforeRestore then beforeRestore(frame) end
    local position = state.settings[state.key]
    if not isSecret(position) and not position then position = state.defaultPosition end
    if state.dragging or locked(frame) then
        state.deferredReflow = true
        return false
    end
    if not restore(frame, position, state.placed) then
        state.deferredReflow = true
        state.deferredFit = state.deferredFit or beforeRestore
        return false
    end
    state.placed = true
    return true
end

function layout.Attach(frame, handle, settings, key, defaultPosition)
    local state = attached[frame]
    if state then return state.handle == handle and state.settings == settings and state.key == key end
    if locked(frame) then return false end

    state = { handle = handle, settings = settings, key = key, defaultPosition = defaultPosition }
    attached[frame] = state
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:SetDontSavePosition(true)
    layout.Reflow(frame)

    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:HookScript("OnDragStart", function(_, button)
        if state.dragging or (button and button ~= "LeftButton") or locked(frame) then return end
        frame:StartMoving()
        state.dragging = true
    end)
    handle:HookScript("OnDragStop", function()
        if not state.dragging then return end
        stopAndSave(frame, state)
        layout.Reflow(frame)
    end)
    frame:HookScript("OnShow", function()
        layout.Reflow(frame)
    end)
    frame:HookScript("OnHide", function()
        stopAndSave(frame, state)
    end)
    return true
end

function layout.Reset(frame, settings, key)
    local state = attached[frame]
    if not state or state.settings ~= settings or state.key ~= key or locked(frame) then return false end
    stop(frame, state)
    state.pendingSave = nil
    state.dropPosition = nil
    settings[key] = nil
    return layout.Reflow(frame)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    for frame, state in pairs(attached) do
        if event == "PLAYER_LOGOUT" or state.deferredStop then stopAndSave(frame, state) end
        if event == "PLAYER_LOGOUT" and state.dropPosition then state.settings[state.key] = state.dropPosition end
        if event == "PLAYER_LOGOUT" and state.pendingSave and not state.dragging then save(frame, state) end
        if event == "PLAYER_REGEN_ENABLED" and state.deferredReflow then layout.Reflow(frame) end
    end
end)
