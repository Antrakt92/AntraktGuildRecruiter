local root = assert(arg[1], "pass the addon directory")

local function equal(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local available = { ["Fonts\\ARIALN.TTF"] = true, ["Fonts\\bHEI00M.ttf"] = true }
local function font(void)
    return {
        SetFont = function(self, path, size)
            if not available[path] then return false end
            self.path, self.size = path:gsub("\\", "/"), size
            if not void then return true end
        end,
        GetFont = function(self) return self.path, self.size, "" end,
        SetText = function(self, text) self.text = text end,
    }
end

local addon = {}
GuildWelcomeForeverDB = {}
GetLocale = function() return "enGB" end
CreateFont = function(name)
    equal(name, "GuildWelcomeForeverLocaleFontProbe")
    return font(true)
end
assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
local Locale = addon.Localization
assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", addon)

do
    local saved = GuildWelcomeForeverDB
    for _, malformed in ipairs({ true, 7, "malformed" }) do
        GuildWelcomeForeverDB = malformed
        equal(Locale.Get(), "auto")
        equal(Locale.GetMessageLanguage(), "auto")
        assert(not Locale.Set("ruRU") and not Locale.SetMessageLanguage("ruRU"))
        equal(GuildWelcomeForeverDB, malformed)
    end
    GuildWelcomeForeverDB = saved
end

local control = font()
assert(Locale.Font(control, 14))
Locale.Bind(control, "Кандидаты")
equal(control.text, "Candidates")
assert(Locale.Set("zhCN"))
equal(Locale.Get(), "zhCN")
equal(Locale.Text("Старт"), "Start")
equal(control.text, "Candidates")
equal(control.path, "Fonts/ARIALN.TTF")
equal(Locale.Name("zhCN", false), "Chinese (Simplified)")

assert(Locale.Set("zhTW"))
equal(Locale.Get(), "zhTW")
equal(Locale.Text("Старт"), "開始")
equal(Locale.Text("Арсений"), "亞歷克斯")
equal(control.path, "Fonts/bHEI00M.ttf")
assert(control.text ~= "Candidates")

assert(Locale.Set("deDE"))
equal(Locale.Text("Арсений"), "Alex")
equal((Locale.Text("Далее %d–%d")):format(2, 60), "Nächster Bereich: 2–60")

do
    local rebound = font()
    Locale.Bind(rebound, "Кандидаты")
    Locale.Bind(rebound, "Literal character name")
    assert(Locale.Set("enUS"))
    equal(rebound.text, "Literal character name")
end

CreateFont = nil
GuildWelcomeForeverDB.forceLocale = nil
assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
Locale = addon.Localization
assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", addon)
control = font()
Locale.Font(control, 14)
Locale.Bind(control, "Кандидаты")
assert(Locale.Set("zhCN"))
equal(control.text, "Candidates")
equal(control.path, "Fonts/ARIALN.TTF")

available["Fonts\\2002.TTF"] = true
available["Fonts\\ARKai_T.ttf"] = true
CreateFont = function() return font(true) end
assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
Locale = addon.Localization
assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", addon)
assert(Locale.Set("zhTW"))
equal(Locale.Text("Маг"), "法師")
assert(Locale.Set("enUS"))
equal(Locale.Text("Маг"), "Mage")
equal(Locale.Text("Список «Не писать»"), "Contact exclusions")
equal(Locale.Text("Исключения"), "Removals")
local shortHint = "Проверь адресата и нажми Enter."
local fallbackHint = shortHint .. " Чтобы отклик попал в очередь, отправь подготовленный текст."
for _, key in ipairs(Locale.Options) do
    if key ~= "auto" then
        assert(Locale.Set(key))
        local short, fallback = Locale.Text(shortHint), Locale.Text(fallbackHint)
        assert(#fallback > #short and fallback:sub(1, #short) == short, key .. " must explain the legacy fallback")
        if key ~= "enUS" and key ~= "ruRU" then
            assert(short ~= "Check the recipient and press Enter." and short ~= shortHint, key .. " must localize the short hint")
            local stats = Locale.Text("Статистика гильдии")
            assert(stats ~= "Guild statistics" and stats ~= "Статистика гильдии", key .. " must localize guild statistics")
            local replies = Locale.Text("Принимать «+» из Общего")
            assert(replies ~= "Accept “+” from General" and replies ~= "Принимать «+» из Общего",
                key .. " must localize the General reply setting")
            local exclusion = Locale.Text("Игрок в списке «Не писать».")
            assert(exclusion ~= "Player is on the do-not-contact list." and exclusion ~= "Игрок в списке «Не писать».",
                key .. " must localize contact exclusions")
        end
        assert(Locale.Text("На 60-м уровне"):find("60", 1, true))
        if key ~= "ruRU" then assert(Locale.Text("Общий чат") ~= "Общий чат") end
        assert(Locale.Text("Загружено участников: %d"):format(73):find("73", 1, true))
        assert(Locale.Text("В диапазоне: %d"):format(42):find("42", 1, true))
        assert(Locale.Text("%s состава"):format("25.0%"):find("25.0%", 1, true))
        assert(Locale.Text("За %d дн. ×"):format(2):find("2", 1, true))
        assert(Locale.Text("%s добавлен в исключения."):format("Alex"):find("Alex", 1, true))
    end
end

do
    local changing = font()
    local setFont = changing.SetFont
    STANDARD_TEXT_FONT = "Fonts\\ARIALN.TTF"
    function changing:SetFont(path, size)
        local applied = setFont(self, path, size)
        self.SetFont = setFont
        assert(Locale.Font(self, size, "zhCN"))
        return applied
    end
    Locale.Font(changing, 14, "enUS")
    equal(changing.path, "Fonts/ARKai_T.ttf")
    STANDARD_TEXT_FONT = nil
end

do
    local caption = font()
    assert(Locale.Set("koKR") and Locale.SetMessageLanguage("enUS"))
    Locale.PaintTemplateSet(caption)
    equal(caption.path, "Fonts/2002.TTF")
    equal(caption.text, "세트 · English")
    assert(Locale.Set("enUS") and Locale.SetMessageLanguage("frFR"))
    local setFont = caption.SetFont
    function caption:SetFont(path, size)
        self.SetFont = setFont
        assert(Locale.SetMessageLanguage("deDE"))
        Locale.PaintTemplateSet(self)
        return setFont(self, path, size)
    end
    Locale.PaintTemplateSet(caption)
    Locale.PaintTemplateSet(caption)
    equal(caption.text, "Set · Deutsch")
end

do
    local face = { id = "shared", path = "Shared.ttf" }
    local enabled = false
    available[face.path], available["Fonts\\2002.TTF"] = true, nil
    local isolated = { Fonts = {
        Refresh = function() enabled = not enabled return true end,
        SharedBaseline = function() return enabled and face end,
        Get = function(id) if enabled and id == face.id then return face end end,
        List = function() return enabled and {face} or {} end,
    } }
    GuildWelcomeForeverDB = {forceLocale = "koKR"}
    assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", isolated)
    assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", isolated)
    local locale, label = isolated.Localization, font()
    locale.Font(label, 14)
    locale.Bind(label, "Старт")
    equal(label.text, "Start")
    locale.RefreshFonts()
    equal(label.path, face.path)
    equal(label.text, "시작")
    locale.RefreshFonts()
    equal(label.text, "Start")
    equal(locale.MessageLocale(), "koKR")
    available[face.path], available["Fonts\\2002.TTF"] = nil, true
end

do
    GetLocale = function() return "enUS" end
    CreateFont = function()
        local probe = font()
        probe.SetFont = function() return true end
        probe.GetFont = function() return nil end
        return probe
    end
    GuildWelcomeForeverDB = {}
    assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", addon)
    Locale = addon.Localization
    assert(loadfile(root .. "/LocalizationTranslations.lua"))("GuildWelcomeForever", addon)
    assert(Locale.Set("koKR"))
    equal(Locale.Text("Старт"), "Start")
    equal(Locale.MessageLocale(), "koKR")
end

do
    local isolated, picker, ready = {}, nil, false
    isolated.RecruitmentWindow = { InCombat = function() return false end }
    local face = {
        file = "Test.ttf", path = "Interface\\AddOns\\AntraktFonts\\fonts\\Test.ttf",
        id = "test", name = "Test", sha256 = string.rep("a", 64),
        latin = true, cyrillic = true, hangul = false, hans = false, hant = false, japanese = false,
    }
    available[face.path] = true
    GuildWelcomeForeverDB = { recruiterFont = face.id }
    CreateFont = function() return font(true) end
    local reads = 0
    AntraktFonts = {
        GetCatalog = function()
            reads = reads + 1
            if reads == 1 then isolated.Fonts.Refresh() end
            if not ready then error("provider not ready") end
            return { formatMajor = 1, catalogRevision = string.rep("a", 64), fonts = { face } }
        end,
        OpenPicker = function(options) picker = options return true end,
    }
    assert(loadfile(root .. "/RecruiterFonts.lua"))("GuildWelcomeForever", isolated)
    assert(loadfile(root .. "/Localization.lua"))("GuildWelcomeForever", isolated)
    equal(reads, 1)
    local locale, label = isolated.Localization, font()
    locale.Font(label, 14)
    equal(locale.EffectiveFontChoice(), "auto")
    ready = true
    locale.RefreshFonts()
    equal(locale.EffectiveFontChoice(), face.id)
    equal(label.path, (face.path:gsub("\\", "/")))
    assert(locale.SetFontChoice("auto"))

    local owner = { GetFontString = function() return label end }
    local count = 0
    local function applied() count = count + 1 end
    local function compare() return isolated.Fonts.Compare(owner, applied) end
    for _, unavailable in ipairs({ function() error("unknown") end, function() return {} end }) do
        owner.IsVisible = unavailable
        assert(not compare() and not picker)
    end
    owner.IsVisible = function() return true end
    assert(compare())
    local obsolete = picker
    assert(compare())
    assert(not obsolete.onSelect(face.path, face.id))
    equal(GuildWelcomeForeverDB.recruiterFont, nil)

    function owner:IsVisible()
        self.IsVisible = function() return true end
        picker.onSelect(face.path, face.id)
        return true
    end
    local setFont = label.SetFont
    function label:SetFont(...)
        self.SetFont = setFont
        picker.onSelect(face.path, face.id)
        return setFont(self, ...)
    end
    assert(picker.onSelect(face.path, face.id))
    equal(count, 1)
    equal(locale.EffectiveFontChoice(), face.id)
    assert(not picker.onSelect(face.path, face.id))
end

print("Localization: live language, catalog samples and script font fallback passed")
