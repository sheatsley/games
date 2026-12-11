# Switchboard ledger

Kept in sync with the project ledger.

## Threads

- Restructure repo as Switchboard: PR 1 squash-merged 2026-12-09; PR 2 (ledger update) merged. Done.
- Update ledger for merged PRs: PR 3 merged 2026-12-09 (prmerge "Merged" status, workflow ownership), then a final ledger tidy. Done.
- Add Waiting on Ryan ledger section: adopts the standard section from `claude/templates/waiting-on-ryan.md` in `sheatsley/dotfiles`.

## Waiting on Ryan

None.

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
- 2026-12-09: `main` uses classic branch protection: signed commits required, rules enforced for admins, force pushes and deletions blocked. Pull requests are not required, because `prmerge` pushes the squashed commit itself. `prmerge` works on `main`. Until 2026-12-09 `prmerge` left PRs shown as "Closed"; it now pushes Ryan's signed squash commit to the PR branch and then to `main`, so GitHub shows PRs as "Merged" and threads archive themselves.
- 2026-12-09: The "Claude workflow management" project owns workflow changes (global CLAUDE.md and settings, the cloud setup script, `prmerge`, hooks, attribution rules, templates). Nothing about them is changed from this project.
- 2026-12-11: Anything only Ryan can do or decide goes under `## Waiting on Ryan` (format in `claude/templates/waiting-on-ryan.md` in `sheatsley/dotfiles`), which his Reminders sync reads. The heading stays with `None.` when nothing is waiting.
