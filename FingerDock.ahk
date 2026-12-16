; =====================================================================
;  FingerDock — edge sidebar macro pad for Windows (AutoHotkey v2)
;
;  • A thin handle lives on the left/right edge of your screen
;  • Hover it to peek the panel, click it to pin the panel open
;  • Drag the handle up/down, or across to the other side, to re-dock it
;  • Panel never steals focus: keys act on the window you were using
;  • Everything is set in fingerdock.ini — save it and the pad reloads
; =====================================================================
#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent
SetTitleMatchMode 2
CoordMode "Mouse", "Screen"
CoordMode "ToolTip", "Screen"
SetWinDelay -1

; FingerDock used to be called MacroPad: close the old script if it's still running
DetectHiddenWindows true
if WinExist(A_ScriptDir "\MacroPad.ahk ahk_class AutoHotkey") {
    WinClose
    Sleep 600
}
if FileExist(A_ScriptDir "\fingerdock.state.ini")             ; tidy up what the old script left behind
    try FileDelete A_ScriptDir "\macropad.state.ini"
DetectHiddenWindows false
try TraySetIcon(A_ScriptDir "\fingerdock.ico")

global CFG   := A_ScriptDir "\fingerdock.ini"
global STATE := A_ScriptDir "\fingerdock.state.ini"    ; dock side/position/page (auto)
global INI := Map(), S := Map(), Pages := [], LY := Map()
global CurPage := 1, IsOpen := false, Pinned := false, Dragging := false, Animating := false
global Side := "right", HMon := 1, HY := 0, HX := 0, PX := 0, PY := 0
global P := "", H := "", PC := "", HC := ""
global Hits := [], HotHit := 0, PressHit := 0
global HandleHot := false, HandleHidden := false, HoverSince := 0, SuppressHover := false
global LastInside := 0, TickN := 0, MicMuted := false, LastMod := ""
global sc := A_ScreenDPI / 96
global IconFont := "Segoe MDL2 Assets"
global LogoCache := Map(), IdCache := Map()
global EDITOR := A_ScriptDir "\FingerDock Editor.html"
global DLDIR := DownloadsDir()
global SrvSock := 0, SrvPort := 0, SrvToken := "", SrvConns := Map()

; Icon names usable in the ini (Segoe Fluent Icons / MDL2 code points)
global ICONS := Map(
    "dockleft", "E90C", "dockright", "E90D", "maximize", "E922", "minimize", "E921", "restore", "E923",
    "monitor", "E7F4", "taskview", "E7C4", "back", "E72B", "forward", "E72A", "up", "E74A", "down", "E74B",
    "globe", "E774", "mail", "E715", "folder", "E8B7", "people", "E716", "chat", "E8BD", "terminal", "E756",
    "note", "E70B", "edit", "E70F", "calculator", "E8EF", "settings", "E713", "home", "E80F",
    "calendar", "E787", "music", "E8D6", "phone", "E717", "link", "E71B", "search", "E721", "code", "E943",
    "mic", "E720", "micoff", "EC54", "video", "E714", "like", "E8E1", "play", "E768", "pause", "E769",
    "playpause", "E768", "next", "E893", "prev", "E892", "volume", "E767", "voldown", "E993", "volup", "E995",
    "mute", "E74F", "crop", "E7A8", "camera", "E722", "paste", "E77F", "copy", "E8C8", "cut", "E8C6",
    "pin", "E718", "pinned", "E840", "unpin", "E77A", "lock", "E72E", "send", "E724", "save", "E74E",
    "refresh", "E72C", "close", "E711", "add", "E710", "star", "E734", "heart", "EB51", "power", "E7E8",
    "eye", "E7B3")

if !FileExist(CFG) {
    MsgBox "Can't find fingerdock.ini next to FingerDock.ahk.", "FingerDock", "Iconx"
    ExitApp
}

GdipStart()
IconFont := FontExists("Segoe Fluent Icons") ? "Segoe Fluent Icons" : "Segoe MDL2 Assets"
LoadConfig()
LoadState()
BuildWindows()
try StartServer()                    ; lets the editor save silently
SetTimer PreloadLogos, -300
SetupTray()
SetupHotkeys()
try MigrateStartup()
LastMod := FileGetTime(CFG, "M")
OnMessage 0x0201, OnLDown        ; WM_LBUTTONDOWN
OnMessage 0x0203, OnLDown        ; WM_LBUTTONDBLCLK (fast repeat clicks)
OnMessage 0x0202, OnLUp          ; WM_LBUTTONUP
OnMessage 0x0205, OnRUp          ; WM_RBUTTONUP
OnMessage 0x020A, OnWheel        ; WM_MOUSEWHEEL
OnExit SaveState
SetTimer Tick, 30
SetTimer WatchConfig, 1000
SetTimer WatchEditorSave, 1000
try WriteEditorIni()                 ; keep the editor's copy of the ini fresh

; =====================================================================
;  Config & state
; =====================================================================
ReadIni(path) {
    data := Map(), data.CaseSense := false
    sec := ""
    for line in StrSplit(FileRead(path, "UTF-8"), "`n", "`r") {
        line := Trim(line, " `t")
        if (line = "" || SubStr(line, 1, 1) = ";")
            continue
        if RegExMatch(line, "^\[(.+)\]$", &m) {
            sec := Trim(m[1])
            data[sec] := Map(), data[sec].CaseSense := false
            continue
        }
        if (sec != "" && (eq := InStr(line, "=")))
            data[sec][Trim(SubStr(line, 1, eq - 1))] := Trim(SubStr(line, eq + 1))
    }
    return data
}

Get(sec, key, def := "") {
    return (INI.Has(sec) && INI[sec].Has(key) && INI[sec][key] != "") ? INI[sec][key] : def
}

