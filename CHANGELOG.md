# Antrakt Guild Recruiter changelog

## 1.18.0 — 2026-12-27

- Shift-click **Font** in recruitment settings to search and compare fonts with a compatible version of Antrakt Fonts. A regular click still opens the quick list.
- The font list recovers if the catalog is temporarily unavailable. Reopening the picker prevents an old selection from overriding your new choice.
- Starting recruitment with General announcements turned off keeps your unsaved announcement in the editor. Click **Save** to keep it for later.
- Replies such as “Thanks, but no” and “Спасибо, но нет!” now clear pending requests. Questions about raids and replies such as “Я не против” leave them open.
- After a reload, muted reply alerts stay muted. Damaged settings no longer turn on General posts or restart recruitment with unintended search or pacing settings.
- Incomplete contact records and uncertain invitation attempts no longer put players back in line for another invite. Valid replies remain available for manual review when their timestamps are unreliable.
- Background searches pause if the addon cannot tell whether the search panel is open. If a zone check fails before a whisper goes out, the player remains eligible for contact.
- If someone leaves and rejoins, a click on their old roster entry can no longer change their rank or remove them. History also ignores confirmations from a different membership.
- Welcome tracking now clears departed members even while the guild name is loading.
- Fixed offline time calculations when the game reports 24 hours alongside a day count. You can reset the level filter even when member levels are unavailable. History no longer shows every entry when it cannot read the search field.

## 1.17.6 — 2026-12-20

- If someone changes their mind, replies such as “No thank you”, “I'm not interested” and “Нет, спс” now clear their pending invite request. Questions and comments about unrelated topics leave it open.
- A player you already welcomed or skipped no longer appears twice when guild chat and the roster spell their name differently. Players with the same name and different member IDs stay separate.
- If the roster changes during a click, the addon cancels the removal or rank change. It also ignores conflicting member IDs in roster and welcome updates.
- Recruitment stays stopped after a reload if the saved level range is invalid or incomplete. Check the levels in Settings before restarting.
- Level, pacing and guild rule fields now accept whole decimal numbers only. A failed read of a rank's offline threshold no longer clears its override.
- Whisper, announcement and welcome editors reject messages made entirely of invisible characters and commands hidden behind them.
- The Guild Log and History scroll indicators now move down as you scroll toward the last entry.
- Adjusted the language and font controls so the Russian template hint fits on smaller screens. Font packs can no longer override the reserved Auto and Antrakt UI Sans choices.

## 1.17.5 — 2026-12-15

- A player using mobile chat no longer appears as inactive when WoW also returns an older offline record for the same character.
- More Russian and English refusals now clear a pending invitation request, including “не приглашай меня”, “я передумала” and “dont invite me”.
- If someone leaves while the addon is processing their join message, they stay out of the welcome queue. They can still be welcomed if they rejoin.
- Saving a whisper and starting recruitment now use the same example name as the preview. This fixes long templates that fit in the preview but failed to save. The addon also skips building a personal preview when no candidate is selected.

## 1.17.4 — 2026-12-14

- The Inactive tab now agrees with Guild statistics when WoW returns conflicting activity for the same character. A conflicting last login no longer counts as proof of inactivity.
- Closing the roster or receiving a roster update during the final click check now cancels the removal or rank change.
- A player who leaves and quickly rejoins can appear in the welcome queue again, even if you skipped the earlier greeting. Delayed lookups from the previous membership no longer put departed players back in the queue.
- An explicit refusal now closes a pending invitation request even if the server clock moved back after a reload.
- Language and template selectors refresh their labels when font support changes, even if the interface language stays the same.
- Recruitment, Who search and guild windows now share combat checks. An error reading combat status no longer interrupts a window drag with a Lua error.

## 1.17.3 — 2026-12-12

- Fixed the Inactive tab showing zero members when WoW had loaded only part of the roster or could not confirm removal permissions. The list and count now include members whose known offline time meets the threshold for their rank.
- You can review those rows while actions are disabled. The addon still checks the roster and your permissions before allowing a removal or rank change.

