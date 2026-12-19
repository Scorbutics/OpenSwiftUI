//
//  ImageRenderer+PlatformImage.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Complete
//  ID: 1FBC52F24D267AB55F5F9A50C2535C6D (SwiftUI)

#if (canImport(UIKit) && canImport(Darwin)) || (canImport(AppKit) && canImport(Darwin))
public import OpenSwiftUICore

// MARK: - ImageRenderer + PlatformImage

@available(OpenSwiftUI_v4_0, *)
extension ImageRenderer {
    #if (canImport(UIKit) && canImport(Darwin))
    /// The rendered image with the renderer's display scale.
    @MainActor
    public var uiImage: UIImage? {
        accessSeed()
        return renderer.platformImage
    }
    #elseif (canImport(AppKit) && canImport(Darwin))
    /// The rendered image with the view's size in points.
    @MainActor
    public var nsImage: NSImage? {
        accessSeed()
        return renderer.platformImage
    }
    #endif
}

extension ImageRendererHost {
    fileprivate var platformImage: PlatformImage? {
        if cgImageNeedsUpdate {
            _ = cgImage
        }
        if _platformImage == nil {
            _platformImage = cgImage.map {
                #if (canImport(UIKit) && canImport(Darwin))
                UIImage(cgImage: $0, scale: cgImageScale, orientation: .up)
                #elseif (canImport(AppKit) && canImport(Darwin))
                NSImage(cgImage: $0, size: cgImageSize)
                #endif
            }
        }
        return _platformImage as? PlatformImage
    }
}
#endif
