; Switchboard - a game-agnostic key remapper with a keystroke overlay

; directives
#Requires AutoHotkey >=2.0                                                                    ; require AutoHotkey v2
#SingleInstance Force                                                                         ; replace any running copy when restarted
KeyHistory(0)                                                                                 ; disable key history (unused, and saves overhead)
ListLines(false)                                                                              ; disable line logging for faster hotkeys
A_MaxHotkeysPerInterval := 1000                                                               ; allow fast scrolling without hotkey warnings

; user configuration
gamesFile := A_ScriptDir "\games.txt"                                                         ; executables to work in, one per line
pauseKey := "Home"                                                                            ; pause or resume every mapping
unbindKey := "Delete"                                                                         ; unbind the next key (press twice to unbind every key)
toggleKey := "F2"                                                                             ; turn the next key into a hold toggle
spamKey := "F3"                                                                               ; turn the next key into a spam toggle (scroll first to set speed)
remapKey := "F4"                                                                              ; remap the next key to the key pressed after it
macroKey := "F5"                                                                              ; start or stop recording a macro
spamRate := 250                                                                               ; default time between spammed presses, in milliseconds
spamLimits := [20, 2000]                                                                      ; fastest and slowest spam rates, in milliseconds
spamStep := 0.15                                                                              ; fraction one scroll notch changes the spam rate by
captureTimeout := 5                                                                           ; seconds to wait for a key before cancelling
heldBrightness := 0.5                                                                         ; how much a held key brightens (negative darkens instead)
overlayEnabled := true                                                                        ; show the keystroke overlay
overlayScale := 1.0                                                                           ; overlay size (1.0 draws 40-pixel keys)
overlayMargin := 24                                                                           ; distance from the bottom-left corner of the screen
overlaySlant := 0.15                                                                          ; how far keys lean right (0 is upright)
overlayFont := "Bahnschrift SemiBold Condensed"                                               ; key label font
toggleColor := 0xFFFFD60A                                                                     ; hold toggle color (yellow)
spamColor := 0xFFFF9F0A                                                                       ; spam toggle color (orange)
remapColor := 0xFFFF453A                                                                      ; remap color (red)
macroColor := 0xFF30D158                                                                      ; macro color (green)
pausedColor := 0xFFFFFFFF                                                                     ; color of every key while paused (white)
fillColor := 0x1EFFFFFF                                                                       ; key background (nearly transparent white)
profileFile := A_ScriptDir "\profiles.ini"                                                    ; where mappings are saved per game

; script configuration
games := []                                                                                   ; executables to work in (read from the games file)
gamesVersion := -1                                                                            ; modified time and size of the games file when last read
ReloadGames()                                                                                 ; read the games file
pauseKey := GetKeyName(pauseKey)                                                              ; normalize key names (e.g. Del becomes Delete)
unbindKey := GetKeyName(unbindKey)                                                            ; normalize the unbind key name
toggleKey := GetKeyName(toggleKey)                                                            ; normalize the toggle key name
spamKey := GetKeyName(spamKey)                                                                ; normalize the spam key name
remapKey := GetKeyName(remapKey)                                                              ; normalize the remap key name
macroKey := GetKeyName(macroKey)                                                              ; normalize the macro key name
reservedKeys := [pauseKey, unbindKey, toggleKey, spamKey, remapKey, macroKey]                 ; never mapped
mouseButtons := ["LButton", "RButton", "MButton", "XButton1", "XButton2"]                     ; mappable buttons
typeColors := Map("toggle", toggleColor, "spam", spamColor,
    "remap", remapColor, "macro", macroColor)                                                 ; outline color for each mapping type
beeps := Map(
    "ready", [[261, 100], [523, 100]],                                                        ; low-high: a game's profile loaded
    "listen", [[523, 100], [523, 100]],                                                       ; double-high: waiting for a key
    "bound", [[523, 100], [523, 100]],                                                        ; double-high: mapping saved
    "unbound", [[523, 100], [392, 100]],                                                      ; high-low: one key unbound
    "cleared", [[523, 100], [392, 100], [261, 100]],                                          ; falling triple: every key unbound
    "deny", [[261, 100], [261, 100]],                                                         ; double-low: cancelled or nothing to do
    "pause", [[523, 200]],                                                                    ; long-high: paused or resumed
    "record", [[523, 100], [523, 100], [523, 100]])                                           ; triple-high: recording a macro
labels := Map("``", "~", "LShift", "SHIFT", "RShift", "SHIFT", "LControl", "CTRL",
    "RControl", "CTRL", "LAlt", "ALT", "RAlt", "ALT", "LWin", "WIN", "RWin", "WIN",
    "AppsKey", "MENU", "Space", "", "CapsLock", "CAPS", "Backspace", "BKSP",
    "Escape", "ESC", "PrintScreen", "PRSC", "ScrollLock", "SCRL", "Insert", "INS",
    "Delete", "DEL", "PgUp", "PGUP", "PgDn", "PGDN", "LButton", "", "RButton", "",
    "MButton", "", "XButton1", "", "XButton2", "")                                            ; key labels that differ from the name
layout := BuildLayout()                                                                       ; where every drawable key sits, in key units

; script setup
activeExe := ""                                                                               ; executable of the focused game ("" when no game is focused)
maps := Map()                                                                                 ; mappings for the focused game, keyed by key name
profiles := Map()                                                                             ; mappings for every game seen this session, keyed by executable
profiles.CaseSense := "Off"                                                                   ; executable names are case-insensitive
paused := false                                                                               ; whether every mapping is paused
capturing := false                                                                            ; whether we are waiting for a key to bind
captureMode := ""                                                                             ; "spam" while waiting for a spam key (enables scrolling)
captured := ""                                                                                ; the key or button pressed while capturing
captureHook := ""                                                                             ; the InputHook used while capturing
recording := false                                                                            ; whether a macro is being recorded
recordHook := ""                                                                              ; the InputHook used while recording
recordEvents := []                                                                            ; recorded key presses and releases
recordHeld := Map()                                                                           ; keys currently held while recording
pendingRate := spamRate                                                                       ; spam rate chosen while waiting for a spam key
lastRate := spamRate                                                                          ; most recently used spam rate
DllCall("QueryPerformanceFrequency", "Int64*", &qpcFrequency := 0)                            ; high-resolution timer
gdipToken := StartGdip()                                                                      ; start GDI+ for drawing the overlay
fontStyle := 0                                                                                ; regular label weight (bold if the font falls back)
fontFamily := LoadFontFamily(overlayFont)                                                     ; load the label font
fonts := Map()                                                                                ; label fonts, keyed by size
DllCall("gdiplus\GdipCreateStringFormat", "Int", 0x5000, "Int", 0, "Ptr*", &textFormat := 0)  ; no wrap or clip
DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", textFormat, "Int", 1)                      ; center labels horizontally
DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", textFormat, "Int", 1)                  ; center labels vertically
overlay := Gui("-Caption +E0x80000 +E0x20 +E0x08000000 +AlwaysOnTop +ToolWindow -DPIScale")   ; click-through, never focused
A_IconTip := "Switchboard"                                                                     ; tray icon tooltip
A_TrayMenu.Insert("1&", "Edit Games", EditGames)                                              ; open the games file from the tray
A_TrayMenu.Insert("2&", "Edit Profiles", EditProfiles)                                        ; open the profile file from the tray
A_TrayMenu.Insert("3&")                                                                       ; separator
OnExit(Cleanup)                                                                               ; release held keys when exiting

