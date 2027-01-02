//
//  SystemSegmentedControl.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Complete

import Foundation
@_spi(Private)
@_spi(ForOpenSwiftUIOnly)
@_spi(UIFrameworks)
@_spi(Headless) import OpenSwiftUICore

// MARK: - SystemSegmentItem

struct SystemSegmentItem {
    var base: PlatformItemList.Item

    var accessibilityIdentifier: String? {
        base.accessibility?.properties.identifierStorage?.value
    }

    var accessibilityHint: String? {
        guard let accessibility = base.accessibility else {
            return nil
        }
        return AccessibilityCore.textsResolvedToPlainText(
            accessibility.properties.hints,
            in: accessibility.environment
        )
    }
}

#if os(iOS) || os(visionOS) || os(macOS)
extension SystemSegmentItem: Hashable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.base.text?.string == rhs.base.text?.string,
              lhs.base.image === rhs.base.image,
              lhs.base.accessibility?.resolvedPlainTextLabel == rhs.base.accessibility?.resolvedPlainTextLabel,
              lhs.base.accessibility?.properties.identifierStorage == rhs.base.accessibility?.properties.identifierStorage,
              lhs.base.isEnabled == rhs.base.isEnabled,
              lhs.base.keyboardShortcut == rhs.base.keyboardShortcut else {
            return false
        }
        #if os(macOS)
        return lhs.base.tooltip == rhs.base.tooltip
        #else
        return true
        #endif
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(base.text?.string)
        hasher.combine(base.image)
        hasher.combine(base.isEnabled)
        hasher.combine(base.keyboardShortcut)
        #if os(macOS)
        hasher.combine(base.tooltip)
        #endif
    }
}

extension PlatformItemList.Item {
    var accessibilityEffectiveText: NSAttributedString? {
        // TODO: AccessibilityCore.textsResolvedToAttributedText / resolveAttributedTextAttributes
        if let resolvedLabel = accessibility?.resolvedPlainTextLabel {
            return NSAttributedString(string: resolvedLabel)
        }
        return text
    }
}

extension PlatformItemList.Item.Accessibility {
    var resolvedPlainTextLabel: String? {
        guard let labelStorage = properties.labelStorage else {
            return nil
        }
        return AccessibilityCore.textsResolvedToPlainText(
            labelStorage.texts,
            in: environment
        )
    }
}
#else

// MARK: - Fallback SystemSegmentedControlStyle

extension AnySegmentedControlStyle {
    static let `default` = Self(SystemSegmentedControlStyle())
}

/// Off Darwin there is no UISegmentedControl to host: the phone's control is drawn as views, at
/// UIKit's metrics (iOS 18): laid out 31 points tall, its 32-point track in the system's gray fill
/// running a point below; segments a point apart at ``segmentFrames(width:count:)``, the selected one a white plate inset by 2
/// points, titles at 13 points, the selected one medium, and a hairline in the point between two
/// segments neither of which is selected.
private struct SystemSegmentedControlStyle: SegmentedControlStyle {
    static let height: CGFloat = 32

    /// The height layout gives the control: the oracle's UISegmentedControl is 31 points tall.
    static let layoutHeight: CGFloat = 31

    /// Between two segments.
    static let gap: CGFloat = 1

    static let inset: CGFloat = 2

    /// Where each segment lies in a control `width` points wide: the oracle (iOS 18, 3x) gives
    /// every segment the same width, the share of the width less the gaps rounded down to the
    /// half point; starts and ends fall on the point below, and the last segment takes what is
    /// left over, a point at most (LabProbes.SegmentProbe, oracle run 49957679281: 28 controls of
    /// 2 to 5 segments, 299 to 366 points wide).
    static func segmentFrames(width: CGFloat, count: Int) -> [(x: CGFloat, width: CGFloat)] {
        guard count > 0 else { return [] }
        let n = CGFloat(count)
        let share = ((width - gap * (n - 1)) / n * 2).rounded(.down) / 2
        let leftover = width - share * n - gap * (n - 1)
        return (0 ..< count).map { index in
            let start = CGFloat(index) * (share + gap)
            let extra = index == count - 1 ? min(max(leftover, 0), 1) : 0
            let x = start.rounded(.down)
            return (x, (start + share + extra).rounded(.down) - x)
        }
    }

    func body(configuration: ResolvedSegmentedControl) -> some View {
        let segments = Array(configuration.segments)
        let selected = configuration.selectedIndex.wrappedValue
        return Group {
            if isInGlassBar { onGlass(configuration, segments: segments, selected: selected) } else { inPage(configuration, segments: segments, selected: selected) }
        }
    }

    @Environment(\.isInGlassBar) private var isInGlassBar

