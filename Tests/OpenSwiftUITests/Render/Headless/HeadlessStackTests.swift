//
//  HeadlessStackTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessStackTests {
    /// Crypro's page: a colour behind a column, in a column. The inner one, which takes any height, takes all that is left.
    @Test
    func aColumnOverAColourTakesTheRoomThatIsLeft() throws {
        let r = _HeadlessRenderer(rootView: AnyView(VStack(spacing: 0) {
            Text("Top").frame(height: 50)
            ZStack {
                Color.red
                VStack(spacing: 0) {
                    Text("Middle").frame(height: 50)
                    Color.blue
                    Text("End").frame(height: 50)
                }
            }
        }), width: 300, height: 600, scale: 1, touches: true)
        let items = r.renderFrame(after: 0).items
        func middle(_ text: String) -> CGFloat? { items.first { $0.kind == .text && $0.text == text }.map { $0.frame[1] + $0.frame[3] / 2 } }
        #expect(abs(try #require(middle("Top")) - 25) <= 1)
        #expect(abs(try #require(middle("Middle")) - 75) <= 1)
        #expect(abs(try #require(middle("End")) - 575) <= 1)
    }

    /// Crypro's header, whose column without a change shows an empty text: it keeps a line's height, whatever its font.
    @Test
    func anEmptyTextKeepsAHeight() throws {
        let r = _HeadlessRenderer(rootView: AnyView(VStack(spacing: 0) {
            Text("").font(.largeTitle).background(Color.red)
            Text("").font(.caption)
            Text("Below").frame(height: 20)
            Spacer(minLength: 0)
        }), width: 300, height: 600, scale: 1, touches: true)
        let below = try #require(r.renderFrame(after: 0).items.first { $0.text == "Below" })
        #expect(abs(below.frame[1] + below.frame[3] / 2 - 38) <= 1)
    }

    /// A character wider than what it is offered is one line, without an empty one under it.
    @Test
    func aCharacterTooWideIsOneLine() throws {
        let r = _HeadlessRenderer(rootView: AnyView(VStack(spacing: 0) {
            Text("M").frame(width: 4)
            Text("Below").frame(height: 20)
            Spacer(minLength: 0)
        }), width: 300, height: 600, scale: 1, touches: true)
        let below = try #require(r.renderFrame(after: 0).items.first { $0.text == "Below" })
        #expect(below.frame[1] < 26, "\(below.frame)")
    }

    /// peakfit's symbols (motu's run 52146797938): a scroll view in a row 244 high is 236, its content of 222 at its top.
    @Test
    func aScrollViewInARowIsOfferedTheRowsHeight() throws {
        let r = _HeadlessRenderer(rootView: AnyView(List {
            ScrollView { Text("First").frame(height: 20); Color.red.frame(height: 194) }
        }), width: 402, height: 874, scale: 1, touches: true)
        let items = r.renderFrame(after: 0).items
        let first = try #require(items.first { $0.text == "First" })
        // A list's first row begins 35 down.
        #expect(abs(first.frame[1] + first.frame[3] / 2 - 49) <= 1, "\(first.frame)")
    }
}
#endif
