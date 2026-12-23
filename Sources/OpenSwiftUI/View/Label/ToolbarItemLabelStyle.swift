//
//  ToolbarItemLabelStyle.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: WIP

import OpenSwiftUICore

// MARK: - ToolbarItemLabelStyle [TBA]

struct ToolbarItemLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        // A bar shows a label's icon, and reads its title.
        Label(configuration).labelStyle(IconOnlyLabelStyle())
    }
}
