//
//  CGImageConversions.swift
//  OpenSwiftUICore
//
//  Audited for 6.5.4
//  Status: Complete
//  ID: BB7900A03A030BC988C08113497314C3 (SwiftUICore)

#if !canImport(CoreGraphics)
import Foundation
#endif
public import OpenCoreGraphicsShims
package import OpenSwiftUI_SPI

@available(OpenSwiftUI_v1_0, *)
extension Image {

    /// Creates a labeled image based on a Core Graphics image instance, usable
    /// as content for controls.
    ///
    /// - Parameters:
    ///   - cgImage: The base graphical image.
    ///   - scale: The scale factor for the image,
    ///     with a value like `1.0`, `2.0`, or `3.0`.
    ///   - orientation: The orientation of the image. The default is
    ///     ``Image/Orientation/up``.
    ///   - label: The label associated with the image. OpenSwiftUI uses the label
    ///     for accessibility.
    public init(
        _ cgImage: CGImage,
        scale: CGFloat,
        orientation: Image.Orientation = .up,
        label: Text
    ) {
        self.init(
            CGImageProvider(
                image: cgImage,
                scale: scale,
                orientation: orientation,
                label: label,
                decorative: false
            )
        )
    }

    /// Creates an unlabeled, decorative image based on a Core Graphics image
    /// instance.
    ///
    /// OpenSwiftUI ignores this image for accessibility purposes.
    ///
    /// - Parameters:
    ///   - cgImage: The base graphical image.
    ///   - scale: The scale factor for the image,
    ///     with a value like `1.0`, `2.0`, or `3.0`.
    ///   - orientation: The orientation of the image. The default is
    ///     ``Image/Orientation/up``.
    public init(
        decorative cgImage: CGImage,
        scale: CGFloat,
        orientation: Image.Orientation = .up
    ) {
        self.init(
            CGImageProvider(
                image: cgImage,
                scale: scale,
                orientation: orientation,
                label: nil,
                decorative: true
            )
        )
    }
}

private struct CGImageProvider: ImageProvider {
    var image: CGImage
    var scale: CGFloat
    var orientation: Image.Orientation
    var label: Text?
    var decorative: Bool

    func resolve(in context: ImageResolutionContext) -> Image.Resolved {
        #if !canImport(CoreGraphics)
        // Drawn from the file the platform's layer keeps it in, in its own pixels (`scale` of them to a point).
        if let (path, size) = _HeadlessPictures.file?(image),
           var resolved = AssetCatalogImages.resolve(
               name: path, bundle: .main, label: AccessibilityImageLabel(label), decorative: decorative, in: context
           ) {
            if size != .zero, scale > 0 {
                resolved.image.contents = .vectorLayer(VectorImageLayer(HeadlessBitmapContents(
                    name: path, file: URL(fileURLWithPath: path), size: size * (1 / scale)
                )))
                resolved.image.scale = scale
                resolved.image.unrotatedPixelSize = size
            }
            resolved.image.orientation = orientation
            return resolved
        }
        #endif
        var graphicsImage = GraphicsImage(
            contents: .cgImage(image),
            scale: scale,
            unrotatedPixelSize: image.size,
            orientation: orientation,
            isTemplate: context.environment.imageIsTemplate()
        )
        graphicsImage.allowedDynamicRange = context.effectiveAllowedDynamicRange(for: graphicsImage)
        if context.environment.shouldRedactContent {
            graphicsImage.redact(in: context.environment)
        }
        return Image.Resolved(
            image: graphicsImage,
            decorative: decorative,
            label: AccessibilityImageLabel(label)
        )
    }

    func resolveNamedImage(in context: ImageResolutionContext) -> Image.NamedResolved? {
        nil
    }
}

extension CGImage {
    package var size: CGSize {
        #if canImport(CoreGraphics)
        CGSize(width: CGFloat(width), height: CGFloat(height))
        #else
        _HeadlessPictures.file?(self)?.size ?? .zero
        #endif
    }

    #if canImport(CoreGraphics)
    private static let sRGB: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    package func applyingOrientation(_ orientation: Image.Orientation) -> CGImage? {
        guard orientation != .up else {
            return self
        }
        let size = self.size
        let newSize = size.apply(orientation)
        guard let context = CGContext(
            data: nil,
            width: Int(newSize.width),
            height: Int(newSize.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: Color.Resolved.srgbExtended,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else {
            return nil
        }
        let transform = CGAffineTransform(orientation: orientation, in: newSize)
        context.concatenate(transform)
        context.draw(self, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    package static func context(_ pixelWidth: Int, _ pixelHeight: Int, prefersMask: Bool) -> CGContext? {
        if prefersMask {
            _CGBitmapContextCreate(
                pixelWidth, pixelHeight,
                nil,
                CGImageAlphaInfo.alphaOnly.rawValue
            )
        } else {
            _CGBitmapContextCreate(
                pixelWidth, pixelHeight,
                CGImage.sRGB,
                CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            )
        }
    }
    #endif
}

#if !canImport(CoreGraphics)
/// Where a picture that is no view's own is kept, as the platform's layer says: a `CGImage` here holds nothing.
@_spi(Headless)
public enum _HeadlessPictures {
    /// The path of a picture's file, and its size in pixels; or an image's name in the bundle, and no size.
    nonisolated(unsafe) public static var file: ((CGImage) -> (path: String, size: CGSize)?)?
}
#endif
