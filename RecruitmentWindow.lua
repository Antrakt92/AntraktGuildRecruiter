local _, addon = ...
local layout = {}
addon.RecruitmentWindow = layout

local surface = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

function layout.Style(frame, headerHeight)
    frame:SetBackdrop(surface)
    frame:SetBackdropColor(0.075, 0.074, 0.070, 1)
    frame:SetBackdropBorderColor(0.30, 0.28, 0.24, 1)
    if not headerHeight then return end
    local header = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(headerHeight)
    header:SetColorTexture(0.101, 0.097, 0.088, 1)
    local edge = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("TOPRIGHT", -1, -1)
    edge:SetHeight(1)
    edge:SetColorTexture(0.49, 0.39, 0.26, 1)
    return header
end

function layout.Rule(parent, left, right, y)
    local line = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
    line:SetPoint("TOPLEFT", left, y)
    line:SetPoint("TOPRIGHT", -right, y)
    line:SetHeight(1)
    line:SetColorTexture(0.25, 0.23, 0.20, 1)
    return line
end

local tabMarks = setmetatable({}, { __mode = "k" })

function layout.MarkTab(button)
    local mark = button:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("BOTTOMLEFT", 5, 0)
    mark:SetPoint("BOTTOMRIGHT", -5, 0)
    mark:SetHeight(2)
    mark:SetColorTexture(0.86, 0.66, 0.37, 1)
    mark:Hide()
    tabMarks[button] = mark
end

local controls = {
    plain = { {0.14, 0.13, 0.12, 1}, {0.30, 0.27, 0.23, 1}, {0.93, 0.90, 0.84} },
    primary = { {0.26, 0.34, 0.25, 1}, {0.43, 0.51, 0.38, 1}, {0.96, 0.96, 0.88} },
    danger = { {0.27, 0.16, 0.14, 1}, {0.46, 0.30, 0.25, 1}, {1, 0.82, 0.76} },
    active = { {0.24, 0.19, 0.13, 1}, {0.43, 0.33, 0.21, 1}, {1, 0.86, 0.63} },
    menuRow = { {0.10, 0.097, 0.088, 0}, {0, 0, 0, 0}, {0.93, 0.90, 0.84} },
    tab = { {0.10, 0.097, 0.088, 0}, {0, 0, 0, 0}, {0.74, 0.71, 0.65} },
    current = { {0.17, 0.15, 0.12, 0.65}, {0, 0, 0, 0}, {1, 0.87, 0.64} },
    disabled = { {0.11, 0.10, 0.09, 1}, {0.21, 0.19, 0.16, 1}, {0.55, 0.52, 0.47} },
}

function layout.PaintControl(button, caption, style, hover)
    local colors = controls[style]
    local fill = colors[1]
    local lift = hover and 0.035 or 0
    button:SetBackdropColor(fill[1] + lift, fill[2] + lift, fill[3] + lift, hover and 1 or fill[4])
    button:SetBackdropBorderColor(unpack(colors[2]))
    caption:SetTextColor(unpack(colors[3]))
    local mark = tabMarks[button]
    if mark then mark:SetShown(style == "current") end
end

function layout.RowTint(texture, index, selected)
    if selected then
        texture:SetColorTexture(0.23, 0.18, 0.12, 1)
    elseif index % 2 == 0 then
        texture:SetColorTexture(0.103, 0.099, 0.090, 1)
    else
        texture:SetColorTexture(0.083, 0.080, 0.074, 1)
    end
end

function layout.StyleInput(edit)
    edit:EnableMouse(true)
    edit:SetFontObject(GameFontHighlight)
    edit:SetTextInsets(7, 7, 0, 0)
    local rim = edit:CreateTexture(nil, "BACKGROUND", nil, 1)
    rim:SetAllPoints()
    rim:SetColorTexture(0.34, 0.30, 0.25, 1)
    local fill = edit:CreateTexture(nil, "BACKGROUND", nil, 2)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.052, 0.051, 0.047, 1)
    edit:HookScript("OnEditFocusGained", function()
        rim:SetColorTexture(0.79, 0.62, 0.37, 1)
    end)
    edit:HookScript("OnEditFocusLost", function()
        rim:SetColorTexture(0.34, 0.30, 0.25, 1)
    end)
end

local attached = {}
local dockRequests = setmetatable({}, { __mode = "k" })
local isSecret = issecretvalue or function() return false end
local viewportMargin = 24

function layout.Decimal(text, digits)
    if isSecret(text) or type(text) ~= "string" then return end
    if #text <= digits and text:match("^%d+$") then return tonumber(text) end
