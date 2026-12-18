//
//  ListRowSeparatorAlignment.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. The guides a list row's separator is aligned to: a row's leading and trailing edges
//  by default. A list does not draw its separators from them yet.
//

public import OpenSwiftUICore

@available(OpenSwiftUI_v4_0, *)
extension HorizontalAlignment {
    private enum ListRowSeparatorLeading: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[HorizontalAlignment.leading]
        }
    }

    private enum ListRowSeparatorTrailing: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[HorizontalAlignment.trailing]
        }
    }

    /// A guide marking the leading edge of a list row's separator.
    public static let listRowSeparatorLeading = HorizontalAlignment(ListRowSeparatorLeading.self)

    /// A guide marking the trailing edge of a list row's separator.
    public static let listRowSeparatorTrailing = HorizontalAlignment(ListRowSeparatorTrailing.self)
}
