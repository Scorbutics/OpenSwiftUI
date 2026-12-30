//
//  AssetCatalogImageTests.swift
//  OpenSwiftUICoreTests

#if !canImport(Darwin)
import Foundation
@testable import OpenSwiftUICore
import Testing

struct AssetCatalogImageTests {
    /// The formats iOS shows besides PNG and JPEG say their size in their headers.
    @Test
    func otherPicturesSizesAreRead() throws {
        for (kind, text, size) in [("webp", "UklGRiwAAABXRUJQVlA4TB8AAAAvAUAAAB8gEEjeHzqN+RcQFPwf3fxHZA/gBgwR/Q8BAA==", CGSize(width: 2, height: 2)),
                                   ("webp", "UklGRkwAAABXRUJQVlA4IEAAAABQAwCdASooABgA", CGSize(width: 40, height: 24)),
                                   ("webp", "UklGRnAAAABXRUJQVlA4WAoAAAAQAAAAJwAAFwAA", CGSize(width: 40, height: 24)),
                                   ("gif", "R0lGODdhAgACAIEAAP///wD/AP8AAAAA/ywAAAAAAgACAAAIBwAFBBgAICAAOw==", CGSize(width: 2, height: 2)),
                                   ("bmp", "Qk1GAAAAAAAAADYAAAAoAAAAAgAAAAIAAAABABgAAAAAABAAAADEDgAAxA4AAAAAAAAAAAAA/wAA////AAAAAP8A/wAAAA==", CGSize(width: 2, height: 2))] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(kind)")
            try #require(Data(base64Encoded: text)).write(to: file); defer { try? FileManager.default.removeItem(at: file) }
            #expect(AssetCatalogImages.pixelSize(of: file) == size, "\(kind)")
        }
    }
}
#endif
