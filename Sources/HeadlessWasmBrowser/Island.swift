//
//  Island.swift
//  HeadlessWasmBrowser
//
//  The islands this module can mount, by target name, each built from the seed the lagoon sends
//  (NRP `mount` / `keys`). One for now: the example's view with state, so a tap changes what it draws.

import Foundation
@_spi(Headless) import OpenSwiftUI

/// What an island reports to the lagoon: its declared outputs, as NRP events.
typealias Emit = (_ name: String, _ detail: [Any]) -> Void

struct IslandSpec {
    let target: String
    /// The view for a seed, its outputs going to `emit`. Throws for a seed the island refuses.
    let make: (_ seed: [String: Any], _ emit: @escaping Emit) throws -> AnyView
}

struct SeedError: Error, CustomStringConvertible {
    let description: String
}

enum Islands {
    static let all: [String: IslandSpec] = [
        CounterCard.target: IslandSpec(target: CounterCard.target) { seed, emit in
            let title = try seed.string("title", or: "Hello from OpenSwiftUI")
            let start = try seed.int("start", or: 0)
            return AnyView(CounterCard(title: title, start: start, tapped: { emit("tapped", [$0]) }))
        },
    ]
}

extension Dictionary where Key == String, Value == Any {
    func string(_ name: String, or fallback: String) throws -> String {
        guard let value = self[name], !(value is NSNull) else { return fallback }
        guard let string = value as? String else { throw SeedError(description: "\(name) is a string") }
        return string
    }

    func int(_ name: String, or fallback: Int) throws -> Int {
        guard let value = self[name], !(value is NSNull) else { return fallback }
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        throw SeedError(description: "\(name) is an integer")
    }
}

/// HeadlessWasmExample's view (a title, a line, a rounded rect, a catalog image) with a button that
/// counts taps: the rounded rect's colour and the count follow the state.
struct CounterCard: View {
    static let target = "HeadlessWasmBrowser.CounterCard"

    var title: String
    var start: Int
    var tapped: (Int) -> Void

    @State private var taps: Int?

    var body: some View {
        let count = taps ?? start
        VStack(spacing: 12) {
            Text(title)
                .font(.title2)
                .bold()
            Text("Taps: \(count)")
                .font(.footnote)
                .foregroundStyle(.secondary)
            RoundedRectangle(cornerRadius: 16)
                .fill(count.isMultiple(of: 2) ? Color.blue : Color.orange)
                .frame(width: 160, height: 90)
            Button("Tap me") {
                taps = count + 1
                tapped(count + 1)
            }
            Image("wave")
        }
        .padding(20)
    }
}
