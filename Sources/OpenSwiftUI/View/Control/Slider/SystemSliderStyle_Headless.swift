//
//  SystemSliderStyle_Headless.swift
//  OpenSwiftUI
//
//  Status: WIP
//
//  Off Darwin there is no UISlider to host: the phone's slider is drawn as views, at UIKit's metrics
//  (iOS 18): a 4-point track across the control, tinted up to the thumb, and a 28-point white thumb.

#if !canImport(Darwin)
@_spi(Headless) import OpenSwiftUICore

// MARK: - PlatformSliderStyle

struct PlatformSliderStyle: SliderStyle {
    @State private var symbolEffectState = SymbolEffectState()

    func makeBody(configuration: Configuration) -> some View {
        HStack {
            ValueLabel(base: configuration.minimumValueLabel)
            // One element, as the UISlider is: the label here, the value from the adjustable
            // modifier around this body.
            HeadlessSlider(value: configuration.$value, onEditingChanged: configuration.onEditingChanged)
                .frame(height: 31)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(.prefix) {
                    configuration.label
                }
            ValueLabel(base: configuration.maximumValueLabel)
        }
    }
}

// MARK: - HeadlessSlider

private struct HeadlessSlider: View {
    @Binding var value: Double

    var onEditingChanged: (Bool) -> Void

    @Environment(\.tintColor)
    private var controlTint: Color?

    @State private var isEditing = false

    static let thumb: CGFloat = 28

    static let track: CGFloat = 4

    static let trackInset: CGFloat = 1

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fraction = CGFloat(min(max(value, 0), 1))
            let center = Self.thumb / 2 + (width - Self.thumb) * fraction
            ZStack(alignment: .leading) {
                // The track is a point in from each end of the control.
                Capsule()
                    .fill(Color(_light: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.2), dark: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.36)))
                    .frame(width: max(width - 2 * Self.trackInset, 0), height: Self.track)
                    .padding(.horizontal, Self.trackInset)
                Capsule()
                    .fill(controlTint ?? .accentColor)
                    .frame(width: max(center - Self.trackInset, 0), height: Self.track)
                    .padding(.leading, Self.trackInset)
                // A 27-point disc in the thumb's 28-point slot, a hairline shadow all round and a
                // soft one below (as the oracle's thumb measures).
                Circle()
                    .fill(Color.white)
                    .frame(width: Self.thumb - 1, height: Self.thumb - 1)
                    .shadow(color: Color.black.opacity(0.08), radius: 1, x: 0, y: 0)
                    .shadow(color: Color.black.opacity(0.15), radius: 5, x: 0, y: 3)
                    .frame(width: Self.thumb, height: Self.thumb)
                    .offset(x: center - Self.thumb / 2)
            }
            .frame(width: width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isEditing {
                            isEditing = true
                            onEditingChanged(true)
                        }
                        let travel = max(width - Self.thumb, 1)
                        value = Double(min(max((drag.location.x - Self.thumb / 2) / travel, 0), 1))
                    }
                    .onEnded { _ in
                        isEditing = false
                        onEditingChanged(false)
                    }
            )
        }
    }
}
#endif