LoadConfig() {
    global INI, S, Pages, LY
    INI := ReadIni(CFG)
    S := Map(
        "Keys",        Integer(Get("Settings", "Keys", 6)),
        "Columns",     Integer(Get("Settings", "Columns", 2)),
        "TileW",       Integer(Get("Settings", "TileWidth", 88)),
        "TileH",       Integer(Get("Settings", "TileHeight", 80)),
        "Gap",         Integer(Get("Settings", "Gap", 8)),
        "Radius",      Integer(Get("Settings", "Radius", 16)),
        "Font",        Get("Settings", "Font", "Segoe UI"),
        "Opacity",     Integer(Get("Settings", "PanelOpacity", 245)),
        "Bg",          Get("Settings", "Background", "1B1C21"),
        "TileColor",   Get("Settings", "TileColor", "2A2C34"),
        "TileHover",   Get("Settings", "TileHover", "363A46"),
        "TextColor",   Get("Settings", "TextColor", "EDEEF2"),
        "SubText",     Get("Settings", "SubText", "8E94A1"),
        "HandleColor", Get("Settings", "HandleColor", "E6E8EE"),
        "OpenOn",      StrLower(Get("Settings", "OpenOn", "hover")),
        "HoverDelay",  Integer(Get("Settings", "HoverDelay", 120)),
        "CloseDelay",  Integer(Get("Settings", "CloseDelay", 450)),
        "AutoClose",   StrLower(Get("Settings", "AutoClose", "apps")),
        "Margin",      Integer(Get("Settings", "EdgeMargin", 10)),
        "HideFS",      Get("Settings", "HideInFullscreen", "true") = "true",
        "ToggleHotkey", Get("Settings", "ToggleHotkey", "^!m"),
        "KeyHotkeys",  Get("Settings", "KeyHotkeys", ""),
        "MicDevice",   Get("Settings", "MicDevice", "Microphone"),
        "AppLogos",    Get("Settings", "AppLogos", "true") = "true",
        "IconSize",    Integer(Get("Settings", "IconSize", 22)),
        "LabelSize",   Integer(Get("Settings", "LabelSize", 12)),
        "ShowLabels",  Get("Settings", "ShowLabels", "true") = "true",
        "HandleLen",   Integer(Get("Settings", "HandleLength", 64)))

    Pages := []
    loop {
        sec := "Page" A_Index
        if !INI.Has(sec)
            break
        keys := []
        loop S["Keys"]
            keys.Push(ParseKey(Get(sec, "Key" A_Index, "")))
        Pages.Push({name: Get(sec, "Name", sec), accent: Get(sec, "Accent", "4C8DFF"), keys: keys})
    }
    if !Pages.Length {
        keys := []
        loop S["Keys"]
            keys.Push(ParseKey(""))
        Pages.Push({name: "No pages", accent: "888888", keys: keys})
    }

    ; layout (physical pixels)
    LY["pad"]  := Round(14 * sc), LY["head"] := Round(52 * sc), LY["gap"] := Round(S["Gap"] * sc)
    LY["tw"]   := Round(S["TileW"] * sc), LY["th"] := Round(S["TileH"] * sc), LY["r"] := S["Radius"] * sc
    LY["cols"] := S["Columns"], LY["rows"] := Ceil(S["Keys"] / S["Columns"])
    LY["dots"] := Round(28 * sc)
    LY["pw"]   := 2 * LY["pad"] + LY["cols"] * LY["tw"] + (LY["cols"] - 1) * LY["gap"]
    LY["ph"]   := LY["head"] + LY["rows"] * LY["th"] + (LY["rows"] - 1) * LY["gap"] + LY["dots"]
    LY["sh"]   := Round(20 * sc)                         ; room for the soft shadow
    LY["cw"]   := LY["pw"] + 2 * LY["sh"], LY["ch"] := LY["ph"] + 2 * LY["sh"]
    LY["hw"]   := Round(16 * sc), LY["hh"] := Round(110 * sc)   ; handle hit area
    LY["margin"] := Round(S["Margin"] * sc)
}

ParseKey(raw) {
    p := StrSplit(raw, "|", " `t", 4)           ; icon | Label | type | value
    return { icon:  p.Length >= 1 ? p[1] : ""
           , label: p.Length >= 2 ? p[2] : ""
           , type:  p.Length >= 3 ? StrLower(p[3]) : ""
           , val:   p.Length >= 4 ? p[4] : "" }
}

