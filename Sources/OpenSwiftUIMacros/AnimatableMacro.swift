//
//  AnimatableMacro.swift
//  OpenSwiftUIMacros
//
//  `@Animatable`, by its documentation: the type's `animatableData` is all its stored variables' own, but those marked
//  `@AnimatableIgnored`.

package import SwiftSyntax
import SwiftSyntaxBuilder
package import SwiftSyntaxMacros

package struct AnimatableMacro: MemberMacro, ExtensionMacro {
    private static func animated(_ declaration: some DeclGroupSyntax) throws -> [(name: String, type: String)] {
        var found: [(name: String, type: String)] = []
        for variable in declaration.memberBlock.members.compactMap({ $0.decl.as(VariableDeclSyntax.self) }) {
            guard variable.bindingSpecifier.tokenKind == .keyword(.var),
                  !variable.modifiers.contains(where: { ["static", "lazy"].contains($0.name.text) }),
                  !variable.attributes.contains(where: { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "AnimatableIgnored" })
            else { continue }
            for binding in variable.bindings {
                // (One with `didSet` is stored too.)
                switch binding.accessorBlock?.accessors {
                case .getter?: continue
                case let .accessors(list)? where !list.allSatisfy({ ["willSet", "didSet"].contains($0.accessorSpecifier.text) }): continue
                default: break
                }
                guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text, name != "animatableData" else { continue }
                // `var a, b: Double`: the type is written once, after the last.
                let own = binding.typeAnnotation ?? variable.bindings.drop { $0 != binding }.lazy.compactMap(\.typeAnnotation).first
                if let type = own?.type.trimmedDescription {
                    found.append((name, type))
                } else if let value = binding.initializer?.value {
                    if value.is(FloatLiteralExprSyntax.self) || value.as(PrefixOperatorExprSyntax.self)?.expression.is(FloatLiteralExprSyntax.self) == true {
                        found.append((name, "Double"))
                    } else if let made = value.as(FunctionCallExprSyntax.self)?.calledExpression.as(DeclReferenceExprSyntax.self) {
                        found.append((name, made.trimmedDescription))
                    } else {
                        throw MacroExpansionErrorMessage("@Animatable requires a type annotation for \(name)")
                    }
                }
            }
        }
        return found
    }

    package static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        var properties = try animated(declaration)
        guard let last = properties.popLast() else { return [] }
        let access = declaration.modifiers.first { ["public", "package"].contains($0.name.text) }.map { "\($0.name.text) " } ?? ""
        // Pairs, the last two innermost.
        var type = "\(last.type).AnimatableData", value = "\(last.name).animatableData", path = "newValue"
        var sets: [String] = []
        for property in properties {
            sets.append("\(property.name).animatableData = \(path).first")
            path += ".second"
        }
        sets.append("\(last.name).animatableData = \(path)")
        for property in properties.reversed() {
            type = "OpenSwiftUICore.AnimatablePair<\(property.type).AnimatableData, \(type)>"
            value = "OpenSwiftUICore.AnimatablePair(\(property.name).animatableData, \(value))"
        }
        return ["""
        \(raw: access)var animatableData: \(raw: type) {
            get { \(raw: value) }
            set {
                \(raw: sets.joined(separator: "\n        "))
            }
        }
        """]
    }

    package static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard !protocols.isEmpty else { return [] }
        return [try ExtensionDeclSyntax("extension \(type.trimmed): OpenSwiftUICore.Animatable {}")]
    }
}

/// Says a variable takes no part in `@Animatable`'s data.
package struct AnimatableIgnoredMacro: PeerMacro {
    package static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] { [] }
}
