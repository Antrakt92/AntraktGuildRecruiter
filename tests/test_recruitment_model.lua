local secretValue = {}
issecretvalue = function(value) return value == secretValue end
GetNormalizedRealmName = function() return "СерверForever" end
GetRealmName = function() return "Сервер Forever" end
local regionalNames = true
RegionalUniqueNamesEnabled = function() return regionalNames end

local function equal(actual, expected, message)
    assert(actual == expected, ("%s: expected %s, got %s"):format(message, tostring(expected), tostring(actual)))
end

local function copySavedHistory(history)
    local result = {}
    for key, entry in pairs(history) do
        local copy = {}
        for field, value in pairs(entry) do copy[field] = value end
        result[key] = copy
    end
    return result
end

local namespace = {}
assert(loadfile(arg[1]:gsub("RecruitmentModel%.lua$", "Localization.lua")))("GuildWelcomeForever", namespace)
assert(loadfile(arg[1]))("GuildWelcomeForever", namespace)
local Model = namespace.RecruitmentModel

local function recordWhisper(model, name, now, elapsed, character, ownsResult)
    return model:RecordWhisperKey(Model.NameKey(name), name, now, elapsed, character, ownsResult)
end
do
    local originalLocale, originalDB = GetLocale, GuildWelcomeForeverDB
    GuildWelcomeForeverDB = {}
    for _, fixture in ipairs({
        { "enGB", "Hi Alex!", "Welcome to" },
        { "zhCN", "Alex，你好！", "欢迎加入" },
        { "zhTW", "Alex，你好！", "歡迎加入" },
        { "ruRU", "Привет, Alex!", "Добро пожаловать" },
        { "unsupported", "Hi Alex!", "Welcome to" },
    }) do
        GetLocale = function() return fixture[1] end
        local fresh = {}
        assert(loadfile(arg[1]:gsub("RecruitmentModel%.lua$", "Localization.lua")))("GuildWelcomeForever", fresh)
        assert(loadfile(arg[1]))("GuildWelcomeForever", fresh)
        assert(fresh.RecruitmentModel.New({}):Render("Alex", "Atlas"):find(fixture[2], 1, true), fixture[1])
        assert(fresh.RecruitmentModel.GetWelcomeTemplate({}):find(fixture[3], 1, true), fixture[1])
    end
    GetLocale, GuildWelcomeForeverDB = originalLocale, originalDB
end
local settings = {}
local model = Model.New(settings)
local day = 24 * 60 * 60
local now = 100 * day

do
    local names = Model.New({})
    assert(recordWhisper(names, "Œil de mŒuf", now))
    equal(names:CanContactKey(Model.NameKey("œIL DE MœUF"), now + 1), nil, "French ligature aliases share a contact hold")
    assert(recordWhisper(names, "Groẞes Herz", now))
    equal(names:CanContactKey(Model.NameKey("großes HERZ"), now + 1), nil, "capital sharp s shares a contact hold")
end

do
    local upper, lower = "Šárka Łucja", "šárka łucja"
    local oldKey = "Šárka Łucja"
    local oldRegionalKey, regionalKey = "Žaneta Říhová", "žaneta říhová"
    local settings = {
        blockedContacts = { ["Ĺubica Ňemec"] = "Ĺubica Ňemec" },
        history = {
            [oldKey] = {
                name = upper, identityKey = oldKey, contactedAt = now, time = now + 1,
                status = "pending", message = "ginv",
            },
            [lower] = {
                name = lower, identityKey = lower, contactedAt = now, time = now + 2, status = "dismissed",
            },
            [oldRegionalKey] = {
                name = "Žaneta-Říhová", identityKey = oldRegionalKey, contactedAt = now, time = now + 1,
                status = "pending", message = "ginv",
            },
        },
        statistics = {
            startedAt = now - day, recoveredWhispers = 2, whispers = 4, guildInvites = 3, searches = 3, scanned = 4,
            scannedNames = { [oldKey] = true, [lower] = true, [oldRegionalKey] = true },
            invitedTargets = { [oldKey] = 1, [lower] = 2 },
        },
    }

    equal(Model.NameKey(upper), lower, "Extended-A aliases share a key")
    equal(Model.NameKey("Ŀudovít"), "ŀudovít", "case pairs can cross a UTF-8 lead byte")
    assert(Model.NameKey("I") ~= Model.NameKey("İ") and Model.NameKey("I") ~= Model.NameKey("ı"),
        "dotted and dotless I keep distinct keys")
    regionalNames = false -- Temporarily missing regional names during login.
    for _ = 1, 2 do
        local loaded = Model.New(settings)
        equal(loaded:CanContactKey(Model.NameKey("ĺubica ňemec"), now + 3), nil, "saved exclusions follow the corrected key")
        equal(loaded:CanContactKey(Model.NameKey(upper), now + 3), nil, "aliases keep the saved cooldown")
        equal(loaded:GetReplyCount(now + 3), 1, "a newer dismissal wins without losing another character's reply")
        equal(settings.history[oldKey], nil, "the old alias is removed")
        equal(settings.history[lower].status, "dismissed", "the merged alias stays dismissed")
        equal(settings.history[regionalKey].identityKey, regionalKey, "the saved regional recipient retains its canonical key")

        local stats = loaded:GetStatistics(now + 3)
        equal(stats.uniqueScanned, 2, "previously split case aliases count as one character")
        equal(stats.scanned, 4, "keep all previously observed rows")
        equal(stats.searches, 3, "keep the recorded search count")
        equal(stats.recoveredWhispers, 2, "keep the previously migrated whisper count")
        equal(stats.whispers, 4, "keep the confirmed whisper count")
        equal(stats.guildInvites, 3, "keep the confirmed invitation count")
        equal(stats.invitedTargets[lower], 3, "sum confirmed invitations recorded under both aliases")
        equal(stats.invitedTargets[oldKey], nil, "discard the duplicate invitation key")
        local savedJournal = { [oldKey] = 3, [lower] = 2, [oldRegionalKey] = 1 }
        equal(loaded:GetGuildInviteTotal(stats, 3, savedJournal), 4, "overlapping saved journal floors do not double-count aliases")
        equal(savedJournal[oldKey], 3, "receiving a journal snapshot never replaces the owner's keys")
        equal(savedJournal[regionalKey], nil, "receiving a journal snapshot does not edit its keys")
        local updatedJournal = { [oldKey] = 3, [lower] = 4, [regionalKey] = 1 }
        equal(loaded:GetGuildInviteTotal(stats, 3, updatedJournal), 5, "a new journal snapshot invalidates the cached merge")
        equal(loaded:GetGuildInviteTotal(stats, 8, updatedJournal), 8, "a saved aggregate floor still applies")
    end
    regionalNames = true
end

local historySettings = { history = {
    ["старый участник"] = { name = "Старый Участник", contactedAt = now - 31 * day },
    ["ждёт эхо"] = { name = "Ждёт Эхо", contactedAt = now - day, awaitingEcho = true },
    ["отклик извне"] = { name = "Отклик Извне", contactedAt = now - day, source = "announcement" },
} }
local tracking = Model.New(historySettings)
local statistics = tracking:GetStatistics(now)
equal(statistics.recoveredWhispers, 1, "legacy history counts only evidenced whispers")
equal(statistics.whispers, 0, "new counter excludes legacy baseline")
local attempt = assert(tracking:BeginWhisper("Свежий Контакт", now))
equal(statistics.whispers, 0, "preparation is not a confirmed send")
assert(tracking:ResolveWhisper(attempt, true))
equal(tracking:ResolveWhisper(attempt, true), nil, "confirmation only counts once")
local rejected = assert(tracking:BeginWhisper("Отказ Клиента", now))
assert(tracking:ResolveWhisper(rejected, false))
tracking:RecordScan({ { name = "Иван Лесной" }, { name = "иван лесной" }, { name = secretValue } }, now)
tracking:RecordScan({ { name = "Иван-Лесной" }, { name = "Анна Тихая" } }, now)
tracking:RecordGuildInviteKey(now, nil)
tracking = Model.New(historySettings)
statistics = tracking:GetStatistics(now + 1)
equal(statistics.whispers, 1, "whisper counter after reload")
equal(statistics.recoveredWhispers, 1, "legacy baseline migrates once")
equal(statistics.searches, 2, "successfully read search results")
equal(statistics.scanned, 4, "repeated who rows still count as observations")
equal(statistics.uniqueScanned, 2, "same Forever name is counted once")
equal(statistics.guildInvites, 1, "confirmed guild invites survive reload")
do
    local model = Model.New({})
    local stats = model:GetStatistics(now)
    local checks = 0
    local previousRealmLookup = RegionalUniqueNamesEnabled
    local stillOwned = true
    RegionalUniqueNamesEnabled = function()
        stillOwned = false
        return true
    end
    local rows = { { name = "Ownership Probe" }, { name = "Ownership-Probe" } }
    local saved = model:RecordScan(rows, now, nil, function()
        checks = checks + 1
        return stillOwned
    end)
    RegionalUniqueNamesEnabled = previousRealmLookup
    equal(saved, false, "checking ownership after identity normalization can cancel a scan")
    equal(checks, 1, "verify scan ownership once before mutating counters")
    equal(stats.searches, 0, "a rejected scan does not increment historical totals")
    equal(stats.scanned, 0, "a rejected scan does not commit any previously processed row")
    equal(next(stats.scannedNames), nil, "a rejected scan leaves all unique names untouched")
    assert(model:RecordScan(rows, now, nil, function() return true end))
    equal(stats.searches, 1, "an owned scan counts as one search")
    equal(stats.scanned, 2, "an owned scan counts both observed rows")
    equal(stats.uniqueScanned, 1, "an owned scan still deduplicates aliases")
end
do
    local returning = "Returning Legacy Whisper"
    local legacy = { history = { [Model.NameKey(returning)] = { name = returning, contactedAt = now - 10 * day } } }
    local recruited = Model.New(legacy)
    local _, _, _, previouslyConfirmed = recruited:GetJournalCounts(now)
    equal(previouslyConfirmed, 1, "the older private contact has confirmed whisper evidence")
    assert(recruited:ReserveAnnouncement(now))
    recruited:ConfirmAnnouncement(now, true)
    assert(recruited:RecordReply(returning, "+", now + 1, true))
    assert(recruited:RecordReply("General Only", "+", now + 1, true))
    equal(recruited:GetReplies(now + 1)[1].source, "announcement", "new reply belongs to the public post")
    equal(Model.New(legacy):GetStatistics(now + 2).recoveredWhispers, 1,
        "a new General reply must not erase a legacy confirmed whisper from recovered statistics")
    local reloaded = Model.New({ history = copySavedHistory(legacy.history) })
    local entries, _, _, confirmed = reloaded:GetJournalCounts(now + 2)
    equal(entries, 2, "both respondents remain in the journal")
    equal(confirmed, 1, "a public reply does not erase confirmed private contact evidence")
    equal(reloaded:GetStatistics(now + 2).recoveredWhispers, 1, "the evidence is usable when rebuilding totals")
    local later = now + 31 * day
    assert(reloaded:ReserveAnnouncement(later))
    reloaded:ConfirmAnnouncement(later, true)
    assert(reloaded:RecordReply(returning, "+", later + 1, true))
    local _, _, _, repeatedConfirmed = reloaded:GetJournalCounts(later + 2)
    equal(repeatedConfirmed, 1, "another public reply retains the same single private contact")
end
do
    local saved = { statistics = { startedAt = now, guildInvites = 1 } }
    local invites = Model.New(saved)
    local stats = invites:GetStatistics(now)
    local old = Model.NameKey("Старый Получатель")
    local known = { [old] = 2 }
    equal(invites:GetGuildInviteTotal(stats, 2, known), 2, "journal recovers the known total")
    assert(invites:RecordGuildInviteKey(now, Model.NameKey("СТАРЫЙ ПОЛУЧАТЕЛЬ")))
    equal(invites:GetGuildInviteTotal(stats, 2, known), 2, "overlapping invite is not added twice")
    assert(invites:RecordGuildInviteKey(now, Model.NameKey("Свежий Получатель")))
    equal(invites:GetGuildInviteTotal(stats, 2, known), 3, "a distinct live invite advances the restored counter")
    equal(invites:GetGuildInviteTotal(stats, 2, { [old] = 4 }), 5, "a new journal snapshot invalidates the total cache")
    invites = Model.New(saved)
    equal(invites:GetGuildInviteTotal(invites:GetStatistics(now), 4, known), 4, "legacy floor survives incomplete target history")
end
do
    local model = Model.New({})
    local stats = model:GetStatistics(now)
    local player = "Owned Reply"
    local previousRealmLookup = RegionalUniqueNamesEnabled
    local sameGuild = true
    RegionalUniqueNamesEnabled = function()
        sameGuild = false
        return true
    end
    local counted = model:RecordGuildInviteKey(now, Model.NameKey("Owned-Reply"), nil, function() return sameGuild end)
    RegionalUniqueNamesEnabled = previousRealmLookup
    equal(counted, nil, "ownership loss during name normalization prevents invite counting")
    equal(stats.guildInvites, 0, "a rejected invitation leaves the aggregate unchanged")
    equal(stats.invitedTargets, nil, "a rejected invitation leaves target history unchanged")
    assert(recordWhisper(model, player, now))
    assert(model:RecordReply(player, "ginv", now + 1))
    equal(model:Dismiss(player, now + 2, nil, function() return false end), nil,
        "a cancelled dismissal cannot change reply history")
    equal(model:GetReplyCount(now + 2), 1, "the owner still has the pending reply")
    equal(model:MarkInvitedKey(Model.NameKey(player), now + 2, nil, function()
        assert(model:Dismiss(player, now + 2))
        return true
    end), nil, "a newer resolution wins if the ownership probe re-enters")
    equal(model:GetReplyCount(now + 2), 0, "the nested dismissal still closes the reply")
    equal(model.settings.history[Model.NameKey(player)].status, "dismissed", "the older invitation cannot overwrite dismissal")
end
local totalHistory, held, uncertain, confirmed = tracking:GetJournalCounts(now + 1)
equal(totalHistory, 4, "no entry for rejected attempt")
equal(held, 3, "expired private contact excluded from hold")
equal(uncertain, 1, "unconfirmed contact still holds")
equal(confirmed, 2, "confirmed private contacts in journal")
assert(tracking:SetContactInterval("never"))
local _, neverHeld = tracking:GetJournalCounts(now + 1)
equal(neverHeld, 4, "hold reflects the selected interval")

equal(model:GetContactInterval(), "month", "new default is 30 days")
assert(model:SetContactInterval("week"))

local publicSettings = { nextAnnouncementAt = now + 1800 }
local public = Model.New(publicSettings)
assert(public:IsAnnouncementEnabled())
for _, flag in ipairs({ "false", 0, "true", 1, {}, secretValue }) do
    local saved = { announcementEnabled = flag }
    local profile = Model.New(saved)
    equal(profile:IsAnnouncementEnabled(), false, "invalid saved flags cannot enable public chat")
    equal(profile:ReserveAnnouncement(now, 100), false, "invalid settings cannot schedule a public post")
    equal(saved.lastAnnouncementAt, nil, "blocked post leaves no cooldown")
    saved.announcementEnabled = true
    assert(profile:ReserveAnnouncement(now, 100), "explicitly enabling General restores posting")
end
equal(publicSettings.inviteOnReply, true, "automatic invite is enabled by default")
for _, value in ipairs({ false, "false", 0, "true", {}, secretValue }) do
    for _, configured in ipairs({ true, false }) do
        local profile = { inviteOnReply = value, inviteOnReplyConfigured = configured or nil }
        equal(Model.New(profile).settings.inviteOnReply, false, "the reply checkbox and sound must agree")
        equal(Model.New(profile).settings.inviteOnReply, false, "reloading must preserve the muted state")
    end
