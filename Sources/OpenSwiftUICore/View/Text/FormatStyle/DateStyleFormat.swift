//
//  DateStyleFormat.swift
//  OpenSwiftUICore
//
//  What Text(_:style:) says for .relative, .offset and .timer where Foundation has no Date.ComponentsFormatStyle
//  (Linux). Darwin's is SystemFormatStyle.DateOffset; its words and rules are followed here.

#if !canImport(Darwin)
package import Foundation

/// The time from now to a date, or since it: `2:32`, `2 hr, 23 min`, `+2 hours`.
package struct DateStyleFormat: Sendable {
    package enum Kind: String, Codable, Sendable {
        case relative
        case offset
        case timer
    }

    package var anchor: Date
    package var kind: Kind
    private var language: Locale = .autoupdatingCurrent

    package init(to anchor: Date, kind: Kind) {
        self.anchor = anchor
        self.kind = kind
    }

    private enum Field: Int {
        case year, month, day, hour, minute, second
    }

    /// How many of each lie between the two, from the greatest that is not nothing; as many as are shown.
    private func fields(at date: Date) -> [(field: Field, value: Int)] {
        let c = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: min(date, anchor),
            to: max(date, anchor)
        )
        let all: [(field: Field, value: Int)] = [
            (.year, c.year ?? 0), (.month, c.month ?? 0), (.day, c.day ?? 0),
            (.hour, c.hour ?? 0), (.minute, c.minute ?? 0), (.second, c.second ?? 0),
        ]
        let first = all.firstIndex { $0.value != 0 } ?? all.count - 1
        return Array(all[first...].prefix(kind == .relative ? 2 : 1))
    }

    private func words(_ field: Field, _ value: Int) -> String {
        let isWide = kind == .offset
        func duration(_ unit: Duration.UnitsFormatStyle.Unit, seconds: Int) -> String {
            Duration.seconds(value * seconds).formatted(
                .units(allowed: [unit], width: isWide ? .wide : .abbreviated).locale(language)
            )
        }
        return switch field {
        case .day: duration(.days, seconds: 86400)
        case .hour: duration(.hours, seconds: 3600)
        case .minute: duration(.minutes, seconds: 60)
        case .second: duration(.seconds, seconds: 1)
        // A Duration knows neither months nor years: CLDR's English for them.
        case .month: "\(value) \(isWide ? "month" : "mth")\(value == 1 ? "" : "s")"
        case .year: "\(value) \(isWide ? "year" : "yr")\(value == 1 ? "" : "s")"
        }
    }
}

extension DateStyleFormat: DiscreteFormatStyle {
    package func format(_ date: Date) -> AttributedString {
        switch kind {
        case .timer:
            let seconds = Int(abs(date.timeIntervalSince(anchor)))
            return AttributedString(Duration.seconds(seconds).formatted(
                .time(pattern: seconds < 3600 ? .minuteSecond(padMinuteToLength: 1) : .hourMinuteSecond(padHourToLength: 1))
                    .locale(language)
                    .grouping(.never)
            ))
        case .relative:
            return AttributedString(fields(at: date).map { words($0.field, $0.value) }.joined(separator: ", "))
        case .offset:
            let shown = fields(at: date).map { words($0.field, $0.value) }.joined()
            return AttributedString((date < anchor ? "-" : "+") + shown)
        }
    }

    /// The time from one change of what is said to the next.
    private func step(at date: Date) -> TimeInterval {
        guard kind != .timer, let smallest = fields(at: date).last?.field else { return 1 }
        return switch smallest {
        case .second: 1
        case .minute: 60
        default: 3600
        }
    }

    package func discreteInput(before input: Date) -> Date? {
        let step = step(at: input), since = input.timeIntervalSince(anchor)
        let last = anchor.addingTimeInterval((since / step).rounded(.down) * step)
        return last < input ? last : anchor.addingTimeInterval(((since / step).rounded(.down) - 1) * step)
    }

    package func discreteInput(after input: Date) -> Date? {
        let step = step(at: input), since = input.timeIntervalSince(anchor)
        let next = anchor.addingTimeInterval(((since / step).rounded(.down) + 1) * step)
        return next > input ? next : next.addingTimeInterval(step)
    }

    package func input(before input: Date) -> Date? { input.addingTimeInterval(-0.001) }

    package func input(after input: Date) -> Date? { input.addingTimeInterval(0.001) }

    package func locale(_ locale: Locale) -> DateStyleFormat {
        var style = self
        style.language = locale
        return style
    }
}
#endif
