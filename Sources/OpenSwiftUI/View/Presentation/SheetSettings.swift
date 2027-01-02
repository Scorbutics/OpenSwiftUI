//
//  SheetSettings.swift
//  OpenSwiftUI
//
//  What a sheet's content says of its sheet, and an iPhone's sheet that is not full height. The numbers are the oracle's
//  (motu's recordings of its own apps on an iPhone 16 Pro, 874 points tall with 62 and 34 of safe area: Questions, run
//  51548095438, a half sheet; Groups, run 51686305829, `height(220)` and `fraction(0.3)`).

import Foundation
@_spi(Headless) import OpenSwiftUICore

struct SheetSettings: Equatable {
    var detents: Set<PresentationDetent> = []
    var selection: Binding<PresentationDetent>?
    var dragIndicator: Visibility?
    var interaction: PresentationBackgroundInteraction?
    var background: AnyView?
    var cornerRadius: CGFloat?

    /// What it is set to: a background's own changes and another binding are not told apart.
    static func == (a: SheetSettings, b: SheetSettings) -> Bool {
        a.detents == b.detents && a.dragIndicator == b.dragIndicator && a.interaction?.kind == b.interaction?.kind
            && a.cornerRadius == b.cornerRadius && (a.background == nil) == (b.background == nil) && (a.selection == nil) == (b.selection == nil)
    }
}

struct SheetSettingsKey: PreferenceKey {
    static var defaultValue: SheetSettings? { nil }

    static func reduce(value: inout SheetSettings?, nextValue: () -> SheetSettings?) { value = value ?? nextValue() }
}

/// One thing the content says; what is around it says it again over it.
struct SheetSetting: ViewModifier {
    var set: (inout SheetSettings) -> Void

    func body(content: Content) -> some View {
        content.transformPreference(SheetSettingsKey.self) { [set] in
            var settings = $0 ?? SheetSettings()
            set(&settings)
            $0 = settings
        }
    }
}

extension PresentationDetent {
    /// How much of the window a sheet takes above the bottom safe area, `full` being the most it can: a half sheet 430 of
    /// 768 points, a fraction that part of the 768 (`fraction(0.3)`: 230.33), a height itself.
    func height(of full: CGFloat) -> CGFloat {
        switch storage {
        case .large: full
        // (iOS 26, TwentySix, run 53256070733: from 414⅓ to 866 of 874, 8 from the window's other edges.)
        case .medium: _HeadlessLook.pick((full * 0.56).rounded(), glass: full * 0.5472)
        case let .fraction(part): min(full * part, full)
        case let .height(height): min(height, full)
        }
    }
}

/// A sheet of iOS 26 that is not full height: off the window's edges, its lower corners rounder (TwentySix, ios-apps-26 run
/// 53256070733: 38.7 above, 55.7 under).
struct GlassSheet: Equatable {
    static let margin: CGFloat = 8
    static let lowerRadius: CGFloat = 55.7

    /// How far past the safe area it goes.
    var below: CGFloat
}

/// A sheet's outline: of one that reaches the window's edge, its top corners; of one that does not, all four.
struct SheetCorners: Shape {
    var radius: CGFloat
    var low: GlassSheet?

    /// The same, for what goes on to the window's edge itself.
    var within: SheetPane { SheetPane(radius: radius) }

    nonisolated func path(in rect: CGRect) -> Path {
        guard let low else { return SheetTopCorners(radius: radius).path(in: rect) }
        var tall = rect
        tall.size.height += low.below
        return UnevenRoundedRectangle(
            topLeadingRadius: radius, bottomLeadingRadius: GlassSheet.lowerRadius, bottomTrailingRadius: GlassSheet.lowerRadius, topTrailingRadius: radius, style: .continuous
        ).path(in: tall)
    }
}

/// The outline of a low sheet's glass, which goes on under it to the window's edge: to 8 from there.
struct SheetPane: Shape {
    var radius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var short = rect
        short.size.height -= GlassSheet.margin
        return UnevenRoundedRectangle(
            topLeadingRadius: radius, bottomLeadingRadius: GlassSheet.lowerRadius, bottomTrailingRadius: GlassSheet.lowerRadius, topTrailingRadius: radius, style: .continuous
        ).path(in: short)
    }
}

/// An iPhone's sheet.
struct PageSheet<Content: View>: View {
    var content: Content
    var dismiss: DismissAction

    @State private var settings: SheetSettings?
    /// The detent a finger left the sheet at, without a selection to keep it.
    @State private var chosen: PresentationDetent?
    @State private var isDismissDisabled = false
    @Environment(\.headlessKeyboard) private var keyboard

