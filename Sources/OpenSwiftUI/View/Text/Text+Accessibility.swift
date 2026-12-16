//
//  Text+Accessibility.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: WIP

import Foundation
import OpenSwiftUICore

extension Text {
    enum Accessibility {
        #if canImport(Darwin)
        static let comma = Text(
            "comma",
            tableName: "Localizable",
            bundle: .openSwiftUI
        )
        #else
        // Off Darwin the framework ships no strings tables: the separator is its development
        // language's value, as an element combining "SCORE" and "0" is read "SCORE, 0".
        static let comma = Text(verbatim: ", ")
        #endif

        static let sidebar = Text(
            "sidebar",
            tableName: "Localizable",
            bundle: .openSwiftUI
        )

        static func drag<S>(_ label: S) -> Text where S: StringProtocol {
            Text("Drag \(String(label))", tableName: "Localizable", bundle: .openSwiftUI)
        }

        static func drop<S>(_ label: S) -> Text where S: StringProtocol {
            Text("Drop \(String(label))", tableName: "Localizable", bundle: .openSwiftUI)
        }
    }
}
