//
//  HeadlessPreferenceLayerTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct BoxKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct LastSizeKey: PreferenceKey {
    static let defaultValue = CGSize.zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessPreferenceLayerTests {
    /// A 40 by 20 box at the trailing end of a row 100 wide, whose bounds go up as an anchor.
    private var row: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 60, height: 20)
            Color.red.frame(width: 40, height: 20).anchorPreference(key: BoxKey.self, value: .bounds) { $0 }
        }
    }

    /// The marked rectangle a layer draws where the anchor says.
    private func mark(_ anchor: Anchor<CGRect>?) -> some View {
        GeometryReader { proxy in
            if let anchor {
                let box = proxy[anchor]
                Color.blue.frame(width: box.width, height: 4).offset(x: box.minX, y: 0)
            }
        }
    }

    private func frames<V: View>(_ view: V) -> [[CGFloat]] {
        _HeadlessRenderer(rootView: AnyView(view), width: 100, scale: 1).render().items.map { $0.frame.map { CGFloat($0) } }
    }

    @Test
    func anOverlayIsMadeFromThePreferenceOfWhatItCovers() throws {
        let all = frames(row.overlayPreferenceValue(BoxKey.self) { mark($0) })
        let box = try #require(all.first { $0[2] == 40 && $0[3] == 20 }), line = try #require(all.last)
        #expect(line[2] == 40 && line[3] == 4)
        #expect(line[0] == box[0] && line[1] == box[1])
    }

    /// Not at its container's corner, an anchor is still read in the space of the view that asks (the oracle, motu's
    /// recording of dime, run 51396649769: a tip under the amount it is about).
    @Test
    func anAnchorIsReadInTheAskingViewsSpace() throws {
        let all = frames(row.overlayPreferenceValue(BoxKey.self) { mark($0) }.padding(.top, 30).padding(.leading, 20).frame(width: 140, alignment: .leading))
        let box = try #require(all.first { $0[2] == 40 && $0[3] == 20 }), line = try #require(all.last)
        #expect(line[2] == 40 && line[3] == 4)
        #expect(line[0] == box[0] && line[1] == box[1])
    }

    /// The same recording: a key that keeps the last value, set behind a symbol.
    @Test
    func anImageSaysNothingToAnAppsKey() {
        var seen: [CGSize] = []
        let view = Image(systemName: "xmark").frame(width: 30, height: 20)
            .background { GeometryReader { Color.clear.preference(key: LastSizeKey.self, value: $0.size) } }
            .onPreferenceChange(LastSizeKey.self) { size in MainActor.assumeIsolated { seen.append(size) } }
        _ = frames(view)
        #expect(seen.last == CGSize(width: 30, height: 20))
    }

    @Test
    func aBackgroundIsDrawnBeforeWhatItIsBehind() throws {
        let all = frames(row.backgroundPreferenceValue(BoxKey.self) { mark($0) })
        let first = try #require(all.first), last = try #require(all.last)
        #expect(first[3] == 4 && last[3] == 20)
    }
}
#endif
