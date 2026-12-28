//
//  HeadlessAccessibility.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition. The accessibility tree of a headless renderer (_HeadlessRenderer):
//  what a screen reader would read, as data, and its actions. With no platform accessibility
//  bridge (UIKit, AppKit), the nodes are read from the view graph directly.

#if !OPENSWIFTUI_SWIFTUI_RENDERER
public import Foundation
import OpenAttributeGraphShims
@_spi(Headless) @_spi(Private) @_spi(ForOpenSwiftUIOnly) public import OpenSwiftUICore

// MARK: - _HeadlessAccessibilityNode

/// One node of a headless renderer's accessibility tree.
@_spi(Headless)
public struct _HeadlessAccessibilityNode: Codable, Equatable, Sendable {
    /// Its index in ``_HeadlessRenderer/accessibilityNodes()``, depth first: what
    /// ``_HeadlessRenderer/performAccessibilityAction(on:)`` names it by.
    public var id: Int
    public var label: String?
    public var value: String?
    /// `button`, `selected`, `header`, `image`, `staticText`, `link`, `toggle`, `notEnabled`.
    public var traits: [String]
    /// x, y, width, height in points, in the renderer's coordinates; nil when not laid out.
    public var frame: [CGFloat]?
    /// Whether it has a default action (a button's, a link's).
    public var actionable: Bool
    /// Whether text can be typed into it (``_HeadlessRenderer/type(_:into:)``): true, or nothing.
    public var editable: Bool?
    /// The ids of its children.
    public var children: [Int]
}

// MARK: - _HeadlessRenderer + accessibility

@_spi(Headless)
extension _HeadlessRenderer {
    /// Builds the accessibility tree, as a screen reader being on does. Call it before the first
    /// ``render()``: what a view graph produces is decided when it is first built.
    public func enableAccessibility() {
        host.enableAccessibility()
        guard host.viewGraph[HeadlessAccessibilityFeature.self] == nil else { return }
        host.viewGraph.append(feature: HeadlessAccessibilityFeature())
    }

    /// The tree as last rendered, depth first; empty unless ``enableAccessibility()`` was called.
    public func accessibilityNodes() -> [_HeadlessAccessibilityNode] {
        flattenedNodes().map(\.description)
    }

    /// Performs the node's default action (a button's tap), as a screen reader's double tap does.
    /// Returns whether the node acted. Render again to see what it changed.
    @discardableResult
    public func performAccessibilityAction(on id: Int) -> Bool {
        let nodes = flattenedNodes()
        guard nodes.indices.contains(id) else { return false }
        return Update.ensure { nodes[id].node.sendAction(.default) }
    }

    /// Types a text into a field, in place of the one it has, as someone does who taps it, clears it, types
    /// and taps elsewhere. Returns whether the node is a field.
    @discardableResult
    public func type(_ text: String, into id: Int) -> Bool {
        let nodes = flattenedNodes()
        guard nodes.indices.contains(id) else { return false }
        return Update.ensure { nodes[id].node.sendAction(HeadlessTextInputAction(), value: text) }
    }

    private func flattenedNodes() -> [(node: AccessibilityNode, description: _HeadlessAccessibilityNode)] {
        let viewGraph = host.viewGraph
        let roots = Update.ensure {
            viewGraph.instantiateIfNeeded()
            return viewGraph[HeadlessAccessibilityFeature.self]?.pointee.rootNodes.value?.nodes ?? []
        }
        var out: [(node: AccessibilityNode, description: _HeadlessAccessibilityNode)] = []
        // What a screen reader reaches, as the platform bridge reads the visibility: a hidden node
        // is skipped with everything under it, and a node whose children are ignored
        // (`accessibilityElement(children: .ignore)`) is one element with nothing under it.
        func visit(_ node: AccessibilityNode) -> Int? {
            let visibility = node.visibility
            // Text and images redacted as placeholders are not read (as iOS reads a placeholder).
            guard !visibility.resolvesToHidden, !node.isPlaceholderOrIgnored else { return nil }
            let id = out.count
            out.append((node, Self.describe(node, id: id)))
            if !visibility.value.contains(.childrenIgnored) {
                out[id].description.children = Self.readingOrder(node.children).compactMap(visit)
            }
            return id
        }
        // A modal element (`accessibilityAddTraits(.isModal)`: a presented sheet or alert) is all a
        // screen reader reaches, as UIKit's accessibilityViewIsModal hides its siblings: the last one
        // in the tree, the one presented over the others.
        if let modal = Self.lastModal(in: roots) {
            _ = visit(modal)
            return out
        }
        for node in Self.readingOrder(roots) { _ = visit(node) }
        return out
    }

