//
//  NavigationPath.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. The saved form (`CodableRepresentation`) follows the documentation's description, a type's
//  name and its JSON for each element, last first; that iOS reads what is written here, or the other way,
//  is not verified.

public import Foundation
public import OpenSwiftUICore

// MARK: - NavigationPath

/// A type-erased list of data representing the content of a navigation stack.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationPath: Equatable {
    /// A value of the path, and how it is saved when it can be.
    struct Element: Equatable {
        var value: AnyHashable
        var saved: (() throws -> (type: String, json: String))?

        init<V>(_ value: V) where V: Hashable {
            // Codable, though not said to be where it was appended: still saved, as its type allows.
            if let codable = value as? any Hashable & Codable {
                self = Self.codable(codable)
            } else {
                self.value = AnyHashable(value)
            }
        }

        init<V>(codable value: V) where V: Hashable, V: Codable {
            self.value = AnyHashable(value)
            saved = {
                guard let type = _mangledTypeName(V.self) else {
                    throw EncodingError.invalidValue(value, .init(codingPath: [], debugDescription: "\(V.self) has no name to be found by"))
                }
                return (type, String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
            }
        }

        private static func codable<V>(_ value: V) -> Self where V: Hashable, V: Codable { Self(codable: value) }

        static func == (a: Self, b: Self) -> Bool { a.value == b.value }
    }

    var elements: [Element] = []

    /// The number of elements in this path.
    public var count: Int { elements.count }

    /// A Boolean that indicates whether this path is empty.
    public var isEmpty: Bool { elements.isEmpty }

    /// Creates a new, empty navigation path.
    public init() {}

    /// Creates a new navigation path from the contents of a sequence.
    public init<S>(_ elements: S) where S: Sequence, S.Element: Hashable {
        self.elements = elements.map { Element($0) }
    }

    /// Creates a new navigation path from the contents of a sequence that contains codable elements.
    public init<S>(_ elements: S) where S: Sequence, S.Element: Hashable, S.Element: Decodable, S.Element: Encodable {
        self.elements = elements.map { Element(codable: $0) }
    }

    /// Creates a new navigation path from a serializable version.
    public init(_ codable: CodableRepresentation) { elements = codable.elements }

    /// Appends a new value to the end of this path.
    public mutating func append<V>(_ value: V) where V: Hashable { elements.append(Element(value)) }

    /// Appends a new codable value to the end of this path.
    public mutating func append<V>(_ value: V) where V: Decodable, V: Encodable, V: Hashable { elements.append(Element(codable: value)) }

    mutating func append(_ element: Element) { elements.append(element) }

    /// Removes values from the end of this path.
    public mutating func removeLast(_ k: Int = 1) { elements.removeLast(k) }

    /// A value that describes the contents of this path in a serializable format, nil when an element of the
    /// path is not codable.
    public var codable: CodableRepresentation? {
        elements.allSatisfy { $0.saved != nil } ? CodableRepresentation(elements: elements) : nil
    }

    /// A serializable representation of a navigation path.
    public struct CodableRepresentation: Codable, Equatable {
        var elements: [Element]

        init(elements: [Element]) { self.elements = elements }

        public init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            elements = []
            while !container.isAtEnd {
                let name = try container.decode(String.self)
                let json = try container.decode(String.self)
                guard let type = _typeByName(name) as? any (Hashable & Codable).Type else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "no codable type \(name)")
                }
                elements.insert(try Self.element(type, json), at: 0)
            }
        }

        private static func element<V>(_ type: V.Type, _ json: String) throws -> Element where V: Hashable, V: Codable {
            Element(codable: try JSONDecoder().decode(V.self, from: Foundation.Data(json.utf8)))
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            for element in elements.reversed() {
                guard let (type, json) = try element.saved?() else { continue }
                try container.encode(type)
                try container.encode(json)
            }
        }
    }
}

@available(*, unavailable)
extension NavigationPath: Sendable {}

@available(*, unavailable)
extension NavigationPath.CodableRepresentation: Sendable {}

/// How a stack reads and changes the path its app gave it, whatever its type.
struct NavigationPathAccess<Path> {
    var values: (Path) -> [AnyHashable]
    var truncate: (inout Path, _ count: Int) -> Void
    var append: (inout Path, NavigationPath.Element) -> Void
}

// MARK: - Destinations

/// The `navigationDestination(for:)` closures of a level, by the type they are for: a preference, as the
/// level's title is. The one nearest the level's root wins.
struct NavigationDestinationsKey: PreferenceKey {
    struct Value: Equatable {
        var views: [ObjectIdentifier: NavigationDestinationView] = [:]

        /// Closures have no equality: one said again may capture something new. One only read again (a
        /// preference beside it changed: a sheet over a pushed page came or went) is the same, and what it
        /// showed stays, the model its app made in it included (the recording of memorize21, run
        /// 52244870549: the game goes on under its information sheet).
        static func == (a: Self, b: Self) -> Bool {
            a.views.count == b.views.count && a.views.allSatisfy { b.views[$0]?.said === $1.said }
        }
    }

    static var defaultValue: Value { Value() }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        value.views.merge(nextValue().views) { first, _ in first }
    }
}

/// What `navigationDestination(for:)` shows for a value, and which time it was said.
struct NavigationDestinationView {
    final class Said: Sendable {}

    var said: Said
    var view: (AnyHashable) -> AnyView?
}

/// What a stack shows for the values of its path: what each of its levels said, by the level's id (0 the
/// root's, then the pushed views', which grow). A level is shown by what the levels under it said.
@MainActor
final class NavigationDestinations {
    private var levels: [Int: NavigationDestinationsKey.Value] = [:]
    private var shown: [() -> NavigationShownValue?] = []
    /// The stack is popping what its path no longer holds.
    var isShowingPath = false

    func show(_ value: AnyHashable) -> NavigationShownValue {
        let model = NavigationShownValue(value)
        shown.removeAll { $0() == nil }
        shown.append { [weak model] in model }
        return model
    }

    /// A level said what it shows: the values over it are shown again by it. Never one at the level or
    /// under it, which could have been what made the level say it.
    func declare(_ destinations: NavigationDestinationsKey.Value, by level: Int) {
        levels[level] = destinations
        for model in shown.compactMap({ $0() }) where model.id > level { model.revision += 1 }
    }

    func forget(_ level: Int) { levels[level] = nil }

    func view(for model: NavigationShownValue) -> AnyView? {
        let type = ObjectIdentifier(Swift.type(of: model.value.base))
        for level in levels.keys.sorted() where level < model.id {
            if let view = levels[level]?.views[type]?.view(model.value) { return view }
        }
        return nil
    }
}

/// A value of the path while it is shown, and the id of its level.
final class NavigationShownValue: ObservableObject {
    let value: AnyHashable
    var id = 0
    /// Counted up when what shows it was said again.
    @Published var revision = 0

    init(_ value: AnyHashable) { self.value = value }
}

/// The view of a value on the path.
struct NavigationValueDestination: View {
    @ObservedObject var model: NavigationShownValue
    var destinations: NavigationDestinations

    var body: some View {
        if let view = destinations.view(for: model) {
            view
        } else {
            // iOS's own answer to a value no destination in the stack is for.
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
        }
    }
}