end
for _, marker in ipairs({ "bad", 0, {}, secretValue }) do
    equal(Model.New({ inviteOnReplyConfigured = marker }).settings.inviteOnReply, false,
        "an invalid migration marker cannot enable reply notifications")
end
publicSettings.inviteOnReply = false
equal(Model.New(publicSettings).settings.inviteOnReply, false, "user opt-out survives reload")
equal(public:RenderAnnouncement("Моя Гильдия", "Набор в {guild}!"), "Набор в Моя Гильдия!", "public substitution")
equal(public:RenderAnnouncement("Моя Гильдия", "{first}"), nil, "private names excluded")
equal(public:SetAnnouncementTemplate("Набор для {name}"), nil, "invalid placeholder cannot be persisted")
local malformedPublic = Model.New({ announcementTemplate = "Набор для {name}" })
equal(malformedPublic:GetAnnouncementTemplate(), Model.DefaultAnnouncement, "saved invalid announcement recovers with defaults")
do
    local oldDB = GuildWelcomeForeverDB
    GuildWelcomeForeverDB = { forceLocale = "ruRU" }
    local settings = { announcementTemplate = "Свой текст для {guild}" }
    local profile = Model.New(settings)
    equal(profile:GetAnnouncementTemplate(), "Свой текст для {guild}", "legacy custom text is kept in the active locale")
    local seen = {}
    for _, locale in ipairs(namespace.Localization.Options) do
        if locale ~= "auto" then
            assert(namespace.Localization.Set(locale))
            local template = profile:GetDefaultAnnouncement()
            local maxWidthGuild = string.rep("界", 24)
            local rendered = assert(profile:RenderAnnouncement(maxWidthGuild, template))
            local whisper = assert(profile:Render("Alex", maxWidthGuild))
            assert(whisper:find(maxWidthGuild, 1, true) and whisper:find("ginv", 1, true), locale)
            local welcome = Model.GetWelcomeTemplate({})
            assert(welcome:find("{guild}", 1, true) and welcome:find("{name}", 1, true), locale)
            assert(not seen[template] and rendered:find(maxWidthGuild, 1, true), locale)
            assert(Model.AnnouncementRequestsPlus(template), locale)
            local prompt = template:match(".*[%.!?] (.+)$")
            if prompt and Model.AnnouncementRequestsPlus(prompt) then
                assert(Model.AnnouncementRequestsPlus("{guild}! " .. prompt), locale)
            end
            seen[template] = true
        end
    end
    assert(namespace.Localization.Set("enUS"))
    assert(profile:GetAnnouncementTemplate():find("is recruiting", 1, true))
    equal(profile:Render("Alex", "Atlas"), "Hi Alex! Atlas is recruiting. Interested? Reply ginv and I'll invite you.", "English whisper")
    equal(Model.GetWelcomeTemplate({ template = "Добро пожаловать в {guild}, {name}! Сомнительные намерения уже одобрены." }),
        "Welcome to {guild}, {name}!", "the old automatically saved welcome yields to the English default")
    assert(profile:SetTemplate("Hello {first}!"))
    assert(namespace.Localization.SetMessageLanguage("zhCN"))
    equal(namespace.Localization.Get(), "enUS", "message selection leaves the interface alone")
    equal(profile:Render("Alex", "Atlas"), "Alex，你好！Atlas 公会正在招募。想加入的话，请回复 ginv。", "Chinese whisper")
    equal(Model.GetWelcomeTemplate({}), "{name}，欢迎加入 {guild}！", "Chinese welcome")
    assert(profile:RenderAnnouncement("Atlas"):find("公会招募", 1, true))
    assert(profile:SetTemplate("你好 {first}"))
    assert(namespace.Localization.SetMessageLanguage("auto"))
    equal(Model.New(settings):GetTemplate(), "Hello {first}!", "the English edit survives an independent language change")
    assert(profile:SetAnnouncementTemplate("Join {guild}!"))
    assert(namespace.Localization.Set("ruRU"))
    equal(Model.New(settings):GetAnnouncementTemplate(), "Свой текст для {guild}", "switching back restores the saved custom text")
    equal(Model.New({ announcementTemplate = Model.DefaultAnnouncement }):GetAnnouncementTemplate(), Model.DefaultAnnouncement,
        "an old implicitly saved default is still the default")

    equal(profile:GetAnnouncementInterval(), 30, "default interval")
    assert(not profile:SetAnnouncementInterval(1))
    assert(profile:SetAnnouncementInterval(60))
    assert(profile:ReserveAnnouncement(now, 100))
    equal(profile:AnnouncementRemaining(now + day, 101), 3599, "elapsed interval survives a clock jump")
    equal(Model.New({ lastAnnouncementAt = now, announcementMinutes = 60 }):AnnouncementRemaining(now + 30), 3570,
        "custom interval remains after reload")
    assert(profile:SetAnnouncementInterval(15))
    equal(profile:AnnouncementRemaining(now, 999), 1, "changing the interval keeps the previous send time")
    assert(profile:ReserveAnnouncement(now, 1000))
    GuildWelcomeForeverDB = oldDB
end
do
    local receiver, longGuild = string.rep("名", 12), string.rep("界", 24)
    local stockWhisper = Model.New({})
    local rendered = assert(stockWhisper:Render(receiver, longGuild))
    assert(#rendered <= 255 and rendered:find(receiver, 1, true) and rendered:find(longGuild, 1, true)
        and rendered:find("ginv", 1, true), "stock whisper keeps player, guild and invite keyword within the byte limit")
    assert(stockWhisper:Render("Alden", "Atlas"):find("Мечи большие", 1, true), "stock wording stays for ordinary names")
    equal(stockWhisper:Render(receiver, longGuild, Model.DefaultTemplate .. " До встречи!"), nil,
        "a custom overflow still gives the author a validation error")
end
equal(public:RenderAnnouncement("  ", "{guild}"), "Название гильдии", "blank guild has a visible placeholder")
equal(public:RenderAnnouncement("Моя Гильдия", "/join Общий"), nil, "public command refused")
equal(public:RenderAnnouncement("Моя Гильдия", string.rep("ф", 123) .. "{guild}"), nil, "public byte limit after substitution")
assert(Model.AnnouncementRequestsPlus(Model.DefaultAnnouncement))
assert(Model.AnnouncementRequestsPlus("Join our guild! WHISPER + TO JOIN."), "edited translated prompt still asks for a short opt-in")
assert(Model.AnnouncementRequestsPlus("Rejoins-nous ! Envoie-moi un + en chuchotement pour nous rejoindre!"))
assert(not Model.AnnouncementRequestsPlus("Do not whisper + to join."))
assert(not Model.AnnouncementRequestsPlus("If you wonder whether to whisper + to join!"))
assert(Model.AnnouncementRequestsPlus('Набор в {guild}! ДЛЯ ПРИГЛАШЕНИЯ НАПИШИ "+" В ЛИЧКУ.'))
assert(not Model.AnnouncementRequestsPlus("Не пиши «+»."))
assert(not Model.AnnouncementRequestsPlus("Напиши «+» в личку, чтобы узнать условия. Для приглашения напиши ginv."))
assert(not Model.AnnouncementRequestsPlus("Не используй фразу для приглашения напиши «+» в личку."))
equal(public:AnnouncementRemaining(now), 0, "first post is immediately ready despite a legacy first-post delay")
assert(public:ReserveAnnouncement(now))
public:ConfirmAnnouncement(now - 1)
equal(publicSettings.lastConfirmedAnnouncementAt, nil, "confirmation cannot predate the attempt")
public:ConfirmAnnouncement(now + 1)
equal(publicSettings.lastConfirmedAnnouncementAt, now + 1, "confirmation stored independently")
public:RecordSessionStart(now)
public:RecordSessionStop(now + 120)
equal(public:AnnouncementRemaining(now), 1800, "successful reservation starts the thirty-minute interval")
assert(not public:ReserveAnnouncement(now + 1799))
public = Model.New(publicSettings)
equal(publicSettings.lastStartedAt, now, "start persists")
equal(publicSettings.lastStoppedAt, now + 120, "stop persists")
equal(publicSettings.lastConfirmedAnnouncementAt, now + 1, "last confirmed publication persists")
assert(not public:ReserveAnnouncement(now + 1799))
assert(public:ReserveAnnouncement(now + 1800))
assert(not public:ReserveAnnouncement(now + 1800))
equal(public:AnnouncementRemaining(now + 1810), 1790, "same interval survives restart")
do
    local config = {}
    local monotonic = Model.New(config)
    assert(monotonic:ReserveAnnouncement(now, 100))
    equal(monotonic:AnnouncementRemaining(now - 600, 160), 1740, "clock rollback keeps live announcement pacing")
    assert(not monotonic:ReserveAnnouncement(now + 3600, 1899), "clock jump cannot shorten the interval")
    monotonic = Model.New(config)
    equal(monotonic:AnnouncementRemaining(now + 3600, 1899), 1, "returning to the same guild retains the live deadline")
    assert(monotonic:ReserveAnnouncement(now, 1900), "elapsed time makes the next announcement ready")
    local reloaded = Model.New({ lastAnnouncementAt = config.lastAnnouncementAt })
    equal(reloaded:AnnouncementRemaining(now + 1, 5), 1799, "reload uses the persisted server timestamp")
end
publicSettings.announcementEnabled = false
assert(not public:ReserveAnnouncement(now + 3600))
equal(public:AnnouncementRemaining(now + 3600), nil, "opt-out")
publicSettings.announcementEnabled = true
assert(public:ReserveAnnouncement(now + 3600))
assert(not public:ReserveAnnouncement(now + 3599))

