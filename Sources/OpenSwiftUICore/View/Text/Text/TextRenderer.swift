//
//  TextRenderer.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: API only. A renderer is kept by no one: the text under it is drawn as it is without it.
//  (`Text.Layout`, which it draws from, holds no lines yet.)
//

public import OpenCoreGraphicsShims

/// A value that can replace the default text view rendering behavior.
@available(OpenSwiftUI_v5_0, *)
public protocol TextRenderer: Animatable {
    /// Draws `layout` into `ctx`.
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext)

    /// Returns the size of the text in `proposal`.
    @available(OpenSwiftUI_v6_0, *)
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize

    /// Returns the size of the extra padding added to any drawing layer used to rasterize the text.
    @available(OpenSwiftUI_v6_0, *)
    var displayPadding: EdgeInsets { get }
}

@available(OpenSwiftUI_v6_0, *)
extension TextRenderer {
    public func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        text.sizeThatFits(proposal)
    }

    public var displayPadding: EdgeInsets { EdgeInsets() }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Returns a new view such that any text views within it will use `renderer` to draw themselves.
    nonisolated public func textRenderer<T>(_ renderer: T) -> some View where T: TextRenderer {
        self
    }
}
