# Headless rendering on Linux

`_HeadlessRenderer` (SPI `Headless`, `OpenSwiftUICore/Render/DisplayList`) renders one view with no
window and no platform renderer, and returns what it drew as data: `_HeadlessSnapshot`, every item of
the display list in root coordinates (fills with their outline, text with its words where
`NonDarwinTextLayout` set them, opacity), at a width, an optional height (else the fitting height), a
display scale and safe-area insets.

    let renderer = _HeadlessRenderer(rootView: AnyView(MyView()), width: 402, scale: 3,
                                     safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0))
    let snapshot = renderer.render()      // Codable
    renderer.update(rootView: AnyView(MyView(other: input)))   // state kept where identity holds

A render is SETTLED. The animations and transitions it starts run to their end before `render()`
returns, as a hosting view's display link would run them, without waiting. While the graph asks for
another frame (`viewGraph.nextUpdate`, or `requestUpdate(after:)`), the host's clock moves on by at
least half a second and the view renders again. Animations read the time, not the number of
frames, so they reach the same end in a few passes. The clock stops after 10 s: an animation that
never ends (`repeatForever`) is drawn where it is then.

## Frame by frame (`renderFrame(at:)`)

A host that draws its own frames (a browser at 30 FPS) steps the view instead of settling it:

    renderer.update(rootView: AnyView(Card(expanded: true)))
    for frame in 0..<30 {
        let snapshot = renderer.renderFrame(at: start + Double(frame) / 30)
    }

Each call renders ONE frame with the renderer's clock set to the timestamp, what is in motion drawn
where it is then; nothing settles. A view never rendered is first sized to fit, as `render()` sizes
it, and keeps that size from then on. The clock never goes back: an earlier timestamp renders at the
clock as it is. Animations read the time, so frames at the same timestamps draw the same; over its
first frames an animator sets its clock from the frames it gets (`AnimatorState.update`), so a spring
starts 1/60 s before the first frame it moves in. Touches (`touch(_:id:at:time:)`) placed at frame
times step a scroll or a push the same way. `render()` is unchanged: still settled.
`renderFrame(after:)` moves the clock by an interval instead.

A snapshot is also one flat buffer per frame (`binaryEncoded()`, read back with
`_HeadlessSnapshot(binary:)`), laid out in [BinaryDisplayList.md](BinaryDisplayList.md).

## Culling (`cullsToBounds`)

With `renderer.cullsToBounds = true`, a snapshot leaves out drawings wholly outside the view's bounds,
or outside the bounds of the scroll view they are in. A long list's rows off screen are not laid out
as text, encoded or drawn, so a frame costs what the screen shows. A shadow's caster is kept as far
out as its blur reaches (3 radii plus its offset). It is off by default: the oracle compares every
item a view draws. A host that only draws frames (the browser's app worker) turns it on.

## Frame timings (`HeadlessFrameTracer.swift`)

With `OPENSWIFTUI_HEADLESS_FRAME_TRACE=1` (or `renderer.tracesFrames = true`) each frame the renderer
draws is timed, phase by phase, in wall-clock seconds, and kept as data until it is taken:

    renderer.tracesFrames = true
    _ = renderer.renderFrame(after: 1.0 / 30)
    let frames = renderer.takeFrameTimings()     // [_HeadlessFrameTiming], Codable

`input` is the touches sent since the last frame, the clock moving on, the transactions the graph had
queued (state changes) and the host's own changes; `update` is the graph brought up to date (bodies,
layout, outputs); `displayList` is the display list handed off, for the frame a render returns the
`_HeadlessSnapshot` built from it. A settled render is several frames. The fitting-height queries a
settled render makes between frames are in none of them. Off, the default, a frame costs one branch
per phase more.

Shapes are data too. A fill that is not a rect, a rounded rect or an ellipse carries its path
(`Item.path`, SVG path data in root coordinates, `evenOdd` when it says so). A gradient fill carries
its kind (linear, radial or elliptical as `radial` with an `aspect`, angular), its stops and its
geometry in root coordinates (`Item.gradient`). A clip around several items is carried by each of
them (`Item.clips`); a clip around one fill is already that fill's shape, because the display list
folds it.