end

-- Keep an intentional blank distinct from a failed read (rank overrides use both).
function layout.ReadDecimal(field, digits)
    local ok, text = pcall(field.GetText, field)
    if not ok or isSecret(text) then return end
    if text == "" then return nil, true end
    return layout.Decimal(text, digits)
end

local function finite(value)
    return not isSecret(value) and type(value) == "number" and value > -math.huge and value < math.huge
end

function layout.ClassIconAppearance(token)
    if isSecret(token) or type(token) ~= "string" or not token:match("^[A-Z]+$") then return end
    local atlas = "classicon-" .. token:lower()
    local lookup = C_Texture and C_Texture.GetAtlasInfo
    if type(lookup) == "function" then
        local ok, info = pcall(lookup, atlas)
        if ok and not isSecret(info) and type(info) == "table" then return atlas end
    end
    local grid = CLASS_ICON_TCOORDS
    local coords = not isSecret(grid) and type(grid) == "table" and grid[token]
    if isSecret(coords) or type(coords) ~= "table" then return end
    for index = 1, 4 do
        local value = coords[index]
        if not finite(value) or value < 0 or value > 1 then return end
    end
    return nil, coords
end

function layout.PaintClassIcon(icon, atlas, coords)
    icon:SetShown(atlas ~= nil or coords ~= nil)
    if atlas then
        icon:SetAtlas(atlas)
    elseif coords then
        icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        icon:SetTexCoord(unpack(coords, 1, 4))
    end
end

local function clamp(value, maximum)
    return math.max(-maximum, math.min(maximum, value))
end

function layout.InCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, combat = pcall(InCombatLockdown)
    return not ok or isSecret(combat) or not not combat
end

local function locked(frame)
    if type(frame.IsProtected) ~= "function" or not layout.InCombat() then return false end
    local ok, protected = pcall(frame.IsProtected, frame)
    return not ok or isSecret(protected) or protected == true
end

function layout.Fit(frame, width, height)
    local dock = dockRequests[frame]
    if (dock and frame.workspace) or not UIParent or not finite(width) or not finite(height)
        or width <= 0 or height <= 0 then return false end
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    if not finite(screenWidth) or not finite(screenHeight)
        or screenWidth <= viewportMargin or screenHeight <= viewportMargin or locked(frame)
        or dockRequests[frame] ~= dock then return false end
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

local function restore(frame, position, state, request)
    local x, y = 0, 0
    local width, height = screenSizeInFrameUnits(frame)
    local frameWidth, frameHeight = frame:GetWidth(), frame:GetHeight()
    local geometry = width ~= nil and finite(frameWidth) and finite(frameHeight) and frameWidth > 0 and frameHeight > 0
    if state.reflow ~= request or (not geometry and state.placed) then return false end
    local saved = not isSecret(position) and type(position) == "table" and position
    local savedTop = state.topOffset and saved and finite(saved.top) and saved.top
    if geometry and saved and finite(saved.x) and (savedTop or finite(saved.y)) then
        x = clamp(clamp(saved.x, 0.5) * width, math.max(0, (width - frameWidth) / 2))
        if not savedTop then y = clamp(saved.y, 0.5) * height end
    end
    if state.topOffset then
        -- Interpret legacy center offsets using the initial window height.
        y = y + state.topOffset
        if geometry then
            if savedTop then y = clamp(savedTop, 0.5) * height end
            local reservedHeight = math.max(frameHeight, state.reservedHeight or 0)
            y = math.min(height / 2, math.max(reservedHeight - height / 2, y))
        end
    elseif geometry then
        y = clamp(y, math.max(0, (height - frameHeight) / 2))
    end
    frame:ClearAllPoints()
    if state.reflow ~= request then return false end
    frame:SetPoint(state.topOffset and "TOP" or "CENTER", UIParent, "CENTER", x, y)
    if state.reflow ~= request then return false end
    frame:SetUserPlaced(true)
    return true
end

local function readPosition(frame, state)
    local x, y = frame:GetCenter()
    local screenX, screenY = UIParent:GetCenter()
    local width, height, ratio = screenSizeInFrameUnits(frame)
    if width and finite(x) and finite(y) and finite(screenX) and finite(screenY) then
        local centerY = y - screenY * ratio
        local position = {
            x = clamp((x - screenX * ratio) / width, 0.5),
            y = clamp(centerY / height, 0.5),
        }
        if state.topOffset then
            local frameHeight = frame:GetHeight()
            if not finite(frameHeight) or frameHeight <= 0 then return end
            position.top = clamp((centerY + frameHeight / 2) / height, 0.5)
        end
        return position
    end
