# FingerDock

**A macro pad that lives on the edge of your screen.** FingerDock is a free sidebar for Windows, written in AutoHotkey v2. Touch the thin handle at the screen edge and a pad of buttons slides out: snap windows, open apps, control media, mute your mic or type a snippet. It never steals focus, so every button acts on the window you were using.

**[⬇ Download FingerDock.zip](https://github.com/VedaManikanta05/fingerdock-macropad/releases/latest/download/FingerDock.zip)** · [Website and live demo](https://vedamanikanta05.github.io/fingerdock-macropad/) · [User manual (PDF)](docs/FingerDock%20-%20User%20Manual.pdf)

![FingerDock Editor demo](docs/demo.gif)

---

## Features

- **Out of the way until you need it.** Hover the handle to peek at the panel, click it to keep it open, and drag it along the edge or across to the other side (this works across monitors). It hides during full-screen video and games.
- **Six kinds of button**
  - `send`: press a key combination such as `#{Left}` or `^+t`
  - `app`: open an app, bring it to the front, or cycle through its windows
  - `run`: open a website, file, folder or Windows setting
  - `text`: type a snippet, with line breaks
  - `multi`: run several steps in a row, with pauses
  - `cmd`: built-ins: system-wide mic mute, always-on-top, see-through window, centre window, lock PC, page switching
- **Pages** with their own accent colour. Switch with the mouse wheel or the dots.
- **Real app logos** on App and Open buttons
- **Hotkeys:** `Ctrl+Alt+M` opens and closes the panel, and every button can have its own shortcut
- **A visual editor** (right-click the panel and choose **Customize…**) with your installed apps, layout presets from 1×4 to 3×4, themes (Dark, Midnight, OLED, Nord, Light and more) and a live preview. It saves straight back to FingerDock.
- **One plain-text config file.** Edit `fingerdock.ini`, save it, and the pad reloads itself.

## Install

1. Download **[FingerDock.zip](https://github.com/VedaManikanta05/fingerdock-macropad/releases/latest/download/FingerDock.zip)** and extract it to a folder you'll keep.
2. Run **FingerDock.exe**. The handle appears on the screen edge, and the FingerDock icon appears in the system tray.
3. Optional: to start FingerDock with Windows, press `Win+R`, type `shell:startup`, and put a shortcut to `FingerDock.exe` in that folder.

Keep `FingerDock.exe`, `fingerdock.ini`, `FingerDock Editor.html` and `fingerdock.ico` together in the same folder.

> **SmartScreen warning:** FingerDock isn't code-signed, so Windows may warn you the first time you run it. Choose **More info**, then **Run anyway**.

### Run from source

Install [AutoHotkey v2](https://www.autohotkey.com), clone or [download this repository](https://github.com/VedaManikanta05/fingerdock-macropad/archive/refs/heads/main.zip), and double-click `FingerDock.ahk`.

## Configure

Open the config with the gear icon on the panel. Each button is one line:

```ini
KeyN = icon | Label | type | value
```

```ini
[Page1]
Name=Windows
Accent=4C8DFF
Key1=dockleft  | Snap Left    | send | #{Left}
Key2=globe     | Browser      | app  | chrome.exe
Key3=settings  | Display      | run  | ms-settings:display
Key4=send      | Quick Reply  | text | Thanks!\nBest regards
Key5=copy      | Copy All     | multi| send: ^a >> sleep: 100 >> send: ^c
Key6=mic       | Mic          | cmd  | micmute
```

Key symbols: `^` Ctrl, `!` Alt, `+` Shift, `#` Win. The [user manual](docs/FingerDock%20-%20User%20Manual.pdf) lists every icon name, setting, built-in command and layout preset, and includes ready-made buttons and troubleshooting tips.

## Repository layout

```
FingerDock.ahk            The program (AutoHotkey v2)
FingerDock Editor.html    The visual editor, opened by Customize…
fingerdock.ini            Default settings: 4 pages, 2×3 layout
fingerdock.ico            Tray icon
index.html                Project website (GitHub Pages)
docs/                     Manual (PDF and text), demo GIF and video, website fonts
```

FingerDock creates `fingerdock.state.ini`, `fingerdock.backup.ini`, `editor-apps.js`, `editor-data.js` and an `icons/` folder on each PC. They're personal to that machine, so `.gitignore` keeps them out of the repo.

## Sister project

Prefer a spinning ring of buttons, or a wheel that opens under your mouse? **[OrbitDock](https://github.com/VedaManikanta05/OrbitDock)** uses the same button types ([website](https://vedamanikanta05.github.io/OrbitDock/)).

## Requirements

Windows 10 or 11. The release `.exe` is self-contained; the `.ahk` needs AutoHotkey v2. The editor opens in Microsoft Edge.
