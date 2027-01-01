//
//  HeadlessEleventhAppsTests.swift
//  OpenSwiftUITests
//
//  What an eleventh batch of apps not seen before asked for, where the oracle's recording of them has it (motu's ios-apps
//  run 53045986155, and its own Elevenths, 53055075686, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessEleventhAppsTests {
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

    private func tap(_ label: String, _ r: _HeadlessRenderer) throws {
        let at = try #require(frame(label, r), "\(r.accessibilityNodes().compactMap(\.label))")
        r.touch(.began, id: 1, at: CGPoint(x: at.midX, y: at.midY), time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: CGPoint(x: at.midX, y: at.midY), time: r.currentTime)
        settle(r)
    }

    private func box(_ name: String) -> some View { Color.red.accessibilityElement().accessibilityLabel(name) }

    /// Emoji Quote: a frame with no end one way keeps its length the other way.
    @Test
    func aFrameWithoutAnEndKeepsItsOtherLength() throws {
        let wide = phone(VStack { box("wide").frame(width: .infinity, height: 50) }.padding(20))
        #expect(try #require(frame("wide", wide)).size == CGSize(width: 362, height: 50))
        let tall = phone(HStack { box("tall").frame(width: 50, height: .infinity) })
        #expect(try #require(frame("tall", tall)).size == CGSize(width: 50, height: 778))
    }

    /// PizzaDelivery: a page wider than the window does not widen the tab bar.
    @Test
    func aTabBarIsAsWideAsTheWindow() throws {
        let r = phone(TabView { Color.red.frame(width: 700, height: 100).tabItem { Text("One") } })
        #expect(abs(try #require(frame("One", r)).midX - 201) < 1)
    }

    /// spot-bvi: a list that padding alone keeps from the bar begins where it is, one under something 35 further down.
    @Test
    func aPaddedListBeginsWithoutAGap() throws {
        func row(_ page: some View) throws -> CGFloat {
            let r = phone(NavigationStack { page.navigationTitle("Title") })
            settle(r)
            return try #require(frame("row", r)).minY
        }
        let list = List { Text("row") }
        let padded = try row(list.padding(.top, 16))
        #expect(abs(try row(list.padding(.top, 60)) - padded - 44) < 1)
        #expect(abs(try row(ZStack { list.padding(.top, 16) }) - padded - 35) < 1)
    }

    private struct Edges: View {
        @State private var last = "none"
        var body: some View {
            ZStack(alignment: .topLeading) {
                Color.white
                Text(last).position(x: 200, y: 80)
                Color.red.frame(width: 60, height: 60).onTapGesture { last = "left" }.position(x: 80, y: 200)
                Color.blue.frame(width: 60, height: 60).onTapGesture { last = "right" }.position(x: 160, y: 200)
                Button { last = "button" } label: { Color.green.frame(width: 60, height: 60) }.position(x: 80, y: 400)
            }.ignoresSafeArea()
        }
    }

    /// Emoji Quote: a finger takes what it comes down beside, the nearer of two.
    @Test
    func aFingerTakesWhatIsBesideIt() {
        func taken(_ x: CGFloat, _ y: CGFloat) -> String? {
            let r = phone(Edges())
            r.touch(.began, id: 1, at: CGPoint(x: x, y: y), time: r.currentTime)
            _ = r.renderFrame(after: 0.05)
            r.touch(.ended, id: 1, at: CGPoint(x: x, y: y), time: r.currentTime)
            settle(r)
            return r.accessibilityNodes().compactMap(\.label).first
        }
        #expect(taken(80, 244) == "left")
        #expect(taken(80, 248) == "none")
        #expect(taken(118, 238) == "none")
        #expect(taken(119, 200) == "left")
        #expect(taken(121, 200) == "right")
        #expect(taken(124, 400) == "button")
        #expect(taken(128, 400) == "none")
    }

    private struct Form: View {
        @State private var text = ""
        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 600)
                    TextField("Name", text: $text).frame(height: 30)
                    Color.clear.frame(height: 900)
                }
            }
        }
    }

    /// not-now: a page goes as far as its field needs over the keyboard, and once.
    @Test
    func aPageGoesToItsFieldOnce() throws {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let r = phone(Form())
        try tap("Name", r)
        settle(r)
        let end = try #require(frame("Name", r)).maxY
        #expect(end <= 538.5 && end > 520, "\(end)")
    }

    private final class Login: ObservableObject {
        @Published var isIn = false
        @Published var isBusy = false
        @Published var name = ""
        @Published var secret = ""
    }

    /// What logs in, seen by the page alone.
    private final class Entry: ObservableObject { @Published var isBusy = false }

    private struct EntryPage: View {
        @EnvironmentObject var login: Login
        @ObservedObject var entry: Entry
        var body: some View {
            VStack {
                TextField("Name", text: $login.name)
                if entry.isBusy { ProgressView() }
            }
            .disabled(entry.isBusy)
        }
    }

    private struct EntryRoot: View {
        @StateObject var login: Login
        var entry: Entry
        var body: some View {
            if login.isIn { Text("inside") } else { EntryPage(entry: entry).environmentObject(login) }
        }
    }

    /// My-Secure-App: a change two views are told of is shown, whichever is told first, after another just before it.
    @Test
    func aChangeIsShownWhicheverViewIsToldFirst() throws {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        for _ in 0 ..< 12 {
            _HeadlessTextInput.reset()
            let login = Login(), entry = Entry()
            let r = phone(EntryRoot(login: login, entry: entry))
            try tap("Name", r)
            entry.isBusy = true
            settle(r)
            entry.isBusy = false
            withAnimation { login.isIn = true }
            settle(r)
            #expect(frame("inside", r) != nil)
        }
    }

    private struct LoginPage: View {
        @ObservedObject var login: Login
        var body: some View {
            if login.isIn {
                NavigationView { Text("inside").navigationTitle("Home") }
            } else {
                VStack {
                    TextField("Name", text: $login.name)
                    SecureField("Secret", text: $login.secret)
                    if login.isBusy { ProgressView() }
                    Button("Log in") {}
                }
                .textFieldStyle(.roundedBorder)
                .disabled(login.isBusy)
            }
        }
    }

    /// My-Secure-App: a page that goes takes its keyboard with it.
    @Test(arguments: [false, true])
    func theKeyboardGoesWithItsPage(isBusyFirst: Bool) throws {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let login = Login()
        let r = phone(LoginPage(login: login))
        try tap("Name", r)
        #expect(_HeadlessTextInput.insert("Ada"))
        settle(r)
        try tap("Secret", r)
        #expect(_HeadlessTextInput.insert("abc"))
        settle(r)
        if isBusyFirst {
            login.isBusy = true
            settle(r)
            login.isBusy = false
        }
        withAnimation { login.isIn = true }
        settle(r)
        settle(r)
        #expect(!r.render().items.contains { $0.text == "space" })
        #expect(abs(try #require(frame("inside", r)).midY - (168.3 + 840) / 2) < 20)
    }

    /// My-Secure-App: the keyboard of a login has the bar with "Passwords"; one of two passwords has none.
    @Test
    func aLoginsKeyboardOffersPasswords() throws {
        _HeadlessTextInput.showsKeyboard = true
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        func keyboard(_ view: some View, _ field: String) throws -> (height: CGFloat, offers: Bool) {
            _HeadlessTextInput.reset()
            let r = phone(view)
            try tap(field, r)
            return (_HeadlessTextInput.keyboardHeight, r.render().items.contains { $0.text == "Passwords" })
        }
        let email = TextField("Email", text: .constant("")).keyboardType(.emailAddress)
        let name = TextField("Name", text: .constant("")), secret = SecureField("Secret", text: .constant(""))
        #expect(try keyboard(VStack { email; secret }, "Email") == (336, true))
        #expect(try keyboard(VStack { name; secret }, "Secret") == (336, true))
        #expect(try keyboard(VStack { name; secret }, "Name") == (336, false))
        #expect(try keyboard(VStack { name; secret; SecureField("Again", text: .constant("")) }, "Secret") == (291, false))
    }

    /// Zoomin: a resizable symbol has the shape of its drawing, not of the box it is set in.
    @Test
    func aResizableSymbolHasItsDrawingsShape() throws {
        let last = HeadlessSymbols.table
        defer { HeadlessSymbols.table = last }
        HeadlessSymbols.table = try HeadlessSymbols.Table(json: Data(#"""
        {"symbols": {"probe.square": {
          "label": "Probe",
          "viewBox": [0, 0, 10, 10],
          "path": "M5 0 L10 5 L5 10 L0 5 Z",
          "sizes": [{"pointSize": 17, "weight": 0, "scale": "large",
                     "width": 20, "height": 18, "baseline": 14, "capHeight": 12,
                     "drawn": [2, 1, 16, 16]}]
        }}}
        """#.utf8))
        let r = phone(Image(systemName: "probe.square").resizable().scaledToFit().frame(height: 40))
        #expect(try #require(frame("Probe", r)).size == CGSize(width: 40, height: 40))
    }
}
#endif
