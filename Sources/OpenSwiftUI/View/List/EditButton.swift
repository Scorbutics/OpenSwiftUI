//
//  EditButton.swift
//  OpenSwiftUI
//
//  Status: WIP. As an iPhone draws it at rest (motu oracle, ApiCases `EditButton.init()`): a
//  button whose label is "Edit", in the default button style (tinted, no padding), one button
//  element. It toggles the environment's edit mode; editing, it reads "Done" (that state's look is
//  not measured).

public import OpenSwiftUICore

/// A button that toggles the edit mode environment value.
@available(OpenSwiftUI_v1_0, *)
@available(macOS, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct EditButton: View {
    @Environment(\.editMode)
    private var editMode

    public init() {}

    public var body: some View {
        Button {
            guard let editMode else { return }
            withAnimation {
                editMode.wrappedValue = editMode.wrappedValue.isEditing ? .inactive : .active
            }
        } label: {
            if editMode?.wrappedValue.isEditing == true {
                Text("Done")
            } else {
                Text("Edit")
            }
        }
    }
}

@available(*, unavailable)
extension EditButton: Sendable {}
