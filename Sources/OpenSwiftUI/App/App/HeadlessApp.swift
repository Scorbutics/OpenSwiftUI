//
//  HeadlessApp.swift
//  OpenSwiftUI
//
//  Status: WIP. An app with its state installed, for a host with no scene support of its own: the host
//  keeps this in a view, and reads `app.body` in that view's body.

@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore
public import OpenAttributeGraphShims

/// An app whose own dynamic properties (`@StateObject`, `@AppStorage`, `@Environment`…) live in the view
/// this is a property of, as an app's scenes have them in its graph: what they hold stays from one read
/// of `app.body` to the next, and a change of it reads the body again.
@_spi(Headless)
public struct _HeadlessInstalledApp<A: App>: DynamicProperty {
    public var app: A

    public init(_ app: A) { self.app = app }

    public static func _makeProperty<V>(
        in buffer: inout _DynamicPropertyBuffer,
        container: _GraphValue<V>,
        fieldOffset: Int,
        inputs: inout _GraphInputs
    ) {
        // An `App` is no DynamicProperty: its fields are added as this property's own, `app` being all it is.
        buffer.addFields(DynamicPropertyCache.fields(of: A.self), container: container, inputs: &inputs, baseOffset: fieldOffset)
    }
}
