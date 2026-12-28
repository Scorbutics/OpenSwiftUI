//
//  DateWheels.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIDatePicker. The date's three wheels are measured
//  (Milestones on iOS, motu's run 51697257631); the time's, and a day's with a time's, follow them unmeasured.

#if !canImport(Darwin)
import Foundation
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

// MARK: - DateWheels

/// A date's components, each a wheel, in the order the locale writes them.
struct DateWheels: View {
    var configuration: DatePickerStyleConfiguration
    /// The month and its year, no day: what a calendar's title opens.
    var isMonthAlone = false

    /// On the card a compact picker opens (Presses, run 52184047455).
    var isCard = false

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var environmentCalendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        WheelBand(margin: isCard ? 16 : 9) {
            HStack(spacing: 5) {
                switch (isMonthAlone || configuration.displayedComponents.contains(.date), !isMonthAlone && configuration.displayedComponents.contains(.hourAndMinute)) {
                case (true, false):
                    ForEach(order, id: \.self) { component in
                        switch component {
                        case "M": months
                        case "d": if !isMonthAlone { days }
                        default: years
                        }
                    }
                case (true, true):
                    wholeDays
                    hours
                    minutes
                    halves
                default:
                    hours
                    minutes
                    halves
                }
            }
        }
        .frame(width: isCard ? 232 : 320)
    }

    private var calendar: Calendar {
        var calendar = environmentCalendar
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    private var date: Date { configuration.selection }

    private func formatter(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.use(calendar, in: locale)
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }

    /// "M", "d" and "y" as the locale orders them.
    private var order: [String] {
        let format = DateFormatter.dateFormat(fromTemplate: "yMMMMd", options: 0, locale: locale) ?? "MMMM d, y"
        let places = ["M", "d", "y"].map { letter in (letter, format.firstIndex { String($0) == letter } ?? format.endIndex) }
        return places.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private var usesHalves: Bool {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "h a").contains("a")
    }

    // MARK: The wheels

    private var months: some View {
        let names = formatter("MMMM").standaloneMonthSymbols ?? []
        return column(names, selected: calendar.component(.month, from: date) - 1, width: 133, inset: (0, 0), alignment: .leading, isCyclic: true) {
            replacing(.month, by: $0 + 1)
        }
    }

    private var days: some View {
        let count = 31
        return column((1 ... count).map(number), selected: calendar.component(.day, from: date) - 1, width: 49, inset: (0, 21), alignment: .trailing, isCyclic: true, side: 0.55) {
            replacing(.day, by: $0 + 1)
        }
    }

    private var years: some View {
        // As far as a wheel is turned: a century and a half each way.
        let year = calendar.component(.year, from: date), first = max(1, year - 150)
        return column((first ... year + 150).map { String($0) }, selected: year - first, width: 75, inset: (0, 10.4), alignment: .trailing, side: 0.8) {
            replacing(.year, by: first + $0)
        }
    }

    /// The days around the date's own, "Fri Dec 25".
    private var wholeDays: some View {
        let around = 200, style = formatter("EEEMMMd")
        return WheelColumn(
            count: 2 * around + 1, selected: around, inset: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 12), alignment: .trailing, side: -1,
            isEnabled: { index in calendar.date(byAdding: .day, value: index - around, to: date).map(isInRange) ?? false },
            select: { index in calendar.date(byAdding: .day, value: index - around, to: date).map(set) }
        ) { index in
            let day = calendar.date(byAdding: .day, value: index - around, to: date) ?? date
            Text(verbatim: calendar.isDateInToday(day) ? "Today" : style.string(from: day).replacingOccurrences(of: ",", with: ""))
        }
        .frame(width: 150)
    }

    /// The width of the hours and of the minutes.
    private var digits: CGFloat { isCard ? 66 : 56 }

    private var hours: some View {
        let hour = calendar.component(.hour, from: date)
        guard usesHalves else {
            return column((0 ..< 24).map { $0 < 10 ? "0\($0)" : "\($0)" }, selected: hour, width: digits, inset: (0, 12), alignment: .trailing, isCyclic: true) {
                replacing(.hour, by: $0)
            }
        }
        return column((0 ..< 12).map { number($0 == 0 ? 12 : $0) }, selected: hour % 12, width: digits, inset: (0, 12), alignment: .trailing, isCyclic: true) {
            replacing(.hour, by: $0 + (hour >= 12 ? 12 : 0))
        }
    }

    private var minutes: some View {
        column((0 ..< 60).map { $0 < 10 ? "0\($0)" : "\($0)" }, selected: calendar.component(.minute, from: date), width: digits, inset: (0, 12), alignment: .trailing, isCyclic: true) {
            replacing(.minute, by: $0)
        }
    }

    @ViewBuilder
    private var halves: some View {
        if usesHalves {
            let hour = calendar.component(.hour, from: date), style = formatter("a")
            column([style.amSymbol, style.pmSymbol], selected: hour / 12, width: isCard ? 90 : 58, inset: (isCard ? 14 : 6, 0), alignment: .leading, side: 1) {
                replacing(.hour, by: hour % 12 + 12 * $0)
            }
        }
    }

    private func column(
        _ words: [String], selected: Int, width: CGFloat, inset: (CGFloat, CGFloat), alignment: HorizontalAlignment,
        isCyclic: Bool = false, side: CGFloat? = nil, date: @escaping (Int) -> Date?
    ) -> some View {
        WheelColumn(
            count: words.count, selected: selected, isCyclic: isCyclic, inset: EdgeInsets(top: 0, leading: inset.0, bottom: 0, trailing: inset.1), alignment: alignment, side: side ?? (alignment == .leading ? -1.2 : 0),
            isEnabled: { date($0).map(isInRange) ?? false },
            select: { date($0).map(set) }
        ) { index in
            Text(verbatim: words.indices.contains(index) ? words[index] : "")
        }
        .frame(width: width)
    }

    // MARK: The date

    private func number(_ value: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: value), number: .none)
    }

    /// The date with one component another; a day its month has not is its last.
    private func replacing(_ component: Calendar.Component, by value: Int) -> Date? {
        var parts = calendar.dateComponents([.era, .year, .month, .day, .hour, .minute, .second], from: date)
        switch component {
        case .year: parts.year = value
        case .month: parts.month = value
        case .day: parts.day = value
        case .hour: parts.hour = value
        default: parts.minute = value
        }
        let day = parts.day ?? 1
        parts.day = 1
        guard let month = calendar.date(from: parts), let last = calendar.range(of: .day, in: .month, for: month)?.count else { return nil }
        if component == .day, day > last { return nil }
        parts.day = min(day, last)
        return calendar.date(from: parts)
    }

    private func isInRange(_ date: Date) -> Bool {
        // A day of the range is in it from its start: the date's own time does not matter without a wheel for it.
        let unit: Calendar.Component = configuration.displayedComponents.contains(.hourAndMinute) ? .minute : .day
        if let minimum = configuration.minimumDate, calendar.compare(date, to: minimum, toGranularity: unit) == .orderedAscending { return false }
        if let maximum = configuration.maximumDate, calendar.compare(date, to: maximum, toGranularity: unit) == .orderedDescending { return false }
        return true
    }

    private func set(_ date: Date) { configuration.selection = date }
}