local replySettings = {}
local repliesFromGeneral = Model.New(replySettings)
equal(repliesFromGeneral:RecordReply("Тестовый Отклик", "+", now, true), nil, "no confirmed announcement")
assert(repliesFromGeneral:ReserveAnnouncement(now))
repliesFromGeneral:ConfirmAnnouncement(now + 1, false)
equal(repliesFromGeneral:RecordReply("Тестовый Отклик", "+", now + 2, true), nil, "public plus must be prompted")
assert(repliesFromGeneral:RecordReply("Другой Отклик", "Кидай инвайт!", now + 2, true))
equal(repliesFromGeneral:RecordReply("Го Отклик", "го", now + 3, true), nil, "public go must be prompted")
local legacyPrompt = Model.New({
    lastConfirmedAnnouncementAt = now, lastAnnouncementRequestedPlus = true,
    history = {
        ["старый плюс"] = { name = "Старый Плюс", contactedAt = now, time = now, status = "pending", source = "announcement", message = "+" },
        ["старый запрос"] = { name = "Старый Запрос", contactedAt = now, time = now, status = "pending", source = "announcement", message = "ginv" },
    },
})
equal(legacyPrompt:GetReplyCount(now + 3), 1, "legacy pending plus lacks per-reply consent while explicit replies survive")
equal(legacyPrompt:NextInviteName(now + 3, 1800), "Старый Запрос", "only explicitly authorized legacy public recruit is invited")
equal(legacyPrompt:RecordReply("Отклик На Условия", "+", now + 3, true), nil, "legacy substring flag is not proof of invitation context")
assert(legacyPrompt:RecordReply("Явный Отклик", "ginv", now + 3, true))
assert(repliesFromGeneral:ReserveAnnouncement(now + 1800))
repliesFromGeneral:ConfirmAnnouncement(now + 1801, true)
equal(repliesFromGeneral:RecordReply("Тестовый Отклик", "+", now + 1802, false), nil, "public brief reply needs a running session")
equal(repliesFromGeneral:RecordReply("Тестовый Отклик", "погнали завтра", now + 1802, true), nil, "qualified reply")
equal(repliesFromGeneral:RecordReply("Тестовый Отклик", "не погнали", now + 1802, true), nil, "negative reply")
assert(repliesFromGeneral:RecordReply("Тестовый Отклик", "ПОГНАЛИ!", now + 1802, true))
assert(repliesFromGeneral:RecordReply("Плюс Один", "+", now + 1803, true))
assert(repliesFromGeneral:RecordReply("Го Отклик", "ГО!", now + 1804, true))
equal(repliesFromGeneral:RecordReply("Поздний Отклик", "кидай", now + 2101, true), nil, "five-minute reply window")
assert(recordWhisper(repliesFromGeneral, "Прямой Собеседник", now + 2101))
assert(repliesFromGeneral:RecordReply("Прямой Собеседник", "Кидай", now + 2102))
repliesFromGeneral = Model.New(replySettings)
equal(#repliesFromGeneral:GetReplies(now + 2103), 5, "public and private consent survive reload")
equal(repliesFromGeneral:GetReplyCount(now + 2103), 5, "counter includes both reply sources")

do
    local settings = { contactInterval = "day" }
    local sender = Model.New(settings)
    local expired, explicit, held = "Expired Plus Hold", "Expired Ginv Hold", "Recent Unconfirmed Hold"
    assert(sender:BeginWhisper(expired, now - day))
    assert(sender:BeginWhisper(explicit, now - 2 * day))
    assert(sender:BeginWhisper(held, now - 10))
    local reloaded = Model.New({ contactInterval = "day", history = copySavedHistory(settings.history) })
    assert(reloaded:CanContactKey(Model.NameKey(expired), now), "the previous hold has elapsed")
    equal(reloaded:RecordReply(explicit, "ginv", now, false), nil, "an uncertain whisper cannot authorize direct consent")
    assert(reloaded:ReserveAnnouncement(now))
    reloaded:ConfirmAnnouncement(now, false)
    equal(reloaded:RecordReply(expired, "+", now, true), nil, "unprompted public plus does not authorize consent")
    assert(reloaded:RecordReply(explicit, "ginv", now, true), "expired uncertain contact can answer the verified public post")
    reloaded:ConfirmAnnouncement(now, true)
    assert(reloaded:RecordReply(expired, "+", now, true), "an expired hold cannot veto independently prompted consent")
    equal(reloaded:RecordReply(held, "ginv", now, true), nil, "the current uncertain whisper hold still suppresses replies")
    assert(reloaded:SetContactInterval("never"))
    equal(reloaded:RecordReply(held, "ginv", now + 2, true), nil, "Never keeps the uncertain hold in effect")
    local _, _, _, confirmed = reloaded:GetJournalCounts(now + 2)
    equal(confirmed, 0, "public replies cannot manufacture evidence of confirmed whispers")
    local live = "Unconfirmed During Server Shift"
    assert(sender:BeginWhisper(live, now - 2 * day, 100))
    assert(sender:ReserveAnnouncement(now, 100))
    sender:ConfirmAnnouncement(now, true, 101)
    equal(sender:RecordReply(live, "ginv", now + 1, true, 102), nil,
        "a genuinely recent uncertain send remains held across a server clock jump")
    local duringRollback = Model.New({ contactInterval = "day" })
    local expiredAfterRollback = "Expired Held Rollback"
    assert(duringRollback:BeginWhisper(expiredAfterRollback, now, 0))
    assert(duringRollback:CanContactKey(Model.NameKey(expiredAfterRollback), now - 60, day))
    assert(duringRollback:ReserveAnnouncement(now - 60, day))
    duringRollback:ConfirmAnnouncement(now - 59, true, day + 1)
    equal(duringRollback:RecordReply(expiredAfterRollback, "ginv", now - 58, false, day + 2), nil,
        "expired uncertain data still cannot authorize a private reply after rollback")
    assert(duringRollback:RecordReply(expiredAfterRollback, "+", now - 58, true, day + 2),
        "new public confirmation survives a server rollback after the elapsed hold expires")
end

do
    for _, aliasFirst in ipairs({ false, true }) do
        local older = { name = "Example", contactedAt = now, time = now + 2,
            status = "pending", message = "invite me", inviteAttempted = true }
        local newer = { name = "Example", contactedAt = now, time = now + 3,
            status = "pending", message = "yes" }
        local profile = Model.New({ history = {
            example = aliasFirst and newer or older,
            EXAMPLE = aliasFirst and older or newer,
        } })
        local reply = profile:GetReplies(now + 4)[1]
        equal(reply.message, "yes", "the newer reply is displayed after alias migration")
        assert(reply.inviteAttempted, "a same-contact alias must retain an already attempted invite")
        equal(profile:NextInviteName(now + 4, 60), nil, "case-only history aliases cannot requeue an invite")
    end
end

do
    local profile = Model.New({ history = {
        EXAMPLE = { name = "Example", contactedAt = now, time = now + 2,
            status = "pending", message = "invite me", inviteAttempted = true },
        ExAmPlE = { name = "Example", contactedAt = now, time = now + 3,
            status = "pending", message = "ginv", source = "announcement" },
        example = { name = "Example", contactedAt = now, time = now + 4,
            status = "pending", message = "yes" },
    } })
    local reply = profile:GetReplies(now + 5)[1]
    equal(reply.message, "yes", "the newest compatible reply is still selected")
    assert(reply.inviteAttempted, "an intervening announcement alias cannot erase private invite evidence")
end

local changedClockSettings = { lastAnnouncementAt = now }
local changedClock = Model.New(changedClockSettings)
changedClock:ConfirmAnnouncement(now, true, 0)
changedClock = Model.New(changedClockSettings)
assert(changedClock:RecordReply("До Порога", "+", now - 600, true, 299))
equal(changedClock:RecordReply("После Порога", "+", now + 50, true, 300), nil, "elapsed receipt age wins over server time")
equal(changedClock:RecordReply("Поиск Остановлен", "+", now - 600, false, 20), nil, "elapsed age does not bypass the session guard")

do
    for _, offset in ipairs({ -3600, 3600 }) do
        local settings = {}
        local sender = Model.New(settings)
        assert(sender:ReserveAnnouncement(now, 100))
        sender:ConfirmAnnouncement(now + offset, true, 101)
        equal(settings.lastConfirmedAnnouncementAt, now + 1, "save the confirmation delay from the matching attempt")
        local saved = Model.New({
            lastAnnouncementAt = settings.lastAnnouncementAt,
            lastConfirmedAnnouncementAt = settings.lastConfirmedAnnouncementAt,
            lastAnnouncementAcceptsShortReplies = settings.lastAnnouncementAcceptsShortReplies,
        })
        assert(saved:RecordReply("Post Relog Plus", "+", now + 3, true, 5),
            "a confirmation persists through a server-clock correction and reload")
        assert(saved:RecordReply("Post Relog Last Second", "+", now + 300, true, 302),
            "a corrected confirmation remains valid through its last full second")
        equal(saved:RecordReply("Post Relog Expired", "+", now + 301, true, 303), nil,
            "a corrected confirmation still expires exactly after five minutes")
    end
end

do
    local originalTime = time
    for _, offset in ipairs({ -3600, 3600 }) do
        local localNow = now + 28800
        time = function() return localNow end
        local settings = {}
        local sender = Model.New(settings)
        assert(sender:ReserveAnnouncement(now, 100))
        localNow = localNow + 1
        sender:ConfirmAnnouncement(now + offset, true, 101)
        local persisted = {}
        for key, value in pairs(settings) do persisted[key] = value end
        local reloaded = Model.New(persisted)
        localNow = localNow + 2
        equal(reloaded:AnnouncementRemaining(now + offset + 2, 5), 1797,
            "reload preserves the cooldown when the server clock is still shifted")
        assert(reloaded:RecordReply("Persistent Shift Plus", "+", now + offset + 2, true, 5),
            "a confirmation remains valid when the server clock is still shifted")
        localNow = localNow + 298
        equal(reloaded:RecordReply("Persistent Shift Expired", "+", now + offset + 300, true, 303), nil,
            "the persisted confirmation expires after five minutes despite the shift")
    end
    local localNow = now + 28800
    time = function() return localNow end
    local settings = {}
    assert(Model.New(settings):ReserveAnnouncement(now, 100))
    localNow = localNow + 3600
    local reloaded = Model.New({ lastAnnouncementAt = settings.lastAnnouncementAt,
        lastAnnouncementLocalAt = settings.lastAnnouncementLocalAt })
    equal(reloaded:AnnouncementRemaining(now + 2, 5), 1798,
        "a local clock jump cannot shorten a healthy server cooldown")
    localNow = settings.lastAnnouncementLocalAt - 5
    equal(reloaded:AnnouncementRemaining(now + 3600, 5), 1800,
        "a local rollback plus server jump cannot reopen the announcement interval")
    equal(reloaded:ReserveAnnouncement(now + 3600, 5), false,
        "the announcement remains unavailable during conflicting clock corrections")
    localNow = settings.lastAnnouncementLocalAt + 1800
    equal(reloaded:AnnouncementRemaining(now + 1800, 5), 0,
        "both clocks can reach the original boundary after recovering")
    localNow = nil
    equal(reloaded:AnnouncementRemaining(now + 200, 5), 1600,
        "an unavailable local clock retains the server-only fallback")
    localNow = now + 28800
    settings = {}
    local sender = Model.New(settings)
    assert(sender:ReserveAnnouncement(now, 100))
    localNow = localNow + 1
    sender:ConfirmAnnouncement(now + 1, true, 101)
    local persisted = {}
    for key, value in pairs(settings) do persisted[key] = value end
    localNow = localNow + 2
    local expired = Model.New(persisted)
    equal(expired:RecordReply("Expired On Server", "+", now + 3601, true, 5), nil,
        "a local clock rollback cannot reopen expired public consent")
    time = originalTime
end

local queue = Model.New({})
do
    local profile = { contactInterval = "day" }
    local model = Model.New(profile)
    assert(recordWhisper(model, "Отклик после возврата", now, 100))
    assert(model:BeginWhisper("Неквитированная личка", now, 101))
    model = Model.New(profile)
    assert(model:RecordReply("Отклик после возврата", "+", now + day, false, 130),
        "a fresh personal reply keeps its receipt clock across guild profile switches")
    equal(model:CanContactKey(Model.NameKey("Неквитированная личка"), now + day, 130), nil,
        "a wall-clock correction cannot bypass the live repeat hold for an unconfirmed send")
    assert(model:CanContactKey(Model.NameKey("Неквитированная личка"), now + 1, 101 + day),
        "the live repeat hold expires on elapsed time even when the server clock rolls back")
    local _, held = model:GetJournalCounts(now + day, 130)
    equal(held, 2, "the journal uses the same repeat deadline as candidate selection")
end
do
    local profile = {}
    local model = Model.New(profile)
    assert(recordWhisper(model, "Короткий свежий ответ", now, 100))
    assert(model:RecordReply("Короткий свежий ответ", "+", now + 8 * day, false, 110))
    model = Model.New(profile)
    equal(model:NextInviteName(now + 8 * day, 1800, 112), "Короткий свежий ответ",
        "a valid private reply must survive the guild profile being reconstructed")
    equal(model:GetReplyCount(now + 31 * day, 113), 1, "a wall-clock jump cannot prune a live reply")
    assert(Model.New({ history = copySavedHistory(profile.history) }):GetReplyCount(now + 8 * day) == 1,
        "the serialized record still has a valid contact and reply time")
    equal(model:GetReplyCount(now + 31 * day, 110 + 30 * day), 0, "live reply expires at the real retention deadline")
end
for _, candidate in ipairs({ "Old Reply", "Zulu Reply", "Alpha Reply" }) do
    assert(recordWhisper(queue, candidate, now))
    assert(queue:RecordReply(candidate, "ginv", candidate == "Old Reply" and now or now + 1))
end
equal(queue:NextInviteName(now + 1799, 1800), "Old Reply", "automatic invite takes the oldest eligible reply")
equal(queue:NextInviteName(now + 1800, 1800), "Alpha Reply", "expired reply is skipped and ties are deterministic")
queue:RecordInviteAttempt("Alpha Reply", true)
equal(queue:NextInviteName(now + 1800, 1800), "Zulu Reply", "attempted reply is skipped")
equal(queue:GetReplyCount(now + 1800), 3, "counter still includes expired and attempted invites awaiting closure")
equal(queue:NextInviteName(now + 1801, 1800), nil, "no eligible replies")
assert(queue:Dismiss("Old Reply", now + 1801))
equal(queue:GetReplyCount(now + 1801), 2, "dismissal updates the count")

local imported = Model.New({})
imported:SetCandidates({
    { name = "Level Conflict", level = 20, guild = "" },
    { name = "Level Conflict", level = 34, guild = "" },
    { name = "Unknown Update", level = 20, guild = "" },
    { name = "Unknown Update" },
    { name = "Stable Candidate", level = 22, guild = "" },
}, 18, 30)
local scoped = imported:GetCandidates(now)
equal(#scoped, 1, "level filtering preserves evidence of conflicts")
equal(scoped[1].name, "Stable Candidate", "unrelated identity remains eligible")

do
    local first = { name = "Class Alias", level = 22, guild = "", class = "Mage", classFile = "MAGE" }
    local conflict = { name = "Class-Alias", level = 22, guild = "", class = "Warrior", classFile = "WARRIOR" }
    local partial = { name = "Class Alias", level = 22, guild = "", class = secretValue }
    for _, rows in ipairs({ { first, conflict, first }, { conflict, first, conflict } }) do
        imported:SetCandidates(rows)
        local candidate = imported:GetCandidates(now)[1]
        assert(candidate, "class disagreement preserves a candidate with known guild and level")
        equal(candidate.class, nil, "conflicting names are omitted")
        equal(candidate.classFile, nil, "conflicting class icons are omitted")
    end
    for _, rows in ipairs({ { partial, first }, { first, partial } }) do
        imported:SetCandidates(rows)
        local candidate = imported:GetCandidates(now)[1]
        equal(candidate.class, "Mage", "another alias can supply missing class information")
        equal(candidate.classFile, "MAGE", "another alias can supply a missing class icon")
    end
    local icon = { name = first.name, level = 22, guild = "", classFile = "MAGE" }
    local label = { name = conflict.name, level = 22, guild = "", class = "Warrior" }
    for _, rows in ipairs({ { icon, label }, { label, icon } }) do
        imported:SetCandidates(rows)
        local candidate = imported:GetCandidates(now)[1]
        equal(candidate.class, nil, "independent class labels cannot be paired with an icon")
        equal(candidate.classFile, "MAGE", "a verified icon survives an unpaired label")
    end
end

do
    local config = {}
    local contacted = Model.New(config)
    contacted:SetCandidates({
        { name = "Reply From Who", level = 27, class = "Hunter", classFile = "HUNTER", guild = "" },
        { name = "Manual Reply", level = 55, class = "Priest", classFile = "PRIEST", guild = "" },
    })
    local manual = assert(contacted:CandidateCharacter("Manual Reply"))
    assert(recordWhisper(contacted, "Reply From Who", now))
    contacted:SetCandidates({})
    assert(recordWhisper(contacted, "Manual Reply", now, nil, manual))
    local _, _, pending = contacted:RecordReply("Reply From Who", "go", now + 1)
    assert(pending)
    contacted:UpdateReplyCharacter(pending, { level = 28, class = "|invalid", classFile = "wrong-token" })
    assert(contacted:RecordReply("Manual Reply", "go", now + 2))
    local replies = Model.New(config):GetReplies(now + 3)
    equal(replies[1].character.level, 28, "new level and previously observed class survive reload")
    equal(replies[1].character.classFile, "HUNTER", "preserve the class icon token")
    equal(replies[1].character.class, "Hunter", "preserve localized class")
    equal(replies[2].character.level, 55, "staged manual whisper retains its character data")
    equal(replies[2].character.classFile, "PRIEST", "preserve manually staged class data")
end

do
    for index, fixture in ipairs({
        { { class = "Warrior" }, { classFile = "MAGE" }, nil, "MAGE" },
        { { class = "Mage", classFile = "MAGE" }, { classFile = "MAGE" }, "Mage", "MAGE" },
        { { class = "Mage", classFile = "MAGE" }, { class = "Warrior" }, "Warrior", nil },
        { { class = "Mage", classFile = "MAGE" }, { class = "Mage" }, "Mage", "MAGE" },
    }) do
        local model = Model.New({})
        local name = "Reply Evidence " .. index
        assert(recordWhisper(model, name, now, nil, fixture[1]))
        local reply, _, entry = model:RecordReply(name, "go", now + 1)
        assert(reply)
        model:UpdateReplyCharacter(entry, fixture[2])
        local displayed = model:GetReplies(now + 2)[1].character
        equal(displayed.class, fixture[3], "older reply labels require corroborating class evidence")
        equal(displayed.classFile, fixture[4], "older reply icons require corroborating class evidence")
    end
end

local goReply = Model.New({})
local pendingGo = assert(goReply:BeginWhisper("Go Reply", now))
equal(goReply:RecordReply("Go Reply", "го", now + 1), nil, "unconfirmed private outreach cannot authorize go")
assert(goReply:ResolveWhisper(pendingGo, true))
equal(goReply:RecordReply("Go Reply", "не го", now + 2), nil, "go negation is not consent")
equal(goReply:RecordReply("Go Reply", "го завтра", now + 3), nil, "qualified go is not consent")
assert(goReply:RecordReply("Go Reply", " ГО!!! ", now + 4))
local _, noGo = goReply:RecordReply("Go Reply", "НЕ ГО!", now + 5)
equal(noGo, "withdrawn", "a direct reversal withdraws a pending go")
equal(goReply:NextInviteName(now + 5, 1800), nil, "withdrawn go cannot trigger an invite")
assert(recordWhisper(goReply, "Old Go Reply", now + 4))
equal(goReply:RecordReply("Old Go Reply", "го", now + 1804), nil, "go uses the 30-minute private context limit")

local reversible = Model.New({})
for index, message in ipairs({ "не   приглашай", "нет,  спасибо", "don’t invite me" }) do
    local name = "Отзыв Согласия " .. index
    assert(recordWhisper(reversible, name, now))
    equal(reversible:RecordReply(name, message, now + 1), nil, "a standalone withdrawal cannot grant consent")
    assert(reversible:RecordReply(name, "go", now + 2))
    local _, reason = reversible:RecordReply(name, message, now + 3)
    equal(reason, "withdrawn", message .. " cancels the pending invite")
end
equal(reversible:NextInviteName(now + 4, 1800), nil, "no normalized withdrawal leaves an armed invite")
assert(recordWhisper(reversible, "Неоднозначный Ответ", now))
for _, message in ipairs({ "го, но не   приглашай", "go, don’t invite me yet", "invite me, maybe" }) do
    equal(reversible:RecordReply("Неоднозначный Ответ", message, now + 1), nil, "withdrawal normalization cannot broaden consent")
end

local receiptSettings = { contactInterval = "day" }
local receipts = Model.New(receiptSettings)
local live = assert(receipts:BeginWhisper("Живой Контакт", now))
equal(receipts:RecordReply("Живой Контакт", "го", now - 600, false, 101), nil,
    "an outstanding whisper is still unconfirmed after a server rollback")
assert(receipts:ResolveWhisper(live, true, 102))
local rolledBack = assert(receipts:RecordReply("Живой Контакт", "ГО!", now - 600, false, 103))
equal(rolledBack.time, now, "save a chronologically valid reply while server time is behind")
equal(receipts:NextInviteName(now - 600, 1800, 104), "Живой Контакт", "auto-invite can use a live reply receipt")
equal(receipts:NextInviteName(now - 600, 1800, 1903), nil, "the live invite deadline is exact")
do
    local _, stale = receipts:RecordReply("Живой Контакт", "не приглашай", now + 1, false, 102)
    equal(stale, nil, "a live refusal predating the response must not supersede it")
end
local _, withdrawal = receipts:RecordReply("Живой Контакт", "не приглашай", now - 600, false, 105)
equal(withdrawal, "withdrawn", "a live pending reply can be withdrawn during rollback")
equal(receipts:NextInviteName(now, 1800, 106), nil, "withdrawal clears the runtime reply index")

do
    local settings = {}
    local model = Model.New(settings)
    local jumpedAt = now + 45 * day
    for _, name in ipairs({ "Clock Invited", "Clock Dismissed", "Clock Withdrawn" }) do
        assert(recordWhisper(model, name, now, 100))
        assert(model:RecordReply(name, "да", now + 1, false, 101))
    end
    assert(model:MarkInvitedKey(Model.NameKey("Clock Invited"), jumpedAt, 102))
    assert(model:Dismiss("Clock Dismissed", jumpedAt, 102))
    local _, result = model:RecordReply("Clock Withdrawn", "не приглашай", jumpedAt, false, 102)
    equal(result, "withdrawn", "the live clock keeps the original response eligible for withdrawal")

    local reloaded = Model.New({ history = copySavedHistory(settings.history) })
    for _, name in ipairs({ "Clock Invited", "Clock Dismissed", "Clock Withdrawn" }) do
        equal(reloaded:RecordReply(name, "да", now + 3, false, 103), nil,
            "a resolved reply remains closed across a wall-clock correction and reload")
    end
    equal(reloaded:GetReplyCount(now + 3, 103), 0, "the corrected wall clock cannot recreate replies")
end

assert(recordWhisper(receipts, "Просроченный Контакт", now, 200))
equal(receipts:RecordReply("Просроченный Контакт", "+", now + 1, false, 2000), nil,
    "young-looking server timestamp cannot extend a witnessed private reply window")
assert(recordWhisper(receipts, "Заменяемый Контакт", now, 200))
assert(recordWhisper(receipts, "Заменяемый Контакт", now + day))
equal(receipts:RecordReply("Заменяемый Контакт", "ginv", now + day - 600, false, 205), nil,
    "overwritten history entries do not inherit earlier receipt evidence")

assert(recordWhisper(receipts, "Чужая История", now + day, 206))
local reloadedReceipts = Model.New({ history = copySavedHistory(receiptSettings.history) })
equal(reloadedReceipts:RecordReply("Чужая История", "ginv", now + day - 600, false, 207), nil,
    "after reload a saved future contact cannot authorize private consent")

local zeroClockSettings = { contactInterval = "never" }
local liveClock = Model.New(zeroClockSettings)
local savedAt = 1700000000
assert(recordWhisper(liveClock, "Не Повторять", savedAt, 30))
assert(liveClock:BeginWhisper("Неизвестная Отправка", savedAt))
zeroClockSettings = { contactInterval = "never", history = copySavedHistory(zeroClockSettings.history) }
local zeroClock = Model.New(zeroClockSettings)
equal(zeroClock:CanContactKey(Model.NameKey("Не Повторять"), 0), nil, "a failed server clock cannot erase the no-repeat journal")
equal(zeroClockSettings.history[Model.NameKey("Не Повторять")].contactedAt, savedAt, "preserve the saved date")
assert(zeroClockSettings.history[Model.NameKey("Неизвестная Отправка")].awaitingEcho)
equal(zeroClock:RecordReply("Не Повторять", "ginv", 0, false, 31), nil,
    "a saved future date still cannot authorize affirmative consent")
equal(zeroClock:CanContactKey(Model.NameKey("Не Повторять"), savedAt + 60 * day), nil, "the hold survives recovered server time")

local combinations = Model.New({})
for index, message in ipairs({ "go", "да GO!", "Погнали, go", "go, го!", "ДА, кидай", "go go", "да + go" }) do
    local name = "Combination " .. index
    assert(recordWhisper(combinations, name, now))
    assert(combinations:RecordReply(name, message, now + 1), message)
end
assert(recordWhisper(combinations, "Без Согласия", now))
for _, message in ipairs({ "не go", "да go завтра", "погнали, go, но потом", "go?", "да, да, потом", "go go go go go" }) do
    equal(combinations:RecordReply("Без Согласия", message, now + 1), nil, message)
end
equal(combinations:RecordReply("Без Согласия", "да go", now + 1800), nil, "short combination expires")
local publicCombo = Model.New({})
assert(publicCombo:ReserveAnnouncement(now))
publicCombo:ConfirmAnnouncement(now, true)
assert(publicCombo:RecordReply("Короткий Ответ", "да, Go", now + 1, true))
publicCombo = Model.New(publicCombo.settings)
equal(publicCombo:NextInviteName(now + 2, 1800), "Короткий Ответ", "public combination survives reload")

do
    local config = {}
    local replies = Model.New(config)
    local positive = {
        "ПРИГЛАШАЙ!", "привет, приглашай", "привет приглашай", "да, кидай инвайт",
        "Здравствуйте. Пригласи меня, пожалуйста!", "хай, можешь пригласить?",
        "hi, invite me", "hello invite me", "Hey! Please send me an invite",
        "yes please invite  me", "hey, can you invite me?", "Yes, I’d like to join.",
        "Добрый день, можно к вам в гильдию?", "приветствую, кинь инв", "зови в гильдию, спасибо",
        "Добрый вечер можно инвайт?", "возьмёте в гильдию?", "ВОЗЬМЕТЕ В ГИЛЬДИЮ?",
        "Good evening, can I join the guild?", "yo shoot me an invite", "yes plz send me a guild invite",
        "guild inv", "I’d love to join", "invite me to the guild, thanks",
    }
    for index, message in ipairs(positive) do
        local name = "New Phrase " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1900), message)
        equal(response.message, message, "display the original phrasing")
    end
    replies = Model.New(config)
    equal(replies:GetReplyCount(now + 1901), #positive, "expanded replies survive reload")
    local other = "No Consent"
    assert(recordWhisper(replies, other, now))
    for _, message in ipairs({
        "привет", "да, но позже", "привет не приглашай", "приглашай завтра",
        "hello how are you", "go?", "invite me later", "hi, invite someone else", "hello don't invite me",
        "can you not invite me?", "hi invite me or maybe not",
        "добрый день", "good evening", "спасибо", "thanks", "inv later", "sounds good, maybe",
        "можно к вам завтра?", "кинь инв после рейда", "can I join next week?", "ready?",
    }) do
        equal(replies:RecordReply(other, message, now + 1), nil, message)
    end
    local _, withdrawn = replies:RecordReply("New Phrase 1", "Привет, не приглашай!", now + 1901)
    equal(withdrawn, "withdrawn", "a greeted refusal withdraws a queued request")

    for index, message in ipairs({
        "окей", "давай", "готова", "инв плз", "хай, кидай, посмотрим",
        "inv plz", "sounds good", "sure", "let’s go", "yo, I’m in!",
    }) do
        local name, late = "New Short " .. index, "Expired Short " .. index
        assert(recordWhisper(replies, name, now))
        assert(recordWhisper(replies, late, now))
        assert(replies:RecordReply(name, message, now + 1799), message)
        equal(replies:RecordReply(late, message, now + 1800), nil, "new short replies expire after 30 minutes")
    end

    local announcements = Model.New({})
    assert(announcements:ReserveAnnouncement(now))
    announcements:ConfirmAnnouncement(now, false)
    equal(announcements:RecordReply("Short Unprompted", "hey, go", now + 1, true), nil, "short public replies need a prompt")
    assert(announcements:RecordReply("Explicit Public", "Hi, please invite me", now + 1, true))
    assert(announcements:RecordReply("English Public", "Hello, can I join the guild?", now + 1, true))
    assert(announcements:RecordReply("Russian Public", "Добрый день, можно к вам?", now + 1, true))
    equal(announcements:RecordReply("Late Public", "Привет приглашай", now + 300, true), nil, "public reply deadline still applies")
    announcements:ConfirmAnnouncement(now, true)
    equal(announcements:RecordReply("Public Abbreviation", "inv plz", now + 1, true), nil, "ambiguous abbreviations require private context")
    equal(announcements:RecordReply("Public Assent", "I'm in", now + 1, true), nil, "generic assent requires private context")
end

do
    local config = {}
    local replies = Model.New(config)
    local messages = { "+", "ГОУ!", "приглашай", "инвайти", "+, гоу, приглашай, инвайти",
        "привет гоу инвайти", "да, инвайтни меня", "газ", "ГАЗ!", "да, газ", "инвайть!", "Привет, инвайть меня)" }
    for index, message in ipairs(messages) do
        local name = "Slang Reply " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1), message)
        equal(response.message, message, "display the original phrasing")
        equal(replies:RecordReply(name, message, now + 2), nil, "repeat consent cannot create another reply")
    end
    replies = Model.New(config)
    equal(replies:GetReplyCount(now + 2), #messages, "each slang reply survives reload exactly once")
    local _, withdrawn = replies:RecordReply("Slang Reply 4", "не инвайти", now + 2)
    equal(withdrawn, "withdrawn", "a slang refusal removes consent")
    local _, withdrawnSoftSign = replies:RecordReply("Slang Reply 11", "не инвайть меня!", now + 2)
    equal(withdrawnSoftSign, "withdrawn", "a refusal in the same spelling removes consent")

    local announcements = Model.New({})
    assert(announcements:ReserveAnnouncement(now))
    announcements:ConfirmAnnouncement(now, false)
    equal(announcements:RecordReply("Unprompted Slang", "гоу", now + 1, true), nil, "bare slang still needs the public prompt")
    equal(announcements:RecordReply("Unprompted Gas", "газ", now + 1, true), nil, "gas needs the public prompt")
    assert(announcements:RecordReply("Slang Public", "+, гоу, приглашай, инвайти", now + 1, true))
    assert(announcements:RecordReply("Public Soft Sign Invite", "инвайть!", now + 1, true))
    announcements:ConfirmAnnouncement(now, true)
    assert(announcements:RecordReply("Prompted Slang", "гоу!", now + 1, true))
    assert(announcements:RecordReply("Prompted Gas", "газ!", now + 1, true))
    announcements = Model.New(announcements.settings)
    equal(announcements:GetReplyCount(now + 2), 4, "public slang replies survive reload")
    assert(recordWhisper(replies, "Qualified Slang", now))
    for _, message in ipairs({ "гоу завтра", "не инвайти", "гоу, но не приглашай", "+, гоу, приглашай, инвайти позже",
        "газ завтра", "не газ", "газировка", "инвайть позже", "не инвайть" }) do
        equal(replies:RecordReply("Qualified Slang", message, now + 1), nil, message)
    end
end

do
    local config = {}
    local replies = Model.New(config)
    local explicit = {
        "g invite", "guild inv me", "inv me to guild", "send inv plz", "Hey there, send me an inv!",
        "hello, drop me an invite", "yeah, throw me an invite, thx",
        "could you invite me", "Hey! Can I join, please?", "can you send me an invite pls?",
        "could I join your guild?", "yeah, guild invite?", "I'd like a guild invite",
    }
    for index, message in ipairs(explicit) do
        local name = "English Explicit " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1900), message)
        equal(response.message, message, "display the original English reply")
    end

    local short = { "im in", "i am in", "lets go", "i'm down", "im down", "go for it",
        "yeah, sounds good", "sure, inv plz", "yes please i'm in", "hey, yeah inv" }
    for index, message in ipairs(short) do
        local name, late = "English Short " .. index, "English Expired " .. index
        assert(recordWhisper(replies, name, now))
        assert(recordWhisper(replies, late, now))
        assert(replies:RecordReply(name, message, now + 1799), message)
        equal(replies:RecordReply(late, message, now + 1800), nil, "casual assent still expires after 30 minutes")
    end
    replies = Model.New(config)
    equal(replies:GetReplyCount(now + 1901), #explicit + #short, "new English replies survive reload")

    local announcements = Model.New({})
    assert(announcements:ReserveAnnouncement(now))
    announcements:ConfirmAnnouncement(now, false)
    assert(announcements:RecordReply("English Announcement", "hey there, can I join please?", now + 1, true))
    announcements:ConfirmAnnouncement(now, true)
    equal(announcements:RecordReply("Public Casual", "yeah sounds good", now + 1, true), nil, "casual assent needs private context")

    local name = "English Qualified"
    assert(recordWhisper(replies, name, now))
    for _, message in ipairs({"ty", "hey there", "inv?", "send me an inv later", "yeah sounds good maybe",
        "can you invite my friend?", "can I join after raid?", "drop me an invite tomorrow", "don't invite me yet"}) do
        equal(replies:RecordReply(name, message, now + 1), nil, message)
    end
    local _, withdrawn = replies:RecordReply("English Explicit 1", "Hey, don't invite me yet", now + 1901)
    equal(withdrawn, "withdrawn", "a pending reply can be deferred")
    local _, declined = replies:RecordReply("English Explicit 2", "no, thx!", now + 1901)
    equal(declined, "withdrawn", "shorthand refusals withdraw consent")
end

do
    local settings = {}
    local replies = Model.New(settings)
    local trialReplies = {
        "Ну, попробуем!", "ну давай попробуем", "привет, давай попробуем",
        "да, попробуем", "давайте попробуем", "можно попробовать", "кидай, попробуем",
        "sure, let’s give it a try!", "Well, let's try.", "I'll give it a shot",
    }
    for index, message in ipairs(trialReplies) do
        local name = "Trial Reply " .. index
        assert(recordWhisper(replies, name, now))
        equal(assert(replies:RecordReply(name, message, now + 1), message).message, message, "display original reply")
    end
    replies = Model.New(settings)
    equal(replies:GetReplyCount(now + 2), #trialReplies, "trial replies survive reload")
    assert(recordWhisper(replies, "Trial Qualified", now))
    for _, message in ipairs({ "ну попробуем завтра", "давай попробуем?", "не давай попробуем",
        "ну попробуем потом", "кидай, попробуем после рейда", "let's try later",
        "let's give it a shot tomorrow", "don't give it a try" }) do
        equal(replies:RecordReply("Trial Qualified", message, now + 1), nil, message)
    end
    equal(replies:RecordReply("Trial Qualified", "ну попробуем", now + 1800), nil, "casual trial replies expire")
    local announcements = Model.New({})
    assert(announcements:ReserveAnnouncement(now))
    announcements:ConfirmAnnouncement(now, true)
    equal(announcements:RecordReply("Trial Stranger", "ну попробуем", now + 1, true), nil,
        "casual trial replies require a recent whisper")
end

do
    local settings = {}
    local replies = Model.New(settings)
    local requests = {
        "Привет! Окей, давай, кидай инвайт :)", "ну да, скинь инвайт плиз",
        "Хай, можно к вам в ги?", "Доброе утро! Го в гильдию",
        "приветик, добавь в гильдию", "Да, давай, инв в ги",
        "Hi! Yeah, sure, guild inv please :)", "Hey, can I get a guild invite?",
        "okay, yeah, please add me to the guild", "hey, inv to guild, thx!",
        "yup, could you send me a guild invite?", "hi, guild invite me pls",
    }
    for index, message in ipairs(requests) do
        local name = "Invite Combination " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1900), message)
        equal(response.message, message, "display original combination")
    end
    replies = Model.New(settings)
    equal(replies:GetReplyCount(now + 1901), #requests, "combined replies survive reload")
    local name = "Qualified Combination"
    assert(recordWhisper(replies, name, now))
    for _, message in ipairs({ "ну да, только не кидай инвайт", "да, давай кидай инвайт завтра",
        "привет, можно к вам в ги после рейда?", "yeah, sure, invite my friend pls",
        "okay, sure, don't add me to your guild", "yeah, sure, guild inv later :)", "hi, how do I join a guild?",
        "да, да, да, да, кидай инвайт" }) do
        equal(replies:RecordReply(name, message, now + 1), nil, message)
    end
    assert(replies:RecordReply(name, "хай, я за :)", now + 1))
    local _, withdrawn = replies:RecordReply(name, "Привет, не сейчас :)", now + 2)
    equal(withdrawn, "withdrawn", "a polite deferral withdraws a pending reply")

    local announcements = Model.New({})
    assert(announcements:ReserveAnnouncement(now))
    announcements:ConfirmAnnouncement(now, false)
    assert(announcements:RecordReply("Public Combination", "Hi! Yeah, sure, guild inv please :)", now + 1, true))
    equal(announcements:RecordReply("Public Casual", "Hey, I'm up for it :)", now + 1, true), nil,
        "casual assent still requires a recent recruitment whisper")
    for index, message in ipairs({ "Can I get an invite?", "Could you send me an invite?", "I'd like an invite" }) do
        local recent, older = "Recent Invite " .. index, "Older Invite " .. index
        assert(recordWhisper(replies, recent, now))
        assert(recordWhisper(replies, older, now))
        assert(replies:RecordReply(recent, message, now + 1), message)
        equal(replies:RecordReply(older, message, now + 1900), nil, "generic invitation needs a recent whisper")
        equal(announcements:RecordReply("Unknown Invite " .. index, message, now + 1, true), nil,
            "generic invitation alone does not identify a guild request")
    end
    for index, message in ipairs({ "Нет, не приглашай.", "No, do not invite me.", "No thanks, I changed my mind." }) do
        local candidate = "Withdraw Combination " .. index
        assert(recordWhisper(replies, candidate, now))
        assert(replies:RecordReply(candidate, "да", now + 1))
        local _, result = replies:RecordReply(candidate, message, now + 2)
        equal(result, "withdrawn", "compound refusal withdraws the pending reply")
    end
end

do
    local settings = {}
    local replies = Model.New(settings)
    for index, message in ipairs({ "Привет, давй", "Хай, двай!", "Привет, даваи :)", "давайй" }) do
        local name = "Davai Typo " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1), message)
        equal(response.message, message, "display original reply with typo")
    end
    equal(Model.New(settings):GetReplyCount(now + 2), 4, "typo replies survive reload")
    assert(recordWhisper(replies, "Davai Qualified", now))
    for _, message in ipairs({ "давй потом", "не давй", "давй?", "давй завтра" }) do
        equal(replies:RecordReply("Davai Qualified", message, now + 1), nil, message)
    end
    equal(replies:RecordReply("Davai Qualified", "давй", now + 1800), nil, "casual typo reply expires")
    assert(replies:ReserveAnnouncement(now))
    replies:ConfirmAnnouncement(now, true)
    equal(replies:RecordReply("Davai Stranger", "Привет, давй", now + 1, true), nil,
        "casual typo reply requires a recent recruitment whisper")
