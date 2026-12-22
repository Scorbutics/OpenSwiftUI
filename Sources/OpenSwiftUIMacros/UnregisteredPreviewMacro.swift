//
//  UnregisteredPreviewMacro.swift
//  OpenSwiftUIMacros
//
//  Status: OpenSwiftUI addition. `#Preview` where there are no Xcode Previews.

package import SwiftSyntax
import SwiftSyntaxBuilder
package import SwiftSyntaxMacros

/// `#Preview` off Apple platforms (no DeveloperToolsSupport): the preview's view is type-checked as it
/// is on Apple platforms, inside a type of its own, and nothing is registered.
package struct UnregisteredPreviewMacro: DeclarationMacro {
    package static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let body: ExprSyntax
        if let closure = node.trailingClosure {
            body = ExprSyntax(closure)
        } else if let argument = node.arguments.last(where: { $0.label?.text == "body" }) {
            body = argument.expression
        } else {
            throw MacroExpansionErrorMessage("#Preview requires a view body")
        }
        let name = context.makeUniqueName("Preview")
        if let closure = body.as(ClosureExprSyntax.self) {
            // What `@Previewable` tags is the preview view's own: a property wrapper has no place in a body.
            var properties: [DeclSyntax] = []
            var statements: [CodeBlockItemSyntax] = []
            for statement in closure.statements {
                if let variable = statement.item.as(VariableDeclSyntax.self),
                   variable.attributes.contains(where: \.isPreviewable) {
                    var property = variable
                    property.attributes = variable.attributes.filter { !$0.isPreviewable }
                    properties.append(DeclSyntax(property.trimmed))
                } else {
                    statements.append(statement)
                }
            }
            if !properties.isEmpty {
                return [
                    """
                    @MainActor
                    private struct \(name): OpenSwiftUICore.View {
                        \(raw: properties.map(\.description).joined(separator: "\n"))
                        var body: some OpenSwiftUICore.View {
                            \(CodeBlockItemListSyntax(statements))
                        }
                    }
                    """,
                ]
            }
            return [
                """
                @MainActor
                private enum \(name) {
                    @OpenSwiftUICore.ViewBuilder
                    static var body: some OpenSwiftUICore.View {
                        \(closure.statements)
                    }
                }
                """,
            ]
        }
        return [
            """
            @MainActor
            private enum \(name) {
                static let body: @MainActor () -> any OpenSwiftUICore.View = \(body)
            }
            """,
        ]
    }
}

extension AttributeListSyntax.Element {
    fileprivate var isPreviewable: Bool {
        guard case let .attribute(attribute) = self else { return false }
        return attribute.attributeName.trimmedDescription.split(separator: ".").last == "Previewable"
    }
}

/// `@Previewable`: a mark `#Preview` reads; on its own it adds nothing.
package struct PreviewableMacro: PeerMacro {
    package static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}
