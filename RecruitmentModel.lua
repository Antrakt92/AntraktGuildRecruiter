local _, addon = ...
local Locale = addon.Localization
local L = Locale.Text
local Model = {}
Model.__index = Model
addon.RecruitmentModel = Model

Model.DefaultTemplate = "Привет, {first}! Набираем в {guild}. Мечи большие, намерения сомнительные. Качаемся вместе. Хочешь к нам? Ответь ginv."
local compactDefaultTemplate = "Привет, {first}! Набираем в {guild}. Для приглашения ответь ginv."
local legacyWelcome = "Добро пожаловать в {guild}, {name}! Сомнительные намерения уже одобрены."
local messageDefaults = {
    enUS = { "Hi {first}! {guild} is recruiting. Interested? Reply ginv and I'll invite you.", "Welcome to {guild}, {name}!" },
    deDE = { "Hallo {first}! Die Gilde {guild} sucht Mitglieder. Interesse? Antworte mit ginv für eine Einladung.", "Willkommen bei {guild}, {name}!" },
    esES = { "¡Hola, {first}! La hermandad {guild} busca miembros. Si te interesa, responde ginv.", "¡Te damos la bienvenida a {guild}, {name}!" },
    esMX = { "¡Hola, {first}! La hermandad {guild} busca integrantes. Si te interesa, responde ginv.", "¡Qué gusto tenerte en {guild}, {name}!" },
    frFR = { "Salut {first} ! La guilde {guild} recrute. Ça te dit ? Réponds ginv pour une invitation.", "Bienvenue dans {guild}, {name} !" },
    itIT = { "Ciao {first}! La gilda {guild} recluta. Ti interessa? Rispondi ginv per un invito.", "Benvenuto nella gilda {guild}, {name}!" },
    ptBR = { "Oi, {first}! A guilda {guild} está recrutando. Se tiver interesse, responda ginv.", "Boas-vindas à guilda {guild}, {name}!" },
    koKR = { "{first}님, 안녕하세요! {guild} 길드에서 새 길드원을 모집합니다. 가입하려면 ginv라고 답장해 주세요.", "{name}님, {guild} 길드에 오신 것을 환영합니다!" },
    ruRU = { Model.DefaultTemplate, "Добро пожаловать в {guild}, {name}!" },
    zhCN = { "{first}，你好！{guild} 公会正在招募。想加入的话，请回复 ginv。", "{name}，欢迎加入 {guild}！" },
    zhTW = { "{first}，你好！{guild} 公會正在招募。想加入的話，請回覆 ginv。", "{name}，歡迎加入 {guild}！" },
}
local legacyAnnouncement = "Гильдия {guild} набирает игроков. Играем вместе и помогаем друг другу. Хочешь к нам? Напиши мне в личку!"
Model.DefaultAnnouncement = "Гильдия {guild} набирает игроков. Играем вместе и помогаем друг другу. Хочешь к нам? Напиши «+» в личку!"
local announcementPrompts = {
    enUS = "Whisper + to join!",
    deDE = "Flüstere mir ein +, wenn du beitreten möchtest!",
    esES = "¡Susúrrame un + para unirte!",
    esMX = "¡Mándame un + por susurro para unirte!",
    frFR = "Envoie-moi un + en chuchotement pour nous rejoindre !",
    itIT = "Mandami un + in sussurro per unirti a noi!",
    ptBR = "Mande um + no sussurro para entrar!",
    koKR = "가입하려면 귓속말로 +를 보내 주세요!",
    ruRU = "Напиши «+» в личку!",
    zhCN = "想加入的话，请密语发送 +！",
    zhTW = "想加入的話，請密語傳送 +！",
}
local announcementDefaults = {
    enUS = "{guild} is recruiting! We play together and help each other.",
    deDE = "Die Gilde {guild} sucht neue Mitglieder! Wir spielen zusammen und helfen einander.",
    esES = "¡La hermandad {guild} está reclutando! Jugamos juntos y nos ayudamos.",
    esMX = "¡La hermandad {guild} busca integrantes! Jugamos en equipo y nos apoyamos.",
    frFR = "La guilde {guild} recrute ! On joue ensemble et on s’entraide.",
    itIT = "La gilda {guild} recluta! Giochiamo insieme e ci aiutiamo.",
    ptBR = "A guilda {guild} está recrutando! Jogamos juntos e nos ajudamos.",
    koKR = "{guild} 길드에서 새 길드원을 모집합니다. 함께 플레이하며 서로 도와요.",
    zhCN = "{guild} 公会招募新成员！我们一起玩，互相帮助。",
    zhTW = "{guild} 公會招募新成員！我們一起玩，互相幫忙。",
}
for locale, body in pairs(announcementDefaults) do
    announcementDefaults[locale] = body .. " " .. announcementPrompts[locale]
end
local announcementPromptTokens = {}
announcementDefaults.ruRU = Model.DefaultAnnouncement
local MESSAGE_LIMIT = 255
Model.AnnouncementIntervals = { 15, 30, 60, 120 }
-- Keep live announcement deadlines across guild switches without saving client uptime.
local announcementAttempts = setmetatable({}, { __mode = "k" })
local announcementConfirmations = setmetatable({}, { __mode = "k" })
-- Entries keep their identities while their guild profile is held in SavedVariables.
local contactClocks = setmetatable({}, { __mode = "k" })
local whisperReceiptClocks = setmetatable({}, { __mode = "k" })
local replyReceiptClocks = setmetatable({}, { __mode = "k" })
local ANNOUNCEMENT_REPLY_WINDOW = 5 * 60
local ANNOUNCEMENT_CLOCK_TOLERANCE = 2
local SHORT_WHISPER_REPLY_WINDOW = 30 * 60
local DAY = 24 * 60 * 60
local REPLY_WINDOW = 7 * DAY
local HISTORY_LIFETIME = 30 * DAY
local contactIntervals = { day = DAY, threeDays = 3 * DAY, week = 7 * DAY, month = 30 * DAY, never = math.huge }
local CANDIDATE_LIMIT = 200
Model.CandidateLimit = CANDIDATE_LIMIT

local isSecret = issecretvalue or function() return false end

local function cleanString(value)
    if not isSecret(value) and type(value) == "string" then return value end
end

local function finite(value)
    return not isSecret(value) and type(value) == "number" and value == value and
        value > -math.huge and value < math.huge
end

local function timestamp(value)
    return finite(value) and value >= 0
end

local function receiptAge(now, at, elapsed, receipt)
    if timestamp(elapsed) and receipt then return elapsed - receipt end
    return now - at
end

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function continuation(byte)
    return byte and byte >= 128 and byte <= 191
end

local function validUTF8(text)
    local offset = 1
    while offset <= #text do
        local first, second, third, fourth = text:byte(offset, offset + 3)
        if first < 128 then
            offset = offset + 1
        elseif first >= 194 and first <= 223 and continuation(second) then
            offset = offset + 2
        elseif first >= 224 and first <= 239 and continuation(second) and continuation(third) and
            (first ~= 224 or second >= 160) and (first ~= 237 or second <= 159) then
            offset = offset + 3
        elseif first >= 240 and first <= 244 and continuation(second) and continuation(third) and continuation(fourth) and
            (first ~= 240 or second >= 144) and (first ~= 244 or second <= 143) then
            offset = offset + 4
        else
            return false
        end
    end
    return true
end

local lowercase = {}
local uppercaseLetters = "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯІЇЄҐЎÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖØÙÚÛÜÝÞŸŒ"
local lowercaseLetters = "абвгдеёжзийклмнопрстуфхцчшщъыьэюяіїєґўàáâãäåæçèéêëìíîïðñòóôõöøùúûüýþÿœ"
for offset = 1, #uppercaseLetters, 2 do
    lowercase[uppercaseLetters:sub(offset, offset + 1)] = lowercaseLetters:sub(offset, offset + 1)
end

-- Latin Extended-A uses adjacent pairs, with a different parity in two sections.
-- Keep dotted and dotless I distinct; simple adjacent pairs do not apply to them.
for _, range in ipairs({ { 0x100, 0x12E }, { 0x132, 0x136 }, { 0x139, 0x147 },
    { 0x14A, 0x176 }, { 0x179, 0x17D } }) do
    for code = range[1], range[2], 2 do
        local nextCode = code + 1
        lowercase[string.char(192 + math.floor(code / 64), 128 + code % 64)] =
            string.char(192 + math.floor(nextCode / 64), 128 + nextCode % 64)
    end
end

local function foldName(value)
    local folded = value:gsub("[A-Z]", string.lower)
    folded = folded:gsub("[\194-\223][\128-\191]", lowercase)
    return (folded:gsub("ẞ", "ß"))
end

local function realmKey(value)
    local realm = cleanString(value)
    return realm and foldName((realm:gsub("[%s'%-]", "")))
end

local function normalizedName(value)
    local name = cleanString(value)
    if not name then return nil end
    name = trim(name):gsub(" +", " ")
    if #name == 0 or #name > 128 or name:find("[^A-Za-z0-9 '\128-\255%-]") then return nil end
    if not name:find("[A-Za-z\128-\255]") then return nil end
    if name:sub(1, 1) == "-" or name:sub(-1) == "-" then return nil end
    if name:find("\194[\128-\159]") or not validUTF8(name) then return nil end
    return name
end

function Model.DisplayName(value)
    local name = normalizedName(value)
    if not name then return nil end
    local character, realm = name:match("^([^%-]+)%-(.+)$")
    if realm then
        local regionalNames = RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
        -- Forever accepts a hyphen between given name and surname, including a surname that matches a realm.
        if not isSecret(regionalNames) and regionalNames == true and
            character:match("^%S+$") and realm:match("^[^%s%-]+$") then
            return character .. " " .. realm
        end
        local realmID = realmKey(realm)
        local normalizedRealm = GetNormalizedRealmName and realmKey(GetNormalizedRealmName())
        local displayRealm = GetRealmName and realmKey(GetRealmName())
        if realmID == normalizedRealm or realmID == displayRealm then return trim(character) end
    end
    return name