## 1.17.2 — 2026-12-12

- Roster actions now stop if a public or officer note changes while you click. In New members, Inactive and For promotion, the player must still qualify for the tab and you must still have the relevant permissions.
- After a reload, a server clock rollback can no longer make an old whisper look recent enough to accept a reply as an invite request.
- Preparing a whisper or greeting preserves text entered while WoW checks chat restrictions, even when the chat box cannot report edits.
- Saving the default welcome text by hand now disables the reset button immediately.
- Interface labels and template language names now update when a font becomes available or disappears. Your selected message language stays the same.

## 1.17.1 — 2026-12-11

- Quick and queued guild greetings now share the same checks when preparing chat text, including cleanup if WoW cuts the draft short.
- The native Who window uses the same combat and request checks when opening, filling the search field, and setting focus.
- Removed unused recruitment wrappers and strengthened tests for matching whispers and invite results to the right player when regional name handling changes.

## 1.17.0 — 2026-12-10

- **Auto** now uses the WoW interface font. Choose Antrakt UI Sans or another compatible font in **Recruitment → Settings → Font**. Your saved selection and favorites carry over.
- Guild Recruiter uses the shared Antrakt UI Sans from Antrakt Fonts for mixed-language names and text. If your chosen font is unavailable, the interface falls back to the automatic font and remembers your choice.
- CurseForge installs Antrakt Fonts alongside Guild Recruiter. If you install manually or disable Antrakt Fonts in WoW, Guild Recruiter still runs with the game's fonts.
- The Guild Recruiter download no longer includes a separate copy of the shared font.

## 1.16.0 — 2026-12-10

### Language and fonts

- Choose the interface language in Recruitment Settings. It follows the game language by default, and hovering over a language previews the translation before you select it.
- The new built-in Antrakt UI Sans covers the supported interface languages, including Chinese and Korean. Install the optional Antrakt Fonts addon for more choices. Preview compatible fonts on hover and star your favorites to keep them near the top.
- Character and guild names, reply text, and other mixed-language text stay readable when the selected font lacks the needed characters. If a font is unavailable, the built-in font takes over while your preference is kept.
- The interface language, template set, and font selectors now use the guild window's colors. Click outside a list or press Escape to close it. Spanish recruitment labels fit their controls.

### Recruitment and guild management

- If the client cannot tell whether a chat box is active, recruitment pauses instead of sending while you may be typing.
- Recruitment history keeps contact dates, replies, and counts when differently capitalized versions of the same player name are merged.
- The guild log reports when WoW cannot load it and stops retrying after repeated failures.
- A roster action is cancelled if the roster view changes between pressing and releasing its button.
- The recruitment guide explains how the addon waits for the native Who window.

## 1.15.0 — 2026-12-10

### Recruitment

- **Do not contact** is available beside candidates and replies. It removes the player from outreach and the reply queue for that guild. Manage the list under **Contact exclusions**. Allowing contact again keeps the existing repeat-contact interval.
- **General** now lets you choose whether a custom announcement accepts short replies such as `+`. The choice is saved per template language. **Auto** recognises the built-in prompt. Short replies still require a confirmed post within five minutes.
- The reply matcher handles full-width input such as `＋` and `ＧＩＮＶ。`, and common punctuation. It also recognises explicit guild invitation requests and withdrawals in German, Spanish, French, Italian, Brazilian Portuguese, Korean, and Simplified and Traditional Chinese.
- Press **Escape** on an unsent whisper to release the candidate immediately. A whisper sent with **Enter** stays in progress until WoW confirms it.
- The selected player stays selected when another reply leaves the list and the remaining replies move between pages. Reply class and level stay tied to the same player.
- Confirmed replies survive reloads and server clock corrections and display in receipt order. Older replies stay available for manual invitations, and reloading preserves their original age.
- Repeat-contact delays and General posting intervals survive reloads and clock corrections. A changing General channel cancels the outdated send without using up its interval.
- **Stop** prevents an in-progress General reply from joining the queue. Replies to confirmed private whispers can still arrive after stopping.
- Whisper confirmations, invite results, withdrawals, and guild joins use the originally matched player in the correct guild, including when regional name handling changes. Cancelled or stale invitations leave the other guild’s replies and totals alone.

