//
//  HeadlessFifteenthAppsTests.swift
//  OpenSwiftUITests
//
//  What a fifteenth batch of apps not seen before asked for, where the oracle has it (ios-apps run 53223790130, on an
//  iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessFifteenthAppsTests {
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

    private func tap(_ label: String, _ r: _HeadlessRenderer) throws {
        let node = try #require(r.accessibilityNodes().first { $0.label == label })
        #expect(r.performAccessibilityAction(on: node.id))
        settle(r)
    }

    private func drawn(_ r: _HeadlessRenderer) -> [String] { r.render().items.compactMap(\.text) }

    private struct Page: View {
        @State var isEditing: Bool
        var body: some View { Text(isEditing ? "Editing" : "Reading") }
    }

    private struct Chosen: View {
        @State var selection: Int?
        var body: some View {
            NavigationView {
                NavigationLink(tag: 1, selection: $selection, destination: { Page(isEditing: selection != nil) }, label: { Text("Item") })
            }
        }
    }

    /// SwiftUIProgrammaticNavigation: the page is made with what the selection says once it is set.
    @Test func aLinkBoundToASelectionMakesItsPageOnceTheSelectionIsSet() throws {
        let r = phone(Chosen())
        try tap("Item", r)
        #expect(drawn(r).contains("Editing") && !drawn(r).contains("Reading"))
    }

    private final class Kept { var isActive = false }
    private struct Unwatched: View {
        let kept: Kept
        var body: some View {
            NavigationView {
                NavigationLink("Go", destination: Text("There"), isActive: Binding(get: { kept.isActive }, set: { kept.isActive = $0 }))
            }
        }
    }

    /// A binding that no view watches still leads to the page.
    @Test func aLinkBoundToWhatNothingWatchesStillLeads() throws {
        let r = phone(Unwatched(kept: Kept()))
        try tap("Go", r)
        #expect(drawn(r).contains("There"))
    }

    private struct Screens: View {
        let title: String
        var body: some View {
            NavigationView {
                NavigationLink("Go", destination: Text("There").navigationBarTitle(title, displayMode: .inline))
                    .navigationBarTitle("Screens")
            }
        }
    }

    /// cwc_swiftui-views-specialist: "Screens" is "Back" beside a title 208 wide, and itself beside a short one.
    @Test(arguments: [("BackgroundGradient.swift", "Back"), ("Signup.swift", "Screens")])
    func aBackButtonSaysWhatTheTitleLeavesRoomFor(title: String, back: String) throws {
        let r = phone(Screens(title: title))
        try tap("Go", r)
        #expect(drawn(r).contains(back), "\(drawn(r))")
    }

    /// NanoQL: a tap on a link in a text opens it, one on the words beside it or under them nothing.
    @Test
    func aLinkInATextIsOpenedWhereItIs() throws {
        final class Opened { var urls: [URL] = [] }
        let opened = Opened()
        let r = phone(
            Text("[Terms](https://example.com/terms) and what else there is to say here, then [privacy](https://example.com/privacy)")
                .frame(width: 300, height: 100, alignment: .topLeading)
                .environment(\.openURL, OpenURLAction { opened.urls.append($0); return .handled })
        )
        let words = try #require(r.render().items.first { $0.text?.contains("Terms") == true }).frame
        func tap(_ x: CGFloat, _ y: CGFloat) {
            let at = CGPoint(x: CGFloat(words[0]) + x, y: CGFloat(words[1]) + y)
            r.touch(.began, id: 1, at: at, time: r.currentTime)
            _ = r.renderFrame(after: 0.05)
            r.touch(.ended, id: 1, at: at, time: r.currentTime)
            settle(r)
        }
        tap(20, 10)
        #expect(opened.urls.map(\.lastPathComponent) == ["terms"])
        tap(120, 10)
        #expect(opened.urls.count == 1)
    }
}
#endif
