-- Catalogue validation follows the Antrakt Fonts independent consumer example.
local _, addon = ...
local Fonts = {}
addon.Fonts = Fonts
local baselineID = "antrakt-ui-sans"
local baselinePath = "Interface\\AddOns\\AntraktFonts\\fonts\\AntraktUISans.ttf"

local fields = {enUS='latin',deDE='latin',esES='latin',esMX='latin',frFR='latin',itIT='latin',ptBR='latin',
    ruRU='cyrillic',koKR='hangul',zhCN='hans',zhTW='hant'}
local glyphs = {'latin','cyrillic','hans','hant','hangul','japanese'}
local function clean(value, kind)
    local ok, result = pcall(function()
        return type(value) == kind and (type(_G.issecretvalue) ~= 'function' or not _G.issecretvalue(value))
    end)
    return ok and result == true
end
local function text(value, limit)
    return clean(value,'string') and #value > 0 and #value <= limit and not value:find('[%c\127]')
end
local function plain(value) return clean(value,'table') and getmetatable(value) == nil end
local provider, getCatalog, records, byID = nil, nil, {}, {}
local comparison, loading
local function sharedMethod(key)
    if not provider or not rawequal(rawget(_G, "AntraktFonts"), provider) then return end
    local method = rawget(provider, key)
    if clean(method, "function") then return method end
end

local function supports(font, locale)
    local field = fields[locale]
    if not field then return false end
    if font.region then
        if locale == 'zhCN' or locale == 'zhTW' then
            if font.region ~= locale then return false end
        elseif font.region == 'zhTW' then return false end
    end
    if not font[field] and not (field == 'latin' and font.latinLocales and font.latinLocales[locale]) then return false end
    local check = sharedMethod("SupportsLocale")
    if not check then return true end
    local ok, covered = pcall(check, font.id, locale)
    return not ok or not clean(covered, "boolean") or covered
end
local function readCatalog(getCatalog)
    local catalog = getCatalog()
    if not plain(catalog) or catalog.formatMajor ~= 1 or not text(catalog.catalogRevision,64)
        or #catalog.catalogRevision ~= 64 or not catalog.catalogRevision:match('^[a-f0-9]+$')
        or not plain(catalog.fonts) then return nil end
    local count = 0
    for key in pairs(catalog.fonts) do
        count = count + 1
        if count > 256 or not clean(key,'number') or key % 1 ~= 0 or key < 1 or key > 256 then return nil end
    end
    if count == 0 then return nil end
    local list, ids, files = {}, {}, {}
    for index = 1,count do
        local font = catalog.fonts[index]
        if not plain(font) or not text(font.id,64) or not font.id:match('^[a-z0-9][a-z0-9%-]*$')
            or font.id == "auto" or font.id == baselineID or ids[font.id]
            or not text(font.name,128) or not text(font.file,128)
            or not font.file:match('^[A-Za-z0-9_.%-]+%.[to]tf$') or files[font.file:lower()]
            or font.path ~= 'Interface\\AddOns\\AntraktFonts\\fonts\\' .. font.file
            or not text(font.sha256,64) or #font.sha256 ~= 64 or not font.sha256:match('^[a-f0-9]+$') then return nil end
        local copy = {id=font.id,name=font.name,path=font.path,region=font.region}
        for _,field in ipairs(glyphs) do
            if not clean(font[field],'boolean') then return nil end
            copy[field] = font[field]
        end
        if font.region ~= nil and font.region ~= 'zhCN' and font.region ~= 'zhTW' then return nil end
        if font.latinLocales ~= nil then
            if not plain(font.latinLocales) then return nil end
            copy.latinLocales = {}
            local total = 0
            for code,value in pairs(font.latinLocales) do
                total = total + 1
                if total > 7 or not clean(code,'string') or fields[code] ~= 'latin' or not clean(value,'boolean') or value ~= true then return nil end
                copy.latinLocales[code] = true
            end
        end
        ids[font.id], files[font.file:lower()] = copy, true
        list[#list+1] = copy
    end
    local shared = catalog.baseline
    if plain(shared) and shared.id == baselineID and shared.path == baselinePath
        and text(shared.name, 128) and not files["antraktuisans.ttf"] then
        local face = {id=baselineID, name=shared.name, path=baselinePath}
        for _, field in ipairs(glyphs) do
            if not clean(shared[field], 'boolean') or not shared[field] then return list, ids end
            face[field] = true
        end
        list[#list+1], ids[baselineID] = face, face
    end
    return list, ids
end
function Fonts.Refresh()
    local current = rawget(_G, "AntraktFonts")
    if not plain(current) then current = nil end
    local getter = current and rawget(current, "GetCatalog")
    if not clean(getter, "function") then getter = nil end
    comparison = nil
    local unchanged = current == provider and getter == getCatalog
    -- A provider that failed during loading can recover without replacing its getter.
    if unchanged and (not getter or loading or #records > 0) then return false end
    provider, getCatalog = current, getter
    records, byID, loading = {}, {}, getter ~= nil
    if getter then
        local request = byID
        local ok, list, index = pcall(readCatalog, getter)
        if byID ~= request then return false end
        loading = false
        if ok and list then
            records, byID = list, index
        elseif unchanged then
            return false
        end
    end
    return true
end

Fonts.Refresh()

function Fonts.SharedBaseline()
    local face = byID[baselineID]
    return face and face.path == baselinePath and face
end

function Fonts.Get(id, locale)
    local font = byID[id]
    if font and supports(font, locale) then return font end
end

function Fonts.List(locale)
    local list = {}
    for _, font in ipairs(records) do
        if supports(font, locale) then list[#list + 1] = font end
    end
    return list
end

function Fonts.PickerHint(locale)
    local hint = sharedMethod("PickerHint")
    if hint and sharedMethod("OpenPicker") then
        local ok, message = pcall(hint, locale)
        if ok and text(message, 256) then return message end
    end
end

local function visible(owner)
    local ok, shown = pcall(owner.IsVisible, owner)
    return ok and clean(shown, "boolean") and shown
end

function Fonts.Compare(owner, onApplied)
    local token = {}
    comparison = token
    local open = sharedMethod("OpenPicker")
    if not open or not visible(owner) then return false end
    local locale = addon.Localization
    local code, catalog = locale.Resolve(), byID
    local items, allowed = {}, {}
    for _, face in ipairs(locale.ListFonts()) do
        items[#items + 1] = { path = face.path, favorite = locale.IsFontFavorite(face.id) }
        allowed[face.id] = face.path
    end
    if #items == 0 then return false end
    local _, size, flags = owner:GetFontString():GetFont()
    local active
    local ok, opened = pcall(open, {
        owner = owner, locale = code, choices = items, selected = locale.GetFontChoice(), size = size, flags = flags,
        onSelect = function(path, id)
            if not active or comparison ~= token or not text(id, 64) or not text(path, 256)
                or allowed[id] ~= path then return false end
            -- Visibility checks and font changes can both re-enter this callback.
            active = false
            if not visible(owner) or addon.RecruitmentWindow.InCombat() or sharedMethod("OpenPicker") ~= open
                or catalog ~= byID or locale.Resolve() ~= code or comparison ~= token
                or not locale.SetFontChoice(id) then return false end
            onApplied()
            return true
        end,
    })
    active = comparison == token and ok and clean(opened, "boolean") and opened
    return active
end
