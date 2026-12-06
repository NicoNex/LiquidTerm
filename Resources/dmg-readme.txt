LiquidTerm — first launch
=========================

1. Drag LiquidTerm into the Applications folder.

2. LiquidTerm is open source and not notarized by Apple, so macOS blocks
   the first launch ("Apple could not verify…"). Allow it once, either way:

   a) System Settings › Privacy & Security, scroll down, and click
      "Open Anyway" next to LiquidTerm. Then open it again.

   b) Or in Terminal:

        xattr -dr com.apple.quarantine /Applications/LiquidTerm.app

From then on it opens normally.

Optional: the Finder service "New LiquidTerm Window Here" appears after
the first launch (or run /System/Library/CoreServices/pbs -update).

Source and issues: https://github.com/NicoNex/LiquidTerm
