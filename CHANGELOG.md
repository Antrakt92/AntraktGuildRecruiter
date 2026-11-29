# Antrakt Guild Recruiter changelog

## Unreleased

- General chat announcements follow the interface language. Save separate custom templates for each language or reset to the translated default.
- Enable or disable General announcements and choose a 15-, 30-, 60-, or 120-minute interval.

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
