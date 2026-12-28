# Binary display list

`_HeadlessSnapshot.binaryEncoded()` (SPI `Headless`,
`OpenSwiftUICore/Render/DisplayList/HeadlessBinaryDisplayList.swift`) writes one frame's snapshot as
one contiguous buffer, for a host that reads it without parsing JSON: a browser reads every table
with a `DataView` or a typed array over the same `ArrayBuffer`. `_HeadlessSnapshot(binary:)` reads it
back to a snapshot equal to the one written. The Codable snapshot is unchanged and stays the
reference: this is the same data, field for field.

    let bytes = renderer.renderFrame(at: time).binaryEncoded()   // [UInt8]
    let snapshot = try _HeadlessSnapshot(binary: bytes)

## Conventions

- Little-endian throughout. `f64` is an IEEE 754 double, `f32` a float, `u8`/`u16`/`u32` unsigned,
  `i64` signed.
- Every section starts on a multiple of 8 bytes from the start of the buffer, and every record size
  is a multiple of 8 (but the string offsets and bytes, last).
- Geometry (`CGFloat`) is always `f64`, whatever `CGFloat` is on the platform; colours and opacity
  are `f32`, as the snapshot holds them.
- A **number list** is `u32 first, u32 count`: `count` numbers from index `first` of the number
  table. Frames, gradient points and shadow offsets are number lists.
- A **string** is a `u32` index into the string table; `0xFFFFFFFF` is none. Strings are
  deduplicated: the same text, path or name is stored once per frame.
- A colour (`rgba`) is four `f32`: red, green, blue, alpha (sRGB, 0…1). An absent colour is
  written as four zeros, and its flag says it is absent.
- Optional fields have a flag; a field whose flag is clear holds zeros and is ignored.

## Header (72 bytes)

| Offset | Type | Field |
| --- | --- | --- |
| 0 | 4 × u8 | magic `OSDL` (`4F 53 44 4C`) |
| 4 | u16 | version, `4` |
| 6 | u16 | header size, `72` |
| 8 | f64 | width (points) |
| 16 | f64 | height (points) |
| 24 | f64 | scale |
| 32 | u32 | item count |
| 36 | u32 | glyph run count |
| 40 | u32 | gradient count |
| 44 | u32 | gradient stop count |
| 48 | u32 | clip count |
| 52 | u32 | shadow count |
| 56 | u32 | number count |
| 60 | u32 | string count |
| 64 | u32 | string byte count |
| 68 | u32 | total size of the buffer in bytes |

## Sections, in order after the header

| Section | Size |
| --- | --- |
| numbers | number count × 8 (`f64`) |
| items | item count × 96 |
| glyph runs | glyph run count × 64 |
| gradients | gradient count × 80 |
| gradient stops | stop count × 24 |
| shadows | shadow count × 40 |
| clips | clip count × 8 |
| string offsets | (string count + 1) × `u32`: string *i* is bytes `offset[i] ..< offset[i+1]` |
| string bytes | string byte count, UTF-8 |

Each section begins where the previous one ends; a reader computes every offset from the header.

## Item (96 bytes), back to front