; hotkey configuration
HotIf(IsCommandable)                                                                          ; command keys work while a game is focused
Hotkey("$" pauseKey, OnPause)                                                                 ; register the pause key
Hotkey("$" unbindKey, OnUnbind)                                                               ; register the unbind key
Hotkey("$" toggleKey, OnBind)                                                                 ; register the toggle key
Hotkey("$" spamKey, OnBind)                                                                   ; register the spam key
Hotkey("$" remapKey, OnBind)                                                                  ; register the remap key
Hotkey("$" macroKey, OnMacro)                                                                 ; register the macro key
HotIf(IsCapturing)                                                                            ; while waiting for a key to bind
for button in mouseButtons                                                                    ; capture mouse buttons (InputHook only sees keys)
    Hotkey("*" button, CaptureMouse.Bind(button))                                             ; register a mouse capture hotkey
Hotkey("*WheelUp", AdjustRate.Bind(-1))                                                       ; scroll up to spam faster
Hotkey("*WheelDown", AdjustRate.Bind(1))                                                      ; scroll down to spam slower
HotIf(IsRecording)                                                                            ; while recording a macro
for button in mouseButtons {                                                                  ; record mouse buttons (InputHook only sees keys)
    Hotkey("~*" button, RecordMouse.Bind(button, "d"))                                        ; record presses
    Hotkey("~*" button " up", RecordMouse.Bind(button, "u"))                                  ; record releases
}
HotIf()                                                                                       ; reset the hotkey context
SetTimer(CheckActive, 250)                                                                    ; watch which game is focused
CheckActive()                                                                                 ; load a profile now if a game is already focused

; functions
; binds a mapping to a key (replacing any existing one), saves it, and redraws the overlay
AddMapping(key, mapping) {
    RemoveMapping(key)                                                                        ; remove any existing mapping first
    maps[key] := InitMapping(mapping)                                                         ; add runtime state and store the mapping
    EnableKey(key, mapping)                                                                   ; register its hotkeys
    SaveProfile()                                                                             ; persist the change
    Redraw()                                                                                  ; show the change
}

; changes the pending spam rate by one scroll notch while waiting for a spam key
AdjustRate(direction, *) {
    global pendingRate
    if captureMode != "spam"                                                                  ; scrolling only matters while binding a spam key
        return
    rate := Round(pendingRate * (1 + spamStep) ** direction)                                  ; scale the rate by one notch
    pendingRate := Min(Max(rate, spamLimits[1]), spamLimits[2])                               ; keep the rate within limits
    captureHook.Timeout := captureTimeout                                                     ; restart the capture timeout
    SoundBeep(Round(523 * Sqrt(250 / pendingRate)), 40)                                       ; higher pitch means faster spam
}

; plays one of the named beep patterns in the beeps map
Beep(name) {
    for tone in beeps[name]                                                                   ; play each tone in order
        SoundBeep(tone[1], tone[2])                                                           ; frequency and duration
}

; returns a lighter (or, with negative heldBrightness, darker) version of an ARGB color
Brighten(color) {
    target := heldBrightness > 0 ? 255 : 0                                                    ; blend toward white or black
    rgb := 0                                                                                  ; the blended red, green, and blue channels
    loop 3 {                                                                                  ; blend each channel
        shift := (A_Index - 1) * 8                                                            ; bit offset of this channel
        channel := (color >> shift) & 0xFF                                                    ; current channel value
        rgb |= Round(channel + (target - channel) * Abs(heldBrightness)) << shift             ; blended value
    }
    return (color & 0xFF000000) | rgb                                                         ; keep the original alpha
}

