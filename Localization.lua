local _, addon = ...
local Localization = {}
addon.Localization = Localization

local english = {
    ["В избранное"] = "Add favorite",
    ["Убрать из избранного"] = "Remove favorite",
    ["Принимать «+» из Общего"] = "Accept “+” from General",
    ["Разрешает «+» и короткие ответы вроде «го». В авто нужна стандартная подсказка. Учитывается только подтверждённое объявление."] = "Accepts “+” and short replies such as “go.” Auto requires the standard prompt. Only confirmed announcements count.",
    ["Не писать"] = "Do not contact",
    ["Список «Не писать»"] = "Contact exclusions",
    ["Снова разрешить"] = "Allow again",
    ["Список исключений пуст."] = "No exclusions.",
    ["%s добавлен в исключения."] = "Added %s to exclusions.",
    ["Исключить из рассылки и убрать из очереди откликов. Отменить можно в списке «Не писать»."] = "Exclude this player from outreach and the reply queue. You can undo this in Contact exclusions.",
    ["Игрок в списке «Не писать»."] = "Player is on the do-not-contact list.",
    ["За %d дн. ×"] = "Active in %d d ×",
    ["Неактивны %d дн. ×"] = "Inactive for %d d ×",
    ["Без данных · %d дн. ×"] = "No activity data · %d d ×",
    ["Не загружено: %d"] = "Not loaded: %d",
    ["Предыдущий ранг"] = "Previous rank",
    ["По выбранным фильтрам записей нет."] = "No entries match these filters.",
    ["Публиковать в «Общем»"] = "Post in General",
    ["Интервал"] = "Interval",
    ["%d мин"] = "%d min",
    ["Общий чат"] = "General chat",
    ["Все уровни"] = "All levels",
    ["Только просмотр"] = "View only",
    ["Журнал контактов"] = "Contact history",
    ["Темп отправки"] = "Whisper cadence",
    ["Оповещения"] = "Notifications",
    ["Язык и шаблоны"] = "Language and templates",
    ["Предпросмотр"] = "Preview",
    ["За сессию"] = "This session",
    ["Известный итог"] = "Known total",
    ["Личные сообщения"] = "Whispers",
    ["Ответов получено"] = "Responses received",
    ["Уникальные игроки"] = "Unique players",
    ["Строки в результатах"] = "Result rows",
    ["Результаты /who"] = "/who results",
    ["Общий чат · %d мин"] = "General · %d min",
    ["По умолчанию"] = "Reset to default",
    ["Клиент отклонил объявление."] = "The client rejected the announcement.",
    ["Чат не подтвердил объявление."] = "Chat did not confirm the announcement.",
    ["WoW заблокировал объявление."] = "WoW blocked the announcement.",
    ["Заметка"] = "Note",
    ["Идёт поиск"] = "Searching",
    ["Клик в мире или клавиша · поиск"] = "World click or key · search",
    ["Клик в мире или клавиша · личка"] = "World click or key · whisper",
    ["Клик в мире или клавиша · приглашение"] = "World click or key · invite",
    ["Клик в мире или клавиша · объявление"] = "World click or key · announce",
    ["Поиск после боя"] = "Search after combat",
    ["Пауза в PvP"] = "Paused in PvP",
    ["Чат ограничен"] = "Chat restricted",
    ["Смена локации"] = "Changing zone",
    ["Кандидаты"] = "Candidates",
    ["Ответы (%d)"] = "Replies (%d)",
    ["Далее %d–%d"] = "Next %d–%d",
    ["Поиск /who"] = "Search /who",
    ["Нажми «Поиск /who», чтобы найти игроков без гильдии."] = "Click Search /who to find players without a guild.",
    ["Нет кандидатов, которым можно написать."] = "No candidates to whisper.",
    ["Согласия от тех, кому ты написал, появятся здесь."] = "Players who accept your whisper will appear here.",
    ["Нужен свежий поиск"] = "Search again",
    ["Пропущен"] = "Skipped",
    ["Общий · "] = "General · ",
    ["Арсений"] = "Alex",
    ["Название гильдии"] = "Guild Name",
    ["%d / 255 байт"] = "%d / 255 bytes",
    ["Пригласить"] = "Invite",
    ["Инвайт не подтверждён"] = "Invite unconfirmed",
    ["Запрос отправлен"] = "Request sent",
    ["Подготовить личку"] = "Draft whisper",
    ["Выделить команду"] = "Select command",
    ["Подготовить инвайт"] = "Draft invite",
    ["Пропустить"] = "Skip",
    ["Закрыть отклик"] = "Dismiss reply",
    [" Доступна часть выдачи WoW. Для остальных сузь поиск."] = " WoW returned a partial list. Narrow the search for more.",
    ["Без гильдии в списке: %d. В ответе WoW: %d.%s"] = "Guildless players listed: %d. WoW returned: %d.%s",
    ["Для рекрутинга нужно состоять в гильдии."] = "You must be in a guild to recruit.",
    ["Не удалось проверить время штатного поиска Who."] = "Could not verify when the built-in Who search ran.",
    ["Укажи диапазон уровней от 1 до 60."] = "Enter a level range from 1 to 60.",
    ["Для этой зоны нужен свежий поиск через «Открыть Who»."] = "Run a fresh search for this zone using Open Who.",
    ["Для этого диапазона уровней нужен свежий поиск через «Открыть Who»."] = "Run a fresh search for this level range using Open Who.",
    ["Гильдия или выбранный игрок изменились. Выбери отклик заново."] = "The guild or selected player changed. Select the reply again.",
    ["Текущая зона недоступна. Попробуй поиск по всему миру."] = "The current zone is unavailable. Try a worldwide search.",
    ["Поиск повторится через %d сек. %s"] = "Search will retry in %d sec. %s",
    ["Нажми Search или Enter в штатном Who. Затем вернись сюда и нажми «Импорт Who»."] = "Press Search or Enter in the built-in Who window, then return here and click Import Who.",
    ["Фильтр /who недоступен."] = "The /who filter is unavailable.",
    ["Гильдия временно недоступна."] = "Guild information is temporarily unavailable.",
    ["Не удалось проверить гильдию. Запусти поиск ещё раз."] = "Could not verify your guild. Run the search again.",
    ["Поиск не завершился."] = "The search did not complete.",
    [" Штатный Who доступен в «Подробностях»."] = " Open Candidates to use the built-in Who window.",
    ["Ждём ответ /who…"] = "Waiting for /who…",
    ["Поиск недоступен."] = "Search is unavailable.",
    ["Игровое поле чата недоступно."] = "The game chat box is unavailable.",
    ["Сначала закрой текущий ввод в чате."] = "Close the active chat box first.",
    ["У твоего ранга нет права приглашать в гильдию."] = "Your rank cannot invite players to the guild.",
    ["Введи команду в игровом чате: /ginvite "] = "Enter this command in game chat: /ginvite ",
    ["Проверь имя и нажми Enter. После инвайта закрой отклик."] = "Check the name and press Enter. Dismiss the reply after inviting.",
    ["Список кандидатов устарел. Обнови поиск /who."] = "The candidate list is stale. Run /who again.",
    ["Чат сейчас ограничен. Подготовь личку, когда ограничение снимется."] = "Chat is restricted. Draft the whisper when chat is available again.",
    ["Сначала сохрани изменённый шаблон."] = "Save your template changes first.",
    ["Подожди подтверждения предыдущей лички этому игроку."] = "Wait for confirmation of the previous whisper to this player.",
    ["Ждём подтверждение такой же лички из предыдущей сессии."] = "Waiting for confirmation of the same whisper from the previous session.",
    ["Игровой чат не подтвердил адресата."] = "Game chat did not confirm the recipient.",
    ["Игровой чат не подтвердил адресата или текст."] = "Game chat did not confirm the recipient or text.",
    ["Проверь адресата и нажми Enter."] = "Check the recipient and press Enter.",
    ["Проверь адресата и нажми Enter. Чтобы отклик попал в очередь, отправь подготовленный текст."] = "Check the recipient and press Enter. Send the prepared text to track replies.",
    ["Отклик закрыт."] = "Reply dismissed.",
    ["Кандидат пропущен в этом проходе."] = "Candidate skipped for this pass.",
    ["Ждём подтверждение общего чата…"] = "Waiting for the General chat confirmation…",
    ["Отправка личек временно недоступна."] = "Whispering is temporarily unavailable.",
    ["Клиент отклонил личку. Рекрутинг продолжится после паузы."] = "The client rejected the whisper. Recruiting will resume after a delay.",
    ["Клиент не подтвердил личку. Этому игроку повторно не пишем."] = "The client did not confirm the whisper. This player will not be contacted again during the cooldown.",
    ["Ждём подтверждение лички…"] = "Waiting for whisper confirmation…",
    ["Клиент не подтвердил приглашение. Отклик остался в «Ответах»."] = "The client did not confirm the invitation. The reply is still listed.",
    ["Запрос приглашения для "] = "Invite request for ",
    ["Скопируй Ctrl+C. Нажми Esc, открой чат, вставь Ctrl+V и отправь Enter."] = "Copy with Ctrl+C. Press Esc, open chat, paste with Ctrl+V, then press Enter.",
    ["Приглашение доступно после боя."] = "Invitations are available after combat.",
    ["Поиск %d–%d"] = "Searching %d–%d",
    ["Поиск игроков"] = "Searching for players",
    ["Личка: "] = "Whisper: ",
    ["Приглашение: "] = "Invite: ",
    ["Готово объявление в общий чат"] = "General announcement ready",
    ["Закрой окно поиска группы"] = "Close the group finder",
    ["Повтор поиска через %d сек."] = "Search retries in %d sec.",
    ["Следующий поиск через %d сек."] = "Next search in %d sec.",
    ["Следующая личка через %d сек."] = "Next whisper in %d sec.",
    ["Ждём завершения ввода текста"] = "Waiting for you to finish typing",
    ["Клиент временно ограничил отправку сообщений"] = "The client temporarily restricted chat",
    ["Следующий поиск /who доступен после боя"] = "The next /who search is available after combat",
    ["Сессия на паузе на арене или поле боя"] = "Session paused in arenas and battlegrounds",
    ["Ждём загрузки новой локации"] = "Waiting for the new zone",
    ["Рекрутинг остановлен"] = "Recruiting stopped",
    ["Очередь %d"] = "Queue %d",
    ["Отправлено %d"] = "Sent %d",
    ["Поисков %d"] = "Searches %d",
    ["Ты пока не состоишь в гильдии"] = "You are not in a guild",
    ["Стоп"] = "Stop",
    ["Старт"] = "Start",
    ["Личный учёт с %s."] = "Personal tracking since %s.",
    ["Из прежней базы восстановлено: %d личек минимум."] = "At least %d whispers recovered from older data.",
    ["История до начала учёта может быть неполной."] = "History before tracking began may be incomplete.",
    ["Объявления выключены"] = "Announcements disabled",
    ["Текст объявления требует правки"] = "Edit the announcement text",
    ["До следующего объявления %02d:%02d"] = "Next announcement in %02d:%02d",
    ["Объявление готово к отправке по «Старту»"] = "Click Start to send the announcement",
    ["Следующее объявление через %02d:%02d"] = "Next announcement in %02d:%02d",
    ["Ждём завершения предыдущей публикации"] = "Waiting for the previous post",
    ["Ждём доступный канал «Общий»"] = "Waiting for the General channel",
    ["Ждём подтверждения прежнего объявления"] = "Waiting for the previous announcement",
    ["Объявление ждёт игрового ввода"] = "Announcement waiting for player input",
    ["Общий чат · выкл."] = "General · off",
    ["Последняя публикация "] = "Last post ",
    ["Последняя попытка "] = "Last attempt ",
    ["Работает"] = "Running",
    ["Повтор через %d с"] = "Retry in %d s",
    ["Поиск через %d с"] = "Search in %d s",
    ["Личка через %d с"] = "Whisper in %d s",
    ["Остановлен"] = "Stopped",
    ["Нет гильдии"] = "No guild",
    ["Очередь %d · ЛС %d/%d"] = "Queue %d · Whispers %d/%d",
    ["Инвайты %d/%s"] = "Invites %d/%s",
    ["Ответы · %d"] = "Replies · %d",
    ["Отправка и поиск остановлены."] = "Sending and searching stopped.",
    ["Рекрутинг доступен участникам гильдии."] = "Recruiting is available to guild members.",
    ["Гильдия изменилась. Проверь настройки и нажми «Старт» снова."] = "Your guild changed. Check your settings and click Start again.",
    ["Проверь текст объявления в настройках общего чата."] = "Check the announcement text in General settings.",
    ["Укажи 1–5 личек за раунд и паузу 5–60 секунд."] = "Enter 1–5 whispers per round with a delay of 5–60 seconds.",
    ["Клиент ещё загружает API рекрутинга."] = "The client is still loading recruitment features.",
    ["Канал «Общий» недоступен. Объявление ждёт подключения к каналу."] = "General is unavailable. The announcement will wait until you join the channel.",
    ["|cffffd100Рекрутер:|r канал «Общий» сейчас недоступен. Поиск игроков продолжится."] = "|cffffd100Recruiter:|r General is unavailable. Searching will continue.",
    ["Рекрутинг запущен. Продолжай играть."] = "Recruiting started. Keep playing.",
    ["1 день"] = "1 day",
    ["3 дня"] = "3 days",
    ["7 дней"] = "7 days",
    ["30 дней"] = "30 days",
    ["Никогда"] = "Never",
    ["Настройки"] = "Settings",
    ["Рекрутер гильдии"] = "Guild Recruiter",
    ["Статистика рекрутинга"] = "Recruitment statistics",
    ["ЛС — отправлено за сессию / всего. Нажми для подробностей."] = "Whispers sent this session / total. Click for details.",
    ["Подтверждённые приглашения"] = "Confirmed invitations",
    ["За сессию / известный итог. Старые записи доступны в /gmanage → Журнал гильдии."] = "This session / known total. Older records are in /gmanage → Guild Log.",
    ["Развернуть настройки"] = "Expand settings",
    ["Ответы рекрутера"] = "Recruitment replies",
    ["Открыть ответы"] = "Open replies",
    ["ЛКМ — выделить команду. Ctrl+C, Enter, Ctrl+V, Enter. ПКМ — весь список."] = "Left-click selects the command. Ctrl+C, Enter, Ctrl+V, Enter. Right-click opens all replies.",
    ["Перетащи, чтобы переместить"] = "Drag to move",
    ["Последний запуск "] = "Last start ",
    ["Последняя остановка "] = "Last stop ",
    ["Ответы (0)"] = "Replies (0)",
    ["Свернуть до плашки"] = "Collapse to the badge",
    ["Лички · за сессию / всего"] = "Whispers · this session / total",
    ["Инвайты · за сессию / всего"] = "Invites · session / total",
    ["Ответы на поиск /who"] = "/who searches with results",
    ["Игроки в /who · уникальные / все строки"] = "Players seen in /who · unique / total",
    ["Игроков в журнале контактов"] = "Players in contact history",
    ["Из них с подтверждённой личкой"] = "With a confirmed whisper",
    ["На паузе по сроку повтора"] = "Within the repeat cooldown",
    ["Из записей без подтверждения лички"] = "Without a confirmed whisper",
    ["Уровни"] = "Levels",
    ["Только текущая зона"] = "Current zone only",
    ["Личек за раунд"] = "Whispers per round",
    ["Пауза, сек."] = "Delay, sec.",
    ["Шаблон лички · {first}, {name}, {guild}"] = "Whisper template · {first}, {name}, {guild}",
    ["Шаблон сохранён."] = "Template saved.",
    ["Сохранить"] = "Save",
    ["Не писать повторно"] = "Do not contact again for",
    ["Оповещать об отклике"] = "Notify on reply",
    ["Автоинвайт"] = "Auto-invite",
    ["Приглашать после согласия"] = "Invite after consent",
    ["При новом отклике прозвучит сигнал. Команда /ginvite доступна в «Ответах»."] = "Plays a sound for a new reply. Open Replies to copy /ginvite.",
    ["Срабатывает на +, го, go, погнали и кидай."] = "Accepts replies such as +, go, yes, and invite me.",
    ["Плашка при входе"] = "Show badge on login",
    ["Текст лички"] = "Whisper text",
    ["Гильдия"] = "Guild",
    ["Статистика"] = "Statistics",
    ["Текст объявления · {guild}"] = "Announcement text · {guild}",
    ["Объявление сохранено."] = "Announcement saved.",
    ["Ответы"] = "Replies",
    ["Открыть Who"] = "Open Who",
    ["Импорт Who"] = "Import Who",
    ["Рекрутинг: настройки ещё не загрузились. Попробуй после входа персонажем."] = "Recruiter: settings are still loading. Try again after login.",
    ["Рекрутинг: окно не открылось. Подробности — /grecruit status"] = "Recruiter: could not open the window. Run /grecruit status for details.",
    ["WoW заблокировал личку. Рекрутинг продолжится после паузы."] = "WoW blocked the whisper. Recruiting will resume after a delay.",
    ["WoW заблокировал приглашение. Отклик остался в «Ответах»."] = "WoW blocked the invitation. The reply is still listed.",
    ["Объявление опубликовано в канале «Общий»."] = "Announcement posted in General.",
    ["Личка отправлена. Ждём ginv."] = "Whisper sent. Waiting for ginv.",
    ["Новый отклик от "] = "New reply from ",
    ["|cffffd100Рекрутер:|r "] = "|cffffd100Recruiter:|r ",
    [" хочет вступить. Открой «Ответы»."] = " wants to join. Open Replies.",
    ["Отклик отозван."] = "Reply withdrawn.",
    ["Отклик отозван. Автоинвайт пропущен."] = "Reply withdrawn. Auto-invite skipped.",
    ["Действие рекрутера (доп. клавиша)"] = "Recruiter action (optional key)",
    ["Guild Recruiter | настройки: %s | окно: %s | гильдия: %s | поиск: %s"] = "Guild Recruiter | settings: %s | window: %s | guild: %s | search: %s",
    ["да"] = "yes",
    ["нет"] = "no",
    ["создано"] = "ready",
    ["не создано"] = "not created",
    ["идёт"] = "active",
    ["готов"] = "ready",
    ["Повышение"] = "Promotion",
    ["Понижение"] = "Demotion",
    ["Исключение"] = "Removal",
    ["Исключение подтверждено: "] = "Removal confirmed: ",
    ["Ранг обновлён: "] = "Rank updated: ",
    ["Сначала выбери участника."] = "Select a member first.",
    ["Клиент сейчас не отдал имя участника."] = "The member name is currently unavailable.",
    ["Состав гильдии загружен не полностью. Обнови список."] = "The guild roster is incomplete. Refresh the list.",
    ["Имя участника неоднозначно. Обнови состав гильдии."] = "The member name is ambiguous. Refresh the guild roster.",
    ["Действие доступно только для другого участника."] = "This action is available for other members.",
    ["Участник защищён от смены ранга и исключения."] = "This member is protected from rank changes and removal.",
    ["Участник не ниже тебя по рангу."] = "This member is at or above your rank.",
    ["Клиент не отдал ранг. Попробуй обновить состав."] = "The rank is unavailable. Try refreshing the roster.",
    ["У твоего ранга нет права на это действие."] = "Your rank cannot perform this action.",
    ["Клиент не подтвердил право на это действие."] = "The client did not confirm permission for this action.",
    ["Такой переход между рангами недоступен."] = "This rank change is unavailable.",
    ["Клиент не разрешил назначить этот ранг."] = "The client did not allow assigning this rank.",
    ["%s  ·  %d в гильдии  ·  %d онлайн"] = "%s  ·  %d members  ·  %d online",
    ["Ждём состав гильдии…"] = "Waiting for the guild roster…",
    ["Нет данных о текущей гильдии"] = "Current guild data unavailable",
    ["К повышению (%d)"] = "For promotion (%d)",
    ["Неактивные (%d)"] = "Inactive (%d)",
    ["Имя недоступно"] = "Name unavailable",
    ["%s%d дн. · %s"] = "%s%d d · %s",
    ["Не менее %d дн."] = "At least %d d",
    ["Защищён"] = "Protected",
    ["След. ранг"] = "Next rank",
    ["%d дн. назад"] = "%d d ago",
    ["%d ч. назад"] = "%d h ago",
    ["В игре"] = "Online",
    ["Мобильный чат"] = "Mobile chat",
    ["%s%d  ·  В гильдии %d"] = "%s%d  ·  %d in guild",
    ["Все ранги"] = "All ranks",
    ["Снять защиту"] = "Unprotect",
    ["Защитить"] = "Protect",
    ["%s%d ч. · %s"] = "%s%d h · %s",
    ["%sМенее часа · %s"] = "%sLess than 1 h · %s",
    ["Не менее %d ч."] = "At least %d h",
    ["В учёте менее часа"] = "Tracking < 1 h",
    ["По выбранным фильтрам участников нет."] = "No members match these filters.",
    ["Ждём обновления состава: "] = "Waiting for the roster update: ",
    ["История"] = "History",
    ["Правила"] = "Rules",
    ["Игра не подтвердила действие: "] = "Game did not confirm the action: ",
    ["Исключил"] = "Removed",
    ["Вступил"] = "Joined",
    ["Вышел"] = "Left",
    ["Ждём данные журнала WoW. При необходимости нажми «Обновить»."] = "Waiting for the WoW guild log. Click Refresh if needed.",
    ["В доступном журнале нет таких записей"] = "No matching entries in the available log",
    ["%d %s · доступный журнал WoW"] = "%d %s · available WoW log",
    [" · записей получено: %d"] = " · %d entries received",
    ["участников"] = "members",
    ["событий"] = "events",
    [" · часть данных недоступна"] = " · some data is unavailable",
    ["Твои записи в журнале · приглашения %d · исключения %d"] = "Your log entries · invites %d · removals %d",
    ["Участник"] = "Member",
    ["Кто"] = "Player",
    ["Приглашения"] = "Invites",
    ["Действие"] = "Action",
    ["Исключения"] = "Removals",
    ["Кого"] = "Target",
    ["Когда"] = "When",
    ["Неизвестно"] = "Unknown",
    ["Статистика гильдии"] = "Guild statistics",
    ["Уровни персонажей"] = "Character levels",
    ["Средний уровень"] = "Average level",
    ["На 60-м уровне"] = "At level 60",
    ["Загружено участников: %d"] = "Members loaded: %d",
    ["По доступным данным"] = "Available data",
    ["Мои итоги"] = "My stats",
    ["Поиск кандидатов"] = "Find candidates",
    ["Сообщения"] = "Messages",
    ["Состав гильдии"] = "Guild roster",
    ["Привет"] = "Greet",
    ["Свернуть до значка"] = "Minimize to icon",
    ["ЛКМ — плашка. ПКМ — настройки."] = "Left-click for the badge. Right-click for settings.",
    ["Приветствия"] = "Welcome messages",
    ["Дополнительно"] = "Advanced",
    ["Воин"] = "Warrior",
    ["Паладин"] = "Paladin",
    ["Охотник"] = "Hunter",
    ["Разбойник"] = "Rogue",
    ["Жрец"] = "Priest",
    ["Шаман"] = "Shaman",
    ["Маг"] = "Mage",
    ["Чернокнижник"] = "Warlock",
    ["Друид"] = "Druid",
    ["Состав по классам"] = "Guild class breakdown",
    ["В диапазоне: %d"] = "In range: %d",
    ["%s состава"] = "%s of roster",
    ["Класс"] = "Class",
    ["Ур."] = "Lvl",
    ["Зона"] = "Zone",
    ["Профессия"] = "Profession",
    ["Очки достижений"] = "Achievement points",
    ["Заметка офицера"] = "Officer note",
    ["Нет записей."] = "No entries.",
    ["Всего"] = "Total",
    ["Онлайн"] = "Online",
    ["Класс: %s ×"] = "Class: %s ×",
    ["Загружено: %d / %d"] = "Loaded: %d / %d",
    ["~%d дн. назад"] = "~%d d ago",
    ["~%d ч. назад"] = "~%d h ago",
    ["Менее часа назад"] = "Less than an hour ago",
    ["Журнал гильдии"] = "Guild Log",
    ["Обновить"] = "Refresh",
    ["События"] = "Events",
    ["Топ приглашений"] = "Top inviters",
    ["Топ исключений"] = "Top removals",
    ["Управление гильдией"] = "Guild Management",
    ["Все"] = "All",
    ["Стаж"] = "Tenure",
    ["Неактивные"] = "Inactive",
    ["Новички"] = "New members",
    ["К повышению"] = "For promotion",
    ["Офлайн по умолчанию, дн."] = "Default offline, days",
    ["Вступили менее, дн."] = "Joined less than, days",
    ["Сначала самый большой стаж. Без даты — срок с первого наблюдения."] = "Longest tenure first. Without a date, time is tracked from first observation.",
    ["У ранга может быть свой срок офлайна."] = "A rank can have its own offline threshold.",
    ["Только участники с известной или примерной датой вступления."] = "Only members with a known or estimated join date.",
    ["Настрой стаж и последний вход для каждого ранга в «Правилах»."] = "Set tenure and last login for each rank under Rules.",
    ["Имя"] = "Name",
    ["Ранг"] = "Rank",
    ["В гильдии"] = "In guild",
    ["Активность"] = "Activity",
    ["За период"] = "Active in period",
    ["Без данных"] = "No activity data",
    ["Новый ранг"] = "New rank",
    ["Правила по рангу"] = "Rank rules",
    ["Мин. стаж, дн."] = "Minimum tenure, days",
    ["Вход за последние, дн."] = "Last seen within, days",
    ["Офлайн от, дн."] = "Offline for at least, days",
    ["Офлайн по умолчанию: %d дн."] = "Default offline threshold: %d d",
    ["%d дн. · общий"] = "%d d · default",
    ["0 отключает условие. Пустой «Офлайн» использует общий срок."] = "0 disables the setting. Leave Offline blank to use the guild default.",
    ["Изменения сохраняются при выходе из поля."] = "Changes are saved when you leave a field.",
    ["Неактивность"] = "Inactivity",
    ["дн."] = "days",
    ["В очереди: %d. Следующий: %s"] = "In queue: %d. Next: %s",
    ["Очередь пока пуста"] = "The queue is empty",
    ["%d / %d байт"] = "%d / %d bytes",
    ["В гильдию вступил %s. Открыть приветствие: /gwelcome"] = "%s joined the guild. Open greetings with /gwelcome",
    ["Чат сейчас ограничен. Попробуй позже."] = "Chat is restricted. Try again later.",
    ["Не удалось открыть игровой чат."] = "Could not open game chat.",
    ["Ждём подтверждение предыдущего приветствия."] = "Waiting for the previous greeting to be confirmed.",
    ["Не удалось открыть поле чата гильдии."] = "Could not open the guild chat box.",
    ["Клиент не переключил чат на канал гильдии."] = "The client did not switch to guild chat.",
    ["Не удалось подтвердить черновик. Проверь текст и канал чата."] = "Could not verify the draft. Check the text and chat channel.",
    ["Приветствие в гильдии"] = "Guild greeting",
    ["Шаблон: {name} — имя новичка, {guild} — гильдия"] = "Template: {name} for the new member, {guild} for the guild",
    ["Введи обычный текст приветствия без команд и разметки."] = "Enter plain greeting text without commands or markup.",
    ["Вставить в чат"] = "Draft in chat",
    ["Рекрутинг"] = "Recruitment",
    ["Поиск Who ещё не запускался."] = "No Who search has run yet.",
    ["Режим игры отключил список Who."] = "This game mode disabled the Who list.",
    ["Список Who недоступен в режиме киоска."] = "The Who list is unavailable in kiosk mode.",
    ["Штатный Who вернул игроков из другой зоны."] = "Built-in Who returned players from a different zone.",
    ["Штатный Who вернул игроков вне диапазона."] = "Built-in Who returned players outside the range.",
    ["Штатный Who: за %d сек. не пришло событие WHO_LIST_UPDATE."] = "Built-in Who: no WHO_LIST_UPDATE after %d sec.",
    ["Результат штатного Who устарел. Обнови список."] = "The built-in Who results are stale. Refresh the list.",
    ["из другой зоны"] = "from another zone",
    ["вне диапазона"] = "outside the range",
    ["Штатный Who"] = "Built-in Who",
    ["Прямой Who"] = "Direct Who",
    [": получен список "] = ": received a list ",
    [", жду подходящий ответ."] = ", waiting for matching results.",
    ["Прямой Who: получено %d из %d."] = "Direct Who: received %d of %d.",
    ["Другой поиск /who прервал запрос. Повтори поиск после паузы."] = "Another /who search interrupted the request. Try again after the cooldown.",
    ["Штатный Who отправил прежний запрос. Подожди и повтори поиск."] = "Built-in Who sent the previous query. Wait and try again.",
    ["Запросы Who перекрылись. Подожди и повтори штатный поиск."] = "Who requests overlapped. Wait and repeat the built-in search.",
    ["Штатный Who: запрос замечен, жду WHO_LIST_UPDATE."] = "Built-in Who: request detected, waiting for WHO_LIST_UPDATE.",
    ["Другой запрос /who сменил список. Повтори штатный поиск."] = "Another /who query changed the list. Repeat the built-in search.",
    ["Прямой Who: окно сменило маршрут результатов, жду ответ."] = "Direct Who: the window rerouted the results. Waiting for a reply.",
    ["Сортировка прервала ожидание штатного Who. Повтори поиск."] = "Sorting interrupted built-in Who. Run the search again.",
    ["Список /who изменился при сортировке. Повтори поиск."] = "Sorting changed the /who list. Run the search again.",
    ["маршрут Who уже включён"] = "Who routing already enabled",
    ["штатное окно Who"] = "built-in Who window",
    ["маршрут Who включён на время запроса"] = "Who routing enabled for this request",
    ["Клиент не дал прочитать результаты /who."] = "The client did not allow reading /who results.",
    ["Штатный Who: получено %d из %d. Можно импортировать."] = "Built-in Who: received %d of %d. Ready to import.",
    ["Клиент заблокировал /who. Попробуй «Открыть Who»."] = "The client blocked /who. Try Open Who.",
    ["Клиент заблокировал штатный Who. Проверь, работает ли его поиск без других аддонов."] = "The client blocked built-in Who. Check whether it works with other addons disabled.",
    ["Дождись окончания текущего /who."] = "Wait for the current /who search.",
    ["Дождись ответа штатного Who."] = "Wait for the built-in Who results.",
    ["Сначала обнови список в штатной вкладке Who, затем нажми «Импорт Who»."] = "Refresh the built-in Who list, then click Import Who.",
    ["Некорректный запрос /who."] = "Invalid /who query.",
    ["Открой штатный Who после боя."] = "Open built-in Who after combat.",
    ["В этом клиенте недоступен импорт из штатного Who."] = "This client cannot import built-in Who results.",
    ["Подожди %d сек. перед новым поиском Who."] = "Wait %d sec. before searching Who again.",
    ["Открой вкладку Who вручную, обнови список и нажми «Импорт Who»."] = "Open the Who tab manually, refresh the list, then click Import Who.",
    ["Не удалось показать вкладку Who. Открой её вручную."] = "Could not open the Who tab. Open it manually.",
    ["Штатный Who открыт. Введи запрос в его поле поиска вручную."] = "Built-in Who is open. Enter the query manually.",
    ["Штатный Who открыт. Нажми Search или Enter в его окне."] = "Built-in Who is open. Press Search or Enter there.",
    ["Поиск /who недоступен в этом клиенте."] = "/who search is unavailable in this client.",
    ["Повтори поиск /who после боя."] = "Run /who again after combat.",
    ["Поиск /who уже идёт."] = "A /who search is already running.",
    ["Закрой окно поиска группы."] = "Close the group finder.",
    ["До следующего /who: %d сек."] = "Next /who in %d sec.",
    ["Другой поиск /who прервал подготовку запроса. Повтори поиск после паузы."] = "Another /who search interrupted query setup. Try again after the cooldown.",
    ["Прямой Who не может направить результаты в окно. Попробуй «Открыть Who»."] = "Direct Who cannot route results to the window. Try Open Who.",
    ["Не удалось подтвердить отправку /who. Попробуй «Открыть Who»."] = "Could not confirm the /who request. Try Open Who.",
    ["Не удалось запустить /who. Попробуй «Открыть Who»."] = "Could not run /who. Try Open Who.",
    ["Прямой Who: SendWho вызван, жду WHO_LIST_UPDATE ("] = "Direct Who: SendWho called, waiting for WHO_LIST_UPDATE (",
    ["WoW вернул игроков из другой зоны."] = "WoW returned players from another zone.",
    ["WoW вернул игроков вне указанного диапазона."] = "WoW returned players outside the requested range.",
    ["Прямой Who: за %d сек. не пришло событие WHO_LIST_UPDATE."] = "Direct Who: no WHO_LIST_UPDATE after %d sec.",
    [" Во время поиска изменился маршрут результатов."] = " Result routing changed during the search.",
    ["Некорректный диапазон поиска /who."] = "Invalid /who search range.",
    ["Не удалось подтвердить ответ /who. Повтори этот диапазон."] = "Could not verify the /who results. Search this range again.",
    ["Ответ /who пришёл для другого диапазона. Повтори поиск."] = "/who returned a different range. Repeat the search.",
    ["Этот ответ /who устарел. Повтори текущий диапазон."] = "The /who results are stale. Search the current range again.",
    ["Во Who есть результаты, но не удалось их прочитать. Повтори диапазон."] = "Who returned results that could not be read. Search the range again.",
    [" Следующий диапазон: %d–%d."] = " Next range: %d–%d.",
    [" На одном или нескольких уровнях Who показал только часть списка. Сузь поиск по зоне."] = " Who returned a partial list for one or more levels. Narrow the search by zone.",
    [" Часть результатов WoW не удалось прочитать. Повтори поиск, чтобы обновить список."] = " Some WoW results could not be read. Search again to refresh the list.",
    [" Все диапазоны проверены."] = " All ranges checked.",
    [" Список содержит до %d недавно найденных игроков."] = " The list holds up to %d recently found players.",
    ["Сообщение не может начинаться с команды /."] = "The message cannot begin with a slash command.",
    ["Введи обычный текст без ссылок, разметки и управляющих символов."] = "Enter plain text without links, markup or control characters.",
    ["В тексте есть повреждённый символ UTF-8."] = "The text contains invalid UTF-8.",
    ["Введи шаблон сообщения."] = "Enter a message template.",
    ["Шаблон длиннее 255 байт."] = "The template exceeds 255 bytes.",
    ["Готовое сообщение длиннее 255 байт."] = "The resulting message exceeds 255 bytes.",
    ["Не удалось определить имя игрока."] = "Could not identify the player name.",
    ["Для общего чата используй только {guild}."] = "Only use {guild} in the General announcement.",
    ["Не удалось проверить кандидата."] = "Could not verify the candidate.",
    ["Есть ответ в очереди."] = "A reply is already queued.",
    ["Отправка не подтверждена · ждём выбранный срок."] = "Delivery unconfirmed · repeat cooldown active.",
    ["Уже писали · без повторов"] = "Already contacted · no repeats",
    ["Недавно уже писали."] = "Already contacted recently.",
    ["Ответ уже отсутствует."] = "The reply is no longer available.",
    ["Язык"] = "Language",
    ["Шрифт"] = "Font",
    ["Шрифт игры"] = "Game font",
    ["Язык интерфейса"] = "Interface language",
    ["Набор шаблонов"] = "Template set",
    ["Набор · %s"] = "Set · %s",
    ["Свой текст сохраняется в выбранном наборе. Если его нет, используется стандартный."] = "Each set uses its saved text or the built-in default.",
    ["Авто (%s)"] = "Auto (%s)",
}

