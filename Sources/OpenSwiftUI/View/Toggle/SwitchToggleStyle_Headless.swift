//
//  SwitchToggleStyle_Headless.swift
//  OpenSwiftUI
//
//  Status: WIP
//
//  Off Darwin there is no UISwitch to host: the phone's switch is drawn as views, as the oracle
//  measures UIKit's (iOS 18). Layout gives it 49 × 31 points; it draws a 51 × 31 capsule from its
//  leading edge (2 points past its trailing one), tinted when on, and a 27-point white thumb 2 points
//  in from the end it sits at.

#if !canImport(Darwin)
@_spi(Headless) import OpenSwiftUICore

struct HeadlessSwitch: View {
    @Binding var isOn: Bool

    var tint: Color?

    /// (iOS 26, motu's TwentySix, ios-apps-26 run 53251533664: 63 by 28, its thumb a capsule 37 by 24.)
    static var size: CGSize { _HeadlessLook.pick(CGSize(width: 49, height: 31), glass: CGSize(width: 63, height: 28)) }

    static var track: CGSize { _HeadlessLook.pick(CGSize(width: 51, height: 31), glass: size) }

    static var thumb: CGSize { _HeadlessLook.pick(CGSize(width: 27, height: 27), glass: CGSize(width: 37, height: 24)) }

    static let inset: CGFloat = 2

    @Environment(\.isInListRow) private var isInListRow

    /// The switch's colour when on, with no tint: the system's green.
    static let on = Color(_light: Color(red: 52 / 255, green: 199 / 255, blue: 89 / 255), dark: Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255))

    /// The track when off: the system's tertiary fill.
    static let off = Color(_light: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: _HeadlessLook.pick(0.16, glass: 0.43)), dark: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: _HeadlessLook.pick(0.32, glass: 0.58)))

    @ViewBuilder
    private var knob: some View {
        if _HeadlessLook.isGlass { Capsule().fill(Color.white) } else { Circle().fill(Color.white) }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(isOn ? (tint ?? Self.on) : Self.off)
                .frame(width: Self.track.width, height: Self.track.height)
            knob

                .frame(width: Self.thumb.width, height: Self.thumb.height)
                .shadow(color: Color.black.opacity(0.08), radius: 1, x: 0, y: 0)
                .shadow(color: Color.black.opacity(0.15), radius: 5, x: 0, y: 3)
                .offset(x: isOn ? Self.track.width - Self.inset - Self.thumb.width : Self.inset)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
        .contentShape(Capsule())
        .onTapGesture { isOn.toggle() }
        // As AccessibilityToggleModifier.Switch configures the platform switch.
        .accessibilityCaptureViewResponders()
        .accessibilityAddTraits(.isSwitch)
        .accessibilityIgnoreViewResponders()
        .modifier(LowInRow(by: isInListRow ? 4 : 0))
    }
}
#endif
