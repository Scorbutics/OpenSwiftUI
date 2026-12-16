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

It needs a backend that runs a whole view graph: Compute (`OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE=1`).
motu's Linux renderer draws the snapshot into pixels and answers its lagoon with it.

## Views added for it (WIP, iPhone look, at rest)

- `ScrollView`: lays out and clips at the initial position; no scrolling or indicators.
- `NavigationStack` + `navigationTitle`: the root under the large title, laid out as an iPhone 16 Pro
  draws it (baseline 74⅓ pt below the safe area, content at 90⅓ pt). No pushes or toolbars.
- `sheet`, `presentationDetents`: compile and leave the view as it is; a presented sheet is not drawn.
- `ShareLink`: draws its label as a button; activating it does nothing.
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
label and add the button trait and their action (`ResolvedButtonStyle`). Plain-text resolution of a
`Text` resolves its string; resolvable attributes and suffixes are not resolved yet.
