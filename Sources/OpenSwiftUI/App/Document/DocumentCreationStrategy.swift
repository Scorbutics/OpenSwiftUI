//
//  DocumentCreationStrategy.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: WIP

#if (canImport(UniformTypeIdentifiers) && canImport(Darwin))
import UniformTypeIdentifiers
#endif

// MARK: - DocumentCreationStrategy

protocol DocumentCreationStrategy: Identifiable where ID == String {
    var id: String { get }

    #if (canImport(UniformTypeIdentifiers) && canImport(Darwin))
    var preferredContentType: UTType? { get }
    #endif

    var newDocumentProvider: AsyncNewDocumentProvider? { get }

    #if (canImport(UniformTypeIdentifiers) && canImport(Darwin))
    var allowedContentTypes: [UTType] { get }
    #endif
}
