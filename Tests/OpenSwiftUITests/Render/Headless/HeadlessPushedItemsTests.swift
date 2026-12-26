//
//  HeadlessPushedItemsTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Over: ViewModifier {
    @Binding var isActive: Bool
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .overlay(isActive ? Text("Over") : nil)
                .sensoryFeedback(.success, trigger: isActive)
                .task {}
        } else {
            content
        }
    }
}

private struct Page: View {
    @State private var isOver = false
    var body: some View {
        ZStack(alignment: .top) {
            Color.gray.ignoresSafeArea()
            Text("Page")
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarItems(leading: Button {} label: { Text("Mine").padding() })
        .onAppear {}
        .sheet(isPresented: $isOver) { Text("Sheet") }
        .modifier(Over(isActive: $isOver))
    }
}

private struct Home: View {
    var body: some View {
        NavigationView {
            VStack { NavigationLink { Page() } label: { Text("Go").frame(width: 200, height: 100) } }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessPushedItemsTests {
    /// iOS's page has the app's own button where the back button would be, and the bar's height above it
    /// (minesweeper_swiftui's game, motu's sixth ten).
    @Test
    func aPushedPageWithoutATitleShowsItsLeadingItem() throws {
        let r = _HeadlessRenderer(rootView: AnyView(Home()), width: 300, height: 500, scale: 1, touches: true)
        for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.016) }
        let t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 250), time: t)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 250), time: t + 0.05)
        for _ in 0 ..< 120 { _ = r.renderFrame(after: 0.016) }
        let items = r.renderFrame(after: 0).items
        let page = try #require(items.first { $0.text == "Page" })
        let mine = try #require(items.first { $0.text == "Mine" })
        #expect(mine.frame[0] < 100 && mine.frame[1] + mine.frame[3] <= 60)
        #expect(page.frame[1] >= 44)
    }
}
#endif
