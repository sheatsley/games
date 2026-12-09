# Switchboard

An [AutoHotkey](https://www.autohotkey.com) script that reroutes your keys while you play. It:

- **Remaps keys on the fly.** Turn any key or mouse button into a hold toggle, a spam toggle, a remap to another key, or a recorded macro, from inside the game and without restarting anything.
- **Remembers each game.** Mappings are saved per game and load automatically whenever that game is focused.
- **Shows what's mapped.** A small keystroke overlay draws each mapped key, in its usual keyboard position and colored by mapping type. Beeps confirm every action, so Switchboard still works in exclusive fullscreen, where the overlay can't appear.

It grew out of the toggles in my older Heroes of the Storm script, generalized for any game: right-click as a toggle to look around in World of Warcraft, mouse buttons remapped to Alt for Age of Empires hotkeys, and toggled or spammed abilities in Heroes of the Storm.

## Requirements

- Windows
- [AutoHotkey v2.0](https://www.autohotkey.com) or later

## Setup

Switchboard only acts inside the games listed in `games.txt`, one executable per line, next to the script. Keeping the list in its own file means updating `switchboard.ahk` never touches it. Out of the box it lists Heroes of the Storm, World of Warcraft (retail and Classic), and Age of Empires II, III, and IV. To add a game, start it, open **Window Spy** from the AutoHotkey tray menu, and add the executable shown after `ahk_exe`. You can open the file with **Edit Games** in the tray menu. Changes take effect as soon as you save. Lines starting with `#`, and anything after a `#`, are comments.

Then run `switchboard.ahk`. It sits in the tray and waits; the first time a listed game is focused, a low-high beep means its profile loaded. To start Switchboard when you log in, put a shortcut to it in `shell:startup`.

## Usage

Inside a listed game, these keys belong to Switchboard and never reach the game:

| Keys | What it does |
| --- | --- |
| `F2`, *key* | Makes *key* a **hold toggle**: press it once to hold it down, and again to release it. |
| `F3`, *key* | Makes *key* a **spam toggle**: press it once to start pressing it repeatedly, and again to stop. To set the speed, scroll before pressing *key*: up for faster, down for slower. The beep pitch rises with speed. The next spam key starts from the last speed you set, and pressing `F3` on a spam key again changes its speed. |
| `F4`, *key1*, *key2* | **Remaps** *key1* so pressing it sends *key2* instead. Holding works too. |
| `F5` … `F5` | **Records a macro** (see below). |
| `Delete`, *key* | Unbinds *key*. |
| `Delete`, `Delete` | Unbinds every key for this game. |
| `Home` | **Pauses** or resumes every mapping. Pausing releases anything held down, and the overlay turns white. |

A *key* can be any keyboard key or a mouse button (left, right, middle, back, or forward). Each key has one mapping at a time, and binding it again replaces the old one. After a command key, Switchboard waits 5 seconds for the next key. Pressing another command key cancels.

### Macros

Press `F5`, play the sequence you want, then press `F5` again. Keys reach the game as usual while you record. The first key you press, together with any modifiers held at that moment, becomes the macro's trigger. If you press Shift+Q and then G two seconds later, pressing Shift+Q from then on replays Shift+Q, then G two seconds later. Timing is kept, including the pause before your second `F5`, so a macro takes as long as you took to record it. Pressing the trigger again while the macro plays does nothing.

`Home` or `Delete` during a recording discards it. Mouse movement isn't recorded, only buttons.

### Beeps

| Beep | Meaning |
| --- | --- |
| Low, high | A game's profile loaded (first time it's focused this session) |
| High, high | Waiting for a key, or a mapping was saved |
| High, high, high | Recording a macro |
| High, low | One key unbound |
| High, mid, low | Every key unbound |
| Low, low | Cancelled, timed out, or nothing to do |
| Long high | Paused or resumed |

### Overlay

The overlay sits in the bottom-left corner of the screen. It draws only mapped keys, each where it would be on a full keyboard, so gaps stand in for unmapped keys. The mouse sits just right of the main keys.

| Color | Mapping |
| --- | --- |
| Yellow | Hold toggle (`F2`) |
| Orange | Spam toggle (`F3`) |
| Red | Remap (`F4`) |
| Green | Macro (`F5`) |
| White | Everything, while paused |

A mapped key brightens while you hold it down. Clicks pass through the overlay, and it never takes focus from the game. It appears over games running windowed or borderless windowed, but not exclusive fullscreen. Keys outside the drawn layout, such as the numpad, still work but aren't drawn.

## Profiles

Mappings are saved to `profiles.ini` next to the script, in one section per game executable:

```ini
[Wow.exe]
map1=RButton toggle
map2=q spam 250
map3=XButton1 remap LAlt
map4=e macro + 0/d/LShift 0/d/e 80/u/e 100/u/LShift 1820/d/g 60/u/g 440/end
```

Spam entries store milliseconds between presses. Macro entries store the trigger's modifiers (`-` for none), then each step as *delay*/*d or u*/*key*. To edit profiles by hand, choose **Edit Profiles** from the tray menu, then **Reload Script** to pick up your changes.

## Configuration

Apart from the game list, everything is set at the top of `switchboard.ahk`:

- **Keys:** `pauseKey`, `unbindKey`, `toggleKey`, `spamKey`, `remapKey`, `macroKey`
- **Spam:** `spamRate` (default 250 ms), `spamLimits`, `spamStep`
- **Timing:** `captureTimeout`
- **Overlay:** `overlayEnabled`, `overlayScale`, `overlayMargin`, `overlaySlant` (0 for upright keys), `overlayFont`, `heldBrightness` (negative values darken instead), and colors

Spam toggles and macros send more than one action per key press, which some games' terms of service forbid. Use them at your own risk.

## How it works

- **Mappings** are AutoHotkey hotkeys created and removed at runtime. Each one is active only while its game is focused, nothing is paused, and Switchboard isn't waiting for a key. Remaps send the target key's press and release separately, so holding works. Toggles ignore key auto-repeat.
- **Waiting for a key** uses an `InputHook` that blocks the key from the game. Mouse buttons, which `InputHook` can't see, are caught by temporary hotkeys.
- **Macros** are recorded with high-resolution timestamps and played back on timers, so pausing or unbinding can stop one partway through.
- **The overlay** is a click-through layered window drawn with GDI+ and shown with per-pixel transparency.