    /// iOS 26's in the middle of a bar: on a capsule of glass, 4 around its segments of 36, each as wide as the widest title and 21
    /// more (TwentySix, ios-apps-26 run 53280030438: "One" and "Two" 47, in 102 by 44).
    private func onGlass(_ configuration: ResolvedSegmentedControl, segments: [Subview], selected: Int?) -> some View {
        GlassSegmentsLayout {
            ForEach(segments.indices, id: \.self) { index in
                Button { configuration.selectedIndex.wrappedValue = index } label: {
                    title(segments[index], isSelected: selected == index, configuration)
                        .padding(.horizontal, 10.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { if selected == index { Capsule(style: .continuous).fill(Color.primary.opacity(0.07)) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(SegmentButtonStyle())
                .disabled(!segments[index][IsSelectionEnabledTraitKey.self])
                .accessibilityAddTraits(selected == index ? .isSelected : [])
            }
        }
        .padding(GlassBar.around)
        .background { GlassFill(shape: Capsule(style: .continuous)) }
    }

    private func inPage(_ configuration: ResolvedSegmentedControl, segments: [Subview], selected: Int?) -> some View {
        SegmentedControlSize {
            control(configuration, segments: segments, selected: selected)
            ForEach(segments.indices, id: \.self) { index in
                title(segments[index], isSelected: selected == index, configuration)
                    .fixedSize()
                    .hidden()
                    .accessibilityHidden(true)
            }
        }
        .frame(height: Self.layoutHeight, alignment: .top)
    }

    private func title(_ segment: Subview, isSelected: Bool, _ configuration: ResolvedSegmentedControl) -> some View {
        segment
            // Of a label, the control takes the title (FocusWater, motu's ios-apps run 52976059018).
            .labelStyle(.titleOnly)
            .font(.system(size: 13, weight: isSelected ? .medium : .regular))
            // A symbol is an image made before the control sets its titles' size (motu's recording
            // of SwiftUI-ToDos-App, run 52295524309: a heart 20.67 wide, as at 17 points).
            .symbolFont(configuration.symbolFont)
            .foregroundStyle(Color.primary)
            .lineLimit(1)
    }

    private func control(_ configuration: ResolvedSegmentedControl, segments: [Subview], selected: Int?) -> some View {
        GeometryReader { geometry in
            let count = max(segments.count, 1)
            let frames = Self.segmentFrames(width: geometry.size.width, count: count)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: _HeadlessLook.pick(8.91, glass: Self.height / 2), style: .continuous)
                    .fill(Color(platformSystemName: "tertiarySystemFill")!)
                ForEach(1 ..< count, id: \.self) { index in
                    if !_HeadlessLook.isGlass, selected != index, selected != index - 1 {
                        Rectangle()
                            .fill(Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255, opacity: 0.3))
                            .frame(width: 1, height: Self.height - 16)
                            .offset(x: frames[index].x - Self.gap, y: 8)
                    }
                }
                if let selected, selected < count {
                    RoundedRectangle(cornerRadius: _HeadlessLook.pick(6.93, glass: Self.height / 2 - Self.inset), style: .continuous)
                        .fill(Color(_light: .white, dark: Color(red: 229 / 255, green: 229 / 255, blue: 241 / 255, opacity: 0.31)))
                        .frame(width: frames[selected].width - 2 * Self.inset, height: Self.height - 2 * Self.inset)
                        .shadow(color: Color.black.opacity(_HeadlessLook.pick(0.12, glass: 0)), radius: 4, x: 0, y: 3)
                        .shadow(color: Color.black.opacity(_HeadlessLook.pick(0.04, glass: 0)), radius: 0.5, x: 0, y: 0.5)
                        .offset(x: frames[selected].x + Self.inset, y: Self.inset)
                }
                ForEach(segments.indices, id: \.self) { index in
                    let segment = segments[index]
                    Button {
                        configuration.selectedIndex.wrappedValue = index
                    } label: {
                        title(segment, isSelected: selected == index, configuration)
                            .frame(width: frames[index].width, height: Self.height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SegmentButtonStyle())
                    .disabled(!segment[IsSelectionEnabledTraitKey.self])
                    .accessibilityAddTraits(selected == index ? .isSelected : [])
                    .offset(x: frames[index].x)
                }
            }
        }
        .frame(height: Self.height)
    }
}

private struct GlassSegmentsLayout: Layout {
    private func width(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        let own = subviews.map { $0.sizeThatFits(.unspecified).width }.max()?.rounded(.up) ?? 0
        guard let room = proposal.width, room.isFinite, !subviews.isEmpty else { return own }
        return min(own, room / CGFloat(subviews.count))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: width(proposal, subviews) * CGFloat(subviews.count), height: GlassBar.itemHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = bounds.width / CGFloat(max(subviews.count, 1))
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * width, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
        }
    }
}

/// A segmented control takes the width it is offered; asked its own (in a navigation bar, or a fixed size), every segment
/// is as wide as the widest title and 18 more, in whole points (motu's SymbolSizes probe, run 52700220153: "A" and "B" 55,
/// "One" and "Longer" 125, "Day", "Week" and "Month" 176).
private struct SegmentedControlSize: Layout {
    static let around: CGFloat = 18

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = CGFloat(max(subviews.count - 1, 1))
        let width = proposal.width ?? {
            let widest = subviews.dropFirst().map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
            return (widest + Self.around).rounded(.up) * count + SystemSegmentedControlStyle.gap * (count - 1)
        }()
        return CGSize(width: width, height: SystemSegmentedControlStyle.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, view) in subviews.enumerated() {
            view.place(at: bounds.origin, proposal: index == 0 ? ProposedViewSize(bounds.size) : .unspecified)
        }
    }
}

/// A segment's title as it is: the control draws the selection, not the button.
private struct SegmentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
#endif
