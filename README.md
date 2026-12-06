# VibeTerm

macOS terminal with Liquid Glass. It needs macOS 26 or later.

- Emulation, PTY and Metal rendering come from [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).
- The window is a clear `NSGlassEffectView`, so the rim refracts what is behind the window. The text sits on a blurred, tinted pane so it stays readable.
- Native tabs and the Terminal.app shortcuts: ⌘N, ⌘T, ⌘W, ⌘⇧[ ⌘⇧], ⌘1–9, ⌘K, ⌘F, ⌘+ ⌘− ⌘0.
- Light and dark follow the system. Pick a theme from View › Theme.
- Dragging the window makes the content wobble like liquid. This turns off with Reduce Motion.

## Build

    ./build-app.sh          # release build, gives VibeTerm.app
    open VibeTerm.app

## License

GPL-3.0-or-later, see LICENSE.
