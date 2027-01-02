//
//  DateCalendar.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIDatePicker. A month to choose a day of: the graphical date
//  picker, and what the compact one opens. Measured on iOS with motu's Presses.

#if !canImport(Darwin)
import Foundation
@_spi(ForOpenSwiftUIOnly)
@_spi(Headless) import OpenSwiftUICore

/// Presses' on iOS (ios-apps run 52182320451): 324 tall alone, 366 and scrolled with a time; five weeks or six, the days
/// have the same height together.
private enum CalendarMetrics {
    static var top: CGFloat { 16 }
    static var title: CGFloat { 37 + 2.0 / 3 }
    static var weekdays: CGFloat { 32 + 2.0 / 3 }
    static var weekdayTop: CGFloat { 15 }
    /// (iOS 26: 44 a week in one of six, TwentySix, ios-apps-26 run 53280030438.)
    static var days: CGFloat { _HeadlessLook.pick(230, glass: 264) }
    static var daysWithTime: CGFloat { 264 }
    static var bottom: CGFloat { 7 + 2.0 / 3 }
    static var time: CGFloat { 44 }
    static var titleInset: CGFloat { 12 }
    static var timeInset: CGFloat { 8 }
    static var turn: CGFloat { 43 + 1.0 / 3 }
    /// The arrows end past the days.
    static var turnOutset: CGFloat { 6 }
}

// MARK: - DateCalendar

struct DateCalendar: View {
    var configuration: DatePickerStyleConfiguration
    /// Its days begin and end so far in it: on a card.
    var inset: CGFloat = 0

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var environmentCalendar
    @Environment(\.timeZone) private var timeZone

    /// The months from the selected date's to the one shown.
    @State private var turned = 0
    /// Its title turns it into two wheels, a month's and a year's.
    @State private var isChoosingMonth = false