end

function Model.ResolveIdentity(value)
    local name = Model.DisplayName(value)
    if name then return foldName(name), name end
end

function Model.NameKey(value)
    local key = Model.ResolveIdentity(value)
    return key
end

local function nameMayRepresentKey(name, key)
    if not name or not cleanString(key) then return false end
    local folded = foldName(name)
    if folded == key then return true end
    local character, suffix = folded:match("^([^%-]+)%-(.+)$")
    if not character then return false end
    -- Either a local realm was removed, or Forever interpreted a single hyphen as a surname separator.
    return trim(character) == key or (character:match("^%S+$") and suffix:match("^[^%s%-]+$")
        and character .. " " .. suffix == key)
end

-- Only inspect the prefix. Keep joiners, spacing and variation selectors in the actual message.
local function invisiblePrefix(cp)
    return cp == 0xA0 or cp == 0xAD or cp == 0x34F or cp == 0x61C
        or cp == 0x115F or cp == 0x1160 or cp == 0x1680 or (cp >= 0x180B and cp <= 0x180F)
        or (cp >= 0x2000 and cp <= 0x200F) or (cp >= 0x2028 and cp <= 0x202F)
        or (cp >= 0x205F and cp <= 0x206F) or cp == 0x2800 or cp == 0x3000 or cp == 0x3164
        or (cp >= 0xFE00 and cp <= 0xFE0F) or cp == 0xFEFF or cp == 0xFFA0
        or (cp >= 0xFFF0 and cp <= 0xFFF8) or (cp >= 0x1BCA0 and cp <= 0x1BCA3)
        or (cp >= 0x1D173 and cp <= 0x1D17A) or (cp >= 0xE0000 and cp <= 0xE0FFF)
end