### Search

- An abandoned `/who` response leaves the search range, candidates, and counts where they were. An overlapping unreadable response cannot undo a valid result already accepted.
- Background search waits while the native Who window is open. Refreshing the candidate list reuses player identities already resolved for that search.

### Guild management

- Click an activity count in **Guild statistics** to open those players in the roster for the selected period. With a partial roster, the view shows how many members WoW has yet to load. The **Inactive** roster tab continues to use the guild’s rank rules.
- Pick a rank directly from the roster dropdown. It supports scrolling and keyboard navigation outside combat and closes when its list is out of date. When WoW provides the rank order without the member’s rank label, the roster can use the name from the guild’s own rank list.
- **History** now keeps up to 100 confirmed actions. Search by name, filter by action, and see previous and new ranks when available. Saved actions stay visible when the server clock is unavailable or moves backwards.
- If a member moves out of the selected class, level, or activity group before you release a row action, the action is cancelled.

### Windows and welcomes

- The guild workspace keeps the latest size, scale, and selected tab if you switch between embedded and standalone views during a resize. It skips a resize when the client cannot provide the necessary geometry or enters combat during the change.
- A queued welcome that loses its chat field during preparation stays in the queue. A leave notice from a previous guild cannot remove someone from the current guild’s welcome queue.
- The new controls use the existing interface languages, including the contact list, General reply setting, activity filters, and history.

### Development

- Run the Lua 5.1 suite with `python tests/check.py`. Pull requests run the same checks automatically.

## 1.14.2 — 2026-12-09

- Resizing the guild workspace keeps the selected reply on screen and the invite command addressed to that player. An invite result received while changing guilds cannot update the wrong guild's reply or count.
- The contact journal keeps confirmed whisper history when a player later replies to a General announcement. An old whisper without a receipt can no longer block a new eligible General reply once the repeat-contact interval has elapsed.
- Press Escape to discard unsaved changes to the inactivity or newcomer threshold. Recruitment and welcome commands can open their standalone panels when the native guild window is temporarily unavailable.
- The Who search stops preparing its request if combat starts during setup. Quick greetings recheck the chat field, channel, and text after updating the chat header.

## 1.14.1 — 2026-12-08

- **Open Who** leaves **Import Who** available in the embedded recruitment tab. A late search or import result after switching guilds cannot update the old guild's queue or statistics.
- Skipped players no longer crowd eligible candidates out of a full list. Conflicting search records no longer combine one class name with a different class icon in candidates or replies.
- Recruitment checks guild, zone, and chat availability before sending. A whisper canceled before sending leaves the player's repeat-contact timer unchanged.
- Entering combat keeps a single guild workspace. Deferred navigation stays with the guild that requested it, and docking a window preserves its standalone position.
- A welcome draft that loses chat focus cannot consume the next welcome when a late confirmation arrives. Changing the interface language preserves labels that have been replaced with literal text.

## 1.14.0 — 2026-12-05