// MARK: - CountDownWheels

/// How long, in hours and minutes: UIKit's `countDownTimer` date picker, its two units named beside the band's rows
/// (motu's Smalls on iOS, run 52091484155: the wheels at 78 and 163 of 320, their rows without a turn-over).
@_spi(Headless)
public struct _HeadlessCountDownWheels: View {
    var duration: Binding<TimeInterval>
    var minuteInterval: Int

    public init(duration: Binding<TimeInterval>, minuteInterval: Int = 1) {
        self.duration = duration
        self.minuteInterval = max(1, minuteInterval)
    }

    public var body: some View {
        let all = max(0, Int(duration.wrappedValue / 60)), hours = min(all / 60, 23), minutes = all % 60
        WheelBand {
            HStack(spacing: 5) {
                wheel(24, step: 1, value: hours, unit: hours == 1 ? "hour" : "hours", side: -0.2) { $0 * 60 + minutes }
                wheel(60 / minuteInterval, step: minuteInterval, value: minutes, unit: "min", side: 0.2) { hours * 60 + $0 }
            }
        }
        .frame(width: 320)
    }

    /// 80 points wide, its numbers ending 28.5 from its start and its unit beginning at 35.
    private func wheel(_ count: Int, step: Int, value: Int, unit: String, side: CGFloat, minutes: @escaping (Int) -> Int) -> some View {
        WheelColumn(
            count: count, selected: min(value / step, count - 1),
            inset: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 51.5), alignment: .trailing, side: side,
            // A countdown has a minute at least.
            select: { duration.wrappedValue = TimeInterval(max(1, minutes($0 * step)) * 60) }
        ) { index in
            Text(verbatim: "\(index * step)").fixedSize()
        }
        .overlay(alignment: .leading) {
            Text(verbatim: unit)
                .font(.system(size: 17, weight: .semibold))
                .fixedSize()
                .padding(.leading, 35)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
        .frame(width: 80)
    }
}
#endif