local function messageProblem(text)
    if text:find("[%c|]") or text:find("\194[\128-\159]") then
        return L("Введи обычный текст без ссылок, разметки и управляющих символов.")
    end
    if not validUTF8(text) then return L("В тексте есть повреждённый символ UTF-8.") end
    for char in text:gmatch("[^\128-\191][\128-\191]*") do
        if char == "/" then return L("Сообщение не может начинаться с команды /.") end
        if #char == 1 then
            if char ~= " " then return nil end
        else
            local cp = char:byte() % (2 ^ (7 - #char))
            for i = 2, #char do cp = cp * 64 + char:byte(i) - 128 end
            if not invisiblePrefix(cp) then return nil end
        end
    end
    return L("Введи шаблон сообщения.")
end

function Model.IsPlainMessage(value)
    local text = cleanString(value)
    return text ~= nil and text ~= "" and #text <= MESSAGE_LIMIT and not messageProblem(text)
end

local function checkedTemplate(value)
    local template = cleanString(value)
    if not template then return nil, L("Введи шаблон сообщения.") end
    template = trim((template:gsub("[\r\n\t]", " ")))
    if template == "" then return nil, L("Введи шаблон сообщения.") end
    if #template > MESSAGE_LIMIT then return nil, L("Шаблон длиннее 255 байт.") end
    local reason = messageProblem(template)
    if reason then return nil, reason end
    return template
end

local function templates(settings, key, oldDefault)
    if type(settings[key]) ~= "table" then settings[key] = {} end
    local saved = settings[key]
    if settings.template ~= nil then
        local legacy = checkedTemplate(settings.template)
        local locale = Locale.Resolve()
        if legacy and legacy ~= oldDefault and saved[locale] == nil then saved[locale] = legacy end
        settings.template = nil
    end
    return saved
end

function Model.New(settings)
    templates(settings, "whisperTemplates", Model.DefaultTemplate)
    if not contactIntervals[settings.contactInterval] then settings.contactInterval = "month" end
    local notify, configured = settings.inviteOnReply, settings.inviteOnReplyConfigured
    settings.inviteOnReply = not isSecret(notify) and (notify == true
        or (notify == nil and not isSecret(configured) and (configured == nil or configured == false)))
    settings.inviteOnReplyConfigured = true
    if type(settings.history) ~= "table" then settings.history = {} end
    local blockedContacts = {}
    if not isSecret(settings.blockedContacts) and type(settings.blockedContacts) == "table" then
        for _, value in pairs(settings.blockedContacts) do
            local key, name = Model.ResolveIdentity(value)
            if key and (not blockedContacts[key] or name < blockedContacts[key]) then
                blockedContacts[key] = name
            end
        end
    end
    settings.blockedContacts = blockedContacts
    return setmetatable({ settings = settings, candidates = {}, candidatesByKey = {} }, Model)
end

function Model:GetContactInterval()
    return self.settings.contactInterval
end

function Model:SetContactInterval(interval)
    if not contactIntervals[interval] then return false end
    self.settings.contactInterval = interval
    return true
end

function Model:GetTemplate()
    return checkedTemplate(self.settings.whisperTemplates[Locale.MessageLocale()]) or self:GetDefaultTemplate()
end

function Model:GetDefaultTemplate()
    return messageDefaults[Locale.MessageLocale()][1]
end

function Model:SetTemplate(value)
    local template, reason = checkedTemplate(value)
    if not template then return nil, reason end
    self.settings.whisperTemplates[Locale.MessageLocale()] = template ~= self:GetDefaultTemplate() and template or nil
    return true
end

function Model.GetWelcomeTemplate(settings)
    return checkedTemplate(templates(settings, "welcomeTemplates", legacyWelcome)[Locale.MessageLocale()])
        or Model.GetDefaultWelcome()
end

function Model.GetDefaultWelcome()
    return messageDefaults[Locale.MessageLocale()][2]
end

function Model.SetWelcomeTemplate(settings, template)
    local saved = templates(settings, "welcomeTemplates", legacyWelcome)
    saved[Locale.MessageLocale()] = template ~= Model.GetDefaultWelcome() and template or nil
end

local function renderTokens(template, tokens, compactTemplate)
    local rendered = trim((template:gsub("{(%a+)}", tokens)))
    if #rendered > MESSAGE_LIMIT and compactTemplate then
        rendered = trim((compactTemplate:gsub("{(%a+)}", tokens)))
    end
    local reason = messageProblem(rendered)
    if reason then return nil, reason end
    if #rendered > MESSAGE_LIMIT then return nil, L("Готовое сообщение длиннее 255 байт.") end
    return rendered
end

function Model:Render(value, guildName, overrideTemplate)
    local character = Model.DisplayName(value)
    if not character then return nil, L("Не удалось определить имя игрока.") end
    local template, reason = checkedTemplate(overrideTemplate == nil and self:GetTemplate() or overrideTemplate)
    if not template then return nil, reason end
    local guild = cleanString(guildName)
    if not guild or trim(guild) == "" then guild = "нашу гильдию" end
    return renderTokens(template, { name = character, first = character:match("^%S+"), guild = guild },
        template == Model.DefaultTemplate and compactDefaultTemplate or nil)
end

local function checkedAnnouncementTemplate(value)
    local template, reason = checkedTemplate(value)
    if not template then return nil, reason end
    for token in template:gmatch("{(%a+)}") do
        if token ~= "guild" then return nil, L("Для общего чата используй только {guild}.") end
    end
    return template
end

function Model:GetDefaultAnnouncement()
    return announcementDefaults[Locale.MessageLocale()]
end

local function announcementTemplates(settings)
    if type(settings.announcementTemplates) ~= "table" then settings.announcementTemplates = {} end
    if settings.announcementTemplate ~= nil then
        local legacy = checkedAnnouncementTemplate(settings.announcementTemplate)
        local oldLocale = Locale.Resolve()
        if legacy and legacy ~= legacyAnnouncement and legacy ~= Model.DefaultAnnouncement
            and settings.announcementTemplates[oldLocale] == nil then
            settings.announcementTemplates[oldLocale] = legacy
        end
        settings.announcementTemplate = nil
    end
    return settings.announcementTemplates
end

function Model:GetAnnouncementTemplate()
    return checkedAnnouncementTemplate(announcementTemplates(self.settings)[Locale.MessageLocale()])
        or self:GetDefaultAnnouncement()
end

function Model:SetAnnouncementTemplate(value)
    local template, reason = checkedAnnouncementTemplate(value)
    if not template then return nil, reason end
    announcementTemplates(self.settings)[Locale.MessageLocale()] = template ~= self:GetDefaultAnnouncement() and template or nil
    return true
end

function Model:GetAnnouncementReplyChoice()
    local choices = self.settings.announcementReplyChoices
    if isSecret(choices) or type(choices) ~= "table" then return end
    local choice = choices[Locale.MessageLocale()]
    if not isSecret(choice) and type(choice) == "boolean" then return choice end
end

function Model:SetAnnouncementReplyChoice(choice)
    if isSecret(choice) or (choice ~= nil and type(choice) ~= "boolean") then return end
    local choices = self.settings.announcementReplyChoices
    if isSecret(choices) or type(choices) ~= "table" then
        if choice == nil then return true end
        choices = {}
        self.settings.announcementReplyChoices = choices
    end
    choices[Locale.MessageLocale()] = choice
    return true
end

function Model.MigrateRecruitmentTemplates(db)
    for _, profiles in pairs({ names = db.recruitment, clubs = db.recruitmentByClub }) do
        if type(profiles) == "table" then
            for _, settings in pairs(profiles) do
                if type(settings) == "table" then
                    if settings.template ~= nil then templates(settings, "whisperTemplates", Model.DefaultTemplate) end
                    if settings.announcementTemplate ~= nil then announcementTemplates(settings) end
                end
            end
        end
    end
end

function Model:RenderAnnouncement(guildName, overrideTemplate)
    local template, reason = checkedAnnouncementTemplate(overrideTemplate == nil and self:GetAnnouncementTemplate() or overrideTemplate)
    if not template then return nil, reason end
    local guild = cleanString(guildName)
    if not guild or trim(guild) == "" then guild = L("Название гильдии") end
    return renderTokens(template, { guild = guild })
end

function Model:IsAnnouncementEnabled()
    local enabled = self.settings.announcementEnabled
    return not isSecret(enabled) and (enabled == nil or enabled == true)
end

function Model:SetAnnouncementInterval(minutes)
    for _, interval in ipairs(Model.AnnouncementIntervals) do
        if minutes == interval then
            self.settings.announcementMinutes = interval
            return true
        end
    end
end

function Model:GetAnnouncementInterval()
    local saved = self.settings.announcementMinutes
    for _, interval in ipairs(Model.AnnouncementIntervals) do
        if saved == interval then return interval end
    end
    return 30
end

local function localWallTime()
    local clock = type(time) == "function" and time()
    return timestamp(clock) and clock or nil
end

local function localAnnouncementAge(at)
    if not timestamp(at) then return nil end
    local current = localWallTime()
    if current and current >= at then return current - at end
end

local function cooldownWallAge(serverAge, localNow, localAt)
    if not timestamp(localNow) or not timestamp(localAt) then return serverAge end
    -- Neither wall clock can shorten a saved cooldown while the other recovers.
    local localAge = math.max(0, localNow - localAt)
    return serverAge >= 0 and math.min(serverAge, localAge) or localAge
end

function Model:AnnouncementRemaining(now, elapsed)
    if not self:IsAnnouncementEnabled() or not timestamp(now) then return nil end
    local lastAt = self.settings.lastAnnouncementAt
    local interval = self:GetAnnouncementInterval() * 60
    local attempt = announcementAttempts[self.settings]
    if attempt and attempt.wall == lastAt and timestamp(elapsed) and elapsed >= attempt.elapsed then
        return math.max(0, math.ceil(attempt.elapsed + interval - elapsed))
    end
    if not timestamp(lastAt) then return 0 end
    local localAt = self.settings.lastAnnouncementLocalAt
    local localNow = timestamp(localAt) and localWallTime()
    local age = cooldownWallAge(now - lastAt, localNow, localAt)
    return math.max(0, math.ceil(interval - age))
end

function Model:ReserveAnnouncement(now, elapsed)
    if self:AnnouncementRemaining(now, elapsed) ~= 0 then return false end
    self.settings.lastAnnouncementAt = now
    self.settings.lastAnnouncementLocalAt = localWallTime()
    announcementAttempts[self.settings] = timestamp(elapsed) and { wall = now, elapsed = elapsed } or nil
    return true
end

local function announcementSentence(text)
    return trim((foldName(text):gsub("。", "."):gsub("！", "!"):gsub("？", "?"):gsub("[.!]+$", "")))
end

for _, prompt in pairs(announcementPrompts) do
    announcementPromptTokens[announcementSentence(prompt)] = true
end

function Model.AnnouncementRequestsPlus(template)
    template = cleanString(template)
    if not template then return false end
    local text = announcementSentence(trim(template))
    local lastSentence = trim(text:match(".*[.!?](.+)$") or text)
    return announcementPromptTokens[lastSentence] == true
        or lastSentence:gsub('«%+»', '"+"') == 'для приглашения напиши "+" в личку'
end

function Model:ConfirmAnnouncement(now, requestedPlus, elapsed)
    local attempted = self.settings.lastAnnouncementAt
    if not timestamp(now) or not timestamp(attempted) then return end
    local serverAt = now
    local reservation = announcementAttempts[self.settings]
    if reservation and reservation.wall == attempted and timestamp(elapsed) then
        if elapsed < reservation.elapsed then return end
        -- Save the confirmed delay from the actual attempt, even if server time moved during the echo.
        now = attempted + math.floor(elapsed - reservation.elapsed)
    elseif now < attempted then
        return
    end
    self.settings.lastConfirmedAnnouncementAt = now
    self.settings.lastConfirmedAnnouncementLocalAt = localWallTime()
    self.settings.lastConfirmedAnnouncementServerAt = serverAt
    self.settings.lastAnnouncementAcceptsShortReplies = requestedPlus == true
    announcementConfirmations[self.settings] = timestamp(elapsed) and { wall = now, elapsed = elapsed } or nil
end

local function announcementReplyAge(settings, now, elapsed)
    local savedAt = settings.lastConfirmedAnnouncementAt
    if not timestamp(savedAt) then return end
    local confirmation = announcementConfirmations[settings]
    if timestamp(elapsed) and confirmation and confirmation.wall == savedAt then
        return elapsed - confirmation.elapsed
    end
    local logicalAge = now - savedAt
    local localAt = settings.lastConfirmedAnnouncementLocalAt
    if isSecret(localAt) then return end
    if localAt == nil then return logicalAge end
    local localAge = localAnnouncementAge(localAt)
    if not localAge then return end
    -- After reload, corroborate the local clock with the confirmed or corrected server timeline.
    if math.abs(logicalAge - localAge) <= ANNOUNCEMENT_CLOCK_TOLERANCE then
        return math.max(logicalAge, localAge)
    end
    local serverAt = settings.lastConfirmedAnnouncementServerAt
    if not timestamp(serverAt) then return end
    local observedAge = now - serverAt
    if math.abs(observedAge - localAge) <= ANNOUNCEMENT_CLOCK_TOLERANCE then
        return math.max(observedAge, localAge)
    end
end

function Model:RecordSessionStart(now)
    if timestamp(now) then self.settings.lastStartedAt = now end
end

function Model:RecordSessionStop(now)
    if timestamp(now) then self.settings.lastStoppedAt = now end
end

function Model:RecordSessionDisconnect(now)
    if timestamp(now) then self.settings.lastDisconnectedAt = now end
end

local function characterSnapshot(character)
    if isSecret(character) or type(character) ~= "table" then return end
    local level = character.level
    if not finite(level) or level < 1 or level > 60 or level % 1 ~= 0 then level = nil end
    local class = cleanString(character.class)
    if class and (#class > 64 or not class:find("%S") or messageProblem(class)) then class = nil end
    local classFile = cleanString(character.classFile)
    if classFile and (#classFile > 20 or not classFile:match("^[A-Z]+$")) then classFile = nil end
    if level or class or classFile then return { level = level, class = class, classFile = classFile } end
end

local function mergeObservedClass(previous, observed)
    if previous == nil then return observed end
    if observed == nil or previous == observed then return previous end
    return false
end

function Model.MergeCandidateClass(candidate, row)
    local observed = characterSnapshot(row)
    if not observed then return end
    -- False makes a conflict survive further duplicates in the same snapshot.
    candidate.classFile = mergeObservedClass(candidate.classFile, observed.classFile)
    if candidate.classFile == false then
        candidate.class = false
    else
        candidate.class = mergeObservedClass(candidate.class, observed.class)
    end
    if observed.class and observed.classFile then candidate.hasClassPair = true end
end

function Model.FinalizeCandidateClass(candidate)
    if candidate.classFile and not candidate.hasClassPair then candidate.class = nil end
    candidate.class, candidate.classFile, candidate.hasClassPair = candidate.class or nil, candidate.classFile or nil, nil
end

function Model:CandidateCharacter(name)
    return characterSnapshot(self.candidatesByKey[Model.NameKey(name)])
end

function Model.CandidateBefore(a, b)
    if a.level ~= b.level then return a.level > b.level end
    return a.name < b.name
end

function Model:SetCandidates(rows, minimum, maximum)
    if isSecret(rows) or type(rows) ~= "table" then return end
    local observations, blocked, seen = {}, {}, {}
    for _, row in ipairs(rows) do
        if not isSecret(row) and type(row) == "table" then
            local name = normalizedName(row.name)
            local key = Model.NameKey(name)
            local guild = cleanString(row.guild)
            local level = row.level
            local validLevel = finite(level) and level >= 1 and level <= 60 and level % 1 == 0
            if key and (guild ~= "" or not validLevel) then
                -- Incomplete or conflicting observations cannot authorize contact.
                blocked[key] = true
            elseif key and guild == "" and validLevel then
                local previous = seen[key]
                if not previous then
                    previous = { key = key, name = name, level = level }
                    seen[key] = previous
                    observations[#observations + 1] = previous
                end
                if previous.level ~= level then
                    blocked[key] = true
                else
                    Model.MergeCandidateClass(previous, row)
                end
            end
        end
    end
    table.sort(observations, Model.CandidateBefore)
    local candidates, byKey = {}, {}
    for _, candidate in ipairs(observations) do
        if not blocked[candidate.key] and (not minimum or candidate.level >= minimum)
            and (not maximum or candidate.level <= maximum) then
            Model.FinalizeCandidateClass(candidate)
            candidates[#candidates + 1], byKey[candidate.key] = candidate, candidate
            if #candidates >= CANDIDATE_LIMIT then break end
        end
    end
    self.candidates, self.candidatesByKey = candidates, byKey
end

local affirmativeReplies = {
    ["да"] = true, ["ага"] = true, ["yes"] = true, ["yep"] = true, ["yeah"] = true,
    ["ок"] = true, ["окей"] = true, ["давай"] = true, ["готов"] = true, ["готова"] = true,
    ["ok"] = true, ["okay"] = true, ["sure"] = true, ["yup"] = true,
}
local privateReplies = {
    ["да да"] = true, ["дада"] = true, ["yes yes"] = true,
    ["да можно"] = true, ["хм да можно"] = true, ["а давай"] = true, ["да давай"] = true,
    ["не против"] = true,
    ["ес"] = true, ["йес"] = true, ["ec"] = true,
    ["инв"] = true, ["инвайт"] = true, ["кидай посмотрим"] = true, ["inv"] = true,
    ["приглос"] = true, ["приглас"] = true, ["приглосик"] = true,
    ["зови"] = true, ["позови"] = true, ["зови меня"] = true, ["позови меня"] = true,
    ["принимай"] = true, ["забирай"] = true, ["я в деле"] = true,
    ["я бы вступил"] = true, ["я бы вступила"] = true, ["давай гляну"] = true,
    ["я не отказался бы от ги"] = true, ["я не отказалась бы от ги"] = true,
    ["я бы не отказался от ги"] = true, ["я бы не отказалась от ги"] = true,
    ["zovi"] = true, ["pozovi"] = true, ["priglos"] = true, ["priglasi"] = true,
    ["давй"] = true, ["двай"] = true, ["даваи"] = true, ["давайй"] = true,
    ["davai"] = true, ["davay"] = true, ["davaj"] = true,
    ["nu davai"] = true, ["nu davay"] = true, ["nu davaj"] = true,
    ["kin inv"] = true, ["davai zovi"] = true, ["hochu v gi"] = true, ["mozhno k vam?"] = true,
    ["ну давай"] = true, ["ладно давай"] = true, ["хорошо давай"] = true,
    ["ок давай"] = true, ["окей давай"] = true, ["ну го"] = true, ["ну гоу"] = true, ["ну погнали"] = true,
    ["попробуем"] = true, ["ну попробуем"] = true, ["давай попробуем"] = true,
    ["ну давай попробуем"] = true, ["давайте попробуем"] = true, ["можно попробовать"] = true,
    ["давай попробую"] = true, ["я попробую"] = true, ["кидай попробуем"] = true,
    ["го потраим"] = true,
    ["можно посмотреть"] = true, ["можн посмотреть"] = true, ["можно глянуть"] = true,
    ["хз можно посмотреть"] = true, ["хз можн посмотреть"] = true, ["хз можно глянуть"] = true,
    ["я за"] = true, ["я согласен"] = true, ["я согласна"] = true, ["давай посмотрим"] = true,
    ["берёте?"] = true, ["берете?"] = true,
    ["i'm in"] = true, ["im in"] = true, ["i am in"] = true,
    ["i'm down"] = true, ["im down"] = true, ["sounds good"] = true,
    ["go ahead"] = true, ["go for it"] = true, ["let's go"] = true, ["lets go"] = true, ["let's do it"] = true,
    ["let's try"] = true, ["lets try"] = true, ["well let's try"] = true, ["let's try it"] = true,
    ["let's give it a try"] = true, ["lets give it a try"] = true, ["i'll give it a try"] = true,
    ["let's give it a shot"] = true, ["i'll give it a shot"] = true,
    ["i'm up for it"] = true, ["im up for it"] = true, ["sure thing"] = true, ["i'm interested"] = true,
    ["i'm game"] = true, ["im game"] = true, ["happy to join"] = true,
    ["i'm down to join"] = true, ["im down to join"] = true,
    ["i'm still keen to join"] = true, ["i'd be up for joining"] = true,
    ["i'll join if you've got room"] = true, ["inv when you can"] = true,
    ["could you send me an invite"] = true, ["could you send me an invite?"] = true,
    ["can i get an invite"] = true, ["can i get an invite?"] = true, ["i'd like an invite"] = true,
}

local shortAnnouncementReplies = {
    ["+"] = true, ["++"] = true, ["плюс"] = true, ["кидай"] = true, ["погнали"] = true,
    ["го"] = true, ["гоу"] = true, ["газ"] = true, ["go"] = true,
}
local explicitInviteReplies = {
    ["ginv"] = true, ["ginvite"] = true, ["приглашай"] = true, ["приглашайте"] = true, ["пригласи"] = true,
    ["инвайти"] = true, ["инвайти меня"] = true, ["инвайтни"] = true, ["инвайтни меня"] = true,
    ["инвайть"] = true, ["инвайть меня"] = true,
    ["пригласи меня"] = true, ["приглашай в гильдию"] = true, ["пригласи в гильдию"] = true,
    ["хочу вступить"] = true, ["хочу в гильдию"] = true, ["вступлю"] = true,
    ["кидай инвайт"] = true, ["кинь инвайт"] = true, ["кидай приглашение"] = true,
    ["кидай ги"] = true, ["кинь ги"] = true, ["скинь ги"] = true, ["кидайте ги"] = true,
    ["можешь пригласить"] = true, ["можете пригласить"] = true,
    ["можешь пригласить?"] = true, ["можете пригласить?"] = true,
    ["кинь инв"] = true, ["кидай инв"] = true, ["кинь приглашение"] = true,
    ["кинь гинв"] = true, ["кидай гинв"] = true, ["можно гинв"] = true, ["можно гинв?"] = true,
    ["дай инвайт"] = true, ["можно инвайт"] = true, ["можно инвайт?"] = true,
    ["можно к вам"] = true, ["можно к вам?"] = true, ["можно в гильдию"] = true, ["можно в гильдию?"] = true,
    ["можно к вам в гильдию"] = true, ["можно к вам в гильдию?"] = true,
    ["зови в гильдию"] = true, ["прими в гильдию"] = true, ["возьмёте в гильдию?"] = true,
    ["зови в ги"] = true, ["позови в гильдию"] = true, ["позови в ги"] = true,
    ["принимайте в ги"] = true, ["го к вам"] = true, ["если есть место кидай инвайт"] = true,
    ["возьмете в гильдию?"] = true,
    ["скинь инвайт"] = true, ["скинь инв"] = true, ["скидывай инвайт"] = true, ["киньте инвайт"] = true,
    ["кинь приглос"] = true, ["кидай приглос"] = true, ["скинь приглос"] = true,
    ["можно приглос"] = true, ["можно приглос?"] = true, ["приглос в ги"] = true, ["приглос в гильдию"] = true,
    ["добавь в гильдию"] = true, ["добавь меня в гильдию"] = true, ["примите в гильдию"] = true,
    ["го в гильдию"] = true, ["го в ги"] = true, ["инв в ги"] = true, ["инвайт в ги"] = true,
    ["можно в ги"] = true, ["можно в ги?"] = true, ["можно к вам в ги"] = true, ["можно к вам в ги?"] = true,
    ["можно в гильду"] = true, ["можно в гильду?"] = true,
    ["invite"] = true, ["invite me"] = true, ["inv me"] = true, ["guild invite"] = true,
    ["send an invite"] = true, ["send me an invite"] = true, ["send invite"] = true,
    ["can you invite me"] = true, ["can you invite me?"] = true, ["could you invite me?"] = true,
    ["you can invite me"] = true,
    ["i want to join"] = true, ["i'd like to join"] = true, ["i'll join"] = true, ["count me in"] = true,
    ["guild inv"] = true, ["send me a guild invite"] = true, ["shoot me an invite"] = true,
    ["invite me to the guild"] = true, ["can i join"] = true, ["can i join?"] = true,
    ["can i join the guild"] = true, ["can i join the guild?"] = true, ["i'd love to join"] = true,
    ["i'm interested in joining"] = true,
    ["g invite"] = true, ["g inv"] = true, ["guild inv me"] = true, ["g invite me"] = true,
    ["guild invite?"] = true, ["guild inv?"] = true,
    ["send inv"] = true, ["send me inv"] = true, ["send me an inv"] = true,
    ["drop me an invite"] = true, ["throw me an invite"] = true, ["hit me with an invite"] = true,
    ["invite me to guild"] = true, ["inv me to guild"] = true, ["invite me to your guild"] = true,
    ["could you invite me"] = true, ["can you send me an invite"] = true, ["can you send me an invite?"] = true,
    ["could i join"] = true, ["could i join?"] = true, ["could i join your guild"] = true,
    ["could i join your guild?"] = true, ["can i join your guild"] = true, ["can i join your guild?"] = true,
    ["i'd like a guild invite"] = true, ["i'd like to join your guild"] = true,
    ["guild invite me"] = true, ["inv to guild"] = true, ["guild inv to me"] = true,
    ["ginvite me"] = true, ["invite me into your guild"] = true,
    ["add me to the guild"] = true, ["add me to your guild"] = true,
    ["could you add me to the guild?"] = true, ["could you add me to the guild"] = true,
    ["can i get a guild invite"] = true, ["can i get a guild invite?"] = true,
    ["could you send me a guild invite"] = true, ["could you send me a guild invite?"] = true,
    ["invítame a la hermandad"] = true, ["invitame a la hermandad"] = true,
    ["invítame al gremio"] = true, ["invitame al gremio"] = true,
    ["lad mich in die gilde ein"] = true, ["lade mich in die gilde ein"] = true,
    ["invite-moi dans la guilde"] = true, ["invite moi dans la guilde"] = true,
    ["invitami nella gilda"] = true,
    ["me convida pra guilda"] = true, ["me convide para a guilda"] = true,
    ["길드에 초대해 주세요"] = true, ["길드 초대 부탁드려요"] = true,
    ["请邀请我加入公会"] = true, ["請邀請我加入公會"] = true,
}

local withdrawnReplies = {
    ["нет"] = true, ["нет спасибо"] = true, ["не хочу"] = true,
    ["нет спс"] = true, ["не нужно"] = true, ["неинтересно"] = true, ["не интересно"] = true,
    ["не хочу в гильдию"] = true, ["не хочу в ги"] = true,
    ["не буду вступать"] = true, ["не буду вступать в ги"] = true, ["не буду вступать в гильдию"] = true,
    ["не хочу вступать"] = true, ["не хочу вступать в ги"] = true, ["не хочу вступать в гильдию"] = true,
    ["не надо"] = true, ["не приглашай"] = true, ["не приглашайте"] = true,
    ["не приглашай меня"] = true, ["не приглашайте меня"] = true,
    ["не приглашай меня в ги"] = true, ["не приглашайте меня в ги"] = true,
    ["не приглашай меня в гильдию"] = true, ["не приглашайте меня в гильдию"] = true,
    ["не надо меня приглашать"] = true, ["не кидай мне инвайт"] = true,
    ["я передумал"] = true, ["я передумала"] = true,
    ["пока что не приглашай"] = true, ["пока не приглашай"] = true,
    ["не приглашай в гильдию"] = true, ["не кидай"] = true, ["не кидай инвайт"] = true,
    ["не кидай ги"] = true, ["кидай ги позже"] = true,
    ["не кидай приглос"] = true, ["не надо приглос"] = true,
    ["не зови"] = true, ["не зови меня"] = true, ["не зови в гильдию"] = true,
    ["не инвайти"] = true, ["не инвайти меня"] = true, ["не инвайтни"] = true,
    ["не инвайть"] = true, ["не инвайть меня"] = true,
    ["не го"] = true, ["не гоу"] = true, ["не go"] = true, ["не погнали"] = true, ["no go"] = true, ["no-go"] = true,
    ["передумал"] = true, ["передумала"] = true, ["не сейчас"] = true, ["пока не надо"] = true,
    ["позже"] = true, ["потом"] = true, ["не сегодня"] = true, ["после рейда"] = true,
    ["давай позже"] = true, ["давай потом"] = true, ["давай завтра"] = true,
    ["пригласи позже"] = true, ["скинь инвайт позже"] = true,
    ["я пока подумаю"] = true, ["отпишусь после данжа"] = true, ["я уже в ги"] = true, ["я уже в гильдии"] = true,
    ["ne seichas"] = true, ["ne priglashai"] = true, ["davai pozhe"] = true,
    ["no"] = true, ["no thanks"] = true, ["nope"] = true,
    ["not interested"] = true, ["i'm not interested"] = true, ["i am not interested"] = true,
    ["i don't want to join"] = true, ["i don't want to join the guild"] = true,
    ["i dont want to join"] = true, ["i dont want to join the guild"] = true,
    ["i do not want to join"] = true, ["i do not want to join the guild"] = true,
    ["dont invite"] = true, ["dont invite me"] = true, ["dont invite me yet"] = true,
    ["dont invite me to the guild"] = true, ["dont send an invite"] = true,
    ["dont inv"] = true, ["don't inv"] = true, ["do not inv"] = true,
    ["dont inv me"] = true, ["don't inv me"] = true, ["do not inv me"] = true,
    ["don't invite me"] = true, ["do not invite me"] = true,
    ["don't invite me to the guild"] = true, ["do not invite me to the guild"] = true,
    ["actually please don't invite me"] = true, ["actually please do not invite me"] = true,
    ["don't invite"] = true, ["do not invite"] = true,
    ["don't invite me yet"] = true, ["do not invite me yet"] = true,
    ["don't send an invite"] = true, ["do not send an invite"] = true,
    ["not yet"] = true, ["not now"] = true, ["hold off"] = true,
    ["later"] = true, ["maybe later"] = true, ["not today"] = true, ["after raid"] = true,
    ["give me a minute"] = true, ["i'll get back to you"] = true, ["already in a guild"] = true,
    ["invite me later"] = true, ["send me an invite later"] = true, ["can you invite me later?"] = true,
    ["changed my mind"] = true, ["i changed my mind"] = true,
    ["no me invites a la hermandad"] = true, ["no me invites al gremio"] = true,
    ["lad mich nicht in die gilde ein"] = true, ["lade mich nicht in die gilde ein"] = true,
    ["ne m'invite pas dans la guilde"] = true, ["non invitarmi nella gilda"] = true,
    ["não me convide para a guilda"] = true, ["길드에 초대하지 말아 주세요"] = true,
    ["请不要邀请我加入公会"] = true, ["請不要邀請我加入公會"] = true,
}

local greetings = {
    ["привет"] = true, ["прив"] = true, ["здравствуй"] = true, ["здравствуйте"] = true,
    ["privet"] = true,
    ["хай"] = true, ["приветствую"] = true, ["добрый день"] = true, ["добрый вечер"] = true,
    ["доброе утро"] = true, ["приветик"] = true,
    ["hi"] = true, ["hey"] = true, ["hello"] = true, ["yo"] = true,
    ["good morning"] = true, ["good evening"] = true, ["hey there"] = true, ["hi there"] = true,
}
local courtesy = {
    ["пожалуйста"] = true, ["плиз"] = true, ["плз"] = true, ["спасибо"] = true,
    ["please"] = true, ["pls"] = true, ["plz"] = true, ["thanks"] = true, ["ty"] = true, ["thx"] = true,
}

local function isAffirmativeReply(reply)
    return affirmativeReplies[reply] or privateReplies[reply]
        or shortAnnouncementReplies[reply] or explicitInviteReplies[reply]
end

local replyCharacters = {
    ["＋"] = "+", ["！"] = "!", ["？"] = "?", ["，"] = ",", ["．"] = ".",
    ["。"] = ".", ["、"] = ",", ["　"] = " ", ["）"] = ")", ["＇"] = "'", ["’"] = "'",
}
for index = 1, 26 do
    -- Fold both fullwidth Latin ranges without touching CJK words or other symbols.
    local letter = string.char(96 + index)
    replyCharacters[string.char(239, 188, 160 + index)] = letter
    replyCharacters[string.char(239, 189, 128 + index)] = letter
end

local function refusalKey(reply)
    if not reply then return end
    if withdrawnReplies[reply] then return reply end
    -- These conversational qualifiers can clarify a refusal but never grant consent.
    -- Single-word courtesies are already removed by normalizedReply.
    local negative = reply:gsub("^actually ", ""):gsub("^thank you but ", ""):gsub("^but ", "")
        :gsub("^спс но ", ""):gsub("^но ", ""):gsub(" thank you$", ""):gsub(" thanks though$", "")
        :gsub("^я не ", "не ")
    if withdrawnReplies[negative] then return negative end
end

local function normalizedReply(value)
    local message = cleanString(value)
    if not message then return nil end
    message = trim(message)
    local normalized = message:gsub("[\224-\239][\128-\191][\128-\191]", replyCharacters)
    local reply = trim((foldName(normalized):gsub("[,.!]+", " ")
        :gsub("%s*[:=]?%-?%)+%f[%s%z]", " "):gsub("%s+", " ")))
    -- Match complete replies after removing a greeting and polite markers at the edges.
    local greeting, remainder = reply:match("^(%S+ %S+) (.+)$")
    if not greetings[greeting] then greeting, remainder = reply:match("^(%S+) (.+)$") end
    if greetings[greeting] then reply = remainder end
    local first, rest = reply:match("^(%S+) (.+)$")
    if courtesy[first] then reply = rest end
    local body, last, question = reply:match("^(.+) ([^%s?]+)(%??)$")
    if courtesy[last] then reply = body .. question end
    if isAffirmativeReply(reply) then return message, reply end

    local negative = refusalKey(reply)
    if negative then return message, negative end

    local refusalPrefix, refusal = reply:match("^(%S+ %S+) (.+)$")
    if not withdrawnReplies[refusalPrefix] then refusalPrefix, refusal = reply:match("^(%S+) (.+)$") end
    negative = withdrawnReplies[refusalPrefix] and refusalKey(refusal)
    if negative then return message, negative end

    local assent, qualification = reply:match("^(.+) но (.+)$")
    if not assent then assent, qualification = reply:match("^(.+) but (.+)$") end
    negative = isAffirmativeReply(assent) and refusalKey(qualification)
    if negative then return message, negative end

    local request = reply
    for _ = 1, 2 do
        first, rest = request:match("^(%S+) (.+)$")
        if not rest or not (isAffirmativeReply(first) or first == "ну" or first == "well") then break end
        request = rest
        local polite, bodyAfterCourtesy = request:match("^(%S+) (.+)$")
        local candidate = courtesy[polite] and bodyAfterCourtesy or request
        local conjunction, qualification = candidate:match("^(%S+) (.+)$")
        local refusal = (conjunction == "но" or conjunction == "but") and qualification or candidate
        negative = refusalKey(refusal)
        if negative then return message, negative end
        if explicitInviteReplies[candidate] or privateReplies[candidate] then return message, candidate end
    end

    -- Match bounded combinations of known words and keep explicit consent when present.
    local count, explicit, short = 0, nil, nil
    for word in reply:gmatch("%S+") do
        count = count + 1
        if count > 4 or not isAffirmativeReply(word) then return end
        if explicitInviteReplies[word] then
            explicit = word
        elseif shortAnnouncementReplies[word] then
            short = word
        end
    end
    local combined = explicit or short
    if count >= 2 and combined then return message, combined end
end

local function clearReply(entry)
    entry.status, entry.message, entry.time = nil, nil, nil
    entry.replyLocalAt = nil
    entry.inviteAttempted, entry.inviteAttemptUncertain = nil, nil
    entry.shortAnnouncementConsent, entry.manualReply = nil, nil
    replyReceiptClocks[entry] = nil
end

local function closeBlockedReply(entry)
    if entry and entry.status == "pending" then
        local at = entry.time
        clearReply(entry)
        entry.status, entry.time = "dismissed", at
    end
end

local function invalidFlag(value)
    return isSecret(value) or (value ~= nil and type(value) ~= "boolean")
end

local function discardInvalidResponse(entry, oldKey, key, now, localNow)
    local manuallyQueued = entry.manualReply == true
    entry.manualReply = nil
    local recentLocalReply = entry.status == "pending" and timestamp(localNow) and timestamp(entry.replyLocalAt)
        and math.abs(localNow - entry.replyLocalAt) < HISTORY_LIFETIME
    local validTime = timestamp(entry.time) and entry.time >= entry.contactedAt
        and (entry.time <= now + HISTORY_LIFETIME or replyReceiptClocks[entry] ~= nil or recentLocalReply)
    local sameIdentity = oldKey == key or (type(oldKey) == "string" and foldName(oldKey) == key)
    if sameIdentity and validTime then
        if entry.status == "dismissed" or entry.status == "invited" then
            entry.message, entry.inviteAttempted, entry.inviteAttemptUncertain = nil, nil, nil
            return
        end
        if entry.status == "pending" and entry.time - entry.contactedAt < REPLY_WINDOW then
            local message, token = normalizedReply(entry.message)
            local publicConsent = explicitInviteReplies[token]
                or (shortAnnouncementReplies[token] and entry.shortAnnouncementConsent == true)
            local unknown = invalidFlag(entry.inviteAttempted)
            local attempted = not unknown and entry.inviteAttempted == true
            local uncertain = unknown or invalidFlag(entry.inviteAttemptUncertain) or entry.inviteAttemptUncertain == true
            if isAffirmativeReply(token) and (entry.source ~= "announcement" or publicConsent or attempted) then
                entry.message = message
                -- Keep uncertain attempts for review without scheduling a second invitation.
                entry.inviteAttempted = (attempted or uncertain) and true or nil
                entry.inviteAttemptUncertain = uncertain or nil
                return
            end
            -- Keep an already attempted legacy invite closed when its review text is no longer eligible.
            if manuallyQueued and attempted then
                entry.status, entry.message = "dismissed", nil
                entry.inviteAttempted, entry.inviteAttemptUncertain = nil, nil
                return
            end
        end
    end
    clearReply(entry)
end

local function newerHistory(entry, previous)
    if entry.contactedAt ~= previous.contactedAt then return entry.contactedAt > previous.contactedAt end
    local at, previousAt = entry.time or entry.contactedAt, previous.time or previous.contactedAt
    if at ~= previousAt then return at > previousAt end
    local closed = entry.status == "dismissed" or entry.status == "invited"
    local previousClosed = previous.status == "dismissed" or previous.status == "invited"
    if closed ~= previousClosed then return closed end
    return entry.awaitingEcho == true and previous.awaitingEcho ~= true
end

local function mergeAliases(aliases)
    local winner = aliases[1]
    for index = 2, #aliases do
        if newerHistory(aliases[index], winner) then winner = aliases[index] end
    end
    if winner.status == "pending" then
        -- Select the reply first so another source cannot discard a matching alias's invite.
        for _, entry in ipairs(aliases) do
            if entry ~= winner and entry.status == "pending" and entry.contactedAt == winner.contactedAt
                and entry.source == winner.source and entry.inviteAttempted then
                local uncertain = entry.inviteAttemptUncertain == true
                    and (not winner.inviteAttempted or winner.inviteAttemptUncertain == true)
                winner.inviteAttempted, winner.inviteAttemptUncertain = true, uncertain or nil
            end
        end
    end
    return winner
end

local function migrateHistory(history, now, localNow)
    local migrated = {}
    for oldKey, entry in pairs(history) do
        local key
        if type(entry) == "table" then
            local savedKey = cleanString(entry.identityKey)
            local foldedKey = savedKey and savedKey == oldKey and foldName(savedKey)
            if foldedKey and nameMayRepresentKey(normalizedName(entry.name), foldedKey) then
                -- A confirmed recipient key survives a temporarily unavailable realm or regional-name API.
                key, entry.identityKey = foldedKey, foldedKey
            else
                key = Model.NameKey(entry.name)
            end
        end
        -- A server-time correction cannot erase a valid contact date or clear a repeat hold.
        if not key or not timestamp(entry.contactedAt) then
            history[oldKey] = nil
        else
            -- Whispers omit the source. Keep an ambiguous contact on hold
            -- without treating it as proof of a private conversation.
            local source, awaiting = entry.source, entry.awaitingEcho
            local unknown = isSecret(source) or (source ~= nil and source ~= "announcement")
            entry.awaitingEcho = (unknown or invalidFlag(awaiting) or awaiting == true) and true or nil
            if entry.awaitingEcho then
                clearReply(entry)
            else
                discardInvalidResponse(entry, oldKey, key, now, localNow)
            end
            if oldKey ~= key then
                if type(oldKey) ~= "string" or foldName(oldKey) ~= key then entry.character = nil end
                -- Legacy aliases can lose a surname. Only a case-only alias may have retained its response.
                local aliases = migrated[key] or {}
                aliases[#aliases + 1], migrated[key] = entry, aliases
                history[oldKey] = nil
            end
        end
    end
    for key, aliases in pairs(migrated) do
        local canonical = history[key]
        if canonical then table.insert(aliases, 1, canonical) end
        history[key] = mergeAliases(aliases)
    end
end

function Model:Prune(now, elapsed)
    local live = timestamp(elapsed)
    local sameClock = live == (self.lastPruneElapsed ~= nil)
    local localNow, lastLocal = localWallTime(), self.lastPruneLocal
    local sameLocalClock = (localNow == nil and lastLocal == nil)
        or (localNow and lastLocal and localNow >= lastLocal and localNow < self.nextLocalExpiry)
    if self.lastPrune and sameClock and now >= self.lastPrune and now - self.lastPrune < 60
        and sameLocalClock
        and (not self.nextExpiry or now < self.nextExpiry)
        and (not live or (elapsed >= self.lastPruneElapsed
            and (not self.nextElapsedExpiry or elapsed < self.nextElapsedExpiry))) then return localNow end
    local active, entries = self.activeHistory, self.activeHistory
    if not active then migrateHistory(self.settings.history, now, localNow) end
    if not active or not sameClock or (self.lastPrune and now < self.lastPrune) then
        active, entries = {}, self.settings.history
        self.activeHistory = active
    end
    local nextExpiry, nextElapsedExpiry, nextLocalExpiry, replies = math.huge, math.huge, math.huge, {}
    for key, entry in pairs(entries) do
        if self.settings.blockedContacts[key] then closeBlockedReply(entry) end
        local activity = live and (replyReceiptClocks[entry] or (not entry.time and contactClocks[entry]))
        local expires = (activity or entry.time or entry.contactedAt) + HISTORY_LIFETIME
        if not activity and entry.status == "pending" and timestamp(localNow) and timestamp(entry.replyLocalAt) then
            -- The 30-day manual review period and proof for an automatic invite use different clocks.
            local age = cooldownWallAge(now - entry.time, localNow, entry.replyLocalAt)
            expires = now + HISTORY_LIFETIME - age
            local localExpiry = entry.replyLocalAt + HISTORY_LIFETIME
            if localNow < localExpiry then nextLocalExpiry = math.min(nextLocalExpiry, localExpiry) end
        end
        if expires > (activity and elapsed or now) then
            active[key] = entry
            if activity then nextElapsedExpiry = math.min(nextElapsedExpiry, expires)
            else nextExpiry = math.min(nextExpiry, expires) end
            if entry.status == "pending" then replies[key] = entry end
        else
            if entries == active then active[key] = nil end
            -- Keep the contact date for future changes to the repeat interval.
            clearReply(entry)
            entry.character = nil
        end
    end
    self.lastPrune, self.nextExpiry, self.replies = now, nextExpiry, replies
    self.lastPruneElapsed, self.nextElapsedExpiry = live and elapsed or nil, nextElapsedExpiry
    self.lastPruneLocal, self.nextLocalExpiry = localNow, nextLocalExpiry
    return localNow
end

local function hasConfirmedWhisper(entry)
    return not entry.awaitingEcho and (entry.source ~= "announcement" or entry.confirmedWhisper == true)
end

local function inviteCount(value)
    return finite(value) and value > 0 and value % 1 == 0 and value or 0
end

local function statisticsFromHistory(self, now)
    if self.statistics then return self.statistics end
    local stats = self.settings.statistics
    if type(stats) ~= "table" or not timestamp(stats.startedAt) then
        local recovered = 0
        for _, entry in pairs(self.settings.history) do
            if hasConfirmedWhisper(entry) then recovered = recovered + 1 end
        end
        stats = { startedAt = now, recoveredWhispers = recovered }
        self.settings.statistics = stats
    end
    for _, key in ipairs({ "recoveredWhispers", "whispers", "guildInvites", "searches", "scanned" }) do
        local count = stats[key]
        stats[key] = finite(count) and count >= 0 and count % 1 == 0 and count or 0
    end
    local scannedNames, uniqueScanned = {}, 0
    if type(stats.scannedNames) == "table" then
        for savedKey in pairs(stats.scannedNames) do
            local key = cleanString(savedKey) and foldName(savedKey)
            if key and not scannedNames[key] then
                scannedNames[key], uniqueScanned = true, uniqueScanned + 1
            end
        end
    end
    stats.scannedNames, stats.uniqueScanned = scannedNames, uniqueScanned

    if type(stats.invitedTargets) == "table" then
        local targets = {}
        for savedKey, value in pairs(stats.invitedTargets) do
            local key = cleanString(savedKey) and foldName(savedKey)
            if key then
                -- Previous case variants held separate confirmed invite events.
                targets[key] = (targets[key] or 0) + inviteCount(value)
            end
        end
        stats.invitedTargets = targets
    end
    self.statistics = stats
    return stats
end

function Model:GetStatistics(now, elapsed)
    if self.statistics then return self.statistics end
    if not timestamp(now) then return nil end
    self:Prune(now, elapsed)
    return statisticsFromHistory(self, now)
end

function Model:RecordScan(rows, now, elapsed, ownsResult)
    local keys = {}
    for _, row in ipairs(rows) do
        local key = not isSecret(row) and type(row) == "table" and Model.NameKey(row.name)
        if key then keys[#keys + 1] = key end
    end
    return self:RecordScanKeys(keys, now, elapsed, ownsResult)
end

function Model:RecordScanKeys(keys, now, elapsed, ownsResult)
    if not timestamp(now) then return false end
    self:Prune(now, elapsed)
    if ownsResult and not ownsResult() then return false end
    local stats = statisticsFromHistory(self, now)
    stats.searches = stats.searches + 1
    stats.scanned = stats.scanned + #keys
    for _, key in ipairs(keys) do
        if not stats.scannedNames[key] then
            stats.scannedNames[key] = true
            stats.uniqueScanned = stats.uniqueScanned + 1
        end
    end
    return true
end

function Model:RecordGuildInviteKey(now, key, elapsed, ownsResult)
    if not timestamp(now) then return end
    if not self.statistics then self:Prune(now, elapsed) end
    if ownsResult and not ownsResult() then return end
    local stats = statisticsFromHistory(self, now)
    if cleanString(key) and key ~= "" then
        if type(stats.invitedTargets) ~= "table" then stats.invitedTargets = {} end
        stats.invitedTargets[key] = inviteCount(stats.invitedTargets[key]) + 1
    end
    stats.guildInvites = stats.guildInvites + 1
    return true
end

function Model:GetGuildInviteTotal(stats, journalFloor, journalTargets)
    local confirmed = stats.guildInvites
    if type(journalTargets) ~= "table" then return math.max(confirmed, inviteCount(journalFloor)) end
    local cached = self.inviteTotalCache
    if not cached or cached.journal ~= journalTargets or cached.confirmed ~= confirmed then
        local targets = type(stats.invitedTargets) == "table" and stats.invitedTargets or {}
        local journal = {}
        for savedKey, value in pairs(journalTargets) do
            local key = cleanString(savedKey) and foldName(savedKey)
            if key then
                -- Journal values are floors from overlapping snapshots, not distinct receipts.
                journal[key] = math.max(journal[key] or 0, inviteCount(value))
            end
        end
        local total = 0
        for key, count in pairs(targets) do
            total = total + math.max(inviteCount(count), journal[key] or 0)
        end
        for key, count in pairs(journal) do
            if targets[key] == nil then total = total + count end
        end
        cached = { journal = journalTargets, confirmed = confirmed, total = total }
        self.inviteTotalCache = cached
    end
    return math.max(confirmed, inviteCount(journalFloor), cached.total)
end

local function contactAge(entry, now, elapsed, localNow)
    local receipt = contactClocks[entry]
    if timestamp(elapsed) and receipt then return elapsed - receipt end
    return cooldownWallAge(now - entry.contactedAt, localNow, entry.contactedLocalAt)
end

function Model:GetJournalCounts(now, elapsed)
    local entries, delayed, unconfirmed, confirmed = 0, 0, 0, 0
    if not timestamp(now) then return entries, delayed, unconfirmed, confirmed end
    local localNow = self:Prune(now, elapsed)
    local interval = contactIntervals[self:GetContactInterval()]
    for _, entry in pairs(self.settings.history) do
        entries = entries + 1
        if contactAge(entry, now, elapsed, localNow) < interval then delayed = delayed + 1 end
        if entry.awaitingEcho then unconfirmed = unconfirmed + 1 end
        if hasConfirmedWhisper(entry) then confirmed = confirmed + 1 end
    end
    return entries, delayed, unconfirmed, confirmed
end

local function canContactKey(self, key, now, elapsed, localNow)
    if self.settings.blockedContacts[key] then return nil, L("Игрок в списке «Не писать».") end
    local entry = self.settings.history[key]
    if entry and entry.status == "pending" then return nil, L("Есть ответ в очереди.") end
    local interval = contactIntervals[self:GetContactInterval()]
    if entry and contactAge(entry, now, elapsed, localNow) < interval then
        if entry.awaitingEcho then return nil, L("Отправка не подтверждена · ждём выбранный срок.") end
        return nil, interval == math.huge and L("Уже писали · без повторов") or L("Недавно уже писали.")
    end
    return true
end

function Model:CanContactKey(key, now, elapsed)
    if not cleanString(key) or key == "" or not timestamp(now) then return nil, L("Не удалось проверить кандидата.") end
    return canContactKey(self, key, now, elapsed, self:Prune(now, elapsed))
end

function Model:GetCandidates(now, elapsed)
    local candidates = {}
    if not timestamp(now) then return candidates end
    local localNow = self:Prune(now, elapsed)
    for _, candidate in ipairs(self.candidates) do
        if canContactKey(self, candidate.key, now, elapsed, localNow) then
            candidates[#candidates + 1] = {
                name = candidate.name,
                key = candidate.key,
                level = candidate.level,
                class = candidate.class,
                classFile = candidate.classFile,
            }
        end
    end
    return candidates
end

local function setHistoryReceipt(self, clocks, entry, elapsed)
    if not timestamp(elapsed) then return false end
    clocks[entry] = elapsed
    self.nextElapsedExpiry = math.min(self.nextElapsedExpiry or math.huge, elapsed + HISTORY_LIFETIME)
    return true
end

local function storeContact(self, key, name, now, awaitingEcho, elapsed, character, localAt)
    local history = self.settings.history
    local previous = history[key]
    local entry = { name = normalizedName(name), identityKey = key, contactedAt = now, contactedLocalAt = localAt,
        awaitingEcho = awaitingEcho,
        character = characterSnapshot(character or self.candidatesByKey[key]) }
    if not setHistoryReceipt(self, contactClocks, entry, elapsed) then
        self.nextExpiry = math.min(self.nextExpiry or math.huge, now + HISTORY_LIFETIME)
    end
    history[key] = entry
    self.activeHistory[key] = entry
    return entry, previous
end

local function beginWhisper(self, key, name, now, elapsed, character, ownsResult)
    if not nameMayRepresentKey(normalizedName(name), key) or not timestamp(now) then
        return nil, L("Не удалось проверить кандидата.")
    end
    local localNow = self:Prune(now, elapsed)
    if ownsResult and not ownsResult() then return end
    local available, reason = canContactKey(self, key, now, elapsed, localNow)
    if not available then return nil, reason end
    statisticsFromHistory(self, now)
    -- Preserve the repeat interval across reload even if the client never echoes the send.
    local entry, previous = storeContact(self, key, name, now, true, elapsed, character, localNow)
    return { key = key, entry = entry, previous = previous }
end

function Model:BeginWhisper(name, now, elapsed, character, ownsResult)
    return beginWhisper(self, Model.NameKey(name), name, now, elapsed, character, ownsResult)
end

function Model:ResolveWhisper(attempt, sent, elapsed)
    local history = self.settings.history
    if history[attempt.key] ~= attempt.entry or not attempt.entry.awaitingEcho then return nil end
    if sent then
        attempt.entry.awaitingEcho = nil
        if timestamp(elapsed) then whisperReceiptClocks[attempt.entry] = elapsed end
        local stats = self:GetStatistics(attempt.entry.contactedAt, elapsed)
        stats.whispers = stats.whispers + 1
    else
        history[attempt.key] = attempt.previous
        self.activeHistory[attempt.key] = attempt.previous
        self.lastPrune = nil
    end
    return true
end

function Model:RecordWhisperKey(key, name, now, elapsed, character, ownsResult)
    local attempt, reason = beginWhisper(self, key, name, now, elapsed, character, ownsResult)
    if not attempt then return nil, reason end
    return self:ResolveWhisper(attempt, true, elapsed)
end

local function finishReply(self, key, entry, now, status, elapsed)
    local receipt = replyReceiptClocks[entry]
    if timestamp(elapsed) and receipt and elapsed >= receipt then
        -- Keep a live resolution on the reply's saved timeline through a server-clock correction.
        now = entry.time + math.floor(elapsed - receipt)
    end
    entry.status, entry.message, entry.time = status, nil, math.max(entry.time, now)
    entry.replyLocalAt = nil
    entry.inviteAttempted, entry.inviteAttemptUncertain = nil, nil
    entry.shortAnnouncementConsent = nil
    self.replies[key] = nil
    setHistoryReceipt(self, replyReceiptClocks, entry, elapsed)
end

function Model:IsContactKeyBlocked(key)
    return self.settings.blockedContacts[key] ~= nil
end

function Model:GetBlockedContacts()
    local contacts, keys = {}, {}
    for key in pairs(self.settings.blockedContacts) do keys[#keys + 1] = key end
    table.sort(keys)
    for index, key in ipairs(keys) do contacts[index] = self.settings.blockedContacts[key] end
    return contacts
end

function Model:BlockContact(value, now, elapsed, ownsResult)
    local key, name = Model.ResolveIdentity(value)
    if not key or not timestamp(now) then return end
    self:Prune(now, elapsed)
    if ownsResult and not ownsResult() then return end
    local blocked = self.settings.blockedContacts
    blocked[key] = blocked[key] or name
    local entry = self.replies[key]
    if entry then finishReply(self, key, entry, now, "dismissed", elapsed) end
    return true
end

function Model:UnblockContact(value, ownsResult)
    local key = Model.NameKey(value)
    if not key or (ownsResult and not ownsResult()) then return end
    local blocked = self.settings.blockedContacts
    if not blocked[key] then return end
    if self.replies then
        closeBlockedReply(self.replies[key])
        self.replies[key] = nil
    else
        -- Before the first prune, legacy case-only aliases can still carry a saved reply.
        for oldKey, entry in pairs(self.settings.history) do
            if type(oldKey) == "string" and foldName(oldKey) == key and type(entry) == "table" then
                closeBlockedReply(entry)
            end
        end
    end
    blocked[key] = nil
    return true
end

-- After reload neither saved wall clock alone may extend a consent window.
local function withinLocalWindow(localNow, localAt, lifetime)
    if isSecret(localAt) then return false end
    if localAt == nil then return true end
    if not timestamp(localAt) then return false end
    return localNow and localNow >= localAt and localNow - localAt < lifetime
end

function Model:RecordReply(name, text, now, allowAnnouncement, elapsed, ownsResult)
    local key = Model.NameKey(name)
    local message, replyKey = normalizedReply(text)
    if not key or not replyKey or not timestamp(now) then return nil end
    local localNow = self:Prune(now, elapsed)
    if self.settings.blockedContacts[key] then return nil end
    local entry = self.settings.history[key]
    local status, changedAt = entry and entry.status, entry and entry.time
    local attempted, awaitingEcho = entry and entry.inviteAttempted, entry and entry.awaitingEcho
    local function canCommit(fromAnnouncement)
        return (not ownsResult or ownsResult(fromAnnouncement)) and not self.settings.blockedContacts[key]
            and self.settings.history[key] == entry
            and (not entry or (entry.status == status and entry.time == changedAt
                and entry.inviteAttempted == attempted and entry.awaitingEcho == awaitingEcho))
    end
    if withdrawnReplies[replyKey] then
        -- After reload a corrected wall clock cannot invalidate an explicit refusal.
        local receipt = entry and replyReceiptClocks[entry]
        if entry and entry.status == "pending" and not entry.inviteAttempted
            and (not receipt or receiptAge(now, entry.time, elapsed, receipt) >= 0) and canCommit(false) then
            finishReply(self, key, entry, now, "dismissed", elapsed)
            return nil, "withdrawn"
        end
        return nil
    end
    if entry and entry.status then return nil end
    if entry and entry.awaitingEcho
        and contactAge(entry, now, elapsed, localNow) < contactIntervals[self:GetContactInterval()] then
        return nil
    end
    -- Only a confirmed receipt for this exact live entry can supersede server-time ordering.
    local privateReceipt = timestamp(elapsed) and entry and whisperReceiptClocks[entry]
    local privateAge = entry and not entry.awaitingEcho and receiptAge(now, entry.contactedAt, elapsed, privateReceipt)
    if privateAge and privateAge < 0 then return nil end
    local privateWindow = explicitInviteReplies[replyKey] and REPLY_WINDOW or SHORT_WHISPER_REPLY_WINDOW
    if not entry or entry.awaitingEcho or entry.source == "announcement" or privateAge >= privateWindow
        or (not privateReceipt and not withinLocalWindow(localNow, entry.contactedLocalAt, privateWindow)) then
        local settings = self.settings
        local confirmedAt, confirmation = settings.lastConfirmedAnnouncementAt, announcementConfirmations[settings]
        local localAt, serverAt = settings.lastConfirmedAnnouncementLocalAt, settings.lastConfirmedAnnouncementServerAt
        local acceptsShort = settings.lastAnnouncementAcceptsShortReplies
        local prompted = acceptsShort == true and shortAnnouncementReplies[replyKey]
        local announcementAge = announcementReplyAge(settings, now, elapsed)
        if allowAnnouncement ~= true or not timestamp(announcementAge) or announcementAge >= ANNOUNCEMENT_REPLY_WINDOW
            or not (explicitInviteReplies[replyKey] or prompted) then return nil end
        if not canCommit(true) or settings.lastConfirmedAnnouncementAt ~= confirmedAt or announcementConfirmations[settings] ~= confirmation
            or settings.lastConfirmedAnnouncementLocalAt ~= localAt or settings.lastConfirmedAnnouncementServerAt ~= serverAt
            or settings.lastAnnouncementAcceptsShortReplies ~= acceptsShort then return nil end
        local confirmedWhisper = entry and hasConfirmedWhisper(entry)
        if confirmedWhisper then
            -- Initialize the historical whisper baseline before changing the contact source.
            statisticsFromHistory(self, now)
        end
        local character = self.candidatesByKey[key] or (entry and entry.character)
        entry = storeContact(self, key, name, now, nil, elapsed, character, localNow)
        entry.source = "announcement"
        entry.confirmedWhisper = confirmedWhisper or nil
        entry.shortAnnouncementConsent = prompted or nil
    else
        if not canCommit(false) then return nil end
        if privateReceipt and now - entry.contactedAt >= REPLY_WINDOW then
            -- Preserve the confirmed age when a server clock jump would make the saved reply invalid.
            now = entry.contactedAt + math.floor(privateAge)
        end
    end
    entry.character = characterSnapshot(entry.character) or characterSnapshot(self.candidatesByKey[key])
    entry.identityKey = key
    entry.status, entry.message, entry.time = "pending", message, math.max(now, entry.contactedAt)
    entry.replyLocalAt = localNow
    if localNow then self.nextLocalExpiry = math.min(self.nextLocalExpiry, localNow + HISTORY_LIFETIME) end
    setHistoryReceipt(self, replyReceiptClocks, entry, elapsed)
    self.replies[key] = entry
    return { name = entry.name, message = entry.message, time = entry.time }, nil, entry
end

function Model:UpdateReplyCharacter(entry, character)
    if self.replies[entry.identityKey] ~= entry then return end
    local observed = characterSnapshot(character)
    if not observed then return end
    local previous = characterSnapshot(entry.character)
    if previous then
        observed.level = observed.level or previous.level
        if observed.classFile then
            if not observed.class and observed.classFile == previous.classFile then observed.class = previous.class end
        elseif observed.class then
            if observed.class == previous.class then observed.classFile = previous.classFile end
        else
            observed.class, observed.classFile = previous.class, previous.classFile
        end
    end
    entry.character = observed
end

local function replyBefore(a, age, b, otherAge)
    if age == otherAge then return a.name < b.name end
    return age > otherAge
end

function Model:GetReplyCount(now, elapsed)
    if not timestamp(now) then return 0 end
    self:Prune(now, elapsed)
    local count = 0
    for _ in pairs(self.replies) do count = count + 1 end
    return count
end

function Model:NextInviteName(now, lifetime, elapsed)
    if not timestamp(now) then return end
    local localNow = self:Prune(now, elapsed)
    local oldest, oldestAge
    for _, entry in pairs(self.replies) do
        local receipt = timestamp(elapsed) and replyReceiptClocks[entry]
        local age = receiptAge(now, entry.time, elapsed, receipt)
        -- A late reply can be fresh, but a damaged contact clock cannot establish consent.
        local contact = entry.contactedLocalAt
        local localFresh = receipt or (not isSecret(contact) and (contact == nil or timestamp(contact))
            and withinLocalWindow(localNow, entry.replyLocalAt, lifetime))
        if not entry.inviteAttempted and age >= 0 and age < lifetime and localFresh
            and (not oldest or replyBefore(entry, age, oldest, oldestAge)) then
            oldest, oldestAge = entry, age
        end
    end
    return oldest and oldest.name
end

function Model:GetReplies(now, elapsed)
    local replies = {}
    if not timestamp(now) then return replies end
    local localNow = self:Prune(now, elapsed)
    for key, entry in pairs(self.replies) do
        local receipt = timestamp(elapsed) and replyReceiptClocks[entry]
        local age = now - entry.time
        if receipt and elapsed >= receipt then
            age = elapsed - receipt
        elseif localNow and timestamp(entry.replyLocalAt) and localNow >= entry.replyLocalAt then
            -- A shared local timeline preserves the order of receipts from different server epochs.
            age = localNow - entry.replyLocalAt
        end
        replies[#replies + 1] = {
            name = entry.name, message = entry.message, time = entry.time, source = entry.source,
            character = characterSnapshot(entry.character) or characterSnapshot(self.candidatesByKey[key]),
            inviteAttempted = entry.inviteAttempted == true,
            inviteAttemptUncertain = entry.inviteAttempted == true and entry.inviteAttemptUncertain == true,
            age = age,
        }
    end
    table.sort(replies, function(a, b)
        return replyBefore(a, a.age, b, b.age)
    end)
    for _, reply in ipairs(replies) do reply.age = nil end
    return replies
end

local function resolveReply(self, key, now, status, elapsed, ownsResult)
    if not cleanString(key) or key == "" or not timestamp(now) then return nil, L("Ответ уже отсутствует.") end
    self:Prune(now, elapsed)
    local entry = self.settings.history[key]
    if ownsResult and (not ownsResult() or self.settings.history[key] ~= entry) then return end
    if not entry or entry.status ~= "pending" then return nil, L("Ответ уже отсутствует.") end
    finishReply(self, key, entry, now, status, elapsed)
    return true
end

function Model:RecordInviteAttempt(name, uncertain)
    local entry = self.replies and self.replies[Model.NameKey(name)]
    if entry then
        entry.inviteAttempted = true
        entry.inviteAttemptUncertain = uncertain == true and true or nil
    end
end

function Model:Dismiss(name, now, elapsed, ownsResult)
    return self:DismissKey(Model.NameKey(name), now, elapsed, ownsResult)
end

function Model:DismissKey(key, now, elapsed, ownsResult)
    return resolveReply(self, key, now, "dismissed", elapsed, ownsResult)
end

function Model:MarkInvitedKey(key, now, elapsed, ownsResult)
    return resolveReply(self, key, now, "invited", elapsed, ownsResult)
end