end

local function save(frame, state)
    local request = state.reflow
    local position = state.dropPosition or readPosition(frame, state)
    if state.reflow ~= request then return false end
    if position then
        state.settings[state.key] = position
        state.matchedPosition = nil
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
    local drag = state.dragging
    if not drag then return end
    local protected = locked(frame)
    if state.dragging ~= drag then return end
    if protected then
        if not state.deferredStop then
            local position = readPosition(frame, state)
            if state.dragging ~= drag then return end
            if not state.deferredStop then state.dropPosition = position end
        end
        state.deferredStop = true
        return
    end
    local request = state.reflow
    stop(frame, state)
    if state.reflow == request and not state.dragging then save(frame, state) end
end

function layout.Reflow(frame, beforeRestore)
    if frame.workspace then return true end
    local state = attached[frame]
    if not state then return false end
    local request = {}
    state.reflow = request
    local defer = state.dragging or locked(frame) or (state.pendingSave and not save(frame, state))
    if state.reflow ~= request then return false end
    if defer then
        state.deferredReflow = true
        if beforeRestore then state.deferredFit = beforeRestore end
        return false
    end
    beforeRestore = beforeRestore or state.deferredFit
    state.deferredFit, state.deferredReflow = nil, nil
    if beforeRestore then beforeRestore(frame) end
    if state.reflow ~= request then return false end
    local position = state.matchedPosition or state.settings[state.key]
    if not isSecret(position) and not position then position = state.defaultPosition end
    defer = state.dragging or locked(frame)
    if state.reflow ~= request then return false end
    if defer then
        state.deferredReflow = true
        return false
    end
    local placed = restore(frame, position, state, request)
    if state.reflow ~= request then return false end
    if not placed then
        state.deferredReflow = true
        state.deferredFit = state.deferredFit or beforeRestore
        return false
    end
    state.placed = true
    return true
end

function layout.Dock(frame, workspace)
    workspace = workspace or false
    if frame.workspace == workspace then return end
    local request = {}
    dockRequests[frame] = request
    local state = attached[frame]
    if workspace and state then
        stopAndSave(frame, state)
        if dockRequests[frame] ~= request then return end
        -- A failed geometry read must not be retried against the docked coordinates.
        state.pendingSave = nil
    end
    -- Reparenting invalidates an in-progress restore against the previous parent.
    if state then state.reflow = request end
    frame.workspace = workspace
    frame:SetParent(workspace or UIParent)
    if dockRequests[frame] ~= request then return end
    frame:SetFrameStrata(workspace and "FULLSCREEN" or "DIALOG")
    if dockRequests[frame] ~= request then return end
    frame:SetScale(1)
    if dockRequests[frame] ~= request then return end
    frame:SetClampedToScreen(not workspace)
    if dockRequests[frame] ~= request then return end
    frame:ClearAllPoints()
    if dockRequests[frame] == request and workspace then frame:SetPoint("TOPLEFT", workspace, "TOPLEFT") end
end

function layout.MatchPosition(frame, source)
    local state, sourceState = attached[frame], attached[source]
    if not state or locked(frame) then return false end
    local positioned = state.matchedPosition ~= nil
    state.matchedPosition = sourceState and readPosition(source, sourceState) or nil
    if positioned or state.matchedPosition then return layout.Reflow(frame) end
    return true
end

function layout.Attach(frame, handle, settings, key, defaultPosition, anchorTop)
    local state = attached[frame]
    if state then return state.handle == handle and state.settings == settings and state.key == key end
    if locked(frame) then return false end

    state = { handle = handle, settings = settings, key = key, defaultPosition = defaultPosition }
    if anchorTop then
        local height = frame:GetHeight()
        if not finite(height) or height <= 0 then return false end
        state.topOffset = height / 2
        -- Leave room for taller views even when this window is dragged while short.
        if finite(anchorTop) and anchorTop > 0 then state.reservedHeight = anchorTop end
    end
    attached[frame] = state
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:SetDontSavePosition(true)
    layout.Reflow(frame)

    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:HookScript("OnDragStart", function(_, button)
        if (button and button ~= "LeftButton") or locked(frame) or frame.workspace or state.dragging then return end
        local drag = {}
        state.dragging = drag
        local ok, reason = pcall(frame.StartMoving, frame)
        if not ok then
            if state.dragging == drag then state.dragging = false end
            error(reason, 0)
        end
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
    state.matchedPosition = nil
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
