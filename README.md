# LiquidTerm

macOS terminal with Liquid Glass. It needs macOS 26 or later.

- Emulation, PTY and Metal rendering come from [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).
- The whole window is a tinted `NSGlassEffectView`. View › Clear Glass switches to the clear style, which refracts the edges more strongly.
- Tabs are glass pills in the titlebar. The glass slides between pills when you switch tabs.
- Terminal.app shortcuts: ⌘N, ⌘T, ⌘W, ⌘⇧W, ⌘⇧[ ⌘⇧], ⌘1–9, ⌘K, ⌘F, ⌘+ ⌘− ⌘0.
- Settings (⌘,): theme, glass style and tint, font, Option as Meta, liquid drag.
- Light and dark follow the system. Pick a theme in Settings or View › Theme.
- Dragging the window makes the content wobble like liquid. This turns off with Reduce Motion.

## Build

    make app    # LiquidTerm.app (release; CONFIG=debug for a debug build)
    make dmg    # LiquidTerm.dmg, drag-to-Applications image
    make run

## License

GPL-3.0-or-later, see LICENSE.
