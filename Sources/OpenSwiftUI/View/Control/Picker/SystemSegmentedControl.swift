//
//  SystemSegmentedControl.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Complete

import Foundation
@_spi(Private)
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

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
/// running a point below; equal segments a point apart, the selected one a white plate inset by 2
/// points, titles at 13 points, the selected one semibold, and a hairline in the point between two
/// segments neither of which is selected.
private struct SystemSegmentedControlStyle: SegmentedControlStyle {
    static let height: CGFloat = 32

    /// The height layout gives the control: the oracle's UISegmentedControl is 31 points tall.
    static let layoutHeight: CGFloat = 31

    /// Between two segments.
    static let gap: CGFloat = 1

    static let inset: CGFloat = 2

    func body(configuration: ResolvedSegmentedControl) -> some View {
        let segments = Array(configuration.segments)
        let selected = configuration.selectedIndex.wrappedValue
        return GeometryReader { geometry in
            let count = max(segments.count, 1)
            let width = (geometry.size.width - Self.gap * CGFloat(count - 1)) / CGFloat(count)
            let stride = width + Self.gap
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8.91, style: .continuous)
                    .fill(Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255, opacity: 0.12))
                ForEach(1 ..< count, id: \.self) { index in
                    if selected != index, selected != index - 1 {
                        Rectangle()
                            .fill(Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255, opacity: 0.3))
                            .frame(width: 1, height: Self.height - 16)
                            .offset(x: stride * CGFloat(index) - Self.gap, y: 8)
                    }
                }
                if let selected, selected < count {
                    RoundedRectangle(cornerRadius: 6.93, style: .continuous)
                        .fill(Color.white)
                        .frame(width: width - 2 * Self.inset, height: Self.height - 2 * Self.inset)
                        .shadow(color: Color.black.opacity(0.12), radius: 4, x: 0, y: 3)
                        .shadow(color: Color.black.opacity(0.04), radius: 0.5, x: 0, y: 0.5)
                        .offset(x: stride * CGFloat(selected) + Self.inset, y: Self.inset)
                }
                HStack(spacing: Self.gap) {
                    ForEach(segments.indices, id: \.self) { index in
                        let segment = segments[index]
                        Button {
                            configuration.selectedIndex.wrappedValue = index
                        } label: {
                            segment
                                .font(.system(size: 13, weight: selected == index ? .semibold : .regular))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .frame(width: width, height: Self.height)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(SegmentButtonStyle())
                        .disabled(!segment[IsSelectionEnabledTraitKey.self])
                        .accessibilityAddTraits(selected == index ? .isSelected : [])
                    }
                }
            }
        }
        .frame(height: Self.height)
        .frame(height: Self.layoutHeight, alignment: .top)
    }
}

/// A segment's title as it is: the control draws the selection, not the button.
private struct SegmentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
#endif
