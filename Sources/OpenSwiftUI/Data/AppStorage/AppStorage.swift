//
//  AppStorage.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI's AppStorage (MIT).
//  Status: a value per key in UserDefaults; a write through any AppStorage updates the views that read the key, and
//  those of an ObservableObject that has it as a property.
//  (A write made on the UserDefaults itself is seen at the next update: Foundation tells of none on Linux.)
//

import Foundation
#if OPENSWIFTUI_OPENCOMBINE
@_spi(ObservableObject) public import OpenCombine
#else
public import Combine
#endif

/// A property wrapper type that reflects a value from `UserDefaults` and invalidates a view on a
/// change in value in that user default.
@available(OpenSwiftUI_v2_0, *)
@frozen
@propertyWrapper
public struct AppStorage<Value>: DynamicProperty {
    @usableFromInline
    let location: AppStorageLocation<Value>

    /// The key's writes: the views that read the value depend on it.
    @ObservedObject private var writes: AppStorageWrites

    @usableFromInline
    init(location: AppStorageLocation<Value>) {
        self.location = location
        self._writes = ObservedObject(wrappedValue: .to(location.key))
    }

    /// The value from the user default, or the default value when the user default holds none.
    public var wrappedValue: Value {
        get {
            location.value
        }
        nonmutating set {
            writes.send()
            location.value = newValue
        }
    }

    /// A binding to the value, written back to the user default.
    public var projectedValue: Binding<Value> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

@available(*, unavailable)
extension AppStorage: Sendable {}

#if OPENSWIFTUI_OPENCOMBINE
@_spi(ObservableObject)
extension AppStorage: _ObservableObjectProperty {
    public var objectWillChange: ObservableObjectPublisher? {
        get { location.publisher }
        set {
            location.publisher = newValue
            if let newValue { writes.add(newValue) }
        }
    }
}
#endif

/// Tells the views of every `AppStorage` of a key that it is written: one for each key, whichever store the
/// key is in (a `UserDefaults` does not say its suite's name, and an app makes one of the same suite at each use).
@usableFromInline
final class AppStorageWrites: ObservableObject {
    @usableFromInline
    let objectWillChange = ObservableObjectPublisher()

    private struct Holder { weak var publisher: ObservableObjectPublisher? }

    /// The publishers of the objects that have the key as a property.
    private let holders = AtomicBox<[Holder]>(wrappedValue: [])

    func add(_ publisher: ObservableObjectPublisher) {
        holders.access { holders in
            holders.removeAll { $0.publisher == nil }
            if !holders.contains(where: { $0.publisher === publisher }) { holders.append(Holder(publisher: publisher)) }
        }
    }

    func send() {
        objectWillChange.send()
        for holder in holders.wrappedValue { holder.publisher?.send() }
    }

    private static let all = AtomicBox<[String: AppStorageWrites]>(wrappedValue: [:])

    static func to(_ key: String) -> AppStorageWrites {
        all.access { all in
            if let writes = all[key] { return writes }
            let writes = AppStorageWrites()
            all[key] = writes
            return writes
        }
    }
}

/// Where an `AppStorage` reads and writes: a key in a store, the default value, and how a value is
/// kept in the store.
@usableFromInline
final class AppStorageLocation<Value> {
    let key: String
    let store: UserDefaults
    let defaultValue: Value
    let read: (UserDefaults, String) -> Value?
    let write: (UserDefaults, String, Value) -> Void
    /// That of the object it is a property of.
    var publisher: ObservableObjectPublisher?

    init(
        key: String,
        store: UserDefaults?,
        defaultValue: Value,
        read: @escaping (UserDefaults, String) -> Value?,
        write: @escaping (UserDefaults, String, Value) -> Void
    ) {
        self.key = key
        self.store = store ?? .standard
        self.defaultValue = defaultValue
        self.read = read
        self.write = write
    }

