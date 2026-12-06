# LiquidTerm

macOS terminal with Liquid Glass. It needs macOS 26 or later.

- Emulation, PTY and Metal rendering come from [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).
- The whole window is a tinted `NSGlassEffectView`. View › Clear Glass switches to the clear style, which refracts the edges more strongly.
- Tabs are glass pills in the titlebar. The glass slides between pills when you switch tabs.
- Terminal.app shortcuts: ⌘N, ⌘T, ⌘W, ⌘⇧W, ⌘⇧[ ⌘⇧], ⌘1–9, ⌘K, ⌘F, ⌘+ ⌘− ⌘0.
- Settings (⌘,): Auto/Light/Dark mode, theme, glass style and opacity, font, Option as Meta, liquid drag.
- Pick a theme in Settings or View › Theme. Tab titles follow the shell's folder, or the title a program sets.
- Custom themes: put JSON files in `~/Library/Application Support/LiquidTerm/Themes/`
  (View › Theme › Open Themes Folder), then relaunch. Give `light`, `dark` or both;
  colors are hex strings and `ansi` holds 16 of them:

  ```json
  {"name": "Mine", "dark": {"bg": "#1a1a1a", "fg": "#e0e0e0", "cursor": "#e0e0e0", "selection": "#444444",
   "ansi": ["000000","cc3333","33cc33","cccc33","3366cc","cc33cc","33cccc","cccccc",
            "666666","ff5555","55ff55","ffff55","5599ff","ff55ff","55ffff","ffffff"]}}
  ```

  The folder also takes iTerm2 `.itermcolors` files and Ghostty theme files (no extension or `.conf`),
  e.g. from [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes); the file name is the theme name.
- Dragging the window makes the content wobble like liquid. This turns off with Reduce Motion.
- Drop a folder on the Dock icon, or run `open -a LiquidTerm /some/dir`, to open a window there.
- Finder: right-click a folder › Services › New LiquidTerm Window Here. If it does not show up,
  run `/System/Library/CoreServices/pbs -update` (`make run` does it) and check System Settings ›
  Keyboard › Keyboard Shortcuts › Services.
- LiquidTerm › Secure Keyboard Entry stops other apps from reading your keystrokes while LiquidTerm is frontmost.
- Control-` from any app brings LiquidTerm to the front, or hides it if it is already in front.

## Build

    make app    # LiquidTerm.app (release; CONFIG=debug for a debug build)
    make dmg    # LiquidTerm.dmg, drag-to-Applications image
    make run

## License

GPL-3.0-or-later, see LICENSE.