- Open the new **Guild Management** icon on the right of **Guild & Communities** to switch between recruitment, greetings, roster, statistics, guild log, history, and rules in the same window. Closing the workspace restores the previous Blizzard tab and its highlight.
- Minimize the recruitment badge to a movable icon. Hover for status, left-click to restore the badge, or right-click for recruitment settings.
- Open the guild workspace in combat to browse the roster and guild records in read-only mode. Outside combat, the controls for managing members are available again.
- Click a roster column heading to sort. The roster and recruitment lists fit more rows as the window grows, and the guild log and action history scroll with the mouse wheel. History shows the member, action, and timestamp for each saved entry.
- Edit promotion and inactivity thresholds directly in the **Rules** table. See which ranks inherit the guild's default offline threshold.
- Click a level band in **Guild Statistics** to filter the class breakdown and reset it with **All levels**. The activity panel shows counts and shares for active members, inactive members, and members with unavailable activity data.
- Recruitment settings group search, pacing, notifications, and language separately. The whisper and General chat editors show a live preview and the rendered message size. General chat keeps the publishing toggle, interval, and status together.
- **My stats** separates session counts from known whisper and invitation totals. The /who section shows responses, unique players, and result rows separately, and the contact history shows how many recorded players are still within the repeat cooldown.
- Recruitment and welcome drafts share the same check for an active chat edit, preserving an in-progress message. The reply matcher continues to require a recognized affirmative reply before adding an invitation to the queue.

## 1.13.1 — 2026-12-03

- Expired replies disappear from the list with their invite buttons. Follow-up refusals such as `не против, но не сейчас` and `please don't invite me to the guild` clear pending replies. Resolved replies stay closed after a server clock correction and reload.
- General announcements keep their cooldown and five-minute reply window after a server clock correction. Conflicting clock readings after reload cannot reopen an expired reply window.
- A full candidate list keeps players you can contact ahead of those still on cooldown. The recruiter checks the current zone once per status update and checks it again before sending a whisper. Switching tabs keeps the correct rows and actions visible.
- Quick greetings and queued welcomes keep their confirmations separate, including after edits. When the guild changes, the addon can retry clearing an outdated greeting while preserving your own edits.
- The guild journal keeps exact join dates when rounded records overlap and retries a failed request once. A late reply from the previous guild cannot refresh the current guild's journal.

## 1.13.0 — 2026-12-03

- **Greet**, beside **Replies**, picks a short greeting in your message language and puts it in guild chat. Press Enter to send it when you want to say hello.
- **Replies** stays visible and shows recognized invitation replies. Removed **Other replies** and its separate review list. Previously reviewed messages remain eligible only when they match a supported invitation reply.
- Replies recognizes more Russian phrases, including `хм, да можно`, `привет, не против`, `да можно`, `го потраим)`, `инвайть!`, `ну я не отказался бы от ги)`, `привет, а давай` and `Привет. Да, давай`.
- Follow-up refusals such as `нет, не хочу)` and `не инвайть` clear pending replies.

## 1.12.0 — 2026-12-03

- **Other replies** shows unmatched messages from players you whispered in the last 30 minutes. Review a message and move it to the invitation list or dismiss it.
- Added more Russian and English reply variants, including `ДА ДА`, `да, да`, `ЕС)`, `кидай ги`, `прив, хз можн посмотреть` and `yes yes`.
- More requests to hold off, including “Нет, пока что не приглашай” and “Actually, please don't invite me”, clear the pending reply.

## 1.11.0 — 2026-12-03

- Replies recognizes more Russian slang and common typos, including `приглос`, `привет, зови)`, `привет, ну давай)` and `привет, давй`. Common transliterations such as `davai`, `privet, davay` and `priglos` also work after a recent recruitment whisper.
- Recognizes more English requests and casual replies, such as `ginvite`, `invite me into your guild`, `I'm game` and `happy to join`. Smileys between words and combinations such as `Привет ) го)` and `+, кидай инвайт` now work.
- Requests to wait, such as `да, но позже` and `invite me later, please`, remove a pending reply from the queue. Refusals such as `не зови` and `не кидай приглос` do the same.

## 1.10.0 — 2026-12-03

