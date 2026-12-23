//
//  HeadlessContainerFrameTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Lab<F: View>: View {
    var frame: (Text) -> F
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Start")
            HStack(spacing: 4) {
                frame(Text("Lab"))
                Text("End")
            }
        }
        .padding(8)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessContainerFrameTests {
    private func centre<V: View>(of text: String, in view: V, width: CGFloat = 402, height: CGFloat? = nil) throws -> CGPoint {
        let r = _HeadlessRenderer(rootView: AnyView(view), width: width, height: height, scale: 3)
        let item = try #require(r.render().items.first { $0.kind == .text && $0.text == text })
        return CGPoint(x: item.frame[0] + item.frame[2] / 2, y: item.frame[1] + item.frame[3] / 2)
    }

    // The oracle's text centre with a count of 2 (capture 50570961671): 183.5, in a 402-point host. Its case with
    // the whole width is off by 5 points here for another reason: the "End" beside it is left no room, and a text
    // with less than a letter's width is 0 points wide there and a letter's here.
    @Test
    func partOfTheHost() throws {
        let whole = HStack(spacing: 0) { Text("Lab").containerRelativeFrame(.horizontal); Color.red.frame(width: 20, height: 9) }
        #expect(abs(try centre(of: "Lab", in: whole).x - 191) < 1)
        #expect(abs(try centre(of: "Lab", in: Lab { $0.containerRelativeFrame(.horizontal, count: 2, spacing: 8) }).x - 183.5) < 1)
    }

    // A vertical scroll view's viewport is the container: a view as tall as it is centred there.
    @Test
    func partOfAScrollView() throws {
        let view = VStack(spacing: 0) {
            Color.red.frame(height: 100)
            ScrollView { Text("Lab").frame(maxWidth: .infinity).containerRelativeFrame(.vertical) }
        }
        #expect(abs(try centre(of: "Lab", in: view, height: 500).y - 300) < 1)
    }

    @Test
    func flipsRightToLeft() throws {
        let row = HStack { Text("Lab"); Spacer() }.frame(width: 402)
        let flipped = row.flipsForRightToLeftLayoutDirection(true)
        let left = try centre(of: "Lab", in: flipped)
        // Laid out from the right, then mirrored: back on the left.
        let mirrored = try centre(of: "Lab", in: flipped.environment(\.layoutDirection, .rightToLeft))
        #expect(left.x < 100 && abs(mirrored.x - left.x) < 1)
    }
}
#endif
