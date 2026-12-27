//
//  HeadlessKeyboard.swift
//  OpenSwiftUICore
//
//  Status: Addition. The room an iPhone's keyboard takes, for a headless renderer that draws one: the field
//  being edited presents it (a `PresentedLayer` of kind `keyboard`), the root draws it at the window's
//  bottom, and what the field is in keeps clear of it, as a keyboard is safe area (`SafeAreaRegions.keyboard`).

package import OpenCoreGraphicsShims

/// The keyboard over a view, as its containers see it.
package struct HeadlessKeyboard: Equatable {
    /// How far it comes up from the window's bottom; none is up at 0.
    package var height: CGFloat = 0
    /// The bottom safe area of the bars around the view (a tab bar's), which the keyboard goes over.
    package var containerBottom: CGFloat = 0

    /// The window's own bottom safe area, which the keyboard covers.
    package var windowBottom: CGFloat = 0

    package init(height: CGFloat = 0, containerBottom: CGFloat = 0, windowBottom: CGFloat = 0) {
        self.windowBottom = windowBottom
        self.height = height
        self.containerBottom = containerBottom
    }

    /// Whether the host shows one. Off, a field is edited with nothing on the screen but its caret.
    @MainActor package static var isShown = false
}

private struct HeadlessKeyboardKey: EnvironmentKey {
    static var defaultValue: HeadlessKeyboard { .init() }
}

extension EnvironmentValues {
    package var headlessKeyboard: HeadlessKeyboard {
        get { self[HeadlessKeyboardKey.self] }
        set { self[HeadlessKeyboardKey.self] = newValue }
    }
}

extension View {
    /// Keeps the view clear of the keyboard: `inset` is what of it is over the view's safe area.
    package func headlessKeyboardInset(_ inset: CGFloat) -> some View {
        let insets = EdgeInsets(top: 0, leading: 0, bottom: max(0, inset), trailing: 0)
        return padding(insets).modifier(_SafeAreaInsetsModifier(elements: [.init(regions: .keyboard, insets: insets)]))
    }
}