- The close button in Guild Management works during combat. Rank changes and removals are still unavailable during combat.
- Guild Log events show joins, departures, and removals. Invitations count toward the separate leaderboard and personal totals.
- The journal and its leaderboards show class icons and levels when they can be matched to the current roster. Conflicting roster details are left blank.
- Recent guild joins and departures keep their order in tenure estimates even when WoW shows the same rounded time for both.
- More Russian and English recruitment replies appear in Replies, including “Ну, попробуем”, “Можно к вам в ги?” and “Yeah, sure, guild inv please”. Greetings and smileys are accepted in common combinations.
- A reply such as “Нет, не приглашай” or “No thanks, I changed my mind” withdraws a pending reply. Generic English requests such as “Can I get an invite?” require a recent recruitment whisper.

## 1.9.0 — 2026-12-03

- Recruit higher-level players first. As new search results arrive, eligible players move into level order, highest first.
- See candidates in two columns, with each player's level and class icon. Hover for the class name and other available details.
- In Guild statistics, see how many members match the selected level range, how many are online, and what share of the guild they represent.
- Check guild activity over the last 1, 2, 7, or 30 days, or enter any period from 1 to 365 days. The summary distinguishes active members, inactive members, and members whose activity is unknown. Offline estimates use the finer time information WoW provides.
- Candidate rows update as eligibility changes. Guild class rows show when opening the filtered roster is unavailable during combat.
- If WoW blocks a guild invitation, the reply remains available to retry.

## 1.8.1 — 2026-12-02

- Sending the prepared `/ginvite` command in WoW Forever closes that player's reply immediately. Copying the command keeps the reply open. On the compact panel, left-click **Replies** to select the command or right-click to open the list.
- A matching game confirmation or guild-invite error also clears the reply. This covers declined invitations, automatic declines, players already invited or in a guild, and players the guild invite could not find.
- Invitation totals still count confirmed sends with a unique chat receipt. A failed attempt or repeated receipt leaves the total alone.
- Use **Close reply** to clear an older reply you have already handled without sending another invitation.

## 1.8.0 — 2026-12-02

- See the player's level and class icon in **Replies** when WoW provides the details. Hover a row to read the full reply.
- Switch between the roster, guild statistics, guild log, history, and rank rules in one window. The header stays in place. The roster shows levels and class icons, and hovering a member shows their available notes and character details.
- **My stats** shows confirmed invites for the session and in total. Open the guild log from there, or return to **My stats** from the log.
- **Template set** selects the saved text for whispers, General announcements, and welcomes. Each editor shows which set is active.
- Recognize `газ` as a short Russian reply to an invitation. The recruiter window keeps its tabs in place when changing views.

## 1.7.0 — 2026-12-02

- Play a sound when a new recruitment reply arrives. Toggle it under **Advanced → Notify on reply**. A repeated reply keeps its existing queue entry and stays quiet.
- Recognize more Russian and English replies, including greetings, shorthand, and polite questions. For example, `привет, приглашай`, `+, гоу, приглашай, инвайти`, `sure, inv plz`, and `hey there, can I join please?` now work.
- Explicit refusals such as `не инвайти` and `don't invite me yet` withdraw a pending reply. Phrases that ask to join later stay out of the queue.

## 1.6.0 — 2026-12-02

- Open **Guild statistics** for class icons, online counts, the average level, and the level distribution. Drag the level range to update class counts. Click a class to open the roster with the same range.
- Recruitment settings are grouped under **Advanced**, and **My stats** has its own tab. The compact panel gives a clearer view of the current recruitment status.
- The roster shrinks from the bottom after a member is removed, keeping the row buttons in place. Guild management also preserves tracked tenure and protection when duplicate member records are reconciled.
- Fresh `/who` results can withdraw stale recruitment drafts while preserving your edits. Replies retain their order across server clock adjustments, and old contact records keep their invitation status after migration.
- General announcements check that the channel is still current, and welcome drafts stay in the correct chat field. Language selection handles unavailable fonts and invalid saved preferences.

## 1.5.0 — 2026-12-01

