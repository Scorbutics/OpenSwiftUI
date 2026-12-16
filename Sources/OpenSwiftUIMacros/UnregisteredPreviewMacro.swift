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
