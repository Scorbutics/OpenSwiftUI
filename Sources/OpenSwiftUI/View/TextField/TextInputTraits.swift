//
//  TextInputTraits.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: the text input traits and the submit action are recorded in the environment, for the
//  text fields below them; on a view that is not a text field they change nothing that is drawn.
//

public import Foundation
public import OpenSwiftUICore

// MARK: - Types

/// The kinds of autocapitalization behavior applied during text input.
@available(OpenSwiftUI_v3_0, *)
public struct TextInputAutocapitalization: Sendable {
    enum Behavior: Sendable { case never, words, sentences, characters }

    let behavior: Behavior

    /// Defines an autocapitalizing behavior that will not capitalize anything.
    public static var never: TextInputAutocapitalization { .init(behavior: .never) }

    /// Defines an autocapitalizing behavior that will capitalize the first letter of every word.
    public static var words: TextInputAutocapitalization { .init(behavior: .words) }

    /// Defines an autocapitalizing behavior that will capitalize the first letter in every sentence.
    public static var sentences: TextInputAutocapitalization { .init(behavior: .sentences) }

    /// Defines an autocapitalizing behavior that will capitalize every letter.
    public static var characters: TextInputAutocapitalization { .init(behavior: .characters) }
}

/// A semantic label describing the label of submission within a view hierarchy.
@available(OpenSwiftUI_v3_0, *)
public struct SubmitLabel: Sendable {
    enum Kind: Sendable { case done, go, send, join, route, search, `return`, next, `continue` }

    let kind: Kind

    /// Defines a submit label with text of "Done".
    public static var done: SubmitLabel { .init(kind: .done) }

    /// Defines a submit label with text of "Go".
    public static var go: SubmitLabel { .init(kind: .go) }

    /// Defines a submit label with text of "Send".
    public static var send: SubmitLabel { .init(kind: .send) }

    /// Defines a submit label with text of "Join".
    public static var join: SubmitLabel { .init(kind: .join) }

    /// Defines a submit label with text of "Route".
    public static var route: SubmitLabel { .init(kind: .route) }

    /// Defines a submit label with text of "Search".
    public static var search: SubmitLabel { .init(kind: .search) }

    /// Defines a submit label with text of "Return".
    public static var `return`: SubmitLabel { .init(kind: .return) }

    /// Defines a submit label with text of "Next".
    public static var next: SubmitLabel { .init(kind: .next) }

    /// Defines a submit label with text of "Continue".
    public static var `continue`: SubmitLabel { .init(kind: .continue) }
}

/// A type that defines various triggers that result in the firing of a submission action.
@available(OpenSwiftUI_v3_0, *)
public struct SubmitTriggers: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Defines triggers originating from text input controls like TextField and SecureField.
    public static let text = SubmitTriggers(rawValue: 1 << 0)

    /// Defines triggers originating from search fields constructed from searchable modifiers.
    public static let search = SubmitTriggers(rawValue: 1 << 1)
}

// MARK: - Environment

/// The keyboards an iPhone has, numbered as UIKit's documentation numbers `UIKeyboardType`.
enum TextInputKeyboard: Int {
    case plain, ascii, numbersAndPunctuation, URL, numberPad, phonePad, namePhonePad, emailAddress, decimalPad, twitter, webSearch, asciiNumberPad

    /// Digits alone.
    var isPad: Bool { [.numberPad, .phonePad, .decimalPad, .asciiNumberPad].contains(self) }
    /// One that begins a sentence with a capital.
}

struct TextInputTraits {
    var keyboardType = TextInputKeyboard.plain
    var autocorrectionDisabled = false
    var autocapitalization: TextInputAutocapitalization?
    var submitLabel = SubmitLabel.return
    /// Whether the return key waits for a text (a search's).
    var submitsText = false
}

private struct TextInputTraitsKey: EnvironmentKey {
    static var defaultValue: TextInputTraits { .init() }
}

/// The submit actions in scope, outermost first.
struct SubmitAction {
    var triggers: SubmitTriggers
    var action: () -> Void
}

private struct SubmitActionsKey: EnvironmentKey {
    static var defaultValue: [SubmitAction] { [] }
}

extension EnvironmentValues {
    var textInputTraits: TextInputTraits {
        get { self[TextInputTraitsKey.self] }
        set { self[TextInputTraitsKey.self] = newValue }
    }

    var submitActions: [SubmitAction] {
        get { self[SubmitActionsKey.self] }
        set { self[SubmitActionsKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension EnvironmentValues {
    /// A Boolean value that determines whether the view hierarchy has auto-correction enabled.
    public var autocorrectionDisabled: Bool {
        get { textInputTraits.autocorrectionDisabled }
        set { textInputTraits.autocorrectionDisabled = newValue }
    }
}

// MARK: - Modifiers

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets whether to disable autocorrection for this view.
    nonisolated public func autocorrectionDisabled(_ disable: Bool = true) -> some View {
        environment(\.autocorrectionDisabled, disable)
    }
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets whether to disable autocorrection for this view.
    @available(*, deprecated, renamed: "autocorrectionDisabled(_:)")
    nonisolated public func disableAutocorrection(_ disable: Bool?) -> some View {
        environment(\.autocorrectionDisabled, disable ?? false)
    }
}

@_spi(Headless)
extension View {
    /// `keyboardType(_:)`, by the number UIKit documents.
    nonisolated public func _keyboardType(_ rawValue: Int) -> some View {
        transformEnvironment(\.textInputTraits) { $0.keyboardType = TextInputKeyboard(rawValue: rawValue) ?? .plain }
    }

    /// `autocapitalization(_:)`, by the number UIKit documents.
    nonisolated public func _autocapitalization(_ rawValue: Int) -> some View {
        let all: [TextInputAutocapitalization] = [.never, .words, .sentences, .characters]
        return textInputAutocapitalization(all.indices.contains(rawValue) ? all[rawValue] : nil)
    }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Sets how often the shift key in the keyboard is automatically enabled.
    nonisolated public func textInputAutocapitalization(
        _ autocapitalization: TextInputAutocapitalization?
    ) -> some View {
        transformEnvironment(\.textInputTraits) { $0.autocapitalization = autocapitalization }
    }

    /// Sets the submit label for this view.
    nonisolated public func submitLabel(_ submitLabel: SubmitLabel) -> some View {
        transformEnvironment(\.textInputTraits) { $0.submitLabel = submitLabel }
    }

    /// Adds an action to perform when the user submits a value to this view.
    nonisolated public func onSubmit(
        of triggers: SubmitTriggers = .text,
        _ action: @escaping () -> Void
    ) -> some View {
        transformEnvironment(\.submitActions) { $0.append(SubmitAction(triggers: triggers, action: action)) }
    }

    /// Prevents submission triggers originating from this view to invoke a submission action configured by a
    /// submission modifier higher up in the view hierarchy.
    nonisolated public func submitScope(_ isBlocking: Bool = true) -> some View {
        transformEnvironment(\.submitActions) { if isBlocking { $0 = [] } }
    }
}