- Open **By class** in Guild Management to see class icons, member counts, online counts, and each class’s share of the guild. Select a class to filter the roster. Percentages stay hidden when the game cannot provide a reliable total.
- Switching the message language keeps saved templates and unsaved drafts with the right language. Validation messages use the interface font, and previews use the message font.
- Switching guilds keeps each guild’s level range, whisper delay, and templates with its own profile.
- Welcome entries recover when guild information becomes available again. Recruitment and welcome drafts preserve edits the game chat makes while filling the chat box.

## 1.4.0 — 2026-11-30

- Choose **Message language** separately from the interface language. In Auto mode, default recruitment whispers, General chat announcements, and guild welcomes follow the interface.
- Use localized defaults in 11 languages. Save custom text for each language, switch back to your drafts while editing, or restore the default in each editor.
- Existing custom whispers and welcomes are carried over into the new language-specific settings.

## 1.3.0 — 2026-11-30

- Switch directly between Settings, Candidates, Replies, and Statistics from the top navigation. Settings are grouped, checkbox labels are clickable, and focused fields are easier to spot.
- The compact panel shows when recruitment needs game input, is waiting for a response, or is on cooldown. Pending replies keep the reply button highlighted while a small indicator pulses.
- Candidate lists, replies, and the guild journal fit the number of visible rows. The roster highlights hovered rows, online members, and open Rules or History panels.
- Guild journal refreshes survive combat and retry once if an earlier request never answers. Partial journal data is marked, and readable records still count.
- Guild join events stay with their original guild. Welcome messages recover from brief interruptions in guild data without adding the same newcomer twice.

## 1.2.0 — 2026-11-29

- Guild management has separate day limits for Inactive and New members. Rank rules still control promotion and can override inactivity. Invalid threshold edits keep the previous value.
- Edit, save, or reset the General chat message while recruiting. The next scheduled post uses the saved text at the existing interval.
- Use the mouse wheel to page through Candidates and Replies. Players on a contact cooldown are hidden from Candidates, and the selected player stays on the visible page as the list changes.
- Delayed /who results now expire based on when the game supplied them. Renaming the same guild keeps a search in progress and lets an announcement resume if it fits with the new name.
- Recruitment drafts and welcome messages preserve player edits, even if the player restores the original wording.

## 1.1.0 — 2026-11-29

- General chat announcements follow the interface language. Save a separate message for each language, restore the translated default, or turn announcements off. Choose a 15-, 30-, 60-, or 120-minute interval.
- Changing zones while the General channel is updating no longer sends the announcement to the old channel or starts its cooldown.
- Fixed `/who` losing results or replacing the search filter when requests overlap. Searches now keep the correct guild's settings during a guild change.
- Edited recruitment whispers count toward contact history when the client confirms them. Long names use shorter default wording when needed, and replies to General announcements preserve historical whisper totals.
- Preparing, cancelling, or moving between guilds preserves unrelated chat drafts. Renaming a guild keeps its welcome queue, and roster actions require confirmed permissions.
- The guild journal scales to its own height so it stays full size when there is enough room.

## 1.0.0 — 2026-11-29

First release for World of Warcraft: Forever 1.60.1.

- Find guildless players with `/who` by level and optionally by zone. The movable compact panel shows the queue, whispers, invitations, and replies.
- Customize whisper and General chat templates. General announcements use a 30-minute interval. Set the repeat-contact interval from one day to no repeats.
- Review replies and copy a prepared `/ginvite` command to send in game. Confirmed actions contribute to recruitment statistics.
- Review guild notes, tenure, inactivity, and promotion rules. The guild log shows invitations, joins, departures, and removals available to the client.
- Prepare welcome messages for newcomers and choose the interface language separately from the client locale.

### Limitations

- Game input advances recruitment and General chat announcements. Send guild invitations manually.
- When the join date is unavailable, the time since the first observation is a lower bound on tenure. Dates inferred from the game log are approximate.
- A player may remain in the welcome queue if the client reports their departure only by ID while the queue only has their name.