    private static func lastModal(in nodes: [AccessibilityNode]) -> AccessibilityNode? {
        for node in nodes.reversed() {
            guard !node.visibility.resolvesToHidden else { continue }
            if let inner = lastModal(in: node.children) { return inner }
            if node.traits[AccessibilityTraitSet(trait: .isModal), default: false] { return node }
        }
        return nil
    }

    /// A container's elements in the order a screen reader reads them, as iOS orders a hosting
    /// view's: row by row, top to bottom, and leading to trailing within a row. Two elements are in
    /// one row when the shorter one's middle is inside the taller one's height; otherwise the one
    /// whose top is higher comes first. Ties, and elements without a frame, keep their order in the
    /// view tree. (The oracle: a scaled text reaching above its stack reads first; a smaller text
    /// beside a taller one reads before it though its top is lower; a text below its row's middle
    /// reads after the row.)
    private static func readingOrder(_ nodes: [AccessibilityNode]) -> [AccessibilityNode] {
        // A container is placed by its own frame (a navigation stack by its whole area, not by the
        // one label it shows); an element, by the shapes of the views it stands for.
        let framed = nodes.map { node in
            (node, node.children.isEmpty
                ? node.globalContentPathBounds ?? node.globalFrame
                : node.globalFrame ?? node.globalContentPathBounds)
        }
        // Leading to trailing: right to left where the container is laid out right to left (the
        // oracle, capture 50436965169: under `layoutDirection` rightToLeft a row reads from its right).
        let rightToLeft = nodes.first?.environment.layoutDirection == .rightToLeft
        func before(_ a: CGRect?, _ b: CGRect?) -> Bool {
            guard let a, let b else { return false }
            let (short, tall) = a.height <= b.height ? (a, b) : (b, a)
            if short.midY > tall.minY, short.midY < tall.maxY { return rightToLeft ? a.maxX > b.maxX : a.minX < b.minX }
            return a.minY < b.minY
        }
        // An insertion sort from the tree's order: each element goes after the last one it does
        // not read before.
        var sorted: [(AccessibilityNode, CGRect?)] = []
        for element in framed {
            var index = sorted.count
            while index > 0, before(element.1, sorted[index - 1].1) { index -= 1 }
            sorted.insert(element, at: index)
        }
        // Then by sort priority, higher first; equal priorities keep the order they read in.
        let priorities = sorted.map { $0.0.sortPriority ?? 0 }
        guard priorities.contains(where: { $0 != 0 }) else { return sorted.map(\.0) }
        return sorted.indices
            .sorted { priorities[$0] != priorities[$1] ? priorities[$0] > priorities[$1] : $0 < $1 }
            .map { sorted[$0].0 }
    }

    private static func describe(_ node: AccessibilityNode, id: Int) -> _HeadlessAccessibilityNode {
        let traits = node.traits
        let known: [(AccessibilityTrait, String)] = [
            (.isButton, "button"), (.isSelected, "selected"), (.isHeader, "header"), (.isImage, "image"),
            (.isStaticText, "staticText"), (.isLink, "link"), (.isToggle, "toggle"), (.isSwitch, "toggle"),
            (.isSearchField, "searchField"),
        ]
        var names = known.filter { traits[AccessibilityTraitSet(trait: $0.0), default: false] }.map(\.1)
        // An element that adjusts (a slider, a stepper) is adjustable, as its action implies.
        if node.properties.actions.contains(where: { $0.matches(AccessibilityAdjustableAction(continuous: nil)) }) {
            names.append("adjustable")
        }
        if !node.isEnabled { names.append("notEnabled") }
        // As the platform bridge frames an element: by the shapes of the views it stands for (a
        // number overflowing its tile included), else by its geometry.
        let frame = (node.globalContentPathBounds ?? node.globalFrame).map { [$0.minX, $0.minY, $0.width, $0.height] }
        return _HeadlessAccessibilityNode(
            id: id,
            // An image in a text is not read (the oracle, Wordle-Like's three buttons).
            label: node.resolvedPlainTextLabel?.replacingOccurrences(of: "\u{FFFC}", with: ""),
            value: node.resolvedPlainTextValue,
            traits: names,
            frame: frame,
            actionable: node.properties.actions.contains { !$0.matches(HeadlessTextInputAction()) },
            editable: node.properties.actions.contains { $0.matches(HeadlessTextInputAction()) } ? true : nil,
            children: []
        )
    }
}

// MARK: - HeadlessAccessibilityFeature

