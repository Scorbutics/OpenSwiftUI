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