    var body: some View {
        let month = shownMonth
        VStack(spacing: 0) {
            title(month)
            if isChoosingMonth {
                DateWheels(configuration: configuration, isMonthAlone: true)
                    .frame(maxWidth: .infinity)
                    .frame(height: CalendarMetrics.weekdays + daysHeight)
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(weekdays.enumerated()), id: \.offset) { pair in
                        Text(verbatim: pair.element)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, CalendarMetrics.weekdayTop)
                .padding(.horizontal, inset)
                .frame(height: CalendarMetrics.weekdays, alignment: .top)
                .accessibilityHidden(true)
                days(month).padding(.horizontal, inset)
            }
            if configuration.displayedComponents.contains(.hourAndMinute) {
                HStack {
                    Text("Time")
                    Spacer()
                    CompactDateButtons(configuration: configuration, components: .hourAndMinute)
                }
                .padding(.horizontal, CalendarMetrics.timeInset)
                .frame(minHeight: 0, idealHeight: CalendarMetrics.time, maxHeight: CalendarMetrics.time)
                .clipped()
            }
        }
        .padding(.top, CalendarMetrics.top)
        .padding(.bottom, CalendarMetrics.bottom)
        // A day chosen elsewhere is shown.
        .onChange(of: configuration.selection) { _, _ in turned = 0 }
    }

    private var daysHeight: CGFloat {
        configuration.displayedComponents.contains(.hourAndMinute) ? CalendarMetrics.daysWithTime : CalendarMetrics.days
    }

    private var calendar: Calendar {
        var calendar = environmentCalendar
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    private func start(of date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.era, .year, .month], from: date)) ?? date
    }

    private var shownMonth: Date {
        calendar.date(byAdding: .month, value: turned, to: start(of: configuration.selection)) ?? configuration.selection
    }

    private var weekdays: [String] {
        let names = calendar.shortStandaloneWeekdaySymbols, first = calendar.firstWeekday - 1
        return (0 ..< names.count).map { names[($0 + first) % names.count].uppercased(with: locale) }
    }

    private func formatted(_ date: Date, _ template: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.use(calendar, in: locale)
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }

    // MARK: Its title

    private func title(_ month: Date) -> some View {
        HStack(spacing: 0) {
            Button { isChoosingMonth.toggle() } label: {
                HStack(spacing: 4) {
                    Text(verbatim: formatted(month, "MMMMy"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isChoosingMonth ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .rotationEffect(.degrees(isChoosingMonth ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
            if !isChoosingMonth {
                turn(-1, "chevron.left", "Previous Month", from: month)
                turn(1, "chevron.right", "Next Month", from: month)
            }
        }
        .buttonStyle(.borderless)
        .padding(.leading, CalendarMetrics.titleInset)
        .padding(.trailing, -CalendarMetrics.turnOutset)
        .frame(height: CalendarMetrics.title)
    }

    private func turn(_ months: Int, _ symbol: String, _ name: LocalizedStringKey, from month: Date) -> some View {
        let there = calendar.date(byAdding: .month, value: months, to: month)
        let last = there.flatMap { calendar.date(byAdding: DateComponents(month: 1, day: -1), to: $0) }
        let isThere = months < 0 ? last.map { isInRange($0) || !isBefore($0) } : there.map { isInRange($0) || !isAfter($0) }
        return Button { turned += months } label: {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: CalendarMetrics.turn, height: CalendarMetrics.title)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(name))
        .disabled(isThere != true)
    }

    // MARK: Its days

    private func days(_ month: Date) -> some View {
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let before = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let weeks = (before + count + 6) / 7, height = daysHeight / CGFloat(weeks)
        return VStack(spacing: 0) {
            ForEach(0 ..< weeks, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(0 ..< 7, id: \.self) { weekday in
                        let number = 7 * week + weekday - before + 1
                        if (1 ... count).contains(number), let date = calendar.date(byAdding: .day, value: number - 1, to: month) {
                            day(number, date, height)
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
                .frame(height: height)
            }
        }
    }

    private func day(_ number: Int, _ date: Date, _ height: CGFloat) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: configuration.selection), isToday = calendar.isDateInToday(date)
        return Button { choose(date) } label: {
            Text(verbatim: "\(number)")
                .font(.system(size: 20, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected && isToday ? AnyShapeStyle(Color.white) : isSelected || isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background { if isSelected { Circle().fill(.tint).opacity(isToday ? 1 : 0.12) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isInRange(date))
        .accessibilityLabel(Text(verbatim: formatted(date, "EEEEMMMMd")))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The day, at the time there was.
    private func choose(_ day: Date) {
        // On its minute (Presses on iOS: 00:26:40 is 00:26:00 once a day is chosen).
        let time = calendar.dateComponents([.hour, .minute], from: configuration.selection)
        var date = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? day
        if let minimum = configuration.minimumDate { date = max(date, minimum) }
        if let maximum = configuration.maximumDate { date = min(date, maximum) }
        configuration.selection = date
    }

    private func isBefore(_ day: Date) -> Bool {
        configuration.minimumDate.map { calendar.compare(day, to: $0, toGranularity: .day) == .orderedAscending } ?? false
    }

    private func isAfter(_ day: Date) -> Bool {
        configuration.maximumDate.map { calendar.compare(day, to: $0, toGranularity: .day) == .orderedDescending } ?? false
    }

    private func isInRange(_ day: Date) -> Bool { !isBefore(day) && !isAfter(day) }
}

// MARK: - CompactDateButtons

/// A date and a time, each a button that opens what it is chosen with.
struct CompactDateButtons: View {
    var configuration: DatePickerStyleConfiguration
    var components: DatePickerComponents

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    @State private var isChoosingDay = false
    @State private var isChoosingTime = false
    @Environment(\.isInListRow) private var isInListRow

    /// 34⅔ on a page (capture 50570961671); in a form's row 36 with a time and 34⅓ without (Presses, run 52182320451).
    private var height: CGFloat { isInListRow ? components.contains(.hourAndMinute) ? 36 : 34 + 1.0 / 3 : 34 + 2.0 / 3 }

    var body: some View {
        HStack(spacing: 4) {
            if components.contains(.date) {
                button(formatted(date: .medium, time: .none), $isChoosingDay) {
                    DateCalendar(configuration: only(.date), inset: 2 + 2.0 / 3).padding(.horizontal, 8).padding(.bottom, 8 + 1.0 / 3).frame(width: 320)
                }
            }
            if components.contains(.hourAndMinute) {
                button(formatted(date: .none, time: .short), $isChoosingTime, isTime: true) {
                    DateWheels(configuration: only(.hourAndMinute), isCard: true).frame(height: 202 + 1.0 / 3)
                }
            }
        }
        .fixedSize()
    }

    private func only(_ components: DatePickerComponents) -> DatePickerStyleConfiguration {
        var configuration = configuration
        configuration.displayedComponents = components
        return configuration
    }

    private func formatted(date: DateFormatter.Style, time: DateFormatter.Style) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.use(calendar, in: locale)
        formatter.timeZone = timeZone
        formatter.dateStyle = date
        formatter.timeStyle = time
        return formatter.string(from: configuration.selection)
    }

    private func button<Chooser: View>(_ text: String, _ isOpen: Binding<Bool>, isTime: Bool = false, @ViewBuilder chooser: @escaping () -> Chooser) -> some View {
        // A time's digits are as wide as each other.
        Text(verbatim: text).font(isTime ? .body.monospacedDigit() : .body)
            // Its own colour, not a form's for its values (KnotClock's sheet on iOS, ios-apps run 51817837496).
            .foregroundStyle(isOpen.wrappedValue ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: _HeadlessLook.pick(8 + 1.0 / 3, glass: height / 2), style: .continuous)
                    .fill(Color(platformSystemName: "tertiarySystemFill")!)
            )
            .contentShape(Rectangle())
            .onTapGesture { isOpen.wrappedValue = true }
            .opensCard(isPresented: isOpen, content: chooser)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { isOpen.wrappedValue = true }
    }
}

extension DateFormatter {
    /// The calendar, where it is not the locale's own: Foundation for WebAssembly (Swift 6.3.3) loses the locale's
    /// patterns once any is set (en_US' "Dec 28, 2026" is "2026 M12 28").
    func use(_ calendar: Calendar, in locale: Locale) {
        if calendar.identifier != locale.calendar.identifier { self.calendar = calendar }
    }
}

#endif