| Offset | Type | Field |
| --- | --- | --- |
| 0 | u8 | kind: 0 fill, 1 text, 2 image, 3 other, 4 backdrop |
| 1 | u8 | outline (when flag `outline`): 0 rect, 1 roundedRect, 2 ellipse, 3 path |
| 2 | u16 | flags (below) |
| 4 | f32 | opacity |
| 8 | i64 | identity |
| 16 | rgba | color |
| 32 | f64 | cornerRadius |
| 40 | number list | frame `[x, y, width, height]` in points |
| 48 | string | text |
| 52 | string | path (SVG path data, `M L Q C Z`, in the snapshot's coordinates) |
| 56 | string | symbol name |
| 60 | string | image file |
| 64 | u32, u32 | glyph runs: first index, count |
| 72 | u32, u32 | clips: first index, count (outermost first) |
| 80 | u32 | gradient index, or `0xFFFFFFFF` |
| 84 | u32 | shadow index, or `0xFFFFFFFF` |
| 88 | number list | the item's parts (below) |

Flags: bit 0 `color`, 1 `cornerRadius`, 2 `text`, 3 `glyphs`, 4 `path`, 5 `evenOdd` is set,
6 `evenOdd` value, 7 `gradient`, 8 `clips`, 9 `shadow`, 10 `symbol`, 11 `image`, 12 `outline`.
An item with flag `glyphs` and a count of 0 has an empty list of runs; without the flag it has
none (likewise `clips`).

### Parts

What few items have is in one number list, a part after another: its tag, how many numbers follow, and those
numbers. A reader leaves out a part whose tag it does not know.

| Tag | Field | Numbers |
| --- | --- | --- |
| 1 | placement | matrix `a b c d tx ty`, box width and height |
| 2 | backdrop | blur, saturation, then its curve's four values when it has one |
| 3 | tone | the 4 × 5 colour matrix |
| 4 | isUnsmoothed | 1 or 0 |
| 5 | projection | how many of the clips are around it, then its 3 × 3 matrix |
| 6 | blur | id, radius, how many of the clips are around it |
| 7 | blends | id, mode (`CGBlendMode`), clips around it: for each, outermost first |
| 8 | a glyph run's lines | the run's index, its width or -1, then for the underline and the strikethrough `1 r g b a`, or `0` |

## Glyph run (64 bytes): a word of text

| Offset | Type | Field |
| --- | --- | --- |
| 0 | f64 | x from the item's left |
| 8 | f64 | baseline below the item's top |
| 16 | f64 | point size |
| 24 | f64 | weight (`Font.Weight` value: 0 regular, 0.3 semibold, 0.4 bold) |
| 32 | string | text |
| 36 | u8 | bit 0 italic, bit 1 has a colour, bit 2 has a font |
| 37 | 3 bytes | zero |
| 40 | rgba | colour (when bit 1) |
| 56 | string | font: the file the glyphs are drawn from when it is not the system font's (when bit 2) |
| 60 | 4 bytes | zero |

## Gradient (80 bytes)

| Offset | Type | Field |
| --- | --- | --- |
| 0 | u8 | kind: 0 linear, 1 radial (elliptical with `aspect`), 2 angular |
| 1 | u8 | zero |
| 2 | u16 | flags: bit 0 start, 1 end, 2 center, 3 startRadius, 4 endRadius, 5 aspect, 6 startAngle, 7 endAngle |
| 4 | u32, u32 | stops: first index, count |
| 12 | 4 bytes | zero |
| 16 | number list | start |
| 24 | number list | end |
| 32 | number list | center |
| 40 | f64 | startRadius |
| 48 | f64 | endRadius |
| 56 | f64 | aspect |
| 64 | f64 | startAngle (radians, clockwise from +x on screen) |
| 72 | f64 | endAngle |

A gradient stop (24 bytes) is `f64` location then `rgba` colour.

## Shadow (40 bytes)

`rgba` colour (0), `f64` blur radius in points (16), number list offset `[dx, dy]` (24), then the
clips that shape the caster and do not cut the shadow: `u32` first index into the clips, or
`0xFFFFFFFF` for none (32), `u32` count (36). The item that carries it is the caster's geometry,
drawn before the caster; the item's own clips cut the shadow.

## Clip (8 bytes)

`string` path (0), `u8` bit 0 `evenOdd` is set, bit 1 its value (4), 3 bytes zero.

## Versioning

A reader refuses a buffer whose magic is not `OSDL`, whose version it does not know, or whose size
is not the one in its header. A change to any record is a new version.

Version 2 added a glyph run's font (64-byte runs) and a shadow's own clips (40-byte shadows).
Version 3 was a browser's only. Version 4 added the backdrop kind and the parts.