Localization.Options = { "auto", "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "ptBR", "koKR", "ruRU", "zhCN", "zhTW" }
local names = {
    enUS = "English", deDE = "Deutsch", esES = "Español (España)", esMX = "Español (Latinoamérica)",
    frFR = "Français", itIT = "Italiano", ptBR = "Português (Brasil)",
    koKR = "한국어", ruRU = "Русский", zhCN = "简体中文", zhTW = "繁體中文",
}
local fallbackNames = { koKR = "Korean", zhCN = "Chinese (Simplified)", zhTW = "Chinese (Traditional)" }
local scriptFonts = {
    koKR = "Fonts\\2002.TTF",
    zhCN = "Fonts\\ARKai_T.ttf",
    zhTW = "Fonts\\bHEI00M.ttf",
}
local native = type(GetLocale) == "function" and GetLocale() or "ruRU"
local clientLocale = names[native] and native or "enUS"
local catalogs = { enUS = english }
local bindings = setmetatable({}, { __mode = "k" })
local fonts = setmetatable({}, { __mode = "k" })
local observers, fontObservers = {}, {}
local messageObservers = {}
local scriptFontPaths = {}
local findScriptFont, fontProbe, baselineAvailable
local fontService = addon.Fonts
local previewLocale, previewFont
local fontAvailability = {}
local fontChoiceAvailable
local isSecret = issecretvalue or function() return false end

local function savedSettings()
    local db = GuildWelcomeForeverDB
    if not isSecret(db) and type(db) == "table" then return db end
end

function Localization.AddTranslations(locale, translations)
    catalogs[locale] = translations
end

function Localization.Get()
    local db = savedSettings()
    local saved = db and db.forceLocale
    if isSecret(saved) then return "auto" end
    if saved == "enGB" then return "enUS" end
    return names[saved] and saved or "auto"
end

function Localization.Resolve(value)
    value = value or Localization.Get()
    return value == "auto" and clientLocale or value
end

local function displayLocale()
    return Localization.Resolve(previewLocale)
end

function Localization.GetMessageLanguage()
    local db = savedSettings()
    local saved = db and db.messageLocale
    return not isSecret(saved) and names[saved] and saved or "auto"
end

function Localization.MessageLocale()
    local saved = Localization.GetMessageLanguage()
    return saved == "auto" and Localization.Resolve() or saved
end

local function readableLocale(locale)
    if scriptFonts[locale] and not baselineAvailable() and findScriptFont(locale) == false then return "enUS" end
    return locale
end

local function translated(source, locale)
    locale = readableLocale(locale)
    if locale == "ruRU" then return source end
    local catalog = catalogs[locale]
    if locale == "esMX" and not (catalog and catalog[source]) then catalog = catalogs.esES end
    return (catalog and catalog[source]) or english[source] or source
end

function Localization.Text(source)
    return translated(source, Localization.Resolve())
end

function Localization.PreviewText(source)
    return translated(source, displayLocale())
end

function Localization.Name(value, fontAvailable)
    local locale = Localization.Resolve(value)
    local canShowNative = fontAvailable ~= false
    local name = (not canShowNative and fallbackNames[locale]) or names[locale]
    if value == "auto" then
        return Localization.Text("Авто (%s)"):format(name)
    end
    return name
end

local function setScriptFont(control, path, size)
    local ok, result = pcall(control.SetFont, control, path, size, "")
    if not ok or isSecret(result) or result == false then return false end
    local read, effective, actualSize = pcall(control.GetFont, control)
    if not read or isSecret(effective) or type(effective) ~= "string" then return false end
    return effective:lower():gsub("/", "\\") == path:lower():gsub("/", "\\")
        and not isSecret(actualSize) and type(actualSize) == "number" and math.abs(actualSize - size) < 0.01
end

local function getFontProbe()
    if fontProbe == nil and type(CreateFont) == "function" then
        local ok, probe = pcall(CreateFont, "GuildWelcomeForeverLocaleFontProbe")
        fontProbe = ok and not isSecret(probe) and probe or false
    end
    return fontProbe
end

baselineAvailable = function()
    local face = fontService and fontService.SharedBaseline()
    return face and fontChoiceAvailable(face.id, "enUS") and face.path
end

findScriptFont = function(locale)
    if scriptFontPaths[locale] ~= nil then return scriptFontPaths[locale] end
    if not getFontProbe() then return nil end
    local path = scriptFonts[locale]
    if setScriptFont(fontProbe, path, 14) then
        scriptFontPaths[locale] = path
    elseif locale == clientLocale and type(STANDARD_TEXT_FONT) == "string"
        and setScriptFont(fontProbe, STANDARD_TEXT_FONT, 14) then
        scriptFontPaths[locale] = STANDARD_TEXT_FONT
    else
        scriptFontPaths[locale] = false
        if fontService then
            for _, face in ipairs(fontService.List(locale)) do
                if fontChoiceAvailable(face.id, locale) then
                    scriptFontPaths[locale] = face.path
                    break
                end
            end
        end
    end
    return scriptFontPaths[locale]
end

local function applyFont(control, size, value)
    local locale = value and Localization.Resolve(value) or displayLocale()
    local font = fonts[control]
    local hoverFont = previewFont
    local function isCurrent()
        return fonts[control] == font and (value and Localization.Resolve(value) or displayLocale()) == locale
            and previewFont == hoverFont
    end
    if fontService then
        local id = font.sample or (hoverFont or Localization.GetFontChoice())
        local face = fontService.Get(id, locale)
        if face and fontChoiceAvailable(id, locale) and isCurrent()
            and setScriptFont(control, face.path, size) then return isCurrent() end
        if not isCurrent() then return false end
        if font.sample == "auto" then
            local path = baselineAvailable()
            if not isCurrent() then return false end
            if path and setScriptFont(control, path, size) then return isCurrent() end
        end
        if not isCurrent() then return false end
    end
    local scriptFont = scriptFonts[locale]
    if scriptFont then
        local path = findScriptFont(locale)
        if not isCurrent() then return false end
        if path ~= false and setScriptFont(control, path or scriptFont, size) then return true end
        if not isCurrent() then return false end
        if path == nil and clientLocale == locale and type(STANDARD_TEXT_FONT) == "string" then
            if setScriptFont(control, STANDARD_TEXT_FONT, size) then return true end
            if not isCurrent() then return false end
        end
        if path == nil and value == nil then scriptFontPaths[locale] = false end
        local shared = baselineAvailable()
        if not isCurrent() then return false end
        if shared and setScriptFont(control, shared, size) then return isCurrent() end
    end
    if not setScriptFont(control, "Fonts\\ARIALN.TTF", size) and isCurrent() and type(STANDARD_TEXT_FONT) == "string" then
        setScriptFont(control, STANDARD_TEXT_FONT, size)
    end
    return not scriptFont
end

function Localization.Font(control, size, value, sample)
    local previous = fonts[control]
    fonts[control] = { size = size, value = value, sample = sample or (previous and previous.sample) }
    return applyFont(control, size, value)
end

-- Player names and free text can use a different script from the interface.
function Localization.KeepReadable(control)
    local font = fonts[control]
    if font then Localization.Font(control, font.size, font.value, "auto") end
end

local function repaint(textChanged, choiceOnly)
    for control, font in pairs(fonts) do
        if not choiceOnly or not font.sample then applyFont(control, font.size, font.value) end
    end
    if textChanged then
        for control, source in pairs(bindings) do control:SetText(translated(source, displayLocale())) end
    end
end

function Localization.GetFontChoice()
    local db = savedSettings()
    local id = db and db.recruiterFont
    return not isSecret(id) and type(id) == "string" and id or "auto"
end

fontChoiceAvailable = function(id, locale)
    if isSecret(id) or type(id) ~= "string" then return false end
    if id == "auto" then return true end
    local face = fontService and fontService.Get(id, locale)
    if not face then return false end
    local available = fontAvailability[face.path]
    if available == nil then
        local probe = getFontProbe()
        if not probe then return false end
        available = setScriptFont(probe, face.path, 14)
        fontAvailability[face.path] = available
    end
    return available
end

function Localization.ListFonts()
    local locale = Localization.Resolve()
    local choices = fontService and fontService.List(locale) or {}
    local available = {}
    for _, face in ipairs(choices) do
        if fontChoiceAvailable(face.id, locale) then available[#available + 1] = face end
    end
    return available
end

local function fontFavorites()
    local db = savedSettings()
    local list = db and db.recruiterFontFavorites
    if not isSecret(list) and type(list) == "table" then return list end
end

function Localization.IsFontFavorite(id)
    local list = fontFavorites()
    if not list then return false end
    local saved = list[id]
    return not isSecret(saved) and saved == true
end

function Localization.ToggleFontFavorite(id)
    local db = savedSettings()
    if not db or not fontService or not fontService.Get(id, Localization.Resolve()) then return false end
    local list = fontFavorites()
    if not list then
        list = {}
        db.recruiterFontFavorites = list
    end
    list[id] = not Localization.IsFontFavorite(id) or nil
    return true
end

function Localization.EffectiveFontChoice()
    local id = Localization.GetFontChoice()
    return fontChoiceAvailable(id, Localization.Resolve()) and id or "auto"
end

function Localization.FontChoiceName(id)
    local locale = Localization.Resolve()
    local face = fontService and fontService.Get(id, locale)
    if face and fontChoiceAvailable(id, locale) then return face.name end
    return Localization.Text("Авто (%s)"):format(Localization.Text("Шрифт игры"))
end

function Localization.SetFontChoice(id)
    local db = savedSettings()
    if not db or not fontChoiceAvailable(id, Localization.Resolve()) then return false end
    db.recruiterFont = id ~= "auto" and id or nil
    previewFont = nil
    repaint(false, true)
    return true
end

function Localization.PreviewFont(id)
    if not fontChoiceAvailable(id, Localization.Resolve()) then id = nil end
    if previewFont == id then return end
    previewFont = id
    repaint(false, true)
end

function Localization.PreviewLanguage(id)
    if isSecret(id) or (id ~= "auto" and not names[id]) then id = nil end
    if previewLocale == id then return end
    previewLocale = id
    repaint(true)
end

function Localization.RefreshFonts()
    local previous = readableLocale(displayLocale())
    if fontService and fontService.Refresh() then
        fontAvailability = {}
        scriptFontPaths = {}
        previewFont = nil
        -- Script availability changes both translated labels and native language names.
        local changed = previous ~= readableLocale(displayLocale())
        repaint(changed)
        for control in pairs(fonts) do
            if type(control.templatePaint) == "table" then
                control.templateLocale = nil
                Localization.PaintTemplateSet(control)
            end
        end
        -- Other language names can change even when the interface language stays readable.
        for _, observer in ipairs(changed and observers or fontObservers) do observer() end
    end
end

function Localization.PaintTemplateSet(control)
    local locale, interface = Localization.MessageLocale(), Localization.Resolve()
    if control.templateLocale == locale and control.templateInterface == interface then return end
    local paint = {}
    control.templatePaint = paint
    local hasFont = Localization.Font(control, 13, nil, "auto")
    if control.templatePaint ~= paint or Localization.MessageLocale() ~= locale or Localization.Resolve() ~= interface then return end
    control.templateLocale, control.templateInterface = locale, interface
    local nativeName = hasFont and (baselineAvailable() or locale == interface or not scriptFonts[locale])
    control:SetText(Localization.Text("Набор · %s"):format(Localization.Name(locale, nativeName)))
end

function Localization.Bind(control, source)
    bindings[control] = english[source] and source or nil
    control:SetText(translated(source, displayLocale()))
end

function Localization.Observe(callback, dependsOnFonts)
    observers[#observers + 1] = callback
    if dependsOnFonts then fontObservers[#fontObservers + 1] = callback end
end

function Localization.ObserveMessages(callback)
    messageObservers[#messageObservers + 1] = callback
end

function Localization.SetMessageLanguage(value)
    local db = savedSettings()
    if not db or isSecret(value) or (value ~= "auto" and not names[value]) then return false end
    if Localization.GetMessageLanguage() == value then return true end
    db.messageLocale = value
    for _, observer in ipairs(messageObservers) do observer() end
    return true
end

function Localization.Set(value)
    local db = savedSettings()
    if not db or isSecret(value) or (value ~= "auto" and not names[value]) then return false end
    local saved = db.forceLocale
    Localization.PreviewLanguage(nil)
    if not isSecret(saved) and saved == value then return true end
    local oldMessageLocale = Localization.MessageLocale()
    db.forceLocale = value
    repaint(true)
    if Localization.MessageLocale() ~= oldMessageLocale then
        for _, observer in ipairs(messageObservers) do observer() end
    end
    for _, observer in ipairs(observers) do observer() end
    return true
end