    var body: some View {
        GeometryReader { window in
            // The window without the keyboard over it.
            let full = window.size.height + max(0, keyboard.height - keyboard.windowBottom) - PresentedLayer.sheetTopGap
            let detents = (settings?.detents ?? []).sorted { $0.height(of: full) < $1.height(of: full) }
            let wanted = settings?.selection?.wrappedValue ?? chosen
            let detent = detents.first { $0 == wanted } ?? detents.first ?? .large
            let isLow = detent != .large, height = min(
                // What it has under its height for the home indicator it keeps over a keyboard (FileManager's sheet 180
                // tall, motu's run 52137570800: 214 over the keys).
                detent.height(of: full) + (isLow && keyboard.height > 0 ? keyboard.windowBottom : 0), window.size.height - PresentedLayer.sheetTopGap
            )
            let isUsable = isLow && isUsable(at: detent, full: full)
            let radius = settings?.cornerRadius ?? PresentedLayer.sheetCornerRadius
            let isGlass = isLow && _HeadlessLook.isGlass
            let outline = SheetCorners(radius: radius, low: isGlass && keyboard.height == 0 ? GlassSheet(below: max(0, window.safeAreaInsets.bottom - GlassSheet.margin)) : nil)
            ZStack(alignment: .bottom) {
                if !isUsable {
                    // The whole window is the sheet's: a touch over the receded presenter reaches nothing, and one over
                    // the page a low sheet dims takes the sheet away.
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { if isLow, !isDismissDisabled { dismiss() } }
                        // A finger that comes down over it moves the sheet too (motu's recording of maby, run 51936490132).
                        .gesture(DragGesture().onEnded { drag in
                            moved(by: drag.translation.height, from: detent, among: detents, full: full)
                        })
                        .accessibilityHidden(true)
                        .ignoresSafeArea()
                }
                ZStack(alignment: .top) {
                    background(radius, glass: isGlass ? outline : nil)
                        .ignoresSafeArea(edges: .bottom)
                    content
                        .presented(dismiss)
                        .padding(.bottom, isGlass ? 6 : 0)
                        .environment(\.isInPageSheet, true)
                        .environment(\.sheetPull, SheetPull(isLarger: detents.last.map { $0 != detent } ?? false) {
                            moved(by: $0, from: detent, among: detents, full: full)
                        })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if settings?.dragIndicator == .visible || (detents.count > 1 && settings?.dragIndicator != .hidden) {
                        Capsule()
                            .fill(_HeadlessLook.isGlass ? Color(_light: Color(white: 0, opacity: 0.27), dark: Color(white: 1, opacity: 0.27)) : Color(_light: Color(red: 196.0 / 255, green: 196.0 / 255, blue: 198.0 / 255), dark: Color(red: 98.0 / 255, green: 98.0 / 255, blue: 103.0 / 255)))
                            .frame(width: 36, height: 5)
                            .padding(.top, 5)
                            .accessibilityLabel(Text(verbatim: "Sheet Grabber"))
                            .accessibilityAddTraits(.isButton)
                    }
                }
                .clipShape(outline)
                .frame(height: height)
                .padding(.horizontal, isGlass ? GlassSheet.margin : 0)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(isUsable ? [] : .isModal)
                .gesture(DragGesture().onEnded { drag in
                    moved(by: drag.translation.height, from: detent, among: detents, full: full)
                })
                .preference(key: LowSheetKey.self, value: isLow ? LowSheet(height: height, isDimming: !isUsable) : nil)
            }
            .frame(width: window.size.width, height: window.size.height, alignment: .bottom)
        }
        .onPreferenceChange(SheetSettingsKey.self) { settings = $0 }
        .onPreferenceChange(InteractiveDismissDisabledKey.self) { isDismissDisabled = $0 }
    }

    /// Whether what is behind the sheet can be used, and is not dimmed.
    private func isUsable(at detent: PresentationDetent, full: CGFloat) -> Bool {
        guard case let .enabled(limit)? = settings?.interaction?.kind else { return false }
        return limit.map { detent.height(of: full) <= $0.height(of: full) } ?? true
    }

    /// A finger lifted after dragging the sheet: to the next height that way, or away, further than half of the way.
    private func moved(by distance: CGFloat, from detent: PresentationDetent, among detents: [PresentationDetent], full: CGFloat) {
        let here = detents.firstIndex(of: detent) ?? 0
        let next = distance > 0 ? here - 1 : here + 1
        guard detents.indices.contains(next) else {
            if distance > min(300, detent.height(of: full) / 2), !isDismissDisabled { dismiss() }
            return
        }
        guard abs(distance) > abs(detents[next].height(of: full) - detent.height(of: full)) / 2 else { return }
        withAnimation(PresentedLayer.sheetAnimation) {
            chosen = detents[next]
            settings?.selection?.wrappedValue = detents[next]
        }
    }

    @ViewBuilder
    private func background(_ radius: CGFloat, glass: SheetCorners?) -> some View {
        if let glass, settings?.background == nil {
            GlassPane(kind: .sheet, shape: glass.within)
        } else if let background = settings?.background {
            background.clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
        } else {
            UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius).fill(.background)
        }
    }
}
