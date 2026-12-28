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

    static let size = CGSize(width: 49, height: 31)

    static let track = CGSize(width: 51, height: 31)

    static let thumb: CGFloat = 27

    static let inset: CGFloat = 2

    /// The switch's colour when on, with no tint: the system's green.
    static let on = Color(_light: Color(red: 52 / 255, green: 199 / 255, blue: 89 / 255), dark: Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255))

    /// The track when off: the system's tertiary fill.
    static let off = Color(_light: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.16), dark: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.32))

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(isOn ? (tint ?? Self.on) : Self.off)
                .frame(width: Self.track.width, height: Self.track.height)
            Circle()
                .fill(Color.white)
                .frame(width: Self.thumb, height: Self.thumb)
                .shadow(color: Color.black.opacity(0.08), radius: 1, x: 0, y: 0)
                .shadow(color: Color.black.opacity(0.15), radius: 5, x: 0, y: 3)
                .offset(x: isOn ? Self.track.width - Self.inset - Self.thumb : Self.inset)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
        .contentShape(Capsule())
        .onTapGesture { isOn.toggle() }
        // As AccessibilityToggleModifier.Switch configures the platform switch.
        .accessibilityCaptureViewResponders()
        .accessibilityAddTraits(.isSwitch)
        .accessibilityIgnoreViewResponders()
    }
}
#endif
