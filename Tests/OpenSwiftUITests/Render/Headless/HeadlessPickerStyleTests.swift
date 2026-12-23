//
//  HeadlessPickerStyleTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// The phone's other picker styles: each one's options, and where they are.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessPickerStyleTests {
    private func texts<V: View>(_ view: V) -> [String] {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer.accessibilityNodes().compactMap(\.label).flatMap { $0.components(separatedBy: ", ") }.filter { !$0.isEmpty }
    }

    private func picker<S: PickerStyle>(_ style: S) -> some View {
        Picker("Fruit", selection: .constant(2)) {
            Text("Apple").tag(1)
            Text("Pear").tag(2)
            Text("Plum").tag(3)
        }
        .pickerStyle(style)
    }

    @Test
    func aWheelShowsTheOptionsAroundTheSelectedOne() {
        #expect(["Apple", "Pear", "Plum"].allSatisfy(texts(picker(.wheel)).contains))
        #expect(["Apple", "Pear", "Plum"].allSatisfy(texts(picker(.inline)).contains))
    }

    @Test
    func aNavigationLinkPickerShowsItsLabelAndTheSelectedOption() {
        let all = texts(NavigationStack { picker(.navigationLink) })
        #expect(all.contains("Fruit") && all.contains("Pear") && !all.contains("Plum"))
    }

    @Test
    func anInlinePickerInAListIsARowPerOption() {
        let all = texts(List { picker(.inline) })
        #expect(["Apple", "Pear", "Plum"].allSatisfy(all.contains))
    }
}
#endif
