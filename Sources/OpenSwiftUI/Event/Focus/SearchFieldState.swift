//
//  SearchFieldState.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Empty

import Foundation
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

struct SearchFieldState {
    var searchState: SearchState
    var suggestionPlacement: SearchSuggestionsPlacement.Role
    var hasSuggestions: Bool?
    var hasCustomAccessory: Bool?
    var selection: ViewIdentity?
    var text: AttributedString
    var isFocused: Bool
    var focusUpdate: SearchFocusUpdate
}

enum SearchState {
    case searching(Bool)
    case notSearching
}

/// The ways that OpenSwiftUI displays search suggestions.
@available(OpenSwiftUI_v4_0, *)
public struct SearchSuggestionsPlacement: Equatable, Sendable {
    var role: Role?

    enum Role {
        case menu
        case content
    }

    /// Search suggestions render automatically based on the current context.
    public static var automatic: SearchSuggestionsPlacement { .init(role: nil) }

    /// Search suggestions render inside a menu attached to the search field.
    public static var menu: SearchSuggestionsPlacement { .init(role: .menu) }

    /// Search suggestions render in the main content of the app.
    public static var content: SearchSuggestionsPlacement { .init(role: .content) }

    /// An efficient set of search suggestion display modes.
    public struct Set: OptionSet, Sendable {
        public typealias Element = SearchSuggestionsPlacement.Set
        public var rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// A set containing the menu suggestion display mode.
        public static var menu: SearchSuggestionsPlacement.Set { .init(rawValue: 1) }

        /// A set containing placements in the main content, excluding the menu.
        public static var content: SearchSuggestionsPlacement.Set { .init(rawValue: 2) }
    }
}

struct SearchFocusUpdate: Equatable {
    var seed: VersionSeed
    var value: Bool

    private static var nextSeed: UInt32 = 0
    static var empty: SearchFocusUpdate = .init(seed: .empty, value: false)

    init(value: Bool) {
        self.seed = VersionSeed(value: Self.nextSeed)
        self.value = value
        Self.nextSeed &+= 1
    }

    private init(seed: VersionSeed, value: Bool) {
        self.seed = seed
        self.value = value
    }

    static func == (lhs: SearchFocusUpdate, rhs: SearchFocusUpdate) -> Bool {
        lhs.seed.matches(rhs.seed)
    }
}
