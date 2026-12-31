//
//  HeadlessStepperStyle.swift
//  OpenSwiftUI
//
//  Status: WIP
//
//  Off Darwin there is no UIStepper to host: the phone's stepper is drawn as views, at the
//  metrics the iOS oracle shows (ApiCases `Stepper`, `Stepper.init(_:value:in:step:format:
//  onEditingChanged:)`): a 94 × 32 control after its label, on a rounded fill, two 46.5-point
//  segments either side of a hairline, a 14-point minus and plus in them. Each segment is one
//  button element, read by the stepper's label and its action ("Lab, Decrement").

#if !canImport(Darwin)
@_spi(Headless) import OpenSwiftUICore

struct HeadlessStepperStyle: StepperStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            HeadlessStepper(configuration: configuration)
        } label: {
            configuration.label
                .accessibilityHidden(true)
        }
    }
}

private struct HeadlessStepper: View {
    var configuration: StepperStyleConfiguration

    static let segment: CGFloat = 46.5

    static let height: CGFloat = 32

    static let glyph: CGFloat = 14

    static let stroke: CGFloat = 1.4

    var body: some View {
        HStack(spacing: 0) {
            segment(action: configuration.onDecrement, name: "Decrement") {
                bar
            }
            // A hairline, half the control's height, on the pixel right of the segments' gap.
            Rectangle()
                .fill(Color(_light: Color(red: 214 / 255, green: 214 / 255, blue: 217 / 255), dark: Color(red: 74 / 255, green: 74 / 255, blue: 81 / 255)))
                .frame(width: 1.0 / 3, height: Self.height / 2)
                .offset(x: 1.0 / 6)
                .frame(width: 1, height: Self.height)
                .accessibilityHidden(true)
            segment(action: configuration.onIncrement, name: "Increment") {
                ZStack {
                    bar
                    bar.rotationEffect(.degrees(90))
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(_light: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.12), dark: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.24)))
        )
        .fixedSize()
    }

    private var bar: some View {
        Capsule()
            .fill(Color.primary)
            .frame(width: Self.glyph, height: Self.stroke)
    }

    private func segment<Glyph: View>(
        action: (() -> Void)?,
        name: String,
        @ViewBuilder glyph: () -> Glyph
    ) -> some View {
        glyph()
            // At the end of its range (FocusWater, motu's ios-apps run 52976059018: black at a half).
            .opacity(action == nil ? 0.5 : 1)
            .frame(width: Self.segment, height: Self.height)
            .contentShape(Rectangle())
            .onTapGesture {
                guard let action else { return }
                configuration.onEditingChanged(true)
                action()
                configuration.onEditingChanged(false)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(name))
            .accessibilityLabel(.prefix) {
                configuration.label
            }
            .accessibilityAddTraits(.isButton)
    }
}
#endif
