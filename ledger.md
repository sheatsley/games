# Switchboard ledger

Kept in sync with the project ledger.

## Open TODOs

(none)

## Ideas (none decided)

- Reload `profiles.ini` automatically when it's hand-edited (the focused game's profile would need swapping while active).
- Tint toggles that are currently on (right-click held, a key spamming).
- A faint mouse outline behind mapped mouse buttons.
- Draw the numpad on the overlay.
- Put the overlay on the game's monitor instead of the primary one.
- Periodically push the overlay back on top, if a game ever covers it.

## Decisions

- 2026-12-08: The project is renamed Understudy -> Switchboard (script `switchboard.ahk`, repo `switchboard`). Default branch is `main`. The tool is the repo root; the older analyses and per-game scripts (`cats`, `darkscrape`, `whitescrape`, `hots`, `diablo`) were removed and remain in history.
- 2026-12-08: No coding or comment style is declared; code style is Claude's call.
- 2026-12-09: `main` uses classic branch protection: signed commits required, rules enforced for admins, force pushes and deletions blocked. Pull requests are not required, because `prmerge` pushes the squashed commit itself. `prmerge` works on `main`.