end

do
    local settings = {}
    local replies = Model.New(settings)
    local messages = { "Привет ) го)", "Привет :) го", "Хай)) давай!", "Hi :) invite me", "Hey :-) guild inv" }
    for index, message in ipairs(messages) do
        local name = "Smiley Reply " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1), message)
        equal(response.message, message, "display original reply with smiley")
    end
    equal(Model.New(settings):GetReplyCount(now + 2), #messages, "smiley replies survive reload")
    assert(recordWhisper(replies, "Smiley Qualified", now))
    for _, message in ipairs({ "Привет ) го потом)", "Хай :) го?", "Hi :) invite my friend", "Привет ) не го)" }) do
        equal(replies:RecordReply("Smiley Qualified", message, now + 1), nil, message)
    end
    local _, withdrawn = replies:RecordReply("Smiley Reply 1", "Привет :) не приглашай", now + 2)
    equal(withdrawn, "withdrawn", "a smiley does not swallow a refusal after the greeting")
end

do
    local settings = {}
    local replies = Model.New(settings)
    local messages = { "Привет, ну давай)", "Ну, давай!", "ладно, давай", "Хорошо, давай :)", "окей давай", "ну го", "ну погнали",
        "davai", "privet, davay)", "Davaj!", "nu davai", "privet :) nu davay", "nu davaj" }
    for index, message in ipairs(messages) do
        local name = "Casual Davai " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1), message)
        equal(response.message, message, "display original casual assent")
    end
    equal(Model.New(settings):GetReplyCount(now + 2), #messages, "casual assents survive reload")
    assert(recordWhisper(replies, "Casual Davai Qualified", now))
    for _, message in ipairs({ "ну давай позже", "ладно давай завтра", "не ну давай", "ну давай?",
        "davai potom", "ne davai", "privet, davai zavtra", "davai?" }) do
        equal(replies:RecordReply("Casual Davai Qualified", message, now + 1), nil, message)
    end
    equal(replies:RecordReply("Casual Davai Qualified", "ну давай", now + 1800), nil, "casual assent expires")
    assert(replies:ReserveAnnouncement(now))
    replies:ConfirmAnnouncement(now, true)
    equal(replies:RecordReply("Casual Davai Stranger", messages[1], now + 1, true), nil,
        "casual assent requires a recent recruitment whisper")
    equal(replies:RecordReply("Transliterated Stranger", "davai", now + 1, true), nil,
        "transliterated assent requires the same context")
end

do
    local settings = {}
    local replies = Model.New(settings)
    local messages = { "приглос", "Привет, приглос)", "приглас", "приглосик плиз", "привет, зови)", "позови меня" }
    for index, message in ipairs(messages) do
        local name = "Slang Invitation " .. index
        assert(recordWhisper(replies, name, now))
        local response = assert(replies:RecordReply(name, message, now + 1), message)
        equal(response.message, message, "display original invite slang")
    end
    equal(Model.New(settings):GetReplyCount(now + 2), #messages, "slang replies survive reload")
    assert(replies:ReserveAnnouncement(now))
    replies:ConfirmAnnouncement(now, false)
    for index, message in ipairs({ "кинь приглос", "скинь приглос", "можно приглос?", "приглос в ги",
        "зови в ги", "позови в гильдию" }) do
        assert(replies:RecordReply("Public Slang " .. index, message, now + 1, true), message)
    end
    equal(replies:RecordReply("Public Bare Slang", "приглос", now + 1, true), nil,
        "bare invite slang requires a recent recruitment whisper")
    assert(recordWhisper(replies, "Slang Qualified", now))
    equal(replies:RecordReply("Slang Qualified", "скинь приглос завтра", now + 1), nil, "deferral stays out of the queue")
    equal(replies:RecordReply("Slang Qualified", "зови завтра", now + 1), nil, "deferred invitation stays out of the queue")
    local _, withdrawn = replies:RecordReply("Slang Invitation 1", "не кидай приглос", now + 2)
    equal(withdrawn, "withdrawn", "declined slang invite is removed from the queue")
    local _, cancelled = replies:RecordReply("Slang Invitation 5", "привет, не зови)", now + 2)
    equal(cancelled, "withdrawn", "a withdrawal with the new wording clears the reply")
end

do
    local settings = {}
    local replies = Model.New(settings)
    local casual = { "Привет, я в деле", "принимай)", "хай, zovi", "privet, priglos", "hey, I'm game",
        "ok, happy to join", "hi, i'm down to join", "+, давай попробуем", "ЕС)", "EC)", "Привет, йес!",
        "прив, хз можн посмотреть", "Прив! Можно посмотреть)", "хз, можно глянуть",
        "Привет, я бы вступил", "давай, гляну", "privet, kin inv", "davai, zovi", "hochu v gi", "mozhno k vam?",
        "I'm still keen to join", "I'd be up for joining", "I'll join if you've got room", "inv when you can",
        "ДА ДА", "да, да", "дада", "yes yes", "хм, да можно", "ХМ ДА МОЖНО!)",
        "Привет, не против", "не против", "ПРИВЕТ НЕ ПРОТИВ!)",
        "да можно", "Привет, да, можно!)", "го потраим)", "Привет, ГО, ПОТРАИМ!",
        "ну я не отказался бы от ги)", "Привет, ну, я не отказалась бы от ги!",
        "я бы не отказался от ги", "я бы не отказалась от ги",
        "привет, а давай", "Привет! А ДАВАЙ)", "а давай", "Привет. Да, давай", "ДА ДАВАЙ!)" }
    local explicit = { "+, кинь инвайт", "Да, го, можно в ги?", "Привет, кинь гинв",
        "привет, можно гинв?", "hi, +, could you send me a guild invite?", "sure, ginvite",
        "well, invite me into your guild", "кидай ги", "Привет, кинь ги)", "да, скинь ги плиз",
        "если есть место, кидай инвайт", "принимайте в ги", "го к вам", "could you add me to the guild?" }
    for _, group in ipairs({ { casual, "Casual Audit ", now + 1 }, { explicit, "Explicit Audit ", now + 1900 } }) do
        for index, message in ipairs(group[1]) do
            local name = group[2] .. index
            assert(recordWhisper(replies, name, now))
            equal(assert(replies:RecordReply(name, message, group[3]), message).message, message, "original wording stays in replies")
        end
    end
    local reopened = Model.New(settings)
    equal(reopened:GetReplyCount(now + 1901), #casual + #explicit, "both groups survive reload")
    for index, message in ipairs({ "Да, но позже", "го, но не приглашай", "go, don't invite me yet",
        "sure, but after raid", "Привет, скинь инвайт позже", "Invite me later, please",
        "да, окей, но не сегодня", "Maybe later", "не кидай ги", "кидай ги позже", "я пока подумаю",
        "отпишусь после данжа", "я уже в ги", "give me a minute", "I'll get back to you", "already in a guild",
        "Actually, please don't invite me.", "Нет, пока что не приглашай.",
        "Не против, но не сейчас", "Sounds good, but not now", "Привет. Да, давай завтра",
        "Please don’t invite me to the guild.", "Не хочу в гильдию",
        "Не приглашай меня", "Привет, не приглашайте меня в ги!", "Нет, не приглашай меня в гильдию",
        "Я передумал", "я передумала", "не надо меня приглашать", "не кидай мне инвайт",
        "dont invite me", "hey, dont invite me yet", "please dont invite me to the guild",
        "dont inv", "don't inv me", "do not inv me", "No, dont send an invite",
        "Нет, спс", "Не нужно, спасибо", "привет, неинтересно", "Не интересно", "Я не хочу в ги",
        "Не буду вступать", "Я не буду вступать в гильдию", "Не хочу вступать в ги",
        "No thank you!", "nope, thanks", "Hey, not interested", "I'm not interested, thank you",
        "I am not interested", "I don't want to join", "I don’t want to join the guild",
        "Actually, don't invite me", "Actually, I changed my mind", "No, I changed my mind",
        "Нет, я не буду вступать", "No, I'm not interested, thank you", "Yes but no thank you",
        "Спасибо, но нет!", "Привет, спасибо, но я не буду вступать", "Спс, но не сейчас",
        "Thanks, but no", "Hi, thank you, but I'm not interested", "ty but don't invite me",
        "Thank you, but no thanks", "no, thanks though" }) do
        local name = "Deferred Audit " .. index
        assert(recordWhisper(reopened, name, now))
        equal(reopened:RecordReply(name, message, now + 1), nil, "deferral cannot add a reply")
        assert(reopened:RecordReply(name, "да", now + 2))
        local _, result = reopened:RecordReply(name, message, now + 3)
        equal(result, "withdrawn", message)
    end
    equal(Model.New(settings):GetReplyCount(now + 1901), #casual + #explicit, "deferrals stay closed after reload")

    local neutralFollowup = "Unrelated Followup"
    assert(recordWhisper(reopened, neutralFollowup, now))
    assert(reopened:RecordReply(neutralFollowup, "да", now + 1))
    local _, unrelated = reopened:RecordReply(neutralFollowup, "не против, но когда рейды?", now + 2)
    equal(unrelated, nil, "a question after consent is not a withdrawal")
    for _, message in ipairs({ "No thank you?", "Actually, when are raids?", "Мне не интересно PvP", "Я не против!",
        "Thanks, but no?", "Спасибо, но нет рейдов?", "Thank you but no raids", "Спасибо, но я не против" }) do
        local _, result = reopened:RecordReply(neutralFollowup, message, now + 2)
        equal(result, nil, "an unrelated follow-up is not a withdrawal")
    end
    equal(reopened:GetReplyCount(now + 2), #casual + #explicit + 1, "an unrelated follow-up leaves consent intact")

    local announcement = Model.New({})
    assert(announcement:ReserveAnnouncement(now))
    announcement:ConfirmAnnouncement(now, false)
    equal(announcement:RecordReply("Private Answer Only", "+, давай попробуем", now + 1, true), nil,
        "a plus before casual assent does not turn it into a public reply")
    equal(announcement:RecordReply("Public Cyrillic Yes", "ЕС)", now + 1, true), nil, "Cyrillic spelling needs a recent whisper")
    equal(announcement:RecordReply("Public Latin Yes", "EC)", now + 1, true), nil, "Latin spelling needs a recent whisper")
    equal(announcement:RecordReply("Public Tentative Reply", "прив, хз можн посмотреть", now + 1, true), nil,
        "tentative reply needs a recent whisper")
    equal(announcement:RecordReply("Public Hesitant Assent", "хм, да можно", now + 1, true), nil,
        "hesitant assent needs a recent whisper")
    equal(announcement:RecordReply("Public Short Assent", "да можно", now + 1, true), nil,
        "short assent needs a recent whisper")
    equal(announcement:RecordReply("Public Trial Slang", "го потраим)", now + 1, true), nil,
        "trial slang needs a recent whisper")
    equal(announcement:RecordReply("Public Indirect Assent", "ну я не отказался бы от ги)", now + 1, true), nil,
        "indirect assent needs a recent whisper")
    equal(announcement:RecordReply("Public Casual Offer", "привет, а давай", now + 1, true), nil,
        "casual assent with a greeting needs a recent whisper")
    equal(announcement:RecordReply("Public Repeated Assent", "Привет. Да, давай", now + 1, true), nil,
        "repeated casual assent needs a recent whisper")
    equal(announcement:RecordReply("Public No Objection", "Привет, не против", now + 1, true), nil,
        "no objection without an explicit request needs a recent whisper")
    assert(announcement:RecordReply("Public Explicit Reply", "+, кинь инвайт", now + 1, true))
    assert(announcement:RecordReply("Public Guild Slang", "кидай ги", now + 1, true))
    for index, message in ipairs({ "го, пригласи друга", "+, invite my friend", "sure, but invite me tomorrow",
        "да, но позже, кидай инвайт", "привет, можно в гильдию после рейда?", "no, +, send me an invite",
        "ес потом", "EC?", "не йес", "кидай ги завтра", "прив, хз", "можно посмотреть потом",
        "можно посмотреть гильдии?", "хз, не хочу посмотреть", "можно?", "хм, да можно позже",
        "не против завтра", "не против, но не сейчас", "не против?", "да можно позже", "да можно?",
        "го потраим потом", "го потраим?", "не го потраим", "потраим",
        "ну я не отказался бы от ги позже", "я бы не отказался от пати", "ну я отказался бы от ги",
        "а давай потом", "привет, а давай?", "привет, а давай в пати",
        "привет. да, давай завтра", "да, давай?", "да, давай в пати" }) do
        local name = "Other Context Audit " .. index
        assert(recordWhisper(replies, name, now))
        equal(replies:RecordReply(name, message, now + 1), nil, message)
    end
end

do
    local name, message = "Indecisive Applicant", "а вы по вечерам играете?"
    local replies = Model.New({})
    assert(recordWhisper(replies, name, now))
    for _, text in ipairs({ message, "нет, не хочу)" }) do
        local reply, result = replies:RecordReply(name, text, now + 1)
        equal(reply, nil, "unrecognized text cannot enter the invite queue")
        equal(result, nil, "unrecognized text does not produce a notification")
    end
    equal(replies:GetReplyCount(now + 2), 0, "questions and refusals do not count as replies")
    assert(replies:RecordReply(name, "да можно", now + 3), "later consent still enters the invite queue")
    local _, withdrawal = replies:RecordReply(name, "нет, не хочу)", now + 4)
    equal(withdrawal, "withdrawn", "an explicit refusal clears an active reply")

    local settings = { history = {} }
    for _, fixture in ipairs({
        { name = "Legacy Question", text = message },
        { name = "Legacy Attempted", text = message, attempted = true },
        { name = "Legacy Consent", text = "да можно" },
    }) do
        settings.history[Model.NameKey(fixture.name)] = {
            name = fixture.name, contactedAt = now, time = now + 1, status = "pending",
            message = fixture.text, manualReply = true, inviteAttempted = fixture.attempted,
        }
    end
    local reopened = Model.New(settings)
    local pending = reopened:GetReplies(now + 2)
    equal(#pending, 1, "only recognized legacy consent is kept")
    equal(pending[1].name, "Legacy Consent", "recognized legacy consent keeps its recipient")
    local question = settings.history[Model.NameKey("Legacy Question")]
    equal(question.contactedAt, now, "the old contact still counts toward the cooldown")
    equal(question.message, nil, "the old unmatched message is discarded")
    equal(question.manualReply, nil, "retired review metadata is removed")
    local attempted = settings.history[Model.NameKey("Legacy Attempted")]
    equal(attempted.status, "dismissed", "an already attempted invitation remains closed")
    equal(reopened:RecordReply(attempted.name, "да можно", now + 3), nil, "a closed invite cannot requeue")
    assert(reopened:RecordReply(question.name, "да можно", now + 3), "the previous question does not suppress later consent")
end

local directSettings = {}
local direct = Model.New(directSettings)
for _, name in ipairs({ "Short Reply", "Late Plus", "Explicit Reply", "Attempted Invite" }) do
    assert(recordWhisper(direct, name, now))
end
assert(direct:RecordReply("Short Reply", "погнали!", now + 1799))
equal(direct:RecordReply("Late Plus", "+", now + 1800), nil, "bare plus expires at 30 minutes")
equal(direct:RecordReply("Late Plus", "да", now + 1800), nil, "ambiguous yes expires at 30 minutes")
assert(direct:RecordReply("Explicit Reply", "ginv", now + 6 * day))
local response, reason = direct:RecordReply("Short Reply", "Не приглашай!", now + 6 * day)
equal(response, nil, "withdrawal cannot produce an invite")
equal(reason, "withdrawn", "withdrawal reports that the queued reply changed")
equal(#direct:GetReplies(now + 6 * day), 1, "withdrawal removes unattempted pending reply")
direct = Model.New(directSettings)
equal(#direct:GetReplies(now + 6 * day), 1, "withdrawal persists across reload")
equal(direct:CanContactKey(Model.NameKey("Short Reply"), now + 6 * day), nil, "withdrawal preserves contact interval")
assert(direct:RecordReply("Attempted Invite", "ginv", now + 6 * day))
direct:RecordInviteAttempt("Attempted Invite")
local _, afterInvite = direct:RecordReply("Attempted Invite", "нет", now + 6 * day + 1)
equal(afterInvite, nil, "withdrawal does not rewrite an already attempted native invite")

local attemptSettings = {}
local invites = Model.New(attemptSettings)
invites:RecordInviteAttempt("Uninitialized Queue", true)
for _, name in ipairs({ "Normal Attempt", "Uncertain Attempt" }) do
    assert(recordWhisper(invites, name, now))
    assert(invites:RecordReply(name, "ginv", now + 1))
end
invites:RecordInviteAttempt("Normal Attempt")
invites:RecordInviteAttempt("Uncertain Attempt", true)
invites = Model.New(attemptSettings)
local attemptedReplies = invites:GetReplies(now + 2)
equal(attemptedReplies[1].inviteAttempted, true, "normal dispatch cannot be retried after reload")
equal(attemptedReplies[1].inviteAttemptUncertain, false, "normal dispatch is not an uncertain attempt")
equal(attemptedReplies[2].inviteAttempted, true, "uncertain native callback cannot be retried after reload")
equal(attemptedReplies[2].inviteAttemptUncertain, true, "uncertain outcome remains visible after reload")
assert(invites:Dismiss("Uncertain Attempt", now + 2))
equal(attemptSettings.history["uncertain attempt"].inviteAttemptUncertain, nil, "closing clears the attempt marker")

equal(Model.NameKey(" ЛЮТИК  ОБЛАКО-СерверForever "), "лютик облако", "local realm, spaces and Cyrillic")
equal(Model.NameKey("Алекс-Ветер"), Model.NameKey("Алекс Ветер"), "Forever surname spelling")
equal(Model.NameKey("Алекс Ветер-OtherRealm"), "алекс ветер-otherrealm", "distinct cross-realm surname")
regionalNames = false
equal(Model.NameKey("Alex-OtherRealm"), "alex-otherrealm", "classic realm names remain distinct")
regionalNames = true
equal(Model.NameKey(secretValue), nil, "restricted value")
equal(Model.NameKey("Alex\n/ginvite"), nil, "command characters refused")
equal(Model.NameKey("Alden-" .. GetNormalizedRealmName()), "alden серверforever", "Forever surname may match current realm")
equal(Model.NameKey("Áldén Nuñez"), Model.NameKey("áldén nuñez"), "Latin-1 case aliases")
equal(Model.NameKey("Alex" .. string.char(194)), nil, "truncated UTF-8 name refused")

local preview = assert(model:Render("Арсений Ветер-СерверForever", "Demo Guild"))
assert(preview:find("Арсений", 1, true) and preview:find("Demo Guild", 1, true) and preview:find("ginv", 1, true))
equal(model:Render("Алекс-Ветер", "The 100% Guild", "{first}: {name} из {guild}"),
    "Алекс: Алекс Ветер из The 100% Guild", "exact token substitution")
equal(model:Render("Ф", "Guild", string.rep("ф", 126) .. "abc"), string.rep("ф", 126) .. "abc", "255-byte UTF-8")
equal(model:Render("Арсений", "Guild", string.rep("ф", 124) .. "{name}"), nil, "length after substitution")
equal(model:SetTemplate(" \n\t "), nil, "blank template refused")
do
    local saved = model:GetTemplate()
    local announcement = model:GetAnnouncementTemplate()
    for _, gap in ipairs({
        " ", "\194\160", "\226\128\139", "\227\128\128", "\239\187\191", " \226\128\141\194\160 ",
        "\226\160\128", "\205\143", "\216\156", "\225\133\159", "\225\133\160", "\225\160\142",
        "\227\133\164", "\239\184\128", "\239\184\143", "\239\190\160", "\243\160\132\128",
        "\239\184\143\226\128\141\194\160",
    }) do
        assert(not Model.IsPlainMessage(gap), "an invisible welcome cannot be sent")
        equal(model:SetTemplate(gap), nil, "invisible whisper refused")
        equal(model:SetAnnouncementTemplate(gap), nil, "invisible announcement refused")
        equal(model:SetTemplate(gap .. "/ginvite Alex"), nil, "hidden leading command refused")
        equal(model:GetTemplate(), saved, "invalid whisper preserves saved text")
        equal(model:GetAnnouncementTemplate(), announcement, "invalid announcement preserves saved text")
        assert(Model.IsPlainMessage("Hi" .. gap .. "你好"), "keep spacing in multilingual messages")
    end
end
equal(model:SetTemplate(" /ginvite Alex"), nil, "slash command template refused")
equal(model:SetTemplate("Привет |Hplayer:Alex|h[Alex]|h"), nil, "markup template refused")
equal(model:Render("Alex", "/say hi", "{guild}"), nil, "substituted slash command refused")
equal(model:Render("Alex", "Guild |cffff0000", "{guild}"), nil, "substituted markup refused")
equal(model:SetTemplate("Hello" .. string.char(240, 159)), nil, "truncated UTF-8 template refused")
equal(model:Render("Alex", "Guild " .. string.char(237, 160, 128), "{guild}"), nil, "UTF-8 surrogate refused")
equal(model:Render("Alex", "Guild", "Hello " .. string.char(240, 159, 152, 128)),
    "Hello " .. string.char(240, 159, 152, 128), "valid UTF-8 supplementary code point allowed")
equal(model:SetTemplate("Первая строка\nОтветь ginv"), true, "single-line template conversion")
equal(model:GetTemplate(), "Первая строка Ответь ginv", "saved template")

model:SetCandidates({
    { name = "Лютик Облако", level = 34, class = "Паладин", guild = "" },
    { name = "лютик облако-СерверForever", level = 34, class = "Паладин", guild = "" },
    { name = "Трава", level = 2, guild = "Other" },
    { name = "Alex Wind", level = 60, guild = "" },
    { name = "Hidden Guild", level = 22, guild = secretValue },
    { name = "Uncertain Guild", level = 22 },
    { name = "Blank Guild", level = 22, guild = " " },
    { name = "Invalid Level", level = math.huge, guild = "" },
    { name = "Partial Level", level = 15.5, guild = "" },
    secretValue,
})
local candidates = model:GetCandidates(now)
equal(#candidates, 2, "only distinct positively guildless candidates")
model:SetCandidates(secretValue)
equal(#model:GetCandidates(now), 2, "restricted result cannot replace previous scan")
equal(candidates[1].name, "Alex Wind", "higher-level candidates are listed first")
equal(candidates[2].name, "Лютик Облако", "preserved full candidate name")
candidates[2].name = "Edited Candidate Row"
equal(model:GetCandidates(now)[2].name, "Лютик Облако", "display rows cannot mutate the candidate snapshot")

local conflictModel = Model.New({})
local conflicting = {}
for index = 1, Model.CandidateLimit + 1 do
    conflicting[index] = { name = ("Candidate %03d"):format(index), level = 50, guild = "" }
end
conflicting[#conflicting + 1] = { name = "candidate 001", level = 51, guild = "A Guild" }
conflictModel:SetCandidates(conflicting)
local eligible = conflictModel:GetCandidates(now)
equal(#eligible, Model.CandidateLimit, "membership suppresses aliases before applying the cap")
equal(eligible[1].name, "Candidate 002", "later guild row overrides selected guildless alias")
equal(eligible[#eligible].name, "Candidate 201", "eligible tail fills the cap")
conflictModel:SetCandidates({
    { name = "Alden-Veter", level = 60, guild = secretValue },
    { name = "Alden Veter", level = 60, guild = "" },
    { name = "Blank Guild", level = 60, guild = "" },
    { name = "blank guild", level = 60 },
    { name = "Invalid Level", level = 61, guild = "" },
    { name = "Conflicting-Level", level = 20, guild = "" },
    { name = "Conflicting Level", level = 60, guild = "" },
})
equal(#conflictModel:GetCandidates(now), 0, "unreadable aliases and invalid or conflicting levels fail closed")
equal(model:RecordReply("Лютик Облако", "ginv", now), nil, "never accepts unsolicited replies")
equal(recordWhisper(model, "Лютик Облако", now), true, "confirmed outreach")
equal(recordWhisper(model, "Лютик-Облако", now + 1), nil, "same player duplicate refused")
equal(model:RecordReply("Лютик Облако", "no ginv", now + 2), nil, "unambiguous reply")
equal(model:RecordReply("Лютик Облако", secretValue, now + 2), nil, "restricted reply")
local response = assert(model:RecordReply("ЛЮТИК ОБЛАКО-СерверForever", "  GINV ", now + 3))
equal(response.name, "Лютик Облако", "reply uses original player name")
equal(response.message, "GINV", "reply trimmed")
equal(model:RecordReply("Лютик Облако", "ginv", now + 4), nil, "reply deduplicated")
equal(#model:GetCandidates(now + 4), 1, "pending reply keeps a candidate out of the list")
local allowed, pendingReason = model:CanContactKey(Model.NameKey("Лютик-Облако"), now + 4)
equal(allowed, nil, "pending reply blocks outreach")
equal(pendingReason, "Есть ответ в очереди.", "direct contact attempts retain their diagnostic")

model = Model.New(settings)
equal(model:GetTemplate(), "Первая строка Ответь ginv", "template restored from saved data")
equal(#model:GetReplies(now + 5), 1, "pending response preserved across reload")
equal(model:CanContactKey(Model.NameKey("Лютик-Облако"), now + 8 * day), nil, "pending reply survives contact cooldown")
equal(model:MarkInvitedKey(Model.NameKey("Лютик Облако"), now + 8 * day), true, "mark invited")
equal(#model:GetReplies(now + 8 * day), 0, "closed reply removed")
equal(model:CanContactKey(Model.NameKey("Лютик Облако"), now + 8 * day), true, "older closed reply no longer blocks")
equal(recordWhisper(model, "Лютик Облако", now + 8 * day), true, "new outreach after cooldown")
assert(model:RecordReply("Лютик Облако", "ginv", now + 8 * day + 2))
equal(model:Dismiss("Лютик Облако", now + 8 * day + 4), true, "dismiss pending reply")
equal(model:CanContactKey(Model.NameKey("Лютик Облако"), now + 8 * day + 5), nil, "dismiss preserves cooldown")
equal(model:RecordReply("Лютик Облако", "ginv", now + 8 * day + 5), nil, "dismissed reply stays closed")
equal(#model:GetReplies(now + 39 * day), 0, "reply expires")
equal(settings.history["лютик облако"].contactedAt, now + 8 * day, "old contact retained for no-repeat mode")

for i = 1, 1000 do assert(recordWhisper(model, "Candidate " .. i, now + 40 * day)) end
local crowdedAt = now + 40 * day
assert(recordWhisper(model, "Extra Candidate", crowdedAt), "an existing history of 1000 recent contacts still allows new players")
equal(model:CanContactKey(Model.NameKey("Candidate 1"), crowdedAt), nil, "the earliest active lockout still applies")
assert(model:ReserveAnnouncement(crowdedAt))
model:ConfirmAnnouncement(crowdedAt, true)
assert(model:RecordReply("Extra Public Reply", "+", crowdedAt + 1, true), "new public replies still enter a large journal")
model = Model.New(settings)
equal(model:CanContactKey(Model.NameKey("Extra Candidate"), crowdedAt + 1), nil, "new contacts retain their lockout after reload")
equal(model:CanContactKey(Model.NameKey("Extra Candidate"), now + 70 * day + 1), true, "the saved contact interval still expires")

local intervals = { day = 1, threeDays = 3, week = 7, month = 30 }
for interval, days in pairs(intervals) do
    local saved = { contactInterval = interval }
    local repeatModel = Model.New(saved)
    assert(recordWhisper(repeatModel, "Дважды Связной", now))
    equal(repeatModel:CanContactKey(Model.NameKey("ДВАЖДЫ-СВЯЗНОЙ"), now + days * day - 1), nil, interval .. " blocks before boundary")
    equal(repeatModel:CanContactKey(Model.NameKey("Дважды Связной"), now + days * day), true, interval .. " allows at boundary")
    assert(repeatModel:SetContactInterval("never"))
    repeatModel = Model.New(saved)
    equal(repeatModel:CanContactKey(Model.NameKey("Дважды Связной"), now + 365 * day), nil, "never across reload")
    equal(repeatModel:CanContactKey(Model.NameKey("Новый Игрок"), now + 365 * day), true, "old history does not block new contacts")
    equal(repeatModel:SetContactInterval("anything"), false, "reject unknown setting")
    equal(repeatModel:GetContactInterval(), "never", "bad setting preserves current selection")
    assert(repeatModel:SetContactInterval(interval))
    equal(repeatModel:CanContactKey(Model.NameKey("Дважды Связной"), now + 365 * day), true, "new setting reuses old history")
end

local uncertainSettings = { contactInterval = "day" }
local uncertain = Model.New(uncertainSettings)
local attempt = assert(uncertain:BeginWhisper("Неизвестный Исход", now))
equal(uncertain:RecordReply("Неизвестный Исход", "yes", now + 1), nil, "an unconfirmed whisper cannot authorize reply")
uncertain = Model.New(uncertainSettings)
equal(uncertain:CanContactKey(Model.NameKey("Неизвестный Исход"), now + 2), nil, "unknown send remains blocked across reload")
assert(uncertain:ResolveWhisper(attempt, true))
assert(uncertain:RecordReply("Неизвестный Исход", "yes", now + 3))
assert(uncertain:Dismiss("Неизвестный Исход", now + 4))
local denied = assert(uncertain:BeginWhisper("Неизвестный Исход", now + day))
assert(uncertain:ResolveWhisper(denied, false))
equal(uncertain:ResolveWhisper(denied, true), nil, "a stale echo cannot confirm a rejected attempt")
assert(uncertain:SetContactInterval("never"))
equal(uncertain:CanContactKey(Model.NameKey("Неизвестный Исход"), now + day + 1), nil, "known rejection restores prior confirmed contact")

local repairSettings = {
    template = " \nПривет\n{first} ",
    history = {
        valid = { name = "Valid", contactedAt = now, status = "pending", message = "gInv", time = now + 1 },
        broken = { name = "Broken", contactedAt = now, status = "pending", message = "ginv" },
        markup = { name = "Markup", contactedAt = now, status = "pending", message = "|Hitem:1|h[x]|h", time = now + 1 },
        mistimed = { name = "Mistimed", contactedAt = now, status = "pending", message = "ginv", time = now - 1 },
        drift = { name = "Drift", contactedAt = now + 80 },
        ["alden"] = { name = "Alden-СерверForever", contactedAt = now, status = "pending",
            message = "ginv", time = now + 2 },
    },
}
local repaired = Model.New(repairSettings)
equal(repaired:GetTemplate(), "Привет {first}", "valid legacy template normalized on load")
equal(#repaired:GetReplies(now + 2), 1, "only proven saved reply displayed")
equal(repaired:CanContactKey(Model.NameKey("Broken"), now + 2), nil, "broken reply metadata preserves recent contact")
equal(repaired:CanContactKey(Model.NameKey("Markup"), now + 2), nil, "non-consent reply preserves recent contact")
equal(repaired:CanContactKey(Model.NameKey("Mistimed"), now + 2), nil, "out-of-order reply preserves recent contact")
equal(repaired:CanContactKey(Model.NameKey("Drift"), now + 2), nil, "clock rollback preserves recent contact")
equal(repaired:RecordReply("Drift", "ginv", now + 2), nil, "reply cannot precede contact timestamp")
equal(repaired:CanContactKey(Model.NameKey("Alden СерверForever"), now + 2), nil, "older canonical-key contact survives migration")
equal(repaired:CanContactKey(Model.NameKey("Alden"), now + 2), true, "ambiguous old key does not claim a different candidate")
equal(#repaired:GetReplies(now + 30 * day), 1, "retention measured from last activity")
equal(#repaired:GetReplies(now + 30 * day + 1), 0, "retention expires while prune cache is warm")
assert(recordWhisper(repaired, "Новичок Согласный", now + 31 * day))
equal(repaired:RecordReply("Новичок Согласный", "да, но не сегодня", now + 31 * day + 1), nil,
    "qualified yes is not consent")
assert(repaired:RecordReply("Новичок Согласный", "ДА!", now + 31 * day + 2))
equal(repaired:GetReplies(now + 31 * day + 2)[1].message, "ДА!", "explicit Russian consent")
repaired:RecordInviteAttempt("Новичок Согласный")
repaired = Model.New(repairSettings)
equal(repaired:GetReplies(now + 31 * day + 3)[1].inviteAttempted, true, "attempt retained across reload")
assert(repaired:MarkInvitedKey(Model.NameKey("Новичок Согласный"), now + 31 * day + 4))
equal(#repaired:GetReplies(now + 31 * day + 4), 0, "join closes attempted reply")

for _, alias in ipairs({ "Alias Person", "ALIAS PERSON" }) do
    for _, closedAt in ipairs({ now + 1, now + 2 }) do
        local duplicate = {
            ["alias person"] = {
                name = "Alias Person", contactedAt = now, status = "pending", message = "ginv", time = now + 1,
            },
            [alias] = { name = "Alias Person", contactedAt = now, status = "dismissed", time = closedAt },
        }
        local merged = Model.New({ history = duplicate })
        equal(#merged:GetReplies(now + 3), 0, "a newer or simultaneous dismissal wins over an alias reply")
        equal(duplicate["alias person"].status, "dismissed", "the canonical record retains dismissal")
        equal(duplicate[alias], nil, "case-only alias is merged")
    end
end

for _, baseKey in ipairs({ "attempt alias", "ATTEMPT ALIAS" }) do
    for _, known in ipairs({ false, true }) do
        local attemptedAliases = {
            [baseKey] = {
                name = "Attempt Alias", contactedAt = now, time = now + 1, status = "pending", message = "ginv",
                inviteAttempted = known or nil, inviteAttemptUncertain = known or nil,
            },
            ["Attempt Alias"] = {
                name = "Attempt Alias", contactedAt = now, time = now + 1, status = "pending", message = "ginv",
                inviteAttempted = true, inviteAttemptUncertain = not known or nil,
            },
        }
        local stored = { history = attemptedAliases }
        for _ = 1, 2 do
            local loaded = Model.New(stored)
            equal(loaded:NextInviteName(now + 2, 1800), nil, "matched alias attempts cannot be sent again")
            local result = loaded:GetReplies(now + 2)[1]
            equal(result.inviteAttempted, true, "case aliases retain dispatch evidence")
            equal(result.inviteAttemptUncertain, not known, "at least one certain attempt confirms dispatch")
        end
    end
end

local laterAlias = {
    ["later alias"] = {
        name = "Later Alias", contactedAt = now, time = now + 1, status = "pending", message = "ginv",
        inviteAttempted = true,
    },
    ["Later Alias"] = { name = "Later Alias", contactedAt = now + 2, time = now + 3, status = "pending", message = "ginv" },
}
equal(Model.New({ history = laterAlias }):NextInviteName(now + 4, 1800), "Later Alias",
    "an earlier attempt does not suppress a distinct later contact")

local repeated = {
    ["Repeat Person"] = { name = "Repeat Person", contactedAt = now, status = "dismissed", time = now + 20 },
    ["REPEAT PERSON"] = { name = "Repeat Person", contactedAt = now + 10 },
}
local merged = Model.New({ history = repeated })
assert(merged:RecordReply("Repeat Person", "ginv", now + 21))
equal(repeated["repeat person"].contactedAt, now + 10, "an earlier contact cannot override a later confirmed one")
equal(#merged:GetReplies(now + 21), 1, "an old closure does not suppress consent after the next contact")
do
    local settings = {}
    local replies = Model.New(settings)
    assert(recordWhisper(replies, "Earlier Reply", now, 100))
    assert(replies:RecordReply("Earlier Reply", "ginv", now + 1, false, 101))
    assert(recordWhisper(replies, "Later Reply", now - 600, 102))
    assert(replies:RecordReply("Later Reply", "ginv", now - 599, false, 103))
    replies = Model.New(settings)
    equal(replies:NextInviteName(now - 598, 1800, 104), "Earlier Reply", "automatic invites follow live receipt order")
    equal(replies:GetReplies(now - 598, 104)[1].name, "Earlier Reply", "manual replies follow live receipt order")
    equal(replies:GetReplies(now + 2)[1].name, "Later Reply", "stored wall time still orders replies without a live clock")
end

do
    local replies = Model.New({})
    assert(recordWhisper(replies, "Width Consent", now))
    local reply = assert(replies:RecordReply("Width Consent", "ＧＩＮＶ。", now + 1))
    equal(reply.message, "ＧＩＮＶ。", "display original reply")
    equal(replies:RecordReply("Width Consent", "ＤＯＮ’Ｔ invite me！", now + 2), nil, "fullwidth refusal")
    equal(replies:GetReplyCount(now + 2), 0, "normalized refusal closes prior consent")
    assert(recordWhisper(replies, "Width Plus", now))
    assert(replies:RecordReply("Width Plus", "　＋！　", now + 1))
    equal(replies:RecordReply("No Public Context", "请邀请我加入公会。", now + 1, true), nil,
        "explicit guild invitation requires recruitment context")
    assert(replies:ReserveAnnouncement(now))
    replies:ConfirmAnnouncement(now, false)
    equal(replies:RecordReply("No Public Prompt", "＋", now + 1, true), nil,
        "fullwidth plus requires the public prompt")
    equal(replies:RecordReply("Public Disabled", "請邀請我加入公會。", now + 1, false), nil,
        "explicit guild invitation requires an eligible announcement source")
    for index, phrase in ipairs({
        "invÍtame a la hermandad", "lade mich in die gilde ein", "Invite-moi dans la guilde",
        "invitami nella gilda", "me convide para a guilda", "길드에 초대해 주세요",
        "请邀请我加入公会。", "請邀請我加入公會！",
    }) do
        assert(replies:RecordReply("Localized " .. index, phrase, now + 1, true), phrase)
    end
    local consentCount = replies:GetReplyCount(now + 1)
    equal(replies:RecordReply("Localized 7", "请不要邀请我加入公会。", now + 2, true), nil,
        "explicit localized withdrawal is not an invitation")
    equal(replies:GetReplyCount(now + 2), consentCount - 1, "localized withdrawal dismisses prior consent")
    for index, phrase in ipairs({
        "ｇｉｎｖ？", "＋， потом", "no, invítame a la hermandad", "invítame al grupo",
        "invite-moi dans le groupe", "请邀请我加入队伍",
    }) do
        equal(replies:RecordReply("Not Consent " .. index, phrase, now + 1, true), nil, phrase)
    end
    equal(replies:RecordReply("Stale Consent", "请邀请我加入公会。", now + day, true), nil,
        "explicit guild invitations expire")
    assert(replies:ReserveAnnouncement(now + day))
    replies:ConfirmAnnouncement(now + day, true)
    assert(replies:RecordReply("Public Width Plus", "＋", now + day + 1, true))
end

do
    local settings = { contactInterval = "day", blockedContacts = { legacy = "  Zed-Last ", bad = "/cmd", badValue = false } }
    local model = Model.New(settings)
    assert(model:IsContactKeyBlocked(Model.NameKey("ZED LAST")))
    assert(recordWhisper(model, "Anna-Last", now, 100))
    assert(model:RecordReply("Anna Last", "ginv", now + 1, false, 101))
    equal(model:BlockContact("Anna Last", now + 2, 102, function() return false end), nil,
        "profile switch cancels permanent block")
    equal(model:GetReplyCount(now + 2, 102), 1, "cancelled block keeps reply")
    assert(model:BlockContact(" Anna-Last ", now + 2, 102))
    equal(table.concat(model:GetBlockedContacts(), "/"), "Anna Last/Zed Last", "clean stable alphabetical list")
    equal(model:GetReplyCount(now + 2, 102), 0, "block closes pending consent")
    equal(model:GetStatistics(now + 2, 102).whispers, 1, "block retains recorded contact stats")
    local reloaded = Model.New(settings)
    assert(reloaded:IsContactKeyBlocked(Model.NameKey("ANNA LAST")))
    equal(reloaded:BeginWhisper("anna-last", now + 2 * day), nil, "block outlives repeat interval")
    local separate = Model.New({})
    assert(separate:CanContactKey(Model.NameKey("Anna Last"), now + 2 * day))
    assert(reloaded:ReserveAnnouncement(now + 2 * day))
    reloaded:ConfirmAnnouncement(now + 2 * day, true)
    equal(reloaded:RecordReply("Zed Last", "+", now + 2 * day + 1, true), nil, "block also stops public consent")
    equal(reloaded:UnblockContact("anna-last", function() return false end), nil, "stale unblock is ignored")
    assert(reloaded:UnblockContact("anna-last"))
    equal(reloaded:GetReplyCount(now + 2 * day + 1), 0, "unblock does not resurrect discarded reply")
    equal(reloaded:CanContactKey(Model.NameKey("Anna Last"), now + 3), nil, "unblock keeps previous repeat interval")
    assert(recordWhisper(reloaded, "Anna Last", now + 2 * day + 1))
    assert(reloaded:RecordReply("Anna Last", "ginv", now + 2 * day + 2))
    local alias = Model.New({
        history = {
            ["Old Reply"] = { name = "Old Reply", contactedAt = now, time = now + 1,
                status = "pending", message = "ginv" },
        },
        blockedContacts = { ["old reply"] = "Old Reply" },
    })
    assert(alias:UnblockContact("Old Reply"))
    equal(alias:GetReplyCount(now + 2), 0, "unblocking before the first history read cannot revive a saved alias reply")
end

do
    local savedDB = GuildWelcomeForeverDB
    GuildWelcomeForeverDB = {}
    local settings = {}
    local profile = Model.New(settings)
    assert(namespace.Localization.SetMessageLanguage("enUS"))
    equal(profile:GetAnnouncementReplyChoice(), nil, "new plus preference defaults to auto")
    assert(profile:SetAnnouncementReplyChoice(false))
    assert(namespace.Localization.SetMessageLanguage("ruRU"))
    equal(profile:GetAnnouncementReplyChoice(), nil, "separate choice per message language")
    assert(profile:SetAnnouncementReplyChoice(true))
    profile = Model.New(settings)
    equal(profile:GetAnnouncementReplyChoice(), true, "opt-in survives reload")
    assert(namespace.Localization.SetMessageLanguage("enUS"))
    equal(profile:GetAnnouncementReplyChoice(), false, "opt-out survives reload")
    equal(profile:SetAnnouncementReplyChoice("false"), nil, "invalid preferences ignored")
    assert(profile:SetAnnouncementReplyChoice(nil))
    equal(profile:GetAnnouncementReplyChoice(), nil, "reset reinstates auto-detection")
    GuildWelcomeForeverDB = savedDB
end

do
    local settings = {}
    local model = Model.New(settings)
    assert(recordWhisper(model, "Owned Reply", now))
    equal(model:RecordReply("Owned Reply", "ginv", now + 1, false, nil, function() return false end), nil,
        "lost ownership cannot queue consent for a detached guild")
    assert(model:RecordReply("Owned Reply", "ginv", now + 1))
    local _, withdrawal = model:RecordReply("Owned Reply", "no", now + 2, false, nil, function() return false end)
    equal(withdrawal, nil, "lost ownership cannot report a withdrawal")
    equal(model:GetReplyCount(now + 2), 1, "lost ownership leaves the existing consent queued")
    local function attemptedDuringCheck()
        model:RecordInviteAttempt("Owned Reply", false)
        return true
    end
    local _, staleWithdrawal = model:RecordReply("Owned Reply", "no", now + 3, false, nil, attemptedDuringCheck)
    equal(staleWithdrawal, nil, "a newly attempted invite cannot be closed by a stale withdrawal")
    equal(model:GetReplyCount(now + 3), 1, "a newer attempt remains queued for the game outcome")

    assert(recordWhisper(model, "Reply Changed", now))
    local function newerConsent()
        assert(model:RecordReply("Reply Changed", "invite me", now + 4))
        return true
    end
    equal(model:RecordReply("Reply Changed", "ginv", now + 4, false, nil, newerConsent), nil,
        "an older whisper event cannot overwrite a reply accepted during ownership validation")
    equal(settings.history["reply changed"].message, "invite me", "preserve the newer consent text")

    local prior = { history = { ["public candidate"] = { name = "Public Candidate", contactedAt = now - day } } }
    local public = Model.New(prior)
    assert(public:ReserveAnnouncement(now))
    public:ConfirmAnnouncement(now, true)
    -- A short reply relies on the recent announcement because the old private contact is stale.
    equal(public:RecordReply("Public Candidate", "+", now + 1, true, nil, function() return false end), nil,
        "a detached public receipt cannot replace private history")
    equal(prior.statistics, nil, "detach before initializing the historical whisper baseline")
    equal(prior.history["public candidate"].contactedAt, now - day, "keep the existing private cooldown")
    local function confirmNewPost()
        assert(public:ReserveAnnouncement(now + 1801))
        public:ConfirmAnnouncement(now + 1801, false)
        return true
    end
    equal(public:RecordReply("Public Candidate", "+", now + 1, true, nil, confirmNewPost), nil,
        "a new confirmation cannot inherit short consent from a superseded announcement")
    equal(prior.history["public candidate"].status, nil, "superseded public evidence leaves private history intact")
end

do
    local settings = {}
    local model = Model.New(settings)
    regionalNames = false
    assert(model:BlockContact("Dual-Surname", now))
    local read = RegionalUniqueNamesEnabled
    local reads = 0
    RegionalUniqueNamesEnabled = function()
        reads = reads + 1
        return reads == 1
    end
    local key, display = Model.ResolveIdentity("Dual-Surname")
    equal(key, "dual surname", "resolve canonical key and display in the same client mode")
    equal(display, "Dual Surname", "the label preserves display case")
    equal(reads, 1, "key and label share one native lookup")
    reads = 0
    local attempt = assert(model:BeginWhisper("Dual-Surname", now))
    RegionalUniqueNamesEnabled = read
    regionalNames = true
    equal(attempt.key, "dual surname", "reserve exactly the key checked against exclusions")
    equal(reads, 1, "resolve an identity once before reserving its cooldown")
    equal(settings.history["dual-surname"], nil, "never reserve under the other, blocked key")
    assert(model:ResolveWhisper(attempt, false))

    model:SetCandidates({ { name = "Dual-Surname", level = 50, guild = "" } })
    reads = 0
    RegionalUniqueNamesEnabled = function()
        reads = reads + 1
        return false
    end
    local candidates = model:GetCandidates(now)
    RegionalUniqueNamesEnabled = read
    equal(reads, 0, "read-only candidate output reuses the already observed identity")
    equal(candidates[1] and candidates[1].name, "Dual-Surname", "eligibility for the validated snapshot is stable")
end

do
    local settings = {}
    local model = Model.New(settings)
    local key = Model.NameKey("Replay Target")
    equal(recordWhisper(model, "Replay Target", now, nil, nil, function() return false end), nil,
        "lost guild ownership never records an outgoing whisper")
    equal(settings.history[key], nil, "lost guild ownership does not create a cooldown")
    equal(settings.statistics, nil, "lost guild ownership does not initialize counters")
    local callback = function()
        assert(model:BlockContact("Replay Target", now))
        return true
    end
    equal(model:BeginWhisper("Replay Target", now, nil, nil, callback), nil, "late exclusion cancels reservation")
    equal(settings.history[key], nil, "late exclusion does not create a hold")
end

do
    local settings = {}
    local model = Model.New(settings)
    local name, key = "Captured-Identity", "captured identity"
    local read = RegionalUniqueNamesEnabled
    RegionalUniqueNamesEnabled = function() error("matched echo must not resolve the recipient again") end
    assert(model:RecordWhisperKey(key, name, now))
    assert(model:RecordReply("Captured Identity", "ginv", now + 1))
    RegionalUniqueNamesEnabled = function() return false end
    local saved = Model.New({ history = copySavedHistory(settings.history) })
    local entries, delayed = saved:GetJournalCounts(now + 1)
    equal(entries, 1, "keyed echo records one contact")
    equal(delayed, 1, "keyed echo keeps one cooldown")
    equal(saved:CanContactKey(Model.NameKey("Captured Identity"), now + 1), nil, "the validated identity survives reload while native alias mode is unavailable")
    equal(saved:CanContactKey(Model.NameKey("Captured-Identity"), now + 1), true, "unrelated identity is not substituted during migration")
    equal(saved:GetReplies(now + 1)[1].name, name, "the pending reply stays on its exact saved identity and display name")
    local malformed = Model.New({ history = {
        ["other player"] = { name = "Actual Player", identityKey = "other player", contactedAt = now },
    } })
    assert(malformed:CanContactKey(Model.NameKey("Other Player"), now + 1))
    assert(not malformed:CanContactKey(Model.NameKey("Actual Player"), now + 1), "an unrelated saved key does not take over a contact")
    RegionalUniqueNamesEnabled = read
end

do
    local savedTime = time
    local wall = now
    time = function() return wall end
    local settings = { contactInterval = "month" }
    local model = Model.New(settings)
    local name = "Wall Corrected Contact"
    local shifted = now - 60 * day
    assert(recordWhisper(model, name, shifted, 100))
    wall = wall + 15
    equal(model:CanContactKey(Model.NameKey(name), now + 15, 115), nil, "live elapsed time remains authoritative")
    local saved = { contactInterval = "month", history = copySavedHistory(settings.history) }
    model = Model.New(saved)
    equal(model:CanContactKey(Model.NameKey(name), now + 15, 1), nil, "server-offset recovery after reload cannot shorten the month hold")
    wall = now - 5
    equal(model:CanContactKey(Model.NameKey(name), now + 40 * day, 2), nil, "local rollback plus a server correction cannot reopen a fresh contact")
    wall = now + 15
    local _, delayed = model:GetJournalCounts(now + 15, 1)
    equal(delayed, 1, "statistics include the same held contact after reload")
    model:SetCandidates({ { name = name, guild = "", level = 43 } })
    equal(#model:GetCandidates(now + 15, 1), 0, "candidate list agrees with the hold after server recovery")
    equal(model:CanContactKey(Model.NameKey(name), now + 40 * day, 2), nil, "a further server jump does not shorten the hold")
    wall = now + 40 * day
    equal(model:CanContactKey(Model.NameKey(name), shifted + 20, 2), nil, "a local forward jump does not shorten the hold")
    wall = now + 30 * day
    assert(model:CanContactKey(Model.NameKey(name), now + 30 * day, 2), "a genuine full month expires the saved hold")
    wall = now
    local legacy = Model.New({ contactInterval = "day", history = {
        ["legacy clock"] = { name = "Legacy Clock", contactedAt = now - day },
    } })
    assert(legacy:CanContactKey(Model.NameKey("Legacy Clock"), now), "old data still uses the wall stamp it actually recorded")
    local uncertain = { contactInterval = "day" }
    assert(Model.New(uncertain):BeginWhisper("Uncertain Wall Contact", shifted, 100))
    local reloaded = Model.New({ contactInterval = "day", history = copySavedHistory(uncertain.history) })
    wall = now + 30
    assert(reloaded:ReserveAnnouncement(now + 30, 2))
    reloaded:ConfirmAnnouncement(now + 30, true, 2)
    equal(reloaded:RecordReply("Uncertain Wall Contact", "+", now + 31, true, 3), nil,
        "server recovery cannot turn a still-held unconfirmed whisper into public consent")
    time = savedTime
end

do
    local settings = {}
    local source = Model.New(settings)
    local originalTime = time
    local localNow, shifted = now, now - 60 * day
    time = function() return localNow end
    assert(recordWhisper(source, "Fresh Receipt", shifted, 100))
    localNow = localNow + 1
    assert(source:RecordReply("Fresh Receipt", "+", shifted + 1, false, 101))
    local profile = { history = copySavedHistory(settings.history) }
    local restored = Model.New(profile)
    localNow = now + 2
    local backward = Model.New({ history = copySavedHistory(settings.history) })
    equal(#backward:GetReplies(shifted - 31 * day, 1), 1,
        "server rollback cannot invalidate a recent pending reply as future data")
    local _, withdrawn = backward:RecordReply("Fresh Receipt", "don't invite me", shifted - 31 * day, false, 2)
    equal(withdrawn, "withdrawn", "a server rollback after reload must not prevent a refusal")
    equal(backward:NextInviteName(shifted + 2, 1800, 3), nil, "clock recovery cannot re-arm a withdrawn request")
    equal(backward:GetReplyCount(shifted + 2, 3), 0, "the withdrawal must also remove the visible reply")
    equal(backward:CanContactKey("fresh receipt", shifted + 2, 3), nil, "a refusal must preserve the repeat hold")
    equal(#restored:GetReplies(now + 2, 1), 1, "wall recovery after relog cannot erase accepted consent")
    equal(restored:NextInviteName(now + 2, 1800, 1), nil, "ambiguous wall clocks do not widen automatic-invite eligibility")
    localNow = now + 30 * day
    equal(#restored:GetReplies(now + 30 * day, 2), 1, "reply lives to its last valid second")
    localNow = localNow + 1
    equal(#restored:GetReplies(now + 30 * day + 1, 3), 0, "accepted consent still expires in exactly 30 genuine days")
    time = originalTime
end

do
    local profile = {}
    local model = Model.New(profile)
    assert(model:RecordWhisperKey("target identity", "Target-Identity", now))
    local _, _, pending = model:RecordReply("Target Identity", "ginv", now + 1)
    regionalNames = false
    model:SetCandidates({
        { name = "Target-Identity", level = 60, guild = "", class = "Warrior", classFile = "WARRIOR" },
        { name = "Target Identity", level = 20, guild = "", class = "Mage", classFile = "MAGE" },
    })
    local view = model:GetReplies(now + 2)[1]
    equal(view.character.classFile, "MAGE", "a pending reply only borrows metadata for its original verified identity")
    model:UpdateReplyCharacter(pending, { level = 21, classFile = "MAGE" })
    equal(model:GetReplies(now + 2)[1].character.level, 21, "live metadata update uses the recorded identity")
    equal(model:MarkInvitedKey("target identity", now + 3, nil, function() return false end), nil,
        "lost guild ownership must leave the canonical pending reply")
    assert(model:MarkInvitedKey("target identity", now + 3), "the verified join resolves the exact canonical reply")
    equal(model:GetReplyCount(now + 3), 0, "the native join closes the matching reply")
    regionalNames = true
end

do
    local settings = {}
    local model = Model.New(settings)
    equal(model:RecordGuildInviteKey(now, Model.NameKey("Invite Target"), nil, function() return false end), nil,
        "lost guild ownership does not record an invite")
    equal(settings.statistics, nil, "lost guild ownership also leaves the statistics baseline untouched")
    assert(model:RecordGuildInviteKey(now, Model.NameKey("Invite Target")))
    equal(model:RecordGuildInviteKey(math.huge, Model.NameKey("Invite Target")), nil, "an invalid receipt time cannot use cached counters")
    equal(model:GetStatistics(now).guildInvites, 1, "only valid verified invitations affect totals")
end

do
    local originalTime = time
    local localNow = now
    time = function() return localNow end
    local settings = {}
    local model = Model.New(settings)
    assert(recordWhisper(model, "Earlier Shifted Reply", now + day, 100))
    localNow = now + 1
    assert(model:RecordReply("Earlier Shifted Reply", "ginv", now + day + 1, false, 101))
    localNow = now + 2
    assert(recordWhisper(model, "Later Corrected Reply", now + 2, 102))
    localNow = now + 3
    assert(model:RecordReply("Later Corrected Reply", "ginv", now + 3, false, 103))
    localNow = now + 4
    local restored = Model.New({ history = copySavedHistory(settings.history) })
    equal(restored:GetReplies(now + 4, 1)[1].name, "Earlier Shifted Reply",
        "the oldest reviewed reply stays first after relog from mixed server epochs")
    equal(restored:NextInviteName(now + 4, 1800, 1), "Later Corrected Reply",
        "manual review order does not grant automatic permission to an ambiguous receipt")
    localNow = now + 10
    equal(restored:GetReplies(now + day + 2, 1)[1].name, "Earlier Shifted Reply",
        "a second server correction cannot reorder locally timed replies")
    localNow = now + 1900
    equal(restored:NextInviteName(now + day + 100, 1800, 1), nil,
        "server correction cannot arm an automatic invite after the saved local deadline")
    equal(restored:GetReplyCount(now + day + 100, 1), 2, "stale automatic invites remain available for manual review")
    localNow = now + 1800
    equal(restored:NextInviteName(now + day + 100, 1800, 1), "Earlier Shifted Reply",
        "both clocks can grant automatic eligibility to the last fresh second")
    localNow = localNow + 1
    equal(restored:NextInviteName(now + day + 100, 1800, 1), nil,
        "automatic eligibility ends exactly at the local deadline")
    localNow = now
    equal(restored:NextInviteName(now + day + 100, 1800, 1), nil,
        "a backwards local clock cannot authenticate a persisted automatic invite")
    time = originalTime
end

do
    local originalTime, wall = time, now
    time = function() return wall end
    local settings = {}
    local source = Model.New(settings)
    local name = "Saved Whisper"
    assert(recordWhisper(source, name, now, 100))
    local function restored()
        return Model.New({ history = copySavedHistory(settings.history) })
    end
    wall = now + 1799
    assert(restored():RecordReply(name, "да", now + 5, false, 1))
    wall = now + 1800
    equal(restored():RecordReply(name, "да", now + 5, false, 1), nil,
        "server rollback cannot extend the short reply window after reload")
    assert(restored():RecordReply(name, "ginv", now + 5, false, 1))
    wall = now + 7 * day
    equal(restored():RecordReply(name, "ginv", now + 5, false, 1), nil,
        "server rollback cannot extend explicit private replies after reload")
    local public = restored()
    assert(public:ReserveAnnouncement(now + 4, 1))
    public:ConfirmAnnouncement(now + 4, true, 1)
    assert(public:RecordReply(name, "+", now + 5, true, 2))
    equal(public:GetReplies(now + 5, 2)[1].source, "announcement", "fresh public consent remains independent")
    wall = now - 1
    equal(restored():RecordReply(name, "+", now + 5, false, 1), nil,
        "backwards local time cannot prove the age of a persisted whisper")
    assert(source:RecordReply(name, "+", now + 5, false, 105), "live receipts still use elapsed time")
    time = originalTime
end

do
    local previousTime = time
    time = function() return now + 1 end
    for _, bad in ipairs({ "bad", {}, -1, math.huge, secretValue }) do
        for _, field in ipairs({ "source", "awaitingEcho", "contactedLocalAt" }) do
            local entry = { name = "Recipient", contactedAt = now, [field] = bad }
            local profile = Model.New({ history = { recipient = entry } })
            equal(profile:RecordReply("Recipient", "+", now + 1), nil, field .. " cannot prove private consent")
            assert(not profile:CanContactKey("recipient", now + 1), "retain repeat hold on malformed receipt")
        end
        local public = Model.New({ lastConfirmedAnnouncementAt = now, lastConfirmedAnnouncementLocalAt = bad,
            lastAnnouncementAcceptsShortReplies = true })
        equal(public:RecordReply("Recipient", "+", now + 1, true), nil, "invalid local confirmation is not legacy")
        for _, field in ipairs({ "contactedLocalAt", "replyLocalAt", "inviteAttempted" }) do
            local entry = { name = "Recipient", contactedAt = now, time = now, message = "yes",
                status = "pending", [field] = bad }
            local profile = Model.New({ history = { recipient = entry } })
            equal(profile:NextInviteName(now + 1, 1800), nil, field .. " cannot authorize an automatic retry")
            equal(profile:GetReplyCount(now + 1), 1, "preserve valid text for manual review")
        end
    end
    for _, uncertain in ipairs({ true, "bad", secretValue }) do
        local entry = { name = "Recipient", contactedAt = now, time = now, message = "yes",
            status = "pending", inviteAttemptUncertain = uncertain }
        for reload = 1, 2 do
            local profile = Model.New({ history = { recipient = entry } })
            equal(profile:NextInviteName(now + reload, 1800), nil, "orphaned uncertainty cannot authorize a retry")
            assert(profile:GetReplies(now + reload)[1].inviteAttemptUncertain)
        end
    end
    local legacy = Model.New({ history = { recipient = { name = "Recipient", contactedAt = now, awaitingEcho = false } } })
    assert(legacy:RecordReply("Recipient", "+", now + 1))
    equal(legacy:NextInviteName(now + 1, 1800), "Recipient", "missing optional legacy fields remain valid")
    time = previousTime
end

print("RecruitmentModel: template, Unicode names, candidate filters, replies and SavedVariables assertions passed")
