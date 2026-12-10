-- Catalogue validation follows the Antrakt Fonts independent consumer example.
local addonName, addon = ...
local Fonts = {}
addon.Fonts = Fonts
Fonts.baseline = "Interface\\AddOns\\" .. addonName .. "\\Media\\fonts\\AntraktUISans.ttf"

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
local function supports(font, locale)
    local field = fields[locale]
    if not field then return false end
    if font.region then
        if locale == 'zhCN' or locale == 'zhTW' then
            if font.region ~= locale then return false end
        elseif font.region == 'zhTW' then return false end
    end
    return font[field] == true or (field == 'latin' and font.latinLocales and font.latinLocales[locale] == true)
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
            or ids[font.id] or not text(font.name,128) or not text(font.file,128)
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
    return list, ids
end
local provider, getCatalog, records, byID = nil, nil, {}, {}

function Fonts.Refresh()
    local current = rawget(_G, "AntraktFonts")
    if not plain(current) then current = nil end
    local getter = current and rawget(current, "GetCatalog")
    if not clean(getter, "function") then getter = nil end
    if current == provider and getter == getCatalog then return false end
    provider, getCatalog = current, getter
    records, byID = {}, {}
    if getter then
        local ok, list, index = pcall(readCatalog, getter)
        if ok and list then records, byID = list, index end
    end
    return true
end

Fonts.Refresh()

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
