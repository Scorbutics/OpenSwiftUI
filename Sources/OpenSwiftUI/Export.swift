@_exported
@_spi(ForOpenSwiftUIOnly)
@_spi(Private)
@_spi(ClarityBoard)
@_spi(Testing)
@_spi(UIFrameworks)
@_spi(RemoteEffects)
@_spi(CustomHoverEffects)
@_spi(DisplayList_ViewSystem)
@_spi(SystemUI)
@_spi(DoNotImport)
public import OpenSwiftUICore
package typealias UniqueID = OpenSwiftUICore.UniqueID

#if canImport(CoreGraphics)
@_exported import CoreGraphics
#else
// Off Apple platforms, the CoreGraphics an app's `import SwiftUI` brings: CGFloat, CGRect, … (from
// Foundation there), and the rest of CoreGraphics' types from OpenCoreGraphics.
@_exported import OpenCoreGraphicsShims
#endif

#if (canImport(CoreTransferable) && canImport(Darwin))
@_exported import CoreTransferable
#endif

#if canImport(DeveloperToolsSupport)
@_exported import DeveloperToolsSupport
#endif

// SwiftUI exports Observation: an app's @Observable model and @Bindable need no import of their own.
#if canImport(OpenObservation)
@_exported public import OpenObservation
#endif

#if canImport(OpenCombine)
public import OpenCombine
public typealias Published = OpenCombine.Published
public typealias ObservableObject = OpenCombine.ObservableObject
#endif