LoadState() {
    global Side, HMon, HY, CurPage
    Side := IniRead(STATE, "State", "Side", Get("Settings", "Side", "right")) = "left" ? "left" : "right"
    HMon := Integer(IniRead(STATE, "State", "Monitor", MonitorGetPrimary()))
    if (HMon < 1 || HMon > MonitorGetCount())
        HMon := MonitorGetPrimary()
    MonitorGetWorkArea HMon, , &t, , &b
    HY := Integer(IniRead(STATE, "State", "Y", (t + b) // 2 - LY["hh"] // 2))
    CurPage := Integer(IniRead(STATE, "State", "Page", 1))
    if (CurPage < 1 || CurPage > Pages.Length)
        CurPage := 1
}

SaveState(*) {
    try {
        IniWrite Side, STATE, "State", "Side"
        IniWrite HMon, STATE, "State", "Monitor"
        IniWrite HY, STATE, "State", "Y"
        IniWrite CurPage, STATE, "State", "Page"
    }
}

WatchConfig() {
    try m := FileGetTime(CFG, "M")
    catch
        return
    if (m != LastMod)
        Reload
}

; =====================================================================
;  Windows: handle + panel (per-pixel-alpha layered windows)
; =====================================================================
BuildWindows() {
    global H, P, HC, PC
    ; E0x08080000 = WS_EX_NOACTIVATE | WS_EX_LAYERED
    H := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08080000 -DPIScale", "FingerDockHandle")
    P := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08080000 -DPIScale", "FingerDock")
    HC := Canvas(LY["hw"], LY["hh"])
    PC := Canvas(LY["cw"], LY["ch"])
    PlaceHandle(true)
}

PlaceHandle(show := false) {
    global HX, HY
    MonitorGetWorkArea HMon, &l, &t, &r, &b
    HY := Clamp(HY, t, b - LY["hh"])
    HX := Side = "left" ? l : r - LY["hw"]
    if show
        H.Show(Format("NA x{} y{} w{} h{}", HX, HY, LY["hw"], LY["hh"]))
    DrawHandle()
}

DrawHandle() {
    c := HC
    c.Clear()
    c.Rect(0, 0, LY["hw"], LY["hh"], 0x01000000)      ; near-invisible, but catches the mouse
    hot := HandleHot || Dragging
    hl := Clamp(S["HandleLen"], 24, 100)
    pw := Round((hot ? 6 : 4) * sc), ph := Round((hot ? hl + 28 : hl) * sc)
    ph := Min(ph, LY["hh"] - 4)
    x := Side = "left" ? Round(3 * sc) : LY["hw"] - pw - Round(3 * sc)
    col := hot ? ARGB(255, Pages[CurPage].accent) : ARGB(140, S["HandleColor"])
    c.FillRound(x, (LY["hh"] - ph) / 2, pw, ph, pw / 2, col)
    c.Update(H.Hwnd, HX, HY)
}

ComputePanelPos() {
    global PX, PY
    MonitorGetWorkArea HMon, &l, &t, &r, &b
    sh := LY["sh"], m := LY["margin"]
    PX := Side = "left" ? l + m - sh : r - m - LY["pw"] - sh
    PY := Clamp(HY + LY["hh"] // 2 - LY["ch"] // 2, t + m - sh, b - m - LY["ph"] - sh)
}

OpenPanel() {
    global IsOpen, LastInside, HotHit, PressHit, MicMuted
    if IsOpen
        return
    IsOpen := true, LastInside := A_TickCount, HotHit := 0, PressHit := 0
    MicMuted := GetMic()
    ComputePanelPos()
    DrawPanel()
    PC.Update(P.Hwnd, PX, PY, 0)
    P.Show(Format("NA x{} y{} w{} h{}", PX, PY, LY["cw"], LY["ch"]))
    Animate(true)
}

ClosePanel(instant := false) {
    global IsOpen, HotHit, PressHit
    if !IsOpen
        return
    IsOpen := false, HotHit := 0, PressHit := 0
    if !instant
        Animate(false)
    P.Hide()
}

; slide + fade, ~110 ms
Animate(opening) {
    global Animating
    Animating := true
    dir := Side = "left" ? -1 : 1, dist := 26 * sc, n := 7
    loop n {
        t := A_Index / n
        e := opening ? 1 - (1 - t) ** 3 : 1 - t ** 2
        PC.Update(P.Hwnd, Round(PX + dir * (1 - e) * dist), PY, Round(255 * e))
        Sleep 10
    }
    Animating := false
}

Present() => PC.Update(P.Hwnd, PX, PY, 255)

Refresh() {
    if IsOpen {
        DrawPanel()
        Present()
    }
}

TogglePanel() {
    global Pinned, SuppressHover
    if !IsOpen {
        OpenPanel()
        Pinned := true
    } else if !Pinned {
        Pinned := true               ; peeking -> click pins it
    } else {
        Pinned := false, SuppressHover := true
        ClosePanel()
        return
    }
    Refresh()
}

; =====================================================================
;  Drawing the panel
; =====================================================================
DrawPanel() {
    global Hits
    c := PC
    c.Clear()
    Hits := []
    pg := Pages[CurPage], acc := pg.accent
    sh := LY["sh"], pad := LY["pad"], pw := LY["pw"], ph := LY["ph"], r := LY["r"]

    ; soft drop shadow
    loop 6 {
        i := (7 - A_Index) * (sh - 6 * sc) / 6
        c.FillRound(sh - i, sh - i + 4 * sc, pw + 2 * i, ph + 2 * i, r + 6 * sc + i, ARGB(8, "000000"))
    }
    ; body + hairline border
    c.FillRound(sh, sh, pw, ph, r + 6 * sc, ARGB(S["Opacity"], S["Bg"]))
    c.StrokeRound(sh + 0.5, sh + 0.5, pw - 1, ph - 1, r + 6 * sc, ARGB(26, "FFFFFF"))

    ; header: page name + pin + settings
    btn := Round(30 * sc), hy := sh + Round(11 * sc)
    nameW := pw - 2 * pad - 2 * btn - Round(4 * sc)
    Hits.Push({kind: "name", x: sh + pad, y: hy, w: nameW, h: btn})
    c.Text(pg.name, sh + pad + 2 * sc, hy, nameW, btn, "Segoe UI Semibold", 15 * sc, ARGB(255, S["TextColor"]), 0)
    bx := sh + pw - pad - 2 * btn - Round(4 * sc)
    for i, b in [["pin", Pinned ? "E840" : "E718"], ["gear", "E713"]] {
        x := bx + (i - 1) * (btn + Round(4 * sc))
        Hits.Push({kind: b[1], x: x, y: hy, w: btn, h: btn})
        if (HotHit = Hits.Length)
            c.FillRound(x, hy, btn, btn, btn / 2, ARGB(255, S["TileHover"]))
        col := (b[1] = "pin" && Pinned) ? ARGB(255, acc) : ARGB(255, S["SubText"])
        c.Text(Chr(Integer("0x" b[2])), x, hy, btn, btn, IconFont, 14 * sc, col)
    }

    ; tiles
    ty0 := sh + LY["head"]
    for i, k in pg.keys {
        col := Mod(i - 1, LY["cols"]), row := (i - 1) // LY["cols"]
        x := sh + pad + col * (LY["tw"] + LY["gap"]), y := ty0 + row * (LY["th"] + LY["gap"])
        w := LY["tw"], h := LY["th"]
        if (k.type = "") {
            c.StrokeRound(x + 0.5, y + 0.5, w - 1, h - 1, r, ARGB(22, "FFFFFF"))
            continue
        }
        Hits.Push({kind: "key", idx: i, x: x, y: y, w: w, h: h})
        n := Hits.Length
        c.FillRound(x, y, w, h, r, ARGB(255, HotHit = n ? S["TileHover"] : S["TileColor"]))
        if (PressHit = n)
            c.FillRound(x, y, w, h, r, ARGB(90, acc))

        icon := LTrim(k.icon, "!"), label := k.label, icol := ARGB(255, acc)
        if (k.type = "cmd" && StrLower(k.val) = "micmute" && MicMuted)
            icon := "micoff", label := "Muted", icol := ARGB(255, "FF5C7A")
        showLbl := S["ShowLabels"] && label != ""
        cy := showLbl ? y + h * 0.36 : y + h / 2           ; icon centre
        isz := S["IconSize"] * sc
        if (logo := KeyLogo(k)) {
            ls := Round(isz * 1.4)
            c.Image(logo, x + (w - ls) / 2, cy - ls / 2, ls, ls)
        } else {
            ic := IconChar(icon)
            if (ic[1] = "")
                ic := [SubStr(label, 1, 1), "Segoe UI Semibold"]
            c.Text(ic[1], x, cy - isz, w, isz * 2, ic[2], isz, icol)
        }
        if showLbl
            c.Text(label, x + 6 * sc, y + h * 0.58, w - 12 * sc, h * 0.30, S["Font"], S["LabelSize"] * sc, ARGB(235, S["TextColor"]))
    }

    ; page dots
    np := Pages.Length, d := 6 * sc, aw := 18 * sc, sp := 6 * sc
    dx := sh + (pw - ((np - 1) * (d + sp) + aw)) / 2
    dy := sh + ph - LY["dots"] / 2
    loop np {
        w := A_Index = CurPage ? aw : d
        Hits.Push({kind: "dot", idx: A_Index, x: dx - 3 * sc, y: dy - 8 * sc, w: w + 6 * sc, h: 16 * sc})
        c.FillRound(dx, dy - d / 2, w, d, d / 2, A_Index = CurPage ? ARGB(255, acc) : ARGB(70, "FFFFFF"))
        dx += w + sp
    }
}

IconChar(s) {
    if (s = "")
        return ["", ""]
    k := StrLower(s)
    if ICONS.Has(k)
        return [Chr(Integer("0x" ICONS[k])), IconFont]
    if RegExMatch(s, "i)^(?:U\+|0x)([0-9A-F]{4,5})$", &m)
        return [Chr(Integer("0x" m[1])), IconFont]
    return [s, "Segoe UI Semibold"]                  ; literal text / letter
}

HitTest(x, y) {
    for i, h in Hits
        if (x >= h.x && x < h.x + h.w && y >= h.y && y < h.y + h.h)
            return i
    return 0
}

; =====================================================================
;  Mouse
; =====================================================================
Tick() {
    global HandleHot, HandleHidden, HoverSince, SuppressHover, LastInside, HotHit, TickN
    if (Dragging || Animating)
        return
    TickN++
    if (Mod(TickN, 33) = 0)                           ; ~1 s: re-assert always-on-top
        KeepOnTop()
    if (S["HideFS"] && Mod(TickN, 15) = 0) {
        fs := IsFullscreen()
        if (fs && !HandleHidden) {
            HandleHidden := true
            H.Hide()
            if (IsOpen && !Pinned)
                ClosePanel(true)
        } else if (!fs && HandleHidden) {
            HandleHidden := false
            H.Show("NA")
            DrawHandle()
        }
    }
    MouseGetPos &mx, &my, &win
    onH := (win = H.Hwnd), onP := (IsOpen && win = P.Hwnd)
    if (onH != HandleHot) {
        HandleHot := onH
        DrawHandle()
    }
    if !onH
        SuppressHover := false

    if !IsOpen {
        if (onH && !SuppressHover && S["OpenOn"] = "hover") {
            if !HoverSince
                HoverSince := A_TickCount
            else if (A_TickCount - HoverSince >= S["HoverDelay"]) {
                HoverSince := 0
                OpenPanel()
            }
        } else
            HoverSince := 0
        return
    }

    if (onP || onH)
        LastInside := A_TickCount
    else if (!Pinned && A_TickCount - LastInside > S["CloseDelay"]) {
        ClosePanel()
        return
    }
    hit := onP ? HitTest(mx - PX, my - PY) : 0
    if (hit != HotHit) {
        HotHit := hit
        Refresh()
    }
}

OnLDown(wParam, lParam, msg, hwnd) {
    global PressHit
    if (hwnd = H.Hwnd) {
        HandleDrag()
        return 0
    }
    if (IsOpen && hwnd = P.Hwnd) {
        MouseGetPos &mx, &my
        PressHit := HitTest(mx - PX, my - PY)
        Refresh()
        return 0
    }
}

OnLUp(wParam, lParam, msg, hwnd) {
    global PressHit
    if (!IsOpen || hwnd != P.Hwnd)
        return
    MouseGetPos &mx, &my
    hit := HitTest(mx - PX, my - PY), was := PressHit
    target := (was && was = hit) ? Hits[hit] : ""
    PressHit := 0
    Refresh()
    if IsObject(target) {
        DoHit(target)
        Refresh()
    }
    return 0
}

OnRUp(wParam, lParam, msg, hwnd) {
    if (hwnd = H.Hwnd || hwnd = P.Hwnd) {
        ShowMenu()
        return 0
    }
}

OnWheel(wParam, lParam, msg, hwnd) {
    if (!IsOpen || hwnd != P.Hwnd)
        return
    GoPage(((wParam >> 16) & 0xFFFF) < 0x8000 ? -1 : 1)
    return 0
}

; click = open/pin/close, drag = move along the edge or flip sides
HandleDrag() {
    global Dragging, Side, HMon, HY
    MouseGetPos &sx, &sy
    moved := false
    while GetKeyState("LButton", "P") {
        MouseGetPos &mx, &my
        if (!moved && (Abs(my - sy) > 5 || Abs(mx - sx) > 30)) {
            moved := true, Dragging := true
            if IsOpen
                ClosePanel(true)
        }
        if moved {
            HMon := MonAt(mx, my)
            MonitorGetWorkArea HMon, &l, &t, &r, &b
            Side := mx < (l + r) // 2 ? "left" : "right"
            HY := my - LY["hh"] // 2
            PlaceHandle()
        }
        Sleep 10
    }
    Dragging := false
    if moved {
        DrawHandle()
        SaveState()
    } else
        TogglePanel()
}

DoHit(h) {
    global Pinned
    switch h.kind {
        case "key":  RunKey(h.idx)
        case "pin":  Pinned := !Pinned
        case "gear": EditConfig()
        case "dot":  GoToPage(h.idx)
        case "name": GoPage(1)
    }
}

GoPage(d) {
    global CurPage
    CurPage := Mod(CurPage - 1 + d + Pages.Length, Pages.Length) + 1
    Refresh()
}

GoToPage(n) {
    global CurPage
    if (n >= 1 && n <= Pages.Length) {
        CurPage := n
        Refresh()
    }
}

SetSide(s) {
    global Side
    Side := s
    PlaceHandle()
    if IsOpen {
        ComputePanelPos()
        Present()
    }
    SaveState()
}

ShowMenu() {
    global Pinned
    m := Menu()
    m.Add(Pinned ? "Unpin panel" : "Pin panel open", (*) => (IsOpen ? TogglePanel() : (OpenPanel(), TogglePanel())))
    m.Add("Dock left", (*) => SetSide("left"))
    m.Add("Dock right", (*) => SetSide("right"))
    m.Add()
    m.Add("Customize…", (*) => OpenEditor())
    m.Add("Edit ini in Notepad", (*) => EditRaw())
    m.Add("Reload", (*) => Reload())
    m.Add("Exit", (*) => ExitApp())
    m.Show()
}

SetupTray() {
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Open / close panel", (*) => HotkeyToggle())
    A_TrayMenu.Add("Dock left", (*) => SetSide("left"))
    A_TrayMenu.Add("Dock right", (*) => SetSide("right"))
    A_TrayMenu.Add("Customize…", (*) => OpenEditor())
    A_TrayMenu.Add("Edit ini in Notepad", (*) => EditRaw())
    A_TrayMenu.Add("Reload", (*) => Reload())
    A_TrayMenu.Add()
    A_TrayMenu.Add("Exit", (*) => ExitApp())
    A_TrayMenu.Default := "Open / close panel"
    A_IconTip := "FingerDock"
}

HotkeyToggle(*) {
    global Pinned
    if IsOpen {
        Pinned := false
        ClosePanel()
    } else {
        OpenPanel()
        Pinned := true
        Refresh()
    }
}

SetupHotkeys() {
    try Hotkey S["ToggleHotkey"], HotkeyToggle
    catch
        Tip("Bad ToggleHotkey in ini")
    for i, hk in StrSplit(S["KeyHotkeys"], ",", " `t") {
        if (hk = "" || i > S["Keys"])
            continue
        try Hotkey hk, RunKey.Bind(i)
        catch
            Tip("Bad key hotkey: " hk)
    }
}

EditConfig() => FileExist(EDITOR) ? OpenEditor() : EditRaw()
EditRaw() => Run('notepad.exe "' CFG '"')

Tip(msg) {
    x := IsOpen ? PX + LY["sh"] : HX
    y := IsOpen ? PY + LY["sh"] - Round(30 * sc) : HY
    ToolTip msg, x, Max(0, y)
    SetTimer () => ToolTip(), -1500
}

IsFullscreen() {
    try {
        hwnd := WinExist("A")
        if (!hwnd || hwnd = P.Hwnd || hwnd = H.Hwnd)
            return false
        cls := WinGetClass(hwnd)
        if (cls = "Progman" || cls = "WorkerW" || cls = "Shell_TrayWnd")
            return false
        if (WinGetMinMax(hwnd) != 0)                  ; maximized/minimized = not full screen
            return false
        if ((WinGetStyle(hwnd) & 0xC00000) = 0xC00000)  ; has a title bar = normal window
            return false
        WinGetPos &wx, &wy, &ww, &wh, hwnd
        MonitorGet MonAt(wx + ww // 2, wy + wh // 2), &ml, &mt, &mr, &mb
        return (wx = ml && wy = mt && ww = mr - ml && wh = mb - mt)
    }
    return false
}

MonAt(x, y) {
    loop MonitorGetCount() {
        MonitorGet A_Index, &l, &t, &r, &b
        if (x >= l && x < r && y >= t && y < b)
            return A_Index
    }
    return MonitorGetPrimary()
}

; push handle (and panel if open) back to the top of the always-on-top band
KeepOnTop() {
    flags := 0x0001 | 0x0002 | 0x0010 | 0x0200       ; NOSIZE|NOMOVE|NOACTIVATE|NOOWNERZORDER
    if !HandleHidden
        DllCall("SetWindowPos", "ptr", H.Hwnd, "ptr", -1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", flags)
    if IsOpen
        DllCall("SetWindowPos", "ptr", P.Hwnd, "ptr", -1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", flags)
}

; =====================================================================
;  App logos (real icons from programs, files, folders, Store apps, links)
; =====================================================================
; For app/run keys: the program's own logo. Put "!" before the icon name
; in the ini (e.g. !globe) to force the symbol instead.
KeyLogo(k) {
    if (!S["AppLogos"] || !(k.type = "app" || k.type = "run") || SubStr(k.icon, 1, 1) = "!")
        return 0
    app := AppIdentity(k.type, k.val)
    return app.shell = "" ? 0 : GetLogo(app.shell)
}

PreloadLogos() {
    for pg in Pages
        for k in pg.keys
            try KeyLogo(k)
    Refresh()
}

; Works out how to find, launch and draw an app/run value.
;   win   = window to look for     pkg   = Store package name (window match)
;   run   = what to launch         shell = path/item used for the logo
AppIdentity(type, val) {
    ck := type "|" val
    if IdCache.Has(ck)
        return IdCache[ck]
    app := {win: "", pkg: "", run: val, shell: ""}
    if (type = "app") {
        p := StrSplit(val, ",", " `t", 2)
        first := p[1], app.run := p.Length > 1 ? p[2] : p[1]
        if InStr(first, "ahk_")
            app.win := first
        else if RegExMatch(first, "i)\.exe$")
            app.win := "ahk_exe " first
    }
    t := app.run
    try {
        if RegExMatch(t, "i)^aumid:(.+)$", &m) {
            app.run := "shell:AppsFolder\" m[1], app.shell := app.run, app.pkg := PkgName(m[1])
        } else if RegExMatch(t, "i)^shell:AppsFolder\\(.+)$", &m) {
            app.shell := t, app.pkg := PkgName(m[1])
        } else if RegExMatch(t, "^([A-Za-z][\w+.\-]+):", &m) {        ; link / protocol (https:, whatsapp:, ms-settings:)
            scheme := m[1], web := scheme ~= "i)^(https?|ftp)$"
            aid := web ? "" : AssocStr(scheme, 21, 0x1000)                ; Store app behind the protocol?
            if InStr(aid, "!") {
                app.shell := "shell:AppsFolder\" aid
                if (type = "app" && app.win = "")
                    app.pkg := PkgName(aid)
            } else {
                exe := AssocStr(scheme, 2, 0x1000)                         ; program behind the protocol
                if (exe != "" && FileExist(exe)) {
                    app.shell := exe
                    if (type = "app" && app.win = "" && !web)
                        app.win := "ahk_exe " FileName(exe)
                }
            }
        } else {
            path := Expand(t)
            if !FileExist(path)
                path := RegExMatch(t, "i)\.exe$") ? ResolveExe(t) : ""
            app.shell := path
            if (type = "app" && app.win = "" && path ~= "i)\.exe$")
                app.win := "ahk_exe " FileName(path)
        }
    }
    IdCache[ck] := app
    return app
}

PkgName(aumid) => RegExReplace(StrSplit(aumid, "!")[1], "_[^_]+$")
FileName(p) => RegExReplace(p, ".*\\")

Expand(s) {
    buf := Buffer(8192, 0)
    DllCall("ExpandEnvironmentStringsW", "wstr", s, "ptr", buf, "uint", 4096)
    return StrGet(buf)
}

AssocStr(assoc, what, flags := 0) {
    size := 1024, buf := Buffer(size * 2, 0)
    if (DllCall("shlwapi\AssocQueryStringW", "uint", flags, "uint", what, "wstr", assoc, "ptr", 0, "ptr", buf, "uint*", &size) = 0)
        return StrGet(buf)
    return ""
}

ResolveExe(name) {
    try {
        if (pid := ProcessExist(name))
            return ProcessGetPath(pid)
    }
    for root in ["HKCU", "HKLM"] {
        try {
            v := Expand(Trim(RegRead(root "\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" name), '"'))
            if FileExist(v)
                return v
        }
    }
    dirs := [A_WinDir, A_WinDir "\System32", EnvGet("LOCALAPPDATA") "\Microsoft\WindowsApps"]
    for d in StrSplit(EnvGet("PATH"), ";")
        dirs.Push(d)
    for d in dirs
        if (d != "" && FileExist(d "\" name))
            return d "\" name
    return ""
}

GetLogo(path) {
    if LogoCache.Has(path)
        return LogoCache[path].bmp
    LogoCache[path] := {bmp: 0}
    img := ShellLogo(path, sc > 1.25 ? 128 : 64)
    if img
        LogoCache[path] := img
    return img ? img.bmp : 0
}

; Ask Windows for the item's icon (same one Explorer / Start shows), with alpha.
ShellLogo(path, size) {
    iid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "wstr", "{BCC18B79-BA16-442F-80C4-8A59C30C463B}", "ptr", iid)  ; IShellItemImageFactory
    if (DllCall("shell32\SHCreateItemFromParsingName", "wstr", path, "ptr", 0, "ptr", iid, "ptr*", &fac := 0) != 0 || !fac)
        return 0
    hbm := 0
    try {
        if (A_PtrSize = 8)
            ComCall(3, fac, "int64", (size << 32) | size, "int", 0x5, "ptr*", &hbm)   ; ICONONLY | BIGGERSIZEOK
        else
            ComCall(3, fac, "int", size, "int", size, "int", 0x5, "ptr*", &hbm)
    }
    ObjRelease(fac)
    return hbm ? HbmToGdip(hbm) : 0
}

HbmToGdip(hbm) {
    bm := Buffer(A_PtrSize = 8 ? 32 : 24, 0)
    DllCall("GetObject", "ptr", hbm, "int", bm.Size, "ptr", bm)
    w := NumGet(bm, 4, "int"), h := Abs(NumGet(bm, 8, "int"))
    if (w < 1 || h < 1) {
        DllCall("DeleteObject", "ptr", hbm)
        return 0
    }
    bi := Buffer(40, 0)
    NumPut("uint", 40, bi, 0), NumPut("int", w, bi, 4), NumPut("int", -h, bi, 8)
    NumPut("ushort", 1, bi, 12), NumPut("ushort", 32, bi, 14)
    bits := Buffer(w * h * 4, 0)
    hdc := DllCall("GetDC", "ptr", 0, "ptr")
    DllCall("GetDIBits", "ptr", hdc, "ptr", hbm, "uint", 0, "uint", h, "ptr", bits, "ptr", bi, "uint", 0)
    DllCall("ReleaseDC", "ptr", 0, "ptr", hdc)
    DllCall("DeleteObject", "ptr", hbm)
    hasAlpha := false
    loop w * h
        if NumGet(bits, A_Index * 4 - 1, "uchar") {
            hasAlpha := true
            break
        }
    if !hasAlpha                                        ; old-style icon without alpha -> opaque
        loop w * h
            NumPut("uchar", 255, bits, A_Index * 4 - 1)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w, "int", h, "int", w * 4, "int", 0xE200B, "ptr", bits, "ptr*", &bmp := 0)
    return bmp ? {bmp: bmp, buf: bits} : 0
}

SavePng(bmp, file) {
    clsid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "wstr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
    return DllCall("gdiplus\GdipSaveImageToFile", "ptr", bmp, "wstr", file, "ptr", clsid, "ptr", 0) = 0
}

; =====================================================================
;  Customize… : scan apps for the editor, then open FingerDock Editor.html
; =====================================================================
OpenEditor() {
    if !FileExist(EDITOR) {
        MsgBox "FingerDock Editor.html is not in this folder.", "FingerDock", "Icon!"
        return
    }
    ToolTip "FingerDock: scanning your apps…"
    try WriteEditorData()
    catch as e
        MsgBox "App scan failed: " e.Message "`nThe editor still works, without the app list.", "FingerDock", "Icon!"
    ToolTip
    url := "file:///" StrReplace(StrReplace(EDITOR, "\", "/"), " ", "%20")
    try Run('msedge.exe --app="' url '"')
    catch
        Run('"' EDITOR '"')
}

IconFile(shell) {
    id := RegExReplace(StrLower(shell), "[^a-z0-9]+", "_")
    if (StrLen(id) > 70)
        id := SubStr(id, -70)
    return "icons/" Trim(id, "_") ".png"
}

; Saves the logo PNG for the editor (once). Returns the relative path or "".
EnsureIcon(shell) {
    rel := IconFile(shell), absP := A_ScriptDir "\" StrReplace(rel, "/", "\")
    if FileExist(absP)
        return rel
    img := ShellLogo(shell, 64)
    if !img
        return ""
    ok := SavePng(img.bmp, absP)
    DllCall("gdiplus\GdipDisposeImage", "ptr", img.bmp)
    return ok ? rel : ""
}

WriteEditorData() {
    DirCreate A_ScriptDir "\icons"
    apps := [], seen := Map()
    ; desktop apps from the Start Menu
    for root in [A_StartMenuCommon "\Programs", A_StartMenu "\Programs"] {
        loop files root "\*.lnk", "R" {
            name := RegExReplace(A_LoopFileName, "i)\.lnk$")
            if (name ~= "i)uninstall|readme|read me|help|website|documentation|release notes|license|manual")
                continue
            try FileGetShortcut A_LoopFileFullPath, &target
            catch
                continue
            target := Expand(target)
            if !(target ~= "i)\.exe$") || !FileExist(target)
                continue
            if (seen.Has(StrLower(target)) || seen.Has("n:" StrLower(name)))
                continue
            seen[StrLower(target)] := 1, seen["n:" StrLower(name)] := 1
            apps.Push({name: name, exe: FileName(target), path: target, aumid: "", icon: EnsureIcon(target)})
        }
    }
    ; Store / packaged apps (WhatsApp, Teams, Spotify, Settings…)
    try {
        for item in ComObject("Shell.Application").NameSpace("shell:AppsFolder").Items() {
            aumid := item.Path, name := item.Name
            if (!InStr(aumid, "!") || seen.Has("n:" StrLower(name)))
                continue
            seen["n:" StrLower(name)] := 1
            apps.Push({name: name, exe: "", path: "", aumid: aumid, icon: EnsureIcon("shell:AppsFolder\" aumid)})
        }
    }
    ; logos for the keys already in the ini
    keyIcons := Map()
    for pg in Pages
        for k in pg.keys
            if (k.type = "app" || k.type = "run") {
                app := AppIdentity(k.type, k.val)
                if (app.shell != "" && (rel := EnsureIcon(app.shell)) != "")
                    keyIcons[k.type "|" k.val] := rel
            }

    out := 'window.MACROPAD_APPS = {"scanned": ' J(FormatTime(, "yyyy-MM-dd HH:mm")) ', "apps": ['
    for i, a in apps
        out .= (i > 1 ? "," : "") '`n{"name":' J(a.name) ',"exe":' J(a.exe) ',"path":' J(a.path) ',"aumid":' J(a.aumid) ',"icon":' J(a.icon) '}'
    out .= '], "keyIcons": {'
    n := 0
    for key, rel in keyIcons
        out .= (n++ ? "," : "") '`n' J(key) ':' J(rel)
    out .= '}};'
    f := FileOpen(A_ScriptDir "\editor-apps.js", "w", "UTF-8-RAW")
    f.Write(out)
    f.Close()
    WriteEditorIni()
}

; editor-data.js = current ini + last backup + folder, so the editor always opens up to date
WriteEditorIni() {
    bak := A_ScriptDir "\fingerdock.backup.ini"
    out := 'window.MACROPAD_DATA = {"folder": ' J(A_ScriptDir) ', "written": ' J(FormatTime(, "yyyy-MM-dd HH:mm:ss"))
    out .= ', "port": ' (SrvPort || 0) ', "token": ' J(SrvToken)
    out .= ', "ini": ' J(FileRead(CFG, "UTF-8")) ', "backup": ' J(FileExist(bak) ? FileRead(bak, "UTF-8") : "") '};'
    f := FileOpen(A_ScriptDir "\editor-data.js", "w", "UTF-8-RAW")
    f.Write(out)
    f.Close()
}

; Fallback save: the editor downloads "fingerdock-save.txt" (Edge blocks .ini downloads). FingerDock picks it up
; from Downloads, backs up the old config, puts the new one here and reloads.
WatchEditorSave() {
    newest := "", t := 0
    loop files DLDIR "\*-save*.*"
        if (A_LoopFileName ~= "i)^(fingerdock-save|macropad-editor-save).*\.(txt|ini)$" && A_LoopFileTimeModified >= t)
            t := A_LoopFileTimeModified, newest := A_LoopFileFullPath
    if (newest = "")
        return
    try {
        txt := FileRead(newest, "UTF-8")
        if !InStr(txt, "[Settings]")
            throw Error("that file isn't a FingerDock config")
        if FileExist(CFG)
            FileCopy CFG, A_ScriptDir "\fingerdock.backup.ini", 1
        f := FileOpen(CFG, "w", "UTF-8-RAW")
        f.Write(txt)
        f.Close()
    } catch as e {
        MsgBox "Couldn't apply the editor's save: " e.Message, "FingerDock", "Icon!"
    }
    loop files DLDIR "\*-save*.*"
        if (A_LoopFileName ~= "i)^(fingerdock-save|macropad-editor-save).*\.(txt|ini)$")
            try FileDelete A_LoopFileFullPath
    ; WatchConfig sees the new ini and reloads the pad
}

; =====================================================================
;  Tiny local server so the editor can save without any download popup.
;  Listens on 127.0.0.1 only (never the network) and needs a secret
;  token that only the local editor-data.js file knows.
; =====================================================================
; (server globals are declared at the top of the script)

StartServer() {
    global SrvSock, SrvPort, SrvToken
    SrvToken := IniRead(STATE, "State", "Token", "")
    if (StrLen(SrvToken) < 24) {
        SrvToken := ""
        loop 32
            SrvToken .= SubStr("abcdefghijkmnpqrstuvwxyz23456789", Random(1, 32), 1)
        try IniWrite SrvToken, STATE, "State", "Token"
    }
    wsa := Buffer(512, 0)
    if DllCall("ws2_32\WSAStartup", "ushort", 0x0202, "ptr", wsa)
        return
    OnMessage 0x5555, OnSockMsg
    loop 8 {
        port := 47612 + A_Index
        sk := DllCall("ws2_32\socket", "int", 2, "int", 1, "int", 6, "ptr")
        if (sk = -1)
            continue
        addr := Buffer(16, 0)
        NumPut("ushort", 2, addr, 0)
        NumPut("ushort", DllCall("ws2_32\htons", "ushort", port, "ushort"), addr, 2)
        NumPut("uint", 0x0100007F, addr, 4)                  ; 127.0.0.1
        if (DllCall("ws2_32\bind", "ptr", sk, "ptr", addr, "int", 16) = 0
            && DllCall("ws2_32\listen", "ptr", sk, "int", 16) = 0) {
            DllCall("ws2_32\WSAAsyncSelect", "ptr", sk, "ptr", P.Hwnd, "uint", 0x5555, "int", 0x08)   ; FD_ACCEPT
            SrvSock := sk, SrvPort := port
            return
        }
        DllCall("ws2_32\closesocket", "ptr", sk)
    }
}

OnSockMsg(wParam, lParam, *) {
    ev := lParam & 0xFFFF
    if (ev = 0x08) {                                          ; FD_ACCEPT
        cs := DllCall("ws2_32\accept", "ptr", wParam, "ptr", 0, "ptr", 0, "ptr")
        if (cs != -1) {
            DllCall("ws2_32\WSAAsyncSelect", "ptr", cs, "ptr", P.Hwnd, "uint", 0x5555, "int", 0x21)  ; FD_READ | FD_CLOSE
            SrvConns[cs] := Buffer(0)
        }
    } else if (ev = 0x01) {                                   ; FD_READ
        if !SrvConns.Has(wParam)
            return 0
        tmp := Buffer(65536)
        n := DllCall("ws2_32\recv", "ptr", wParam, "ptr", tmp, "int", 65536, "int", 0, "int")
        if (n <= 0)
            return 0
        old := SrvConns[wParam], nb := Buffer(old.Size + n)
        if old.Size
            DllCall("RtlMoveMemory", "ptr", nb, "ptr", old, "uptr", old.Size)
        DllCall("RtlMoveMemory", "ptr", nb.Ptr + old.Size, "ptr", tmp, "uptr", n)
        SrvConns[wParam] := nb
        try SrvHandle(wParam)
        catch
            SrvClose(wParam)
    } else if (ev = 0x20) {                                   ; FD_CLOSE
        SrvClose(wParam)
    }
    return 0
}

SrvHandle(cs) {
    buf := SrvConns[cs]
    head := StrGet(buf, Min(buf.Size, 16384), "CP28591")       ; bytes 1:1
    hp := InStr(head, "`r`n`r`n")
    if !hp
        return
    hlen := hp + 3
    cl := RegExMatch(head, "im)^Content-Length:\s*(\d+)", &m) ? Integer(m[1]) : 0
    if (buf.Size < hlen + cl)
        return                                               ; wait for the rest
    if !RegExMatch(head, "^([A-Z]+) (\S+)", &rq)
        return SrvSend(cs, 400, "bad request")
    method := rq[1], url := rq[2], body := ""
    if cl {
        bb := Buffer(cl + 2, 0)
        DllCall("RtlMoveMemory", "ptr", bb, "ptr", buf.Ptr + hlen, "uptr", cl)
        body := StrGet(bb, "UTF-8")
    }
    if (method = "OPTIONS")
        return SrvSend(cs, 204, "")
    if !InStr(url, "token=" SrvToken)
        return SrvSend(cs, 403, "forbidden")
    if (url ~= "^/ping")
        return SrvSend(cs, 200, "macropad")
    if (url ~= "^/ini")
        return SrvSend(cs, 200, FileRead(CFG, "UTF-8"))
    if (method = "POST" && url ~= "^/save") {
        if !InStr(body, "[Settings]")
            return SrvSend(cs, 400, "not a FingerDock config")
        try {
            if FileExist(CFG)
                FileCopy CFG, A_ScriptDir "\fingerdock.backup.ini", 1
            fo := FileOpen(CFG, "w", "UTF-8-RAW")
            fo.Write(body)
            fo.Close()
        } catch as e {
            return SrvSend(cs, 500, e.Message)
        }
        return SrvSend(cs, 200, "saved")                     ; WatchConfig reloads the pad
    }
    return SrvSend(cs, 404, "not found")
}

SrvSend(cs, status, text) {
    reason := Map(200, "OK", 204, "No Content", 400, "Bad Request", 403, "Forbidden", 404, "Not Found", 500, "Server Error")[status]
    blen := StrPut(text, "UTF-8") - 1
    msg := "HTTP/1.1 " status " " reason "`r`n"
        . "Content-Type: text/plain; charset=utf-8`r`n"
        . "Access-Control-Allow-Origin: *`r`n"
        . "Access-Control-Allow-Methods: GET, POST, OPTIONS`r`n"
        . "Access-Control-Allow-Headers: *`r`n"
        . "Access-Control-Allow-Private-Network: true`r`n"
        . "Cache-Control: no-store`r`n"
        . "Content-Length: " blen "`r`n"
        . "Connection: close`r`n`r`n" text
    ob := Buffer(StrPut(msg, "UTF-8"))
    total := StrPut(msg, ob, "UTF-8") - 1, sent := 0, tries := 0
    while (sent < total && tries < 400) {
        r := DllCall("ws2_32\send", "ptr", cs, "ptr", ob.Ptr + sent, "int", total - sent, "int", 0, "int")
        if (r > 0)
            sent += r
        else {
            tries++
            Sleep 5                                          ; socket busy, try again
        }
    }
    SrvClose(cs)
}

SrvClose(cs) {
    if SrvConns.Has(cs)
        SrvConns.Delete(cs)
    DllCall("ws2_32\closesocket", "ptr", cs)
}

DownloadsDir() {
    try {
        guid := Buffer(16)
        DllCall("ole32\CLSIDFromString", "wstr", "{374DE290-123F-4565-9164-39C4925E467B}", "ptr", guid)
        if (DllCall("shell32\SHGetKnownFolderPath", "ptr", guid, "uint", 0, "ptr", 0, "ptr*", &p := 0) = 0) {
            path := StrGet(p, "UTF-16")
            DllCall("ole32\CoTaskMemFree", "ptr", p)
            return path
        }
    }
    return EnvGet("USERPROFILE") "\Downloads"
}

J(s) {
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`t", "\t")
    return '"' s '"'
}

; If Windows was starting the old MacroPad.ahk at login, point that shortcut at FingerDock.
MigrateStartup() {
    loop files A_Startup "\*.lnk" {
        try {
            FileGetShortcut A_LoopFileFullPath, &target
            if (target ~= "i)\\MacroPad\.ahk$") {
                FileCreateShortcut A_ScriptFullPath, A_Startup "\FingerDock.lnk", A_ScriptDir, , "FingerDock", A_ScriptDir "\fingerdock.ico"
                FileDelete A_LoopFileFullPath
            }
        }
    }
}

Clamp(v, lo, hi) => Max(lo, Min(hi, v))
ARGB(a, hex) => (a << 24) | (Integer("0x" hex) & 0xFFFFFF)

; =====================================================================
;  Actions
; =====================================================================
RunKey(i, *) {
    k := Pages[CurPage].keys[i]
    if (k.type = "")
        return
    try RunAction(k.type, k.val)
    catch as e
        Tip("Error on '" k.label "': " e.Message)
    ac := S["AutoClose"]
    if (IsOpen && !Pinned && (ac = "always" || (ac = "apps" && (k.type = "app" || k.type = "run"))))
        ClosePanel()
}

RunAction(type, val) {
    switch type {
        case "send", "keys": Send val
        case "text":  SendText StrReplace(val, "\n", "`n")
        case "run":   Run val
        case "app":   FocusApp(val)
        case "cmd":   RunCmd(val)
        case "sleep": Sleep Integer(val)
        case "multi":
            for step in StrSplit(val, ">>", " `t") {
                p := StrSplit(step, ":", " `t", 2)
                RunAction(StrLower(p[1]), p.Length > 1 ? p[2] : "")
                Sleep 60
            }
        default: throw Error("unknown action type '" type "'")
    }
}

; app | msedge.exe   or   app | ahk_class CabinetWClass , explorer.exe
FocusApp(val) {
    app := AppIdentity("app", val)
    ids := []
    if (app.win != "") {
        for id in WinGetList(app.win)
            if (WinGetTitle(id) != "")
                ids.Push(id)
    } else if (app.pkg != "") {                       ; Store app: match by package folder
        for id in WinGetList() {
            try {
                if (WinGetTitle(id) != "" && InStr(WinGetProcessPath(id), "\WindowsApps\" app.pkg "_"))
                    ids.Push(id)
            }
        }
    }
    if !ids.Length
        return Run(app.run)
    if WinActive("ahk_id " ids[1]) {
        if (ids.Length > 1)
            WinActivate ids[ids.Length]
        else
            WinMinimize ids[1]
    } else
        WinActivate ids[1]
}

RunCmd(val) {
    p := StrSplit(val, " ", " `t", 2)
    arg := p.Length > 1 ? p[2] : ""
    switch StrLower(p[1]) {
        case "micmute":    ToggleMic()
        case "pin":        PinActive()
        case "seethrough": SeeThroughActive()
        case "center":     CenterActive()
        case "lock":       DllCall("LockWorkStation")
        case "nextpage":   GoPage(1)
        case "prevpage":   GoPage(-1)
        case "page":       GoToPage(Integer(arg))
        case "edit":       EditConfig()
        case "customize":  OpenEditor()
        case "reload":     Reload
        case "close":      ClosePanel()
        default: throw Error("unknown cmd '" p[1] "'")
    }
}

GetMic() {
    try return SoundGetMute(, S["MicDevice"])
    return false
}

ToggleMic() {
    global MicMuted
    try {
        SoundSetMute -1, , S["MicDevice"]
        MicMuted := SoundGetMute(, S["MicDevice"])
        Tip(MicMuted ? "Mic muted" : "Mic live")
    } catch {
        Send "#!k"                           ; Windows 11 call-mute fallback
        Tip("Mic toggled (Win+Alt+K)")
    }
}

PinActive() {
    hwnd := WinExist("A")
    WinSetAlwaysOnTop -1, hwnd
    Tip((WinGetExStyle(hwnd) & 0x8) ? "Pinned on top" : "Unpinned")
}

SeeThroughActive() {
    hwnd := WinExist("A")
    WinSetTransparent (WinGetTransparent(hwnd) = "" ? 190 : "Off"), hwnd
}

CenterActive() {
    hwnd := WinExist("A")
    if (WinGetMinMax(hwnd) != 0)
        WinRestore hwnd
    WinGetPos &x, &y, &w, &h, hwnd
    MonitorGetWorkArea MonAt(x + w // 2, y + h // 2), &l, &t, &r, &b
    WinMove l + (r - l - w) // 2, t + (b - t - h) // 2, , , hwnd
}

; =====================================================================
;  Tiny GDI+ canvas (anti-aliased drawing onto a 32-bit layered window)
; =====================================================================
GdipStart() {
    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("uint", 1, si)
    DllCall("gdiplus\GdiplusStartup", "ptr*", &tok := 0, "ptr", si, "ptr", 0)
}

FontExists(name) {
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", name, "ptr", 0, "ptr*", &f := 0)
    if f
        DllCall("gdiplus\GdipDeleteFontFamily", "ptr", f)
    return f != 0
}

class Canvas {
    __New(w, h) {
        this.w := w, this.h := h
        bi := Buffer(40, 0)
        NumPut("uint", 40, bi, 0), NumPut("int", w, bi, 4), NumPut("int", -h, bi, 8)
        NumPut("ushort", 1, bi, 12), NumPut("ushort", 32, bi, 14)
        this.hdc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        this.hbm := DllCall("CreateDIBSection", "ptr", this.hdc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        DllCall("SelectObject", "ptr", this.hdc, "ptr", this.hbm, "ptr")
        DllCall("gdiplus\GdipCreateFromHDC", "ptr", this.hdc, "ptr*", &g := 0)
        this.g := g
        DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)      ; anti-alias
        DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)    ; half-pixel
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", 4)  ; AA text (works on alpha)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7)  ; high-quality bicubic
    }

    Image(bmp, x, y, w, h) => DllCall("gdiplus\GdipDrawImageRect", "ptr", this.g, "ptr", bmp, "float", x, "float", y, "float", w, "float", h)

    Clear() => DllCall("gdiplus\GdipGraphicsClear", "ptr", this.g, "uint", 0)

    Rect(x, y, w, h, argb) {
        DllCall("gdiplus\GdipCreateSolidFill", "uint", argb, "ptr*", &b := 0)
        DllCall("gdiplus\GdipFillRectangle", "ptr", this.g, "ptr", b, "float", x, "float", y, "float", w, "float", h)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
    }

    Path(x, y, w, h, r) {
        d := Max(1, Min(r * 2, w, h))
        DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &p := 0)
        DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x,         "float", y,         "float", d, "float", d, "float", 180, "float", 90)
        DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x + w - d, "float", y,         "float", d, "float", d, "float", 270, "float", 90)
        DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x + w - d, "float", y + h - d, "float", d, "float", d, "float", 0,   "float", 90)
        DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x,         "float", y + h - d, "float", d, "float", d, "float", 90,  "float", 90)
        DllCall("gdiplus\GdipClosePathFigure", "ptr", p)
        return p
    }

    FillRound(x, y, w, h, r, argb) {
        p := this.Path(x, y, w, h, r)
        DllCall("gdiplus\GdipCreateSolidFill", "uint", argb, "ptr*", &b := 0)
        DllCall("gdiplus\GdipFillPath", "ptr", this.g, "ptr", b, "ptr", p)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
        DllCall("gdiplus\GdipDeletePath", "ptr", p)
    }

    StrokeRound(x, y, w, h, r, argb, width := 1) {
        p := this.Path(x, y, w, h, r)
        DllCall("gdiplus\GdipCreatePen1", "uint", argb, "float", width, "int", 2, "ptr*", &pen := 0)
        DllCall("gdiplus\GdipDrawPath", "ptr", this.g, "ptr", pen, "ptr", p)
        DllCall("gdiplus\GdipDeletePen", "ptr", pen)
        DllCall("gdiplus\GdipDeletePath", "ptr", p)
    }

    ; align: 0 left, 1 center, 2 right — always vertically centred, single line with ellipsis
    Text(str, x, y, w, h, font, size, argb, align := 1) {
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", font, "ptr", 0, "ptr*", &fam := 0)
        if !fam
            DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", "Segoe UI", "ptr", 0, "ptr*", &fam := 0)
        DllCall("gdiplus\GdipCreateFont", "ptr", fam, "float", size, "int", 0, "int", 2, "ptr*", &f := 0)
        DllCall("gdiplus\GdipCreateStringFormat", "int", 0x1000, "int", 0, "ptr*", &fmt := 0)   ; NoWrap
        DllCall("gdiplus\GdipSetStringFormatAlign", "ptr", fmt, "int", align)
        DllCall("gdiplus\GdipSetStringFormatLineAlign", "ptr", fmt, "int", 1)
        DllCall("gdiplus\GdipSetStringFormatTrimming", "ptr", fmt, "int", 3)                   ; ellipsis
        DllCall("gdiplus\GdipCreateSolidFill", "uint", argb, "ptr*", &b := 0)
        rc := Buffer(16)
        NumPut("float", x, "float", y, "float", w, "float", h, rc)
        DllCall("gdiplus\GdipDrawString", "ptr", this.g, "wstr", str, "int", -1, "ptr", f, "ptr", rc, "ptr", fmt, "ptr", b)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
        DllCall("gdiplus\GdipDeleteStringFormat", "ptr", fmt)
        DllCall("gdiplus\GdipDeleteFont", "ptr", f)
        DllCall("gdiplus\GdipDeleteFontFamily", "ptr", fam)
    }

    Update(hwnd, x, y, alpha := 255) {
        pt := Buffer(8), sz := Buffer(8), src := Buffer(8, 0)
        NumPut("int", x, "int", y, pt)
        NumPut("int", this.w, "int", this.h, sz)
        blend := (alpha << 16) | (1 << 24)      ; SourceConstantAlpha, AC_SRC_ALPHA
        DllCall("UpdateLayeredWindow", "ptr", hwnd, "ptr", 0, "ptr", pt, "ptr", sz
            , "ptr", this.hdc, "ptr", src, "uint", 0, "uint*", &blend, "uint", 2)
    }
}
