# Switchboard

Switchboard is a game-agnostic AutoHotkey v2 script: hold toggles, spam toggles, remaps and macros, with a click-through keystroke overlay and beep feedback. See `README.md` for what it does and how it's used.

## Toolchain

- AutoHotkey v2, Windows only. The whole program is one file, `switchboard.ahk`, with no external libraries.
- Nothing in a cloud or Linux session can run it. AutoHotkey under Wine worked once and later crashed, so don't rely on it; review changes by reading them.

## Layout

- `switchboard.ahk`: the whole program.
- `games.txt`: executables Switchboard acts in, one per line. Ryan's file.
- `profiles.ini`: saved mappings, one section per game executable. Ryan's file.
- `README.md`: user-facing documentation. Keep it in step with behavior changes.
- `ledger.md`: open TODOs, ideas and decisions for this repo.

## Testing

There are no automated tests. Ryan tests on his Windows PC, sometimes over Sunshine/Moonlight streaming. Every PR states what to test in-game.

## Branches

The default branch is `main`. Branch from it and target it.

## Locked decisions

- `games.txt` and `profiles.ini` are Ryan's and tracked. Script changes never edit them.
- AutoHotkey names are case-insensitive, so globals and function names must not collide (`unbindKey` vs `UnbindKey` was a real bug).
- All sends use `{Blind}`.
- `UpdateLayeredWindow` blend settings are passed by pointer (`"UInt*", 0x01FF0000`).
- Keep `KeyWait(..., "T1")` before listening for a key; Sunshine streaming breaks physical key state.
- Command keys: `F2` hold, `F3` spam, `F4` remap, `F5` macro, `Delete` unbind, `Home` pause.
- Flag anything in a change that raises account risk compared with the old `hots.ahk` (in history under `hots/`). Faster spam and macros are the risky parts in Blizzard games; plain toggles have never been flagged.
- Ideas beyond the ask go to Ryan as suggestions (and into `ledger.md`); never build them unasked.
