//
//  ListMenuPickerStyle.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: WIP

import OpenAttributeGraphShims
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

// MARK: - ListMenuPickerStyle

/// The menu a list gives a picker that asked for no style.
struct ListMenuPickerStyle: PickerStyle {
    static func _makeView<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where SelectionValue: Hashable {
        let configuration = value.value[offset: { .of(&$0.configuration) }]
        let body = _GraphValue(MenuPickerStyle.Body(configuration: configuration, isBordered: true, isAutomatic: true))
        return MenuPickerStyle.Body<SelectionValue>.Value._makeView(view: body, inputs: inputs)
    }

    static func _makeViewList<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs where SelectionValue: Hashable {
        let configuration = value.value[offset: { .of(&$0.configuration) }]
        let body = _GraphValue(MenuPickerStyle.Body(configuration: configuration, isBordered: true, isAutomatic: true))
        return MenuPickerStyle.Body<SelectionValue>.Value._makeViewList(view: body, inputs: inputs)
    }
}