; returns the position and size of every drawable key, in key units, keyed by key name
BuildLayout() {
    spots := Map()                                                                            ; drawable keys, keyed by name
    spots.CaseSense := "Off"                                                                  ; key names are case-insensitive
    rows := [                                                                                 ; x, y, and keys (with widths where not 1) for each run of keys
        [0, 0, ["Escape"]],
        [2, 0, ["F1", "F2", "F3", "F4"]],
        [6.5, 0, ["F5", "F6", "F7", "F8"]],
        [11, 0, ["F9", "F10", "F11", "F12"]],
        [0, 1.25, ["``", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", ["Backspace", 2]]],
        [0, 2.25, [["Tab", 1.5], "q", "w", "e", "r", "t", "y", "u", "i", "o", "p", "[", "]", ["\", 1.5]]],
        [0, 3.25, [["CapsLock", 1.75], "a", "s", "d", "f", "g", "h", "j", "k", "l", ";", "'", ["Enter", 2.25]]],
        [0, 4.25, [["LShift", 2.25], "z", "x", "c", "v", "b", "n", "m", ",", ".", "/", ["RShift", 2.75]]],
        [0, 5.25, [["LControl", 1.25], ["LWin", 1.25], ["LAlt", 1.25], ["Space", 6.25],
            ["RAlt", 1.25], ["RWin", 1.25], ["AppsKey", 1.25], ["RControl", 1.25]]],
        [19, 0, ["PrintScreen", "ScrollLock", "Pause"]],
        [19, 1.25, ["Insert", "Home", "PgUp"]],
        [19, 2.25, ["Delete", "End", "PgDn"]],
        [20, 4.25, ["Up"]],
        [19, 5.25, ["Left", "Down", "Right"]]]
    for row in rows {                                                                         ; lay out each run of keys left to right
        x := row[1]                                                                           ; left edge of the next key
        for key in row[3] {                                                                   ; place each key
            name := key is Array ? key[1] : key                                               ; key name
            width := key is Array ? key[2] : 1                                                ; key width
            spots[name] := {x: x, y: row[2], w: width, h: 1, radii: 0}                        ; keyboard key
            x += width                                                                        ; move to the next key
        }
    }
    buttons := [                                                                              ; name, x, y, width, height, and corner radii (in key units) for each button
        ["LButton", 15.5, 1.25, 1.2, 1.75, [0.6, 0.1, 0.1, 0.1]],
        ["MButton", 16.7, 1.5, 0.6, 1.1, [0.24, 0.24, 0.24, 0.24]],
        ["RButton", 17.3, 1.25, 1.2, 1.75, [0.1, 0.6, 0.1, 0.1]],
        ["XButton2", 15.5, 3.2, 0.5, 0.8, [0.12, 0.12, 0.12, 0.12]],
        ["XButton1", 15.5, 4.05, 0.5, 0.8, [0.12, 0.12, 0.12, 0.12]]]
    for button in buttons                                                                     ; place each mouse button
        spots[button[1]] := {x: button[2], y: button[3], w: button[4], h: button[5], radii: button[6]}
    spots.width := 0, spots.height := 0                                                       ; overall layout size, in key units
    for name, spot in spots {                                                                 ; find the layout's extent
        spots.width := Max(spots.width, spot.x + spot.w)                                      ; widest point
        spots.height := Max(spots.height, spot.y + spot.h)                                    ; lowest point
    }
    return spots
}

; stops a macro recording without saving it
CancelRecording() {
    global recording := false                                                                 ; stop recording
    recordHook.Stop()                                                                         ; stop listening for keys
    Beep("deny")                                                                              ; double-low beep to indicate the recording was discarded
}

; waits for the next key or mouse button and returns its name ("" if cancelled or reserved)
CaptureKey(mode := "", allowed := "") {
    global capturing, captureMode, captured, captureHook
    captured := ""                                                                            ; clear any previous capture
    captureMode := mode                                                                       ; tells AdjustRate whether scrolling is allowed
    captureHook := InputHook("I L0 T" captureTimeout)                                         ; ignore our own sends and collect no text
    captureHook.KeyOpt("{All}", "NS")                                                         ; get notified of (and block) every key
    captureHook.OnKeyDown := CaptureKeyDown                                                   ; remember the first key pressed
    captureHook.OnKeyUp := CaptureKeyUp                                                       ; finish once that key is released
    capturing := true                                                                         ; enables mouse capture and disables mappings
    captureHook.Start()                                                                       ; start listening (before the beep, so early presses count)
    Beep("listen")                                                                            ; double-high beep to indicate we're waiting for a key
    captureHook.Wait()                                                                        ; wait for a key, a mouse button, or the timeout
    capturing := false                                                                        ; re-enable mappings
    captureMode := ""                                                                         ; stop accepting scroll adjustments
    if IsReserved(captured) and captured != allowed                                           ; reserved keys cancel the capture
        return ""
    return captured
}

; remembers the first key pressed while capturing
CaptureKeyDown(hook, vk, sc) {
    global captured
    if captured = ""                                                                          ; ignore any keys after the first
        captured := KeyName(vk)                                                               ; remember the key
}

; finishes capturing once the captured key is released (so its release is blocked too)
CaptureKeyUp(hook, vk, sc) {
    if KeyName(vk) = captured                                                                 ; only the captured key finishes the capture
        hook.Stop()                                                                           ; stop listening
}

; captures a mouse button while waiting for a key
CaptureMouse(button, *) {
    global captured
    if captured = "" {                                                                        ; ignore buttons pressed after a key
        captured := button                                                                    ; remember the button
        captureHook.Stop()                                                                    ; finish the capture
    }
}

; loads the profile of the focused game, or unloads mappings when focus leaves it
CheckActive() {
    global activeExe, maps
    ReloadGames()                                                                             ; pick up edits to the games file
    exe := ""                                                                                 ; executable of the focused window
    try exe := WinGetProcessName("A")                                                         ; may fail briefly while windows change
    if !IsGame(exe)                                                                           ; ignore windows that aren't configured games
        exe := ""
    if exe = activeExe                                                                        ; nothing changed
        return
    if activeExe != "" {                                                                      ; unload the previous game's mappings
        if recording                                                                          ; discard an unfinished recording
            CancelRecording()
        for key, mapping in maps {                                                            ; release and disable every mapping
            Release(key, mapping)                                                             ; let go of anything held down
            DisableKey(key, mapping)                                                          ; turn off its hotkeys
        }
        overlay.Hide()                                                                        ; hide the overlay outside the game
    }
    activeExe := exe                                                                          ; remember the focused game
    maps := Map()                                                                             ; no mappings until a profile loads
    if exe = ""                                                                               ; no game is focused
        return
    firstLoad := !profiles.Has(exe)                                                           ; whether this game is new this session
    if firstLoad                                                                              ; read the game's saved mappings once per session
        profiles[exe] := LoadProfile(exe)
    maps := profiles[exe]                                                                     ; use the game's mappings
    for key, mapping in maps                                                                  ; turn its hotkeys on
        EnableKey(key, mapping)
    overlay.Show("NA")                                                                        ; show the overlay without taking focus
    Redraw()                                                                                  ; draw the game's mappings
    if firstLoad                                                                              ; low-high beep the first time a game is focused
        Beep("ready")
}

; releases held keys and shuts down GDI+ when the script exits
Cleanup(*) {
    ReleaseAll()                                                                              ; let go of anything held down
    DllCall("gdiplus\GdiplusShutdown", "Ptr", gdipToken)                                      ; shut down GDI+
}

; turns off a mapping's hotkeys
DisableKey(key, mapping) {
    HotIf(IsLive)                                                                             ; mapping hotkeys live in this context
    for name in mapping.hotkeys                                                               ; turn off each hotkey
        try Hotkey(name, "Off")
    HotIf()                                                                                   ; reset the hotkey context
}

; draws one key's background, outline, and label at its layout position
DrawKey(graphics, key, outline, fill, unit, pad) {
    spot := layout[key]                                                                       ; where the key sits, in key units
    gap := unit * 0.06                                                                        ; space between neighboring keys
    x := pad + spot.x * unit + gap, y := pad + spot.y * unit + gap                            ; top-left corner, in pixels
    w := spot.w * unit - 2 * gap, h := spot.h * unit - 2 * gap                                ; size, in pixels
    radii := []                                                                               ; corner radii, in pixels
    if !(spot.radii is Array)                                                                 ; keyboard keys have evenly rounded corners
        radii := [unit * 0.16, unit * 0.16, unit * 0.16, unit * 0.16]
    else                                                                                      ; mouse buttons have their own corner radii
        for radius in spot.radii
            radii.Push(radius * unit)
    matrix := 0                                                                               ; slant transform (keyboard keys only)
    if !(spot.radii is Array) and overlaySlant != 0 {                                         ; lean the key (and its label) to the right
        DllCall("gdiplus\GdipCreateMatrix2", "Float", 1, "Float", 0, "Float", -overlaySlant,
            "Float", 1, "Float", overlaySlant * (y + h / 2), "Float", 0, "Ptr*", &matrix)     ; shear about the key's center
        DllCall("gdiplus\GdipSetWorldTransform", "Ptr", graphics, "Ptr", matrix)              ; apply the shear
    }
    path := RoundedRect(x, y, w, h, radii)                                                    ; the key's shape
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", fill, "Ptr*", &brush := 0)                 ; background brush
    DllCall("gdiplus\GdipFillPath", "Ptr", graphics, "Ptr", brush, "Ptr", path)               ; draw the background
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)                                          ; free the background brush
    DllCall("gdiplus\GdipCreatePen1", "UInt", outline, "Float", Max(1.5, unit * 0.05), "Int", 2, "Ptr*", &pen := 0)  ; outline pen
    DllCall("gdiplus\GdipDrawPath", "Ptr", graphics, "Ptr", pen, "Ptr", path)                 ; draw the outline
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)                                              ; free the outline pen
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)                                            ; free the shape
    label := KeyLabel(key)                                                                    ; text drawn on the key
    if label != "" and fontFamily {                                                           ; draw the label in the outline color
        size := unit * (StrLen(label) = 1 ? 0.5 : StrLen(label) <= 3 ? 0.34 : 0.27)           ; shrink longer labels
        rect := Buffer(16)                                                                    ; label bounds
        NumPut("Float", x, "Float", y, "Float", w, "Float", h, rect)                          ; center the label on the key
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", outline, "Ptr*", &brush := 0)          ; label brush
        DllCall("gdiplus\GdipDrawString", "Ptr", graphics, "WStr", label, "Int", -1, "Ptr", GetFont(size),
            "Ptr", rect, "Ptr", textFormat, "Ptr", brush)                                     ; draw the label
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)                                      ; free the label brush
    }
    if matrix {                                                                               ; undo the slant for the next key
        DllCall("gdiplus\GdipResetWorldTransform", "Ptr", graphics)                           ; remove the shear
        DllCall("gdiplus\GdipDeleteMatrix", "Ptr", matrix)                                    ; free the shear
    }
}

; opens the games file in Notepad (from the tray menu)
EditGames(*) {
    if !FileExist(gamesFile)                                                                  ; create an empty file to open
        FileAppend("", gamesFile)
    Run('notepad.exe "' gamesFile '"')                                                        ; open the file
}

; opens the profile file in Notepad (from the tray menu)
EditProfiles(*) {
    if !FileExist(profileFile)                                                                ; create an empty file to open
        FileAppend("", profileFile)
    Run('notepad.exe "' profileFile '"')                                                      ; open the file
}

; registers the hotkeys that carry out a mapping
EnableKey(key, mapping) {
    prefix := IsMouse(key) ? "*" : "*$"                                                       ; keyboard hotkeys use the hook
    switch mapping.type {
        case "toggle":                                                                        ; press toggles down/up; release is ignored
            hotkeys := Map(prefix key, PressToggle.Bind(key), prefix key " up", LiftKey.Bind(key))
        case "spam":                                                                          ; press starts or stops spamming; release is ignored
            hotkeys := Map(prefix key, PressSpam.Bind(key), prefix key " up", LiftKey.Bind(key))
        case "remap":                                                                         ; press and release are sent as the target key
            hotkeys := Map(prefix key, PressRemap.Bind(key, "down"), prefix key " up", PressRemap.Bind(key, "up"))
        case "macro":                                                                         ; only the recorded modifier combination plays the macro
            hotkeys := Map((IsMouse(key) ? "" : "$") mapping.mods key, PlayMacro.Bind(key),
                "~" prefix key " up", LiftKey.Bind(key))                                      ; watch the release without blocking it
    }
    mapping.hotkeys := []                                                                     ; hotkeys registered for this mapping
    HotIf(IsLive)                                                                             ; mappings work while a game is focused and nothing is paused
    for name, callback in hotkeys {                                                           ; register each hotkey
        try {                                                                                 ; skip keys AutoHotkey can't hook
            Hotkey(name, callback, "On")                                                      ; create or re-enable the hotkey
            mapping.hotkeys.Push(name)                                                        ; remember it for DisableKey
        }
    }
    HotIf()                                                                                   ; reset the hotkey context
}

; returns a cached GDI+ font for the label font at a pixel size
GetFont(size) {
    id := Round(size * 10)                                                                    ; cache key (limits how many sizes get cached)
    if !fonts.Has(id) {                                                                       ; create the font the first time it's needed
        DllCall("gdiplus\GdipCreateFont", "Ptr", fontFamily, "Float", id / 10, "Int", fontStyle, "Int", 2, "Ptr*", &font := 0)
        fonts[id] := font                                                                     ; cache it
    }
    return fonts[id]
}

; adds the runtime state every mapping needs and returns the mapping
InitMapping(mapping) {
    mapping.hotkeys := []                                                                     ; hotkeys registered for this mapping
    mapping.pressed := false                                                                  ; whether the key is held (highlights it and skips auto-repeat)
    mapping.down := false                                                                     ; whether a hold toggle is down
    mapping.on := false                                                                       ; whether a spam toggle is running
    mapping.timer := ""                                                                       ; spam timer callback
    mapping.playing := false                                                                  ; whether a macro is playing
    mapping.step := 1                                                                         ; next macro event to play
    mapping.waited := false                                                                   ; whether the next macro event's delay has passed
    mapping.token := 0                                                                        ; changes to cancel a playing macro
    mapping.held := Map()                                                                     ; keys a playing macro is holding down
    return mapping
}

; returns whether an executable is one of the configured games
IsGame(exe) {
    if exe = ""                                                                               ; no window
        return false
    for game in games                                                                         ; compare against each configured game
        if exe = game
            return true
    return false
}

; hotkey criteria: which hotkeys are active right now
IsCapturing(*) => capturing                                                                   ; waiting for a key to bind
IsGameActive(*) => activeExe != "" and WinActive("ahk_exe " activeExe)                        ; a configured game is focused
IsCommandable(*) => IsGameActive() and !capturing                                             ; command keys work
IsLive(*) => IsCommandable() and !paused and !recording                                       ; mappings work
IsRecording(*) => recording and IsGameActive()                                                ; recording a macro

; returns whether a key name is Shift, Ctrl, Alt, or Win (left or right)
IsModifier(key) => RegExMatch(key, "i)^[LR](Shift|Control|Alt|Win)$")

; returns whether a key name is a mouse button
IsMouse(key) => RegExMatch(key, "i)^([LRM]Button|XButton[12])$")

; returns whether a key is one of Switchboard's command keys
IsReserved(key) {
    for reserved in reservedKeys                                                              ; compare against each command key
        if key = reserved
            return true
    return false
}

; returns the text drawn on a key
KeyLabel(key) => labels.Has(key) ? labels[key] : StrUpper(key)

; returns the AutoHotkey key name for a virtual-key code
KeyName(vk) => GetKeyName(Format("vk{:X}", vk))

; marks a mapped key as released, so the next press counts (and auto-repeat doesn't)
LiftKey(key, *) {
    SetHeld(key, false)                                                                       ; remove the highlight (and let the next press count)
}

; returns a GDI+ font family for the label font (falling back to bold Segoe UI)
LoadFontFamily(name) {
    global fontStyle
    for candidate in [name, "Segoe UI", "Tahoma"] {                                           ; try the configured font first
        if !DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", candidate, "Ptr", 0, "Ptr*", &family := 0) {
            fontStyle := candidate = name ? 0 : 1                                             ; fallback fonts are drawn bold
            return family
        }
    }
    return 0                                                                                  ; no font found, so keys are drawn without labels
}

; reads the games file and returns its executables (blank lines and # comments are skipped)
LoadGames(file) {
    executables := []                                                                         ; executables to work in
    try text := FileRead(file)                                                                ; the whole games file
    catch {                                                                                   ; without a games file, Switchboard works in nothing
        TrayTip("No games file found at " file ". Choose Edit Games from the tray menu to add one.", "Switchboard", 2)
        return executables
    }
    for line in StrSplit(text, "`n", "`r") {                                                  ; read each line
        line := Trim(RegExReplace(line, "#.*"))                                               ; drop comments and surrounding spaces
        if line != ""                                                                         ; skip blank lines
            executables.Push(line)
    }
    return executables
}

; reads a game's saved mappings from the profile file and returns them as a Map
LoadProfile(exe) {
    loaded := Map()                                                                           ; mappings, keyed by key name
    loaded.CaseSense := "Off"                                                                 ; key names are case-insensitive
    try section := IniRead(profileFile, exe)                                                  ; every line in the game's section
    catch                                                                                     ; no saved mappings for this game
        return loaded
    for line in StrSplit(section, "`n", "`r") {                                               ; parse each mapping
        parts := StrSplit(line, "=", , 2)                                                     ; split the INI key from the value
        if parts.Length < 2                                                                   ; skip malformed lines
            continue
        try {                                                                                 ; skip lines that don't parse
            key := ParseMapping(parts[2], &mapping)                                           ; key name and mapping
            loaded[key] := InitMapping(mapping)                                               ; add runtime state
        }
    }
    return loaded
}

; returns the current time in milliseconds (with sub-millisecond resolution)
Now() {
    DllCall("QueryPerformanceCounter", "Int64*", &counter := 0)                               ; read the high-resolution timer
    return counter * 1000 / qpcFrequency                                                      ; convert to milliseconds
}

; handles the toggle, spam, and remap keys: waits for the key(s) to bind, then binds them
OnBind(ThisHotkey) {
    global pendingRate, lastRate
    command := LTrim(ThisHotkey, "$")                                                         ; which command key was pressed
    if paused or recording {                                                                  ; binding is unavailable while paused or recording
        Beep("deny")                                                                          ; double-low beep to indicate nothing happened
        return
    }
    exe := activeExe                                                                          ; the game we're binding for
    KeyWait(command, "T1")                                                                    ; wait for the command key to be released
    pendingRate := lastRate                                                                   ; scrolling starts from the last spam rate used
    key := CaptureKey(command = spamKey ? "spam" : "")                                        ; the key to bind
    if key = "" or exe != activeExe {                                                         ; cancelled, timed out, or the game lost focus
        Beep("deny")                                                                          ; double-low beep to indicate nothing was bound
        return
    }
    if command = toggleKey                                                                    ; hold toggle
        mapping := {type: "toggle"}
    else if command = spamKey {                                                               ; spam toggle at the chosen rate
        mapping := {type: "spam", rate: pendingRate}
        lastRate := pendingRate                                                               ; the next spam key starts from this rate
    } else {                                                                                  ; remap: wait for the key to send instead
        target := CaptureKey()                                                                ; the key to send instead
        if target = "" or target = key or exe != activeExe {                                  ; cancelled or pointless
            Beep("deny")                                                                      ; double-low beep to indicate nothing was bound
            return
        }
        mapping := {type: "remap", target: target}
    }
    AddMapping(key, mapping)                                                                  ; bind, save, and draw the mapping
    Beep("bound")                                                                             ; double-high beep to indicate the mapping was saved
}

; handles the macro key: starts recording, or stops recording and saves the macro
OnMacro(ThisHotkey) {
    if paused {                                                                               ; recording is unavailable while paused
        Beep("deny")                                                                          ; double-low beep to indicate nothing happened
        return
    }
    if recording                                                                              ; second press saves the macro
        StopRecording()
    else                                                                                      ; first press starts recording
        StartRecording()
}

; handles the pause key: pauses or resumes every mapping (or discards a recording)
OnPause(ThisHotkey) {
    global paused
    if recording {                                                                            ; the pause key discards a recording instead
        CancelRecording()
        return
    }
    paused := !paused                                                                         ; flip the pause state
    if paused                                                                                 ; let go of anything held down
        ReleaseAll()
    Redraw()                                                                                  ; turn the overlay white (or back to color)
    Beep("pause")                                                                             ; long-high beep to indicate the pause state changed
}

; handles the unbind key: unbinds the next key, or every key if pressed twice
OnUnbind(ThisHotkey) {
    if recording {                                                                            ; the unbind key discards a recording instead
        CancelRecording()
        return
    }
    if paused {                                                                               ; unbinding is unavailable while paused
        Beep("deny")                                                                          ; double-low beep to indicate nothing happened
        return
    }
    exe := activeExe                                                                          ; the game we're unbinding for
    KeyWait(unbindKey, "T1")                                                                  ; wait for the unbind key to be released
    key := CaptureKey("", unbindKey)                                                          ; the key to unbind (the unbind key itself is allowed)
    if exe != activeExe                                                                       ; the game lost focus
        Beep("deny")                                                                          ; double-low beep to indicate nothing was unbound
    else if key = unbindKey {                                                                 ; pressed twice: unbind every key
        RemoveAllMappings()
        Beep("cleared")                                                                       ; falling triple beep to indicate every key was unbound
    } else if key != "" and RemoveMapping(key) {                                              ; unbind one key
        SaveProfile()                                                                         ; persist the change
        Redraw()                                                                              ; remove the key from the overlay
        Beep("unbound")                                                                       ; high-low beep to indicate the key was unbound
    } else                                                                                    ; cancelled, or the key wasn't mapped
        Beep("deny")                                                                          ; double-low beep to indicate nothing was unbound
}

; converts a saved line (e.g. "q spam 250") into a mapping and returns its key name
ParseMapping(text, &mapping) {
    tokens := StrSplit(text, " ")                                                             ; key name, mapping type, then type-specific values
    switch tokens[2] {
        case "toggle":                                                                        ; e.g. "RButton toggle"
            mapping := {type: "toggle"}
        case "spam":                                                                          ; e.g. "q spam 250"
            mapping := {type: "spam", rate: Integer(tokens[3])}
        case "remap":                                                                         ; e.g. "XButton1 remap LAlt"
            mapping := {type: "remap", target: tokens[3]}
        case "macro":                                                                         ; e.g. "q macro + 0/d/LShift 0/d/q 85/u/q 2000/end"
            events := []                                                                      ; delay (ms), direction, and key for each event
            loop tokens.Length - 3 {                                                          ; parse each event
                fields := StrSplit(tokens[A_Index + 3], "/", , 3)                             ; delay, direction, key
                events.Push({delay: Integer(fields[1]), dir: fields[2], key: fields.Length = 3 ? fields[3] : ""})
            }
            mapping := {type: "macro", mods: tokens[3] = "-" ? "" : tokens[3], events: events}
        default:                                                                              ; unknown mapping types are skipped
            throw ValueError("unknown mapping type: " tokens[2])
    }
    return tokens[1]
}

; plays a macro from the start (presses while it's already playing are ignored)
PlayMacro(key, *) {
    mapping := maps[key]                                                                      ; the macro to play
    if !mapping.playing {                                                                     ; ignore presses until the macro finishes
        mapping.playing := true                                                               ; mark the macro as playing
        mapping.step := 1                                                                     ; start from the first event
        mapping.waited := false                                                               ; the first delay hasn't passed yet
        mapping.token += 1                                                                    ; identify this playback (so a cancel can stop it)
        PlayStep(mapping, mapping.token)                                                      ; play until the first delay
    }
    SetHeld(key, true)                                                                        ; highlight the key while it's held (after sending, so input isn't delayed)
}

; plays a macro's events until the next delay, then schedules itself to continue
PlayStep(mapping, token) {
    if mapping.token != token                                                                 ; the macro was cancelled
        return
    while mapping.step <= mapping.events.Length {                                             ; play the remaining events
        event := mapping.events[mapping.step]                                                 ; next event
        if event.delay > 0 and !mapping.waited {                                              ; wait before playing this event
            mapping.waited := true                                                            ; the delay will have passed when we resume
            SetTimer(PlayStep.Bind(mapping, token), -event.delay)                             ; resume after the delay
            return
        }
        mapping.waited := false                                                               ; the next event needs its own delay
        mapping.step += 1                                                                     ; move past this event
        if event.dir = "end"                                                                  ; the trailing delay has passed
            break
        Send("{Blind}{" event.key (event.dir = "d" ? " down}" : " up}"))                      ; press or release the key
        if event.dir = "d"                                                                    ; remember held keys, so a cancel can release them
            mapping.held[event.key] := true
        else if mapping.held.Has(event.key)                                                   ; forget released keys
            mapping.held.Delete(event.key)
    }
    mapping.playing := false                                                                  ; the macro finished
}

; sends a remapped key's target when the key is pressed or released
PressRemap(key, direction, *) {
    Send("{Blind}{" maps[key].target " " direction "}")                                       ; press or release the target key
    SetHeld(key, direction = "down")                                                          ; highlight the key while it's held
}

; starts or stops spamming a key
PressSpam(key, *) {
    mapping := maps[key]                                                                      ; the spam mapping
    if mapping.pressed                                                                        ; ignore auto-repeat while the key is held
        return
    mapping.on := !mapping.on                                                                 ; flip the spam state
    if mapping.on {                                                                           ; start spamming
        mapping.timer := SpamTick.Bind(key)                                                   ; spam callback for this key
        SpamTick(key)                                                                         ; press once right away
        SetTimer(mapping.timer, mapping.rate)                                                 ; then keep pressing at the spam rate
    } else                                                                                    ; stop spamming
        SetTimer(mapping.timer, 0)
    SetHeld(key, true)                                                                        ; highlight the key until LiftKey (after sending, so input isn't delayed)
}

; holds a key down, or releases it if it's already held
PressToggle(key, *) {
    mapping := maps[key]                                                                      ; the toggle mapping
    if mapping.pressed                                                                        ; ignore auto-repeat while the key is held
        return
    mapping.down := !mapping.down                                                             ; flip the toggle state
    Send("{Blind}{" key (mapping.down ? " down}" : " up}"))                                   ; hold or release the key
    SetHeld(key, true)                                                                        ; highlight the key until LiftKey (after sending, so input isn't delayed)
}

; records one key or button press or release while recording a macro
RecordEvent(key, direction) {
    if !recording or IsReserved(key)                                                          ; command keys aren't recorded
        return
    if direction = "d" {                                                                      ; a press
        if recordHeld.Has(key)                                                                ; skip auto-repeat
            return
        recordHeld[key] := true                                                               ; the key is now held
    } else {                                                                                  ; a release
        if !recordHeld.Has(key)                                                               ; skip releases of keys pressed before recording
            return
        recordHeld.Delete(key)                                                                ; the key is no longer held
    }
    recordEvents.Push({time: Now(), key: key, dir: direction})                                ; record the event
}

; records keyboard presses and releases (InputHook callbacks)
RecordKeyDown(hook, vk, sc) => RecordEvent(KeyName(vk), "d")
RecordKeyUp(hook, vk, sc) => RecordEvent(KeyName(vk), "u")

; records mouse button presses and releases (hotkey callbacks)
RecordMouse(button, direction, *) => RecordEvent(button, direction)

; repaints the overlay with the current mappings, pause state, and held keys
Redraw(*) {
    if !overlayEnabled or activeExe = ""                                                      ; nothing to draw
        return
    unit := 40 * overlayScale                                                                 ; size of one key, in pixels
    pad := Ceil(unit * (0.1 + Abs(overlaySlant) / 2))                                         ; room for leaning keys
    width := Ceil(layout.width * unit) + 2 * pad                                              ; overlay width, in pixels
    height := Ceil(layout.height * unit) + 2 * pad                                            ; overlay height, in pixels
    info := Buffer(40, 0)                                                                     ; BITMAPINFOHEADER for a 32-bit top-down bitmap
    NumPut("UInt", 40, "Int", width, "Int", -height, "UShort", 1, "UShort", 32, info)         ; header fields
    hdc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")                                     ; drawing context
    hbm := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", info, "UInt", 0, "Ptr*", &bits := 0, "Ptr", 0, "UInt", 0, "Ptr")  ; bitmap
    obm := DllCall("SelectObject", "Ptr", hdc, "Ptr", hbm, "Ptr")                             ; draw into the bitmap
    DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdc, "Ptr*", &graphics := 0)                  ; GDI+ canvas
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", graphics, "Int", 4)                        ; smooth (anti-aliased) edges
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", graphics, "Int", 4)                    ; smooth text
    RenderKeys(graphics, unit, pad)                                                           ; draw the mapped keys
    origin := Buffer(8)                                                                       ; where the overlay goes on screen
    NumPut("Int", overlayMargin, "Int", A_ScreenHeight - height - overlayMargin, origin)      ; bottom-left corner
    size := Buffer(8)                                                                         ; overlay size
    NumPut("Int", width, "Int", height, size)                                                 ; width and height
    source := Buffer(8, 0)                                                                    ; top-left of the bitmap
    DllCall("UpdateLayeredWindow", "Ptr", overlay.Hwnd, "Ptr", 0, "Ptr", origin, "Ptr", size, "Ptr", hdc,
        "Ptr", source, "UInt", 0, "UInt*", 0x01FF0000, "UInt", 2)                             ; show the bitmap with per-pixel transparency
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", graphics)                                    ; free the canvas
    DllCall("SelectObject", "Ptr", hdc, "Ptr", obm)                                           ; restore the drawing context
    DllCall("DeleteObject", "Ptr", hbm)                                                       ; free the bitmap
    DllCall("DeleteDC", "Ptr", hdc)                                                           ; free the drawing context
}

; releases anything a mapping is holding: toggled keys, spam timers, remapped keys, and macros
Release(key, mapping) {
    if mapping.down {                                                                         ; release a held toggle
        Send("{Blind}{" key " up}")
        mapping.down := false
    }
    if mapping.on {                                                                           ; stop a spam toggle
        SetTimer(mapping.timer, 0)
        mapping.on := false
    }
    if mapping.type = "remap" and GetKeyState(mapping.target)                                 ; release a held remap target
        Send("{Blind}{" mapping.target " up}")
    if mapping.playing {                                                                      ; cancel a playing macro
        mapping.token += 1                                                                    ; stops any scheduled steps
        mapping.playing := false
    }
    for heldKey in mapping.held                                                               ; release keys the macro was holding
        Send("{Blind}{" heldKey " up}")
    mapping.held := Map()                                                                     ; nothing is held anymore
    mapping.pressed := false                                                                  ; the next press counts
}

; releases everything every mapping is holding
ReleaseAll() {
    for key, mapping in maps                                                                  ; release each mapping
        Release(key, mapping)
}

; rereads the games file if it changed (or appeared, or disappeared) since it was last read
ReloadGames() {
    global games, gamesVersion
    version := ""                                                                             ; modified time and size ("" if the file is missing)
    try version := FileGetTime(gamesFile, "M") "|" FileGetSize(gamesFile)
    if version == gamesVersion                                                                ; unchanged since the last read
        return
    gamesVersion := version                                                                   ; remember this version
    games := LoadGames(gamesFile)                                                             ; reread the executables
}

; unbinds every key for the focused game
RemoveAllMappings() {
    keys := []                                                                                ; copy the key names (the Map changes while unbinding)
    for key in maps
        keys.Push(key)
    for key in keys                                                                           ; unbind each key
        RemoveMapping(key)
    SaveProfile()                                                                             ; persist the change
    Redraw()                                                                                  ; clear the overlay
}

; releases and removes a key's mapping; returns whether the key was mapped
RemoveMapping(key) {
    if !maps.Has(key)                                                                         ; nothing to unbind
        return false
    mapping := maps[key]                                                                      ; the mapping to remove
    Release(key, mapping)                                                                     ; let go of anything it's holding
    DisableKey(key, mapping)                                                                  ; turn off its hotkeys
    maps.Delete(key)                                                                          ; forget it
    return true
}

; draws every mapped key that has a spot in the layout
RenderKeys(graphics, unit, pad) {
    for key, mapping in maps {                                                                ; draw each mapped key
        if !layout.Has(key)                                                                   ; keys without a spot (e.g. numpad) aren't drawn
            continue
        outline := paused ? pausedColor : typeColors[mapping.type]                            ; white while paused
        fill := fillColor                                                                     ; nearly transparent background
        if mapping.pressed {                                                                  ; highlight keys while they're held
            outline := Brighten(outline)                                                      ; brighter outline and label
            fill := (Min((fill >> 24) * 2, 255) << 24) | (fill & 0xFFFFFF)                    ; slightly stronger background
        }
        DrawKey(graphics, key, outline, fill, unit, pad)                                      ; draw the key
    }
}

; returns a GDI+ path for a rectangle with rounded corners (radii: top-left, top-right, bottom-right, bottom-left)
RoundedRect(x, y, w, h, radii) {
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path := 0)                           ; empty path
    corners := [[x, y, 180], [x + w, y, 270], [x + w, y + h, 0], [x, y + h, 90]]              ; corner and arc start angle
    for index, corner in corners {                                                            ; add each corner's arc (GDI+ joins them with straight edges)
        d := Max(2 * radii[index], 1)                                                         ; arc diameter (at least 1 pixel)
        cx := index = 2 or index = 3 ? corner[1] - d : corner[1]                              ; arc box left edge
        cy := index >= 3 ? corner[2] - d : corner[2]                                          ; arc box top edge
        DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", cx, "Float", cy, "Float", d, "Float", d,
            "Float", corner[3], "Float", 90)                                                  ; quarter-circle corner
    }
    DllCall("gdiplus\GdipClosePathFigure", "Ptr", path)                                       ; close the shape
    return path
}

; writes the focused game's mappings to its section of the profile file
SaveProfile() {
    if activeExe = ""                                                                         ; no game to save for
        return
    lines := ""                                                                               ; the game's section, one mapping per line
    for key, mapping in maps                                                                  ; serialize each mapping
        lines .= "map" A_Index "=" SerializeMapping(key, mapping) "`n"
    try IniDelete(profileFile, activeExe)                                                     ; replace the whole section
    if lines != ""                                                                            ; an empty section is simply removed
        IniWrite(RTrim(lines, "`n"), profileFile, activeExe)
}

; converts a mapping into a single line for the profile file (the reverse of ParseMapping)
SerializeMapping(key, mapping) {
    switch mapping.type {
        case "spam":                                                                          ; e.g. "q spam 250"
            return key " spam " mapping.rate
        case "remap":                                                                         ; e.g. "XButton1 remap LAlt"
            return key " remap " mapping.target
        case "macro":                                                                         ; e.g. "q macro + 0/d/LShift 0/d/q 85/u/q 2000/end"
            text := key " macro " (mapping.mods = "" ? "-" : mapping.mods)                    ; "-" means no modifiers
            for event in mapping.events                                                       ; append each event
                text .= " " event.delay "/" event.dir (event.dir = "end" ? "" : "/" event.key)
            return text
    }
    return key " toggle"                                                                      ; e.g. "RButton toggle"
}

; highlights a key on the overlay while it's held down, and removes the highlight on release
SetHeld(key, held) {
    if !maps.Has(key) or maps[key].pressed = held                                             ; nothing changed (e.g. auto-repeat)
        return
    maps[key].pressed := held                                                                 ; remember whether the key is held
    Redraw()                                                                                  ; show the change
}

; presses a spammed key once (called by its spam timer)
SpamTick(key) {
    if IsGameActive()                                                                         ; never spam into other windows
        Send("{Blind}{" key "}")
}

; starts GDI+ and returns its token
StartGdip() {
    DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")                                           ; load GDI+
    input := Buffer(A_PtrSize = 8 ? 24 : 16, 0)                                               ; GdiplusStartupInput
    NumPut("UInt", 1, input)                                                                  ; GDI+ version 1
    DllCall("gdiplus\GdiplusStartup", "Ptr*", &token := 0, "Ptr", input, "Ptr", 0)            ; start GDI+
    return token
}

; starts recording a macro (every key and mouse button until the macro key is pressed again)
StartRecording() {
    global recording, recordHook, recordEvents, recordHeld
    KeyWait(macroKey, "T1")                                                                   ; wait for the macro key to be released
    ReleaseAll()                                                                              ; let go of toggles and spam so they don't leak into the recording
    Beep("record")                                                                            ; triple-high beep to indicate recording started
    recordEvents := []                                                                        ; start with an empty recording
    recordHeld := Map()                                                                       ; no keys held yet
    recordHook := InputHook("I L0 V")                                                         ; let keys through, ignore our own sends, collect no text
    recordHook.KeyOpt("{All}", "N")                                                           ; get notified of every key
    recordHook.OnKeyDown := RecordKeyDown                                                     ; record presses
    recordHook.OnKeyUp := RecordKeyUp                                                         ; record releases
    recording := true                                                                         ; enables mouse recording and disables mappings
    recordHook.Start()                                                                        ; start listening
}

; stops recording and binds the macro to its first key (with any modifiers held at the time)
StopRecording() {
    global recording := false                                                                 ; stop recording
    endTime := Now()                                                                          ; the macro lasts until now (the trailing delay)
    recordHook.Stop()                                                                         ; stop listening for keys
    for key in recordHeld                                                                     ; release anything still held when recording stopped
        recordEvents.Push({time: endTime, key: key, dir: "u"})
    trigger := 0                                                                              ; index of the first non-modifier press (the trigger)
    for index, event in recordEvents {                                                        ; find the trigger
        if event.dir = "d" and !IsModifier(event.key) {
            trigger := index
            break
        }
    }
    if !trigger {                                                                             ; nothing (or only modifiers) was recorded
        Beep("deny")                                                                          ; double-low beep to indicate nothing was saved
        return
    }
    held := Map()                                                                             ; modifiers held when the trigger was pressed
    loop trigger - 1 {                                                                        ; replay the events before the trigger
        event := recordEvents[A_Index]
        if event.dir = "d"                                                                    ; modifier pressed
            held[event.key] := true
        else if held.Has(event.key)                                                           ; modifier released
            held.Delete(event.key)
    }
    symbols := Map("Shift", "+", "Control", "^", "Alt", "!", "Win", "#")                      ; hotkey modifier symbols
    mods := ""                                                                                ; modifier symbols for the trigger hotkey (e.g. "+" for Shift)
    for key in held {                                                                         ; add each held modifier once (left and right count the same)
        symbol := symbols[SubStr(key, 2)]
        if !InStr(mods, symbol)
            mods .= symbol
    }
    events := []                                                                              ; events with the delay before each one, in milliseconds
    previous := recordEvents[trigger].time                                                    ; time of the previous event
    for index, event in recordEvents {                                                        ; the trigger (and modifiers before it) play right away
        delay := index > trigger ? Round(event.time - previous) : 0
        if index >= trigger                                                                   ; measure the next delay from this event
            previous := event.time
        events.Push({delay: delay, key: event.key, dir: event.dir})
    }
    events.Push({delay: Round(endTime - previous), key: "", dir: "end"})                      ; trailing delay
    AddMapping(recordEvents[trigger].key, {type: "macro", mods: mods, events: events})        ; bind and save
    Beep("bound")                                                                             ; double-high beep to indicate the macro was saved
}
