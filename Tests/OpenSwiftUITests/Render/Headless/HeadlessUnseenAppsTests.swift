//
//  HeadlessUnseenAppsTests.swift
//  OpenSwiftUITests
//
//  What twenty apps not seen before asked for, where the oracle's recordings of them have it (motu's ios-apps runs
//  52525879179 and 52545438402, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import Testing

private struct Choosing: View {
    @State var chosen = "none"
    var options: [String]

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Text("Choose")
                Spacer()
                Picker("Label", selection: $chosen) { ForEach(options, id: \.self) { Text($0) } }.pickerStyle(.menu)
            }
            .padding(36)
            Color.clear.frame(height: 160)
        }
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessUnseenAppsTests {
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let renderer = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment
        )
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    private func frame(_ label: String, in renderer: _HeadlessRenderer) throws -> CGRect {
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        let f = try #require(nodes.last { $0.label == label }?.frame, "\(nodes.compactMap(\.label))")
        return CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
    }

    /// SwiftUIWebSockets: "Connect " is a space wider than "Connect" (69 points beside 64⅔).
    @Test
    func textsLastSpaceCounts() throws {
        let r = renderer(VStack { Text("Connect "); Text("Connect") })
        let (wide, bare) = (try frame("Connect ", in: r).width, try frame("Connect", in: r).width)
        #expect(wide > bare + 3 && wide < bare + 6)
    }

    /// As documented: what is dark becomes clear, and what is bright opaque.
    @Test
    func luminanceBecomesOpacity() throws {
        let r = renderer(HStack(spacing: 0) { Color.white; Color.black }.luminanceToAlpha().frame(width: 100, height: 50))
        let fills = r.render().items.compactMap { $0.color }
        #expect(fills.map { (Double($0.alpha) * 100).rounded() } == [100, 0])
    }

    /// Touchdown: a header before its section's two rows and a footer after them, each as tall as both.
    @Test
    func sectionInHorizontalGridHasLinesOfItsOwn() throws {
        let rows = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let r = renderer(LazyHGrid(rows: rows, spacing: 10) {
            Section {
                ForEach(0 ..< 3) { Color.red.frame(width: 100, height: 62).accessibilityElement().accessibilityLabel("cell \($0)") }
            } header: {
                Color.gray.frame(width: 85).accessibilityElement().accessibilityLabel("header")
            } footer: {
                Color.gray.frame(width: 85).accessibilityElement().accessibilityLabel("footer")
            }
        }.frame(height: 140))
        let header = try frame("header", in: r), footer = try frame("footer", in: r)
        let cells = try (0 ..< 3).map { try frame("cell \($0)", in: r) }
        #expect(header.height == 140)
        #expect(footer.height == 140)
        #expect(cells[0].minX == header.maxX + 10)
        #expect(abs(cells[1].minX - cells[0].minX) < 0.4)
        #expect(cells[1].minY > cells[0].maxY)
        #expect(cells[2].minX == cells[0].maxX + 10)
        #expect(footer.minX == cells[2].maxX + 10)
    }

    @Test
    func sectionHeaderSpansVerticalGrid() throws {
        let r = renderer(LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 0) {
            ForEach(0 ..< 2) { section in
                Section("Head \(section)") { ForEach(0 ..< 3) { Text("Cell \(section) \($0)") } }
            }
        })
        let heads = try (0 ..< 2).map { try frame("Head \($0)", in: r) }
        let first = try frame("Cell 0 0", in: r), third = try frame("Cell 0 2", in: r)
        #expect(heads.allSatisfy { $0.minX == 0 })
        #expect(first.minY >= heads[0].maxY - 0.4)
        #expect(third.minY >= first.maxY - 0.4)
        #expect(heads[1].minY >= third.maxY - 0.4)
    }

    /// Touchdown: "ADD TO CART" is on one line.
    @Test
    func buttonsTextTakesTheRoomOfItsSpacers() throws {
        let r = renderer(Button {} label: {
            Spacer()
            Text("Add to cart").font(.system(.title2, design: .rounded)).fontWeight(.bold).textCase(.uppercase)
            Spacer()
        }.padding(15).frame(width: 370))
        #expect(try frame("ADD TO CART", in: r).height < 40)
    }

    /// Bullseye: kerned letters are apart.
    @Test
    func kerningSpacesLetters() throws {
        let r = renderer(VStack { Text("letters").font(.footnote); Text("LETTERS").font(.footnote); Text("LETTERS ").kerning(2).font(.footnote) })
        #expect(abs(try frame("LETTERS ", in: r).width - (try frame("LETTERS", in: r).width) - 16) < 5)
    }

    @Test
    func linesKeepTheirRoom() throws {
        let r = renderer(VStack {
            Text("one").lineLimit(2, reservesSpace: true)
            Text("two\nlines")
            Text("three").lineLimit(1 ... 3)
        })
        let two = try frame("two\nlines", in: r).height
        #expect(abs(try frame("one", in: r).height - two) < 0.4)
        #expect(try frame("three", in: r).height < two)
    }

    /// ReActAgent's field for a question, and SignatureStudio's of one line.
    @Test
    func growingFieldKeepsItsLines() throws {
        let r = renderer(VStack(spacing: 0) {
            TextField("Ask", text: .constant(""), axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(3 ... 6)
            TextField("Message", text: .constant(""), axis: .vertical).textFieldStyle(.roundedBorder)
        }.padding(.horizontal, 32))
        let ask = try frame("Ask", in: r), message = try frame("Message", in: r)
        #expect(ask.minX == 38 && ask.width == 326)
        #expect(abs(ask.height - 64.33) < 0.4)
        #expect(abs(message.height - 22) < 0.7)
    }

    /// ReActAgent: the keyboard is the system's, whatever the app says of its field's text.
    @Test
    func keysAreAsTallWhateverTheFieldKeeps() throws {
        func space(_ field: some View) throws -> [Double] {
            _HeadlessTextInput.reset()
            _HeadlessTextInput.showsKeyboard = true
            defer {
                _HeadlessTextInput.showsKeyboard = false
                _HeadlessTextInput.reset()
            }
            let r = _HeadlessRenderer(rootView: AnyView(field), width: 402, height: 874, scale: 1, touches: true)
            func turn() -> _HeadlessSnapshot {
                for _ in 0 ..< 3 { RunLoop.flushObservers() }
                return r.renderFrame(after: 1.0 / 60)
            }
            _ = turn()
            #expect(r.touch(.began, id: 0, at: CGPoint(x: 201, y: 437)))
            _ = turn()
            r.touch(.ended, id: 0, at: CGPoint(x: 201, y: 437))
            for _ in 0 ..< 60 { _ = turn() }
            let space = try #require(turn().items.last { $0.text == "space" })
            return space.frame.map { Double($0) }
        }
        let field = TextField("Ask", text: .constant(""), axis: .vertical)
        #expect(try space(field.lineLimit(3 ... 6).textCase(.uppercase)) == space(field))
    }

    /// PathMapper: a long menu is over its control, all but as long as the window, its first row marked.
    @Test
    func longMenuFillsTheWindow() throws {
        let options = (1 ... 30).map { "Room \($0)" }
        let r = renderer(Choosing(options: options))
        let control = try #require(r.accessibilityNodes().last { $0.traits.contains("button") })
        let box = try #require(control.frame)
        #expect(abs(box[3] - 28.67) < 0.4, "\(box)")
        _ = r.performAccessibilityAction(on: control.id)
        for _ in 0 ..< 60 { _ = r.render() }
        let first = try frame("Room 1", in: r), second = try frame("Room 2", in: r)
        #expect(abs(first.minY - 62) < 0.4, "\(first)")
        #expect(abs(second.minY - 106) < 0.4, "\(second)")
        #expect(abs(first.maxX - 382) < 0.4, "\(first)")
    }
}
#endif
