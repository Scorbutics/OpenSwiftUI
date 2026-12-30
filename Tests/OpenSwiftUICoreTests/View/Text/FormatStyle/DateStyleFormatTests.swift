//
//  DateStyleFormatTests.swift
//  OpenSwiftUICoreTests

#if !canImport(Darwin)
import Foundation
@testable import OpenSwiftUICore
import Testing

struct DateStyleFormatTests {
    private let anchor = Date(timeIntervalSinceReferenceDate: 700_000_000)

    private func said(_ kind: DateStyleFormat.Kind, _ seconds: TimeInterval) -> String {
        String(DateStyleFormat(to: anchor, kind: kind)
            .locale(Locale(identifier: "en_US"))
            .format(anchor.addingTimeInterval(seconds)).characters)
    }

    /// The examples Text.DateStyle's documentation gives, and both sides of the date.
    @Test
    func saysWhatTheDocumentationShows() {
        #expect(said(.timer, 152) == "2:32")
        #expect(said(.timer, -152) == "2:32")
        #expect(said(.timer, 36 * 3600 + 59 * 60 + 1) == "36:59:01")
        #expect(said(.timer, 0) == "0:00")
        #expect(said(.offset, 2 * 3600 + 5) == "+2 hours")
        #expect(said(.offset, -86400 * 95) == "-3 months")
        #expect(said(.relative, 2 * 3600 + 23 * 60 + 9) == "2 hr, 23 min")
        #expect(said(.relative, 5) == "5 sec")
    }

    @Test
    func changesAsItsWordsDo() throws {
        let timer = DateStyleFormat(to: anchor, kind: .timer)
        #expect(timer.discreteInput(after: anchor.addingTimeInterval(3.4)) == anchor.addingTimeInterval(4))
        #expect(timer.discreteInput(before: anchor.addingTimeInterval(3.4)) == anchor.addingTimeInterval(3))
        #expect(timer.discreteInput(after: anchor.addingTimeInterval(4)) == anchor.addingTimeInterval(5))
        #expect(timer.discreteInput(before: anchor.addingTimeInterval(4)) == anchor.addingTimeInterval(3))
        let relative = DateStyleFormat(to: anchor, kind: .relative)
        #expect(relative.discreteInput(after: anchor.addingTimeInterval(3700)) == anchor.addingTimeInterval(3720))
    }

    @Test
    func isAText() {
        for style in [Text.DateStyle.timer, .relative, .offset] {
            #expect(Text(anchor, style: style) == Text(anchor, style: style))
            #expect(Text(anchor, style: style).resolveString(in: EnvironmentValues()).isEmpty == false)
        }
    }
}
#endif
