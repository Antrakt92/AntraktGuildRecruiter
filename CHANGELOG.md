# Antrakt Guild Recruiter changelog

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
