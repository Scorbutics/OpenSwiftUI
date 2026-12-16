//
//  SystemSliderStyle_Headless.swift
//  OpenSwiftUI
//
//  Status: WIP
//
//  Off Darwin there is no UISlider to host: the phone's slider is drawn as views, at UIKit's metrics
//  (iOS 18): a 4-point track across the control, tinted up to the thumb, and a 28-point white thumb.

#if !canImport(Darwin)
import OpenSwiftUICore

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

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fraction = CGFloat(min(max(value, 0), 1))
            let center = Self.thumb / 2 + (width - Self.thumb) * fraction
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.2))
                    .frame(width: width, height: Self.track)
                Capsule()
                    .fill(controlTint ?? .accentColor)
                    .frame(width: max(center, 0), height: Self.track)
                Circle()
                    .fill(Color.white)
                    .frame(width: Self.thumb, height: Self.thumb)
                    .shadow(color: Color.black.opacity(0.15), radius: 4, x: 0, y: 3)
                    .shadow(color: Color.black.opacity(0.06), radius: 0.5, x: 0, y: 0.5)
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
