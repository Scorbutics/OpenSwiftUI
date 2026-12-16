# Text on Linux

On Apple platforms CoreText resolves fonts, measures and lays out text. Elsewhere `Text` used to stop at
the first font it resolved (`Font.platformFont` was a platform-unimplemented failure), so no view with
text could render. This is what replaces CoreText there, piece by piece, at the places that were
`#else _openSwiftUIPlatformUnimplemented…`.

| Piece | Where | What it does |
| --- | --- | --- |
| Font traits | `Shim/FontNonDarwinShims.swift` | `CTFontDescriptor` and `CTFont` carry point size, weight, design, italic and family. |
| Text styles | `Font/TextStyleNonDarwin.swift` | The iOS sizes and weights of each text style at the default Dynamic Type size; other sizes scale with `body`. |
| Resolution | `FontDefinition.swift`, `Font.swift` | `DefaultFontDefinition` and the font cache build those descriptors and fonts. `bold()`, `italic()` and `fontWeight(_:)` modify them. |
| Faces | `Font/PlatformFontFace.swift` | A font file at a weight, through HarfBuzz: line extents, and the advance of shaped text (kerning, ligatures). A variable font is set on its `wght` axis. |
| Layout | `Text/Text+LayoutNonDarwin.swift` | Runs in their own fonts, wrapped at words to the proposed width, with line limits; sizes and baselines for `measured(…)`. |

## The font

`OPENSWIFTUI_FONT` (and `OPENSWIFTUI_FONT_ITALIC`) name the font file. Without them the first of
`PlatformFontFace.searchPaths` that exists is used. San Francisco cannot be used outside Apple
platforms, so a build that compares against SwiftUI uses an open font on both sides; Inter
(`InterVariable.ttf`, SIL Open Font License) is close to its proportions.

## Building

`CHarfBuzz` is a system library (`pkg-config harfbuzz`; `apt-get install libharfbuzz-dev
libfreetype-dev`), on by default off Darwin and switched with `OPENSWIFTUI_TEXT_HARFBUZZ=0|1`.
Without it text still lays out, with an approximate advance per character.

## Not yet

Breaking inside a word wider than the line, kerning across runs, bidirectional text, hyphenation and
truncation marks; drawing glyphs (the display list carries text items with their frames, and a
renderer draws them); the remaining font modifiers (`monospaced`, `width`, `leading`, features);
`maxFontMetrics`; per-style Dynamic Type tables.
