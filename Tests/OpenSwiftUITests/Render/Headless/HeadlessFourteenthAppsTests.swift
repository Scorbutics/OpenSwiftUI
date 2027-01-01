//
//  HeadlessFourteenthAppsTests.swift
//  OpenSwiftUITests
//
//  What a fourteenth batch of apps not seen before asked for, where the oracle has it (motu's Fourteenths and Heights,
//  ios-apps runs 53202176428 and 53203542991, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessFourteenthAppsTests {
    private func phone<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let r = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment, touches: true
        )
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 12 { _ = r.renderFrame(after: 0.1) } }

    private func frame(_ label: String, _ r: _HeadlessRenderer) -> CGRect? {
        r.accessibilityNodes().last { $0.label == label }?.frame.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) }
    }

    private func tap(_ at: CGPoint, _ r: _HeadlessRenderer) {
        r.touch(.began, id: 1, at: at, time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: at, time: r.currentTime)
        settle(r)
    }

    private func drag(_ from: CGFloat, _ to: CGFloat, _ r: _HeadlessRenderer) {
        r.touch(.began, id: 1, at: CGPoint(x: 200, y: from), time: r.currentTime)
        for step in 1 ... 10 {
            _ = r.renderFrame(after: 0.016)
            r.touch(.moved, id: 1, at: CGPoint(x: 200, y: from + (to - from) * CGFloat(step) / 10), time: r.currentTime)
        }
        r.touch(.ended, id: 1, at: CGPoint(x: 200, y: to), time: r.currentTime)
        settle(r); settle(r)
    }

    private func near(_ frame: CGRect?, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Bool {
        guard let frame else { return false }
        return abs(frame.minX - x) < 1 && abs(frame.minY - y) < 1 && abs(frame.width - width) < 1 && abs(frame.height - height) < 1
    }

    /// A title a list's rows say is inline until the list is pulled down, whatever mode it asks for.
    @Test func aTitleByTheRows() {
        let r = phone(NavigationStack { List { Text("Head").navigationTitle("Title"); ForEach(0 ..< 20) { Text("Row \($0)") } } })
        #expect(near(frame("Head", r), 20, 100.33, 362, 44), "\(frame("Head", r) as Any)")
        drag(600, 300, r)
        drag(300, 700, r)
        #expect(near(frame("Head", r), 20, 152.33, 362, 44), "\(frame("Head", r) as Any)")
        let under = phone(NavigationStack { VStack { Text("Over"); List { Text("Head").navigationTitle("Title") } } })
        #expect((frame("Title", under)?.minX ?? 0) < 20)
        let both = phone(NavigationStack { List { Text("Head").navigationTitle("Title") }.navigationTitle("Outer") })
        #expect(near(frame("Head", both), 20, 152.33, 362, 44), "\(frame("Head", both) as Any)")
    }

    @Test func rowsByTheirInsets() {
        func row(_ name: String, _ top: CGFloat, _ bottom: CGFloat) -> some View {
            Text(name).listRowInsets(EdgeInsets(top: top, leading: 20, bottom: bottom, trailing: 20))
        }
        let r = phone(List {
            row("None", 0, 0); row("Twenty", 20, 20); row("Thirty", 30, 30); row("Above", 30, 0)
            Color.red.frame(height: 40).listRowInsets(EdgeInsets(top: 15, leading: 20, bottom: 15, trailing: 20))
            Color.red.frame(height: 40).listRowInsets(EdgeInsets(top: 1, leading: 20, bottom: 1, trailing: 20))
            Text("After")
        })
        #expect(near(frame("None", r), 20, 97, 362, 44))
        #expect(near(frame("Twenty", r), 20, 141, 362, 44))
        #expect(near(frame("Thirty", r), 20, 185, 362, 60))
        #expect(near(frame("Above", r), 20, 245, 362, 44))
        #expect(near(frame("After", r), 20, 403, 362, 44), "\(frame("After", r) as Any)")
    }

    @Test func pickersBesideOthers() {
        let r = phone(Form {
            HStack { Image(systemName: "star"); Picker("Beside", selection: .constant(1)) { Text("Option 1").tag(1) } }
            VStack(alignment: .leading) { Text("Over"); Picker("Under", selection: .constant(1)) { Text("Option 1").tag(1) } }
            Text("After")
        })
        #expect(near(frame("After", r), 20, 228.33, 362, 44), "\(frame("After", r) as Any)")
    }

    private struct Editors: View {
        @State var three = "One\nTwo\nThree"
        var body: some View { Form { TextEditor(text: $three); TextEditor(text: .constant("")); Text("After") } }
    }

    /// Editors in rows: by lines of 12 points, or, on a page with a large title, of their own font.
    @Test func editorsInRows() {
        let r = phone(Editors())
        #expect(near(frame("One\nTwo\nThree", r), 20, 97, 362, 80), "\(frame("One\nTwo\nThree", r) as Any)")
        #expect(near(frame("After", r), 20, 221, 362, 44), "\(frame("After", r) as Any)")
        // In neither a list nor a scroll view, of its own font (`TextEditor.init(text:)`, capture 50570961671).
        func height<V: View>(_ view: V) -> CGFloat { frame("One\nTwo\nThree", phone(view))?.height ?? 0 }
        let editor = TextEditor(text: .constant("One\nTwo\nThree")).fixedSize(horizontal: false, vertical: true)
        #expect(abs(height(ScrollView { editor }) - 58) < 1, "\(height(ScrollView { editor }))")
        #expect(height(editor) > 70, "\(height(editor))")
        let titled = phone(NavigationStack { Editors().navigationTitle("Title") })
        // 316.33 with the system font's own leading, which the tests have no table of.
        let end = frame("After", titled)?.minY ?? 0
        #expect(end > 305 && end < 317, "\(end)")
    }

    /// The space asked for between lines is not added to the style's own.
    @Test func linesApart() {
        func height(_ font: Font, _ spacing: CGFloat) -> CGFloat {
            frame("L\nTwo\nThree", phone(Text("L\nTwo\nThree").font(font).lineSpacing(spacing)))?.height ?? 0
        }
        let loose = Font.body.leading(.loose), plain = height(.body, 0), own = height(loose, 0) - plain
        #expect(own > 1, "\(own)")
        #expect(abs(height(loose, 1) - plain - own) < 0.4)
        #expect(abs(height(loose, 10) - plain - 20) < 0.4)
    }
}
#endif
