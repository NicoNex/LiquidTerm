<div align="center">

<img src="Resources/AppIcon.svg" width="128" alt="LiquidTerm app icon">

# LiquidTerm

**A fast, open-source macOS terminal built from Liquid Glass.**

The whole window is Apple's Liquid Glass, so your desktop shows through and bends at the edges. The text sits on a tinted layer that keeps it readable. Rendering runs on the GPU with Metal, and every Terminal.app shortcut you already know works.

[**Download the latest release**](https://github.com/NicoNex/LiquidTerm/releases/latest) · macOS 26 Tahoe or later · Apple silicon

[![Build](https://github.com/NicoNex/LiquidTerm/actions/workflows/release.yml/badge.svg)](https://github.com/NicoNex/LiquidTerm/actions/workflows/release.yml)
[![Latest build](https://img.shields.io/github/v/release/NicoNex/LiquidTerm?label=latest%20build&color=brightgreen)](https://github.com/NicoNex/LiquidTerm/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/license-GPLv3-blue.svg)](LICENSE)
![Platform: macOS 26+ on Apple silicon](https://img.shields.io/badge/macOS_26+-Apple_silicon-0A84FF?logo=apple&logoColor=white)

<img src="docs/screenshots/clear-glass.jpg" alt="LiquidTerm window of clear Liquid Glass over vivid glowing ribbons, which bend and refract at its edges, Dracula theme, three tabs" width="880">

</div>

## Why LiquidTerm

Most terminals are an opaque rectangle, or a flat blur that washes out the text. LiquidTerm uses the native Liquid Glass material that macOS Tahoe introduced. It is the same glass that macOS uses for its own controls, so the terminal looks like part of the system rather than something pasted on top of it.

- **Liquid Glass you can read.** The background is real `NSGlassEffectView` glass with lensing at the edges. A theme-coloured layer, whose opacity you set, keeps text crisp over any wallpaper. With Reduce Transparency turned on, it becomes solid.
- **GPU rendering.** Text is drawn with Metal through [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), and output is parsed off the main thread. Tabs you aren't looking at don't draw, and an idle window does no work.
- **Feels like Terminal.app.** ⌘T, ⌘W, ⌘1–9, ⌘K, ⌘F and the rest do what your fingers expect. The shell starts as a login shell, with your full environment: ssh-agent, locale and `TMPDIR`.
- **Small and native.** About 1,600 lines of Swift: AppKit, SwiftUI and SwiftTerm. No Electron and no web view.

<p align="center"><img src="docs/screenshots/clear-light.jpg" alt="Clear Liquid Glass terminal in light mode, GitHub theme: the ribbons behind it stay sharp and bend at the window's edges" width="880"></p>

| Clear glass, almost no fill | Frosted glass | Frosted, light mode |
|---|---|---|
| <img src="docs/screenshots/clear-tokyo.jpg" alt="Clear Liquid Glass terminal with the Tokyo theme and almost no fill"> | <img src="docs/screenshots/frosted-dark.jpg" alt="Frosted Liquid Glass terminal with no fill, Dracula theme: the wallpaper blurs inside and the orb on the edge is cut sharp by the rim"> | <img src="docs/screenshots/light-mode.jpg" alt="Frosted Liquid Glass terminal in light mode with the GitHub theme"> |

## Features

### Glass tabs
- Tabs are glass pills on their own row under the titlebar, so the titlebar stays free to drag, and double-clicking it zooms the window (or whatever your system setting says). When you switch tabs, the glass slides from one pill to the next. With a single tab, no pills are shown.
- Drag a pill to reorder it. Drag it away from the bar to tear it into its own window, or drop it on another window's tab bar to move it there.
- **Window › Move Tab to New Window** and **Window › Merge All Windows**.
- Middle-click a tab to close it.
- Each tab is named after its current folder, read from the shell process, so it stays right even when the shell never reports it. A title set by a program (vim, ssh, your prompt) takes precedence.

### Themes, light and dark
- **Auto, Light or Dark** mode. In Auto, every theme follows the system.
- 15 built-in themes, each with a light and a dark variant where the family has one: Classic, Catppuccin, Gruvbox, Tokyo, Dracula, Nord, One, Solarized, Rosé Pine, Kanagawa, Everforest, GitHub, Ayu, Monokai Pro and Sea Shells.
- **Bring your own themes**: drop macOS Terminal `.terminal` profiles, iTerm2 `.itermcolors` files, Ghostty theme files or JSON into the themes folder. The [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes) collection works as-is.
- Frosted or Clear glass, each with its own opacity, from almost clear to almost solid. Changes apply live to every window.

### Made for macOS
- **Session restore**: windows, their positions and each tab's folder come back when you relaunch.
- **Close safety**: closing a tab, a window or the app asks first if a program such as ssh, vim or a build is still running.
- **Quick terminal**: press Control-` in any app to drop a terminal down from the top of the screen. Turn it on in Settings.
- **Notifications** when a command longer than 10 seconds finishes while you are looking elsewhere, and for programs that send OSC 9 or OSC 777 notifications.
- **Finder integration**: right-click a folder › Services › *New LiquidTerm Window Here*. You can also drop a folder on the Dock icon, or run `open -a LiquidTerm ~/project`. The Dock menu has **New Window**.
- **Drop files on the terminal** to type their paths, escaped for the shell, as Terminal.app does.
- **Secure Keyboard Entry** (LiquidTerm menu): stops other apps from reading your keystrokes while you type passwords.
- Bell: off, sound, flash, or both. When LiquidTerm is in the background, the bell bounces its Dock icon once.
- Block, bar or underline cursor, optional blinking, scrollback size, any monospaced font.
- Option-as-Meta is off by default, as in Terminal.app, so keyboard layouts that type `@ # [ ]` with Option keep working.

<img src="docs/screenshots/settings.jpg" alt="LiquidTerm Settings window: appearance mode, theme, glass, opacity, font, cursor, scrollback, bell, notifications, quick terminal" width="880">

## Install

1. Download `LiquidTerm.dmg` from the [latest release](https://github.com/NicoNex/LiquidTerm/releases/latest).
2. Open it and drag **LiquidTerm** to **Applications**.
3. The first time only, allow it: LiquidTerm is free and not notarized by Apple, so macOS blocks the first launch. Open **System Settings › Privacy & Security** and click **Open Anyway**. You can also run this in Terminal:

   ```sh
   xattr -dr com.apple.quarantine /Applications/LiquidTerm.app
   ```

The disk image includes a *Read Me First* file with the same steps.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N / ⌘T | New window / new tab (in the current folder) |
| ⌘W / ⌘⇧W | Close tab / close window |
| ⌘⇧[ / ⌘⇧] | Previous / next tab |
| ⌘1 … ⌘8, ⌘9 | Go to tab 1–8, last tab |
| ⌘K | Clear scrollback |
| ⌘F, ⌘G, ⌘⇧G | Find, next, previous |
| ⌘+ / ⌘− / ⌘0 | Bigger / smaller / default font size |
| ⌃⌘F | Full screen |
| ⌘, | Settings |
| ⌃` | Quick terminal, from any app (when turned on) |

## Custom themes

Open **View › Theme › Open Themes Folder** (`~/Library/Application Support/LiquidTerm/Themes/`), add files, then relaunch LiquidTerm. The file name is the theme name. A file named like a built-in theme replaces it.

- `.terminal`: profiles exported from macOS Terminal. Only their colours are used.
- `.itermcolors`: iTerm2 colour schemes.
- No extension, or `.conf`: Ghostty themes.
- `.json`: give `light`, `dark` or both. A theme with only one of them uses it in both modes.

```json
{"name": "Mine", "dark": {"bg": "#1a1a1a", "fg": "#e0e0e0", "cursor": "#e0e0e0", "selection": "#444444",
 "ansi": ["000000","cc3333","33cc33","cccc33","3366cc","cc33cc","33cccc","cccccc",
          "666666","ff5555","55ff55","ffff55","5599ff","ff55ff","55ffff","ffffff"]}}
```

A file that doesn't parse is skipped and logged; it never stops the app from starting.

## Build from source

You need macOS 26 and Swift 6 (the Xcode Command Line Tools are enough).

```sh
git clone https://github.com/NicoNex/LiquidTerm.git
cd LiquidTerm
make run      # builds LiquidTerm.app and opens it
make install  # builds it and installs it in /Applications, out of quarantine
make dmg      # LiquidTerm.dmg, the drag-to-Applications disk image
```

`CONFIG=debug` builds a debug version. Every push to `main` makes GitHub Actions build the disk image and publish it as a new release.

## FAQ

**How is it different from Terminal.app, iTerm2 or Ghostty?**
It is built around the Liquid Glass look and keeps Terminal.app's shortcuts and behaviour. It is deliberately small: there are no split panes, profiles or scripting. If you need those, iTerm2 and Ghostty are excellent.

**Does the transparency hurt readability?**
A layer in your theme's background colour sits over the glass, and you choose its opacity. Frosted glass (the default) blurs what is behind it. Clear glass shows the background, and refracts it at the edges, more strongly. Light ANSI colours are given a minimum contrast so they stay legible on light themes.

**Why does macOS warn me the first time I open it?**
Notarization needs a paid Apple Developer account. The app is signed ad hoc and built in public by GitHub Actions from this repository. See [Install](#install).

## Credits and license

Terminal emulation by [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), by Miguel de Icaza. Theme palettes come from their authors via [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes).

LiquidTerm is free software under the [GNU GPL v3 or later](LICENSE).

<sub>Keywords: macOS terminal emulator, Liquid Glass terminal, macOS Tahoe terminal, GPU-accelerated Metal terminal, transparent terminal for Mac, Swift terminal app, iTerm2 alternative, Terminal.app alternative, open source.</sub>