    var value: Value {
        get { read(store, key) ?? defaultValue }
        set { write(store, key, newValue) }
    }
}

// MARK: - The kinds of value a user default keeps

private func plain<T>(_: T.Type) -> (UserDefaults, String) -> T? {
    { store, key in store.object(forKey: key) as? T }
}

private func plainWrite<T>(_: T.Type) -> (UserDefaults, String, T) -> Void {
    { store, key, value in store.set(value, forKey: key) }
}

private func optionalWrite<T>(_: T.Type) -> (UserDefaults, String, T?) -> Void {
    { store, key, value in
        if let value { store.set(value, forKey: key) } else { store.removeObject(forKey: key) }
    }
}

extension AppStorage {
    private init<T>(_ defaultValue: Value, _ key: String, store: UserDefaults?, _: T.Type) where Value == T {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: defaultValue, read: plain(T.self), write: plainWrite(T.self)))
    }

    /// Creates a property that can read and write to a boolean user default.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Bool {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: wrappedValue,
            read: { store, key in store.object(forKey: key).map { _ in store.bool(forKey: key) } },
            write: plainWrite(Bool.self)))
    }

    /// Creates a property that can read and write to an integer user default.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Int {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: wrappedValue,
            read: { store, key in store.object(forKey: key).map { _ in store.integer(forKey: key) } },
            write: plainWrite(Int.self)))
    }

    /// Creates a property that can read and write to a double user default.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Double {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: wrappedValue,
            read: { store, key in store.object(forKey: key).map { _ in store.double(forKey: key) } },
            write: plainWrite(Double.self)))
    }

    /// Creates a property that can read and write to a string user default.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == String {
        self.init(wrappedValue, key, store: store, String.self)
    }

    /// Creates a property that can read and write to a URL user default.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == URL {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: wrappedValue,
            read: { store, key in store.url(forKey: key) },
            write: { store, key, value in store.set(value, forKey: key) }))
    }

    /// Creates a property that can read and write to a user default as data.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Data {
        self.init(wrappedValue, key, store: store, Data.self)
    }

    /// Creates a property that can read and write to a date user default.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Date {
        self.init(wrappedValue, key, store: store, Date.self)
    }

    /// Creates a property that can read and write to an integer user default, transforming that to
    /// a `RawRepresentable` data type.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == Int {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: wrappedValue,
            read: { store, key in (store.object(forKey: key) as? Int).flatMap(Value.init(rawValue:)) },
            write: { store, key, value in store.set(value.rawValue, forKey: key) }))
    }

    /// Creates a property that can read and write to a string user default, transforming that to a
    /// `RawRepresentable` data type.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == String {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: wrappedValue,
            read: { store, key in (store.object(forKey: key) as? String).flatMap(Value.init(rawValue:)) },
            write: { store, key, value in store.set(value.rawValue, forKey: key) }))
    }
}

// MARK: - Optional values: nil when the user default holds none

extension AppStorage where Value: ExpressibleByNilLiteral {
    private init<T>(optional key: String, store: UserDefaults?, _: T.Type) where Value == T? {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: nil,
            read: { store, key in .some(store.object(forKey: key) as? T) },
            write: optionalWrite(T.self)))
    }

    /// Creates a property that can read and write an optional boolean user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == Bool? { self.init(optional: key, store: store, Bool.self) }
    /// Creates a property that can read and write an optional integer user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == Int? { self.init(optional: key, store: store, Int.self) }
    /// Creates a property that can read and write an optional double user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == Double? { self.init(optional: key, store: store, Double.self) }
    /// Creates a property that can read and write an optional string user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == String? { self.init(optional: key, store: store, String.self) }
    /// Creates a property that can read and write an optional URL user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == URL? {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: nil,
            read: { store, key in .some(store.url(forKey: key)) },
            write: optionalWrite(URL.self)))
    }
    /// Creates a property that can read and write an optional data user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == Data? { self.init(optional: key, store: store, Data.self) }
    /// Creates a property that can read and write an optional date user default.
    public init(_ key: String, store: UserDefaults? = nil) where Value == Date? { self.init(optional: key, store: store, Date.self) }

    /// Creates a property that can save and restore an optional string, transforming it to an
    /// optional `RawRepresentable` data type.
    public init<R>(_ key: String, store: UserDefaults? = nil) where Value == R?, R: RawRepresentable, R.RawValue == String {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: nil,
            read: { store, key in .some((store.object(forKey: key) as? String).flatMap(R.init(rawValue:))) },
            write: { store, key, value in
                if let value { store.set(value.rawValue, forKey: key) } else { store.removeObject(forKey: key) }
            }))
    }

    /// Creates a property that can save and restore an optional integer, transforming it to an
    /// optional `RawRepresentable` data type.
    public init<R>(_ key: String, store: UserDefaults? = nil) where Value == R?, R: RawRepresentable, R.RawValue == Int {
        self.init(location: AppStorageLocation(key: key, store: store, defaultValue: nil,
            read: { store, key in .some((store.object(forKey: key) as? Int).flatMap(R.init(rawValue:))) },
            write: { store, key, value in
                if let value { store.set(value.rawValue, forKey: key) } else { store.removeObject(forKey: key) }
            }))
    }
}
