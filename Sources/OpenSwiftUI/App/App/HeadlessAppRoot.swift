//
//  HeadlessAppRoot.swift
//  OpenSwiftUI
//
//  Status: Addition. An app in a renderer that has no windows of its own: its body is evaluated in the
//  renderer's graph, with the app's own dynamic properties installed (a `@StateObject` of the app's keeps
//  its object, and a change to it updates what its window shows).

import OpenAttributeGraphShims
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

/// What `content` finds in the app's scenes, kept up to date with the app.
public struct _HeadlessAppRoot<Application>: PrimitiveView, UnaryView where Application: App {
    var app: Application
    var content: (Application.Body) -> AnyView

    public init(app: Application, content: @escaping (Application.Body) -> AnyView) {
        self.app = app
        self.content = content
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        var inputs = inputs
        let (scenes, _) = AppBodyAccessor<Application>().makeBody(
            container: view[offset: { .of(&$0.app) }],
            inputs: &inputs.base,
            fields: DynamicPropertyCache.fields(of: Application.self)
        )
        let content = Attribute(Content(root: view.value, scenes: scenes.value))
        return AnyView.makeDebuggableView(view: _GraphValue(content), inputs: inputs)
    }

    private struct Content: Rule {
        @Attribute var root: _HeadlessAppRoot
        @Attribute var scenes: Application.Body

        var value: AnyView { root.content(scenes) }
    }
}
