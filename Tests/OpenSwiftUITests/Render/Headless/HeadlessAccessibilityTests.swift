//
//  HeadlessAccessibilityTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessAccessibilityTests {
    private func renderer<V: View>(_ view: V, width: CGFloat = 200) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: width, scale: 2)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    @Test
    func textAndButtonsAreFramedNodes() throws {
        let nodes = renderer(VStack(spacing: 0) {
            Text("Title")
            (Text("Hi").accessibilityLabel("Greeting") as Text)
            Button("Go") {}
        }).accessibilityNodes()
        #expect(nodes.map(\.label) == ["Title", "Greeting", "Go"])
        #expect(nodes[0].traits == ["staticText"])
        #expect(nodes[2].traits.contains("button"))
        #expect(nodes.map(\.actionable) == [false, false, true])
        let frames = try nodes.map { try #require($0.frame) }
        // Stacked top down, each below the last.
        #expect(frames[0][1] == 0)
        #expect(frames[1][1] == frames[0][1] + frames[0][3])
        #expect(frames[2][1] == frames[1][1] + frames[1][3])
        #expect(frames.allSatisfy { $0[2] > 0 && $0[3] > 0 })
    }

    @Test
    func anElementIgnoringItsChildrenIsOneNode() throws {
        // The 2048 tile's shape: a fill, its number over it, read as one labelled element.
        let nodes = renderer(VStack(spacing: 0) {
            Color.orange
                .frame(width: 40, height: 40)
                .overlay { Text("8") }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("8")
            Text("Below")
        }).accessibilityNodes()
        #expect(nodes.map(\.label) == ["8", "Below"])
        #expect(nodes[0].children.isEmpty)
        let frame = try #require(nodes[0].frame)
        #expect(frame[2] == 40 && frame[3] == 40)
    }

    @Test
    func aLabelOnSeveralElementsLabelsEachOfThem() throws {
        // The 2048 board's shape: tiles that are one element each, a hidden grid beside them, and
        // the board's label over them all. iOS reads one node per tile, each with the board's label.
        func tile(_ text: String) -> some View {
            Color.orange
                .frame(width: 40, height: 40)
                .overlay { Text(text) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text)
        }
        let plain = renderer(HStack(spacing: 0) { tile("2"); tile("4") }).accessibilityNodes()
        #expect(plain.map(\.label) == ["2", "4"])
        let labelled = renderer(
            HStack(spacing: 0) { tile("2"); tile("4") }.accessibilityLabel("board")
        ).accessibilityNodes()
        #expect(labelled.map(\.label) == ["board", "board"])
        let board = renderer(
            GeometryReader { _ in
                ZStack(alignment: .topLeading) {
                    Color.gray.accessibilityHidden(true)
                    ForEach(["2", "4"], id: \.self) { value in
                        tile(value)
                            .offset(x: value == "2" ? 0 : 50)
                            .transition(.scale.combined(with: .opacity))
                            .zIndex(1)
                    }
                }
                .frame(width: 100, height: 100)
                .position(x: 50, y: 50)
                .clipShape(.rect(cornerRadius: 4))
                .animation(.snappy, value: 1)
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel("board")
        ).accessibilityNodes()
        #expect(board.map(\.label) == ["board", "board"])
        // Their frames come from their views' shapes: the modifier over both cannot give one frame.
        #expect(board.map(\.frame) == [[0, 0, 40, 40], [50, 0, 40, 40]])
    }

    @Test
    func anElementIsFramedByWhatItsViewsDraw() throws {
        // A number taller than its tile: the element covers both.
        let nodes = renderer(
            Color.orange
                .frame(width: 40, height: 10)
                .overlay { Text("2").font(.system(size: 30)).fixedSize() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("2")
                .padding(.vertical, 40)
        ).accessibilityNodes()
        let frame = try #require(nodes.first?.frame)
        #expect(frame[3] > 30)
        #expect(frame[1] < 40)
    }

    @Test
    func hiddenNodesAreNotRead() {
        let nodes = renderer(VStack(spacing: 0) {
            Text("Seen")
            Text("Unseen").accessibilityHidden(true)
        }).accessibilityNodes()
        #expect(nodes.map(\.label) == ["Seen"])
    }

    @Test
    func combinedChildrenAreReadAsOneListSeparatedByCommas() {
        let nodes = renderer(VStack(spacing: 0) {
            Text("SCORE")
            Text("0")
        }.accessibilityElement(children: .combine)).accessibilityNodes()
        #expect(nodes.map(\.label) == ["SCORE, 0"])
    }

    @Test
    func aSliderIsReadByItsLabelAndValue() {
        let nodes = renderer(
            Slider(value: .constant(0.35)) { Text("Time") }.labelsHidden()
        ).accessibilityNodes()
        #expect(nodes.map(\.label) == ["Time"])
        #expect(nodes.first?.value == "35%")
        #expect(nodes.first?.traits.contains("adjustable") == true)
    }

    @Test
    func anActionTapsTheButton() throws {
        struct Counter: View {
            @State var count = 0
            var body: some View {
                VStack {
                    Text("Count \(count)")
                    Button("Add") { count += 1 }
                }
            }
        }
        let renderer = renderer(Counter())
        let add = try #require(renderer.accessibilityNodes().first { $0.label == "Add" })
        #expect(renderer.performAccessibilityAction(on: add.id))
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().first?.label == "Count 1")
        let text = try #require(renderer.accessibilityNodes().first)
        #expect(!renderer.performAccessibilityAction(on: text.id))
    }

    @Test
    func selectedIsATrait() {
        let nodes = renderer(HStack {
            Button("One") {}.accessibilityAddTraits(.isSelected)
            Button("Two") {}
        }).accessibilityNodes()
        #expect(nodes.map { $0.traits.contains("selected") } == [true, false])
    }

    @Test
    func noNodesUnlessEnabled() {
        let renderer = _HeadlessRenderer(rootView: AnyView(Text("Hi")), width: 100)
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().isEmpty)
    }
}
#endif