Off Apple platforms `Path.strokedPath(_:)` computes the outline in Swift (`PathStroker`):
OpenRenderBox converts a recorded stroke only with CoreGraphics. Curves are flattened to within
0.05 pt. Every segment, join (miter within its limit, else bevel; round) and cap (butt, square, round)
is a polygon wound the same way, and dashes cut the line first. So the outline filled with the
nonzero rule paints exactly the stroke, though it is not the single contour CoreGraphics returns.

A shadow a fill casts (`shadow(color:radius:x:y:)`, not an inner one) is an item of its own, drawn
before the fill: the caster's geometry with `Item.shadow` (colour, radius, offset).

`roundsFittingHeightUp` lays a view out at its fitting height rounded up to a whole point, as a
hosting controller sized to fit does on iOS.

## System symbols (`HeadlessSymbols`, `OpenSwiftUICore/View/Image/HeadlessSymbols.swift`)

SF Symbols are Apple's and not open, and their catalog is read through CoreUI. Off CoreUI, a system
symbol resolves from a table in the file `OPENSWIFTUI_SYMBOLS` names: for each symbol, its box (the
size layout gives it), its baseline and cap height at a point size, weight and image scale, as
measured on a system that has the symbols, and a stand-in drawing from an icon set whose licence
allows it (absolute `M`/`L`/`Q`/`C`/`Z` path data in a view box). The image is a template laid out
with those metrics, so what is around a symbol is placed as the system places it; the stand-in fills
the box in the foreground colour. A size not in the table scales the nearest one by the point size.
The snapshot draws it as a path fill with `Item.symbol`, the symbol's name, so a comparison can set
its box apart. Its accessibility label is the table's. A symbol not in the table is empty, with a
warning, as before.

It needs a backend that runs a whole view graph: Compute (`OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE=1`).
motu's Linux renderer draws the snapshot into pixels and answers its lagoon with it.

## Views added for it (WIP, iPhone look, at rest)

- `ScrollView`: lays out and clips at the initial position; no scrolling or indicators.
- `NavigationStack` + `navigationTitle`: the root under the large title, laid out as an iPhone 16 Pro
  draws it (baseline 74⅓ pt below the safe area, content at 90⅓ pt). No pushes or toolbars.
- `sheet`, `presentationDetents`: compile and leave the view as it is; a presented sheet is not drawn.
- `ShareLink`: draws its label as a button; activating it does nothing.
- `Slider` (`SystemSliderStyle_Headless`): a UISlider's look, a 4 pt track tinted up to the value and
  a 27 pt white thumb with its two shadows; one adjustable element, read by its label and value.
- A segmented `Picker`: a UISegmentedControl's look, a 32 pt track, separators, and a white plate
  with shadows under the selection; each segment a button, the selected one `selected`.
- `BorderedProminentButtonStyle` takes the iPhone's prominent bordered path.
- Off Darwin, `DefaultButtonStyle` and `BorderlessButtonStyle` take the iPhone's borderless path and
  `BorderedButtonStyle` the iPhone's bordered one.

## Accessibility tree (SPI `Headless`, `OpenSwiftUI/Accessibility/HeadlessAccessibility.swift`)

With no UIKit or AppKit bridge, the nodes are read from the view graph itself, as a platform host does
when a screen reader is on:

    renderer.enableAccessibility()        // before the first render()
    _ = renderer.render()
    let nodes = renderer.accessibilityNodes()      // [_HeadlessAccessibilityNode], depth first, Codable
    renderer.performAccessibilityAction(on: id)    // a button's tap; render() again to see it

Each node has a label (an explicit `accessibilityLabel`, else the text), a value, traits (`button`,
`selected`, `header`, `staticText`, …), a frame in points in the renderer's coordinates, whether it has
a default action, and its children. `enableAccessibility()` adds a `ViewGraphFeature` that requests
`AccessibilityNodesKey` from every view, treats the root as a container (its elements carry their
geometry), and gives `Text` a provider that labels it with its own content. Buttons combine their
label and add the button trait and their action (`ResolvedButtonStyle`). A labelled image that is not
decorative is an element with the image trait. An adjustable element (a slider) has the
`adjustable` trait. Combined children are read separated by ", ". Plain-text resolution of a
`Text` resolves its string; resolvable attributes and suffixes are not resolved yet.