/// Asks every view of the graph for its accessibility nodes, and text for its own (labelled with
/// its content, a static text), as a platform host does when a screen reader is on; keeps the
/// root's nodes, which no platform bridge collects here.
private struct HeadlessAccessibilityFeature: ViewGraphFeature {
    var rootNodes: WeakAttribute<AccessibilityNodeList> = .init()

    func modifyViewInputs(inputs: inout _ViewInputs, graph: ViewGraph) {
        inputs.preferences.requiresAccessibilityNodes = true
        inputs.needsAccessibility = true
        // The root is a container, as a platform host's root element is: its elements carry their
        // frames (AccessibilityContainerModifier does the same for the views it contains).
        inputs.needsAccessibilityGeometry = inputs.needsGeometry
        // And the views' responders, whose shapes frame the elements a modifier spans several of.
        inputs.needsAccessibilityViewResponders = true
        inputs.textAccessibilityProvider = HeadlessTextAccessibilityProvider.self
        inputs.imageAccessibilityProvider = HeadlessImageAccessibilityProvider.self
    }

    mutating func modifyViewOutputs(outputs: inout _ViewOutputs, inputs: _ViewInputs, graph: ViewGraph) {
        rootNodes = WeakAttribute(outputs.accessibilityNodes)
    }

    mutating func uninstantiate(graph: ViewGraph) {
        rootNodes = WeakAttribute()
    }
}

private struct HeadlessTextAccessibilityProvider: TextAccessibilityProvider {
    static func makeView(
        content: StyledTextContentView,
        text: Text,
        resolved: ResolvedStyledText
    ) -> some View {
        content
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// What a view of the engine's own is made of, which sets no preference of the app's. A conditional in it would
/// answer the app's keys with their defaults, over what a view beside it says (the oracle, motu's recording of dime,
/// run 51396649769: a callout with a symbol in it learns its size from its background, by a key that keeps the last).
private struct WithoutAppPreferences<Content: View>: View, UnaryView, PrimitiveView {
    var content: Content

    nonisolated static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        var inputs = inputs
        for key in inputs.preferences.keys where !_typeName(key, qualified: true).hasPrefix("OpenSwiftUI") {
            inputs.preferences.keys.remove(key)
        }
        return Content.makeDebuggableView(view: view[offset: { .of(&$0.content) }], inputs: inputs)
    }
}

/// An image that is not decorative is an element, labelled with its label (a system symbol's, its
/// name as the platform reads it); one with nothing to draw (no asset or symbol of that name) too, at
/// the zero size it is laid out at, as iOS reads it. A system symbol's element is
/// framed by its glyph, not by the box layout gives it, as iOS frames it; a resizable one's glyph
/// fills its frame.
private struct HeadlessImageAccessibilityProvider: ImageAccessibilityProvider {
    static func makeView(image: Image, resolved: Image.Resolved) -> some View {
        WithoutAppPreferences(content: element(resolved))
    }

    @ViewBuilder
    private static func element(_ resolved: Image.Resolved) -> some View {
        if !resolved.decorative, let label = resolved.label {
            // An image's own name is not read with other text (the oracle, motu's recordings of Wiggles, Skailer and
            // Expenso, run 51371440023: a button of a picture or symbol and texts is its texts; of one alone, its name).
            let storage = AccessibilityLabelStorage(texts: [label.text], placement: label.isName ? .optional : .assign)
            if let glyph = glyphInsets(resolved) {
                resolved.overlay {
                    Color.clear
                        .accessibilityElement()
                        .accessibility(AccessibilityProperties.LabelKey.self, storage)
                        .accessibilityAddTraits(.isImage)
                        .padding(glyph)
                }
            } else {
                resolved
                    .accessibility(AccessibilityProperties.LabelKey.self, storage)
                    .accessibilityAddTraits(.isImage)
            }
        } else {
            resolved
        }
    }

    /// Where a system symbol's glyph is in its box, as insets; nil for any other image, and for a
    /// resizable symbol (its glyph is stretched over the whole frame).
    private static func glyphInsets(_ resolved: Image.Resolved) -> EdgeInsets? {
        #if !OPENSWIFTUI_LINK_COREUI
        guard resolved.image.resizingInfo == nil,
              case let .vectorLayer(layer) = resolved.image.contents,
              let symbol = layer.contents as? HeadlessSymbolContents
        else { return nil }
        let box = symbol.size, glyph = symbol.drawn
        return EdgeInsets(
            top: glyph.minY, leading: glyph.minX,
            bottom: box.height - glyph.maxY, trailing: box.width - glyph.maxX
        )
        #else
        return nil
        #endif
    }
}
#endif
