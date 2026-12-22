//
//  MetadataAccessor.h
//  OpenSwiftUI_SPI
//
//  Status: OpenSwiftUI addition. Calls a generic type's metadata accessor with the Swift calling
//  convention it is defined with. A call through a C function type assumes C's, which matches on the
//  usual 64-bit targets but not on WebAssembly, where the call would trap.

#ifndef MetadataAccessor_h
#define MetadataAccessor_h

#include "OpenSwiftUIBase.h"

OPENSWIFTUI_ASSUME_NONNULL_BEGIN
OPENSWIFTUI_EXTERN_C_BEGIN

/// The metadata `accessor` returns for a complete request with the two generic arguments.
OPENSWIFTUI_EXPORT
const void *_OpenSwiftUI_callMetadataAccessor2(const void *accessor, const void *argument0, const void *argument1)
    OPENSWIFTUI_SWIFT_NAME(_callMetadataAccessor2(_:_:_:));

OPENSWIFTUI_EXTERN_C_END
OPENSWIFTUI_ASSUME_NONNULL_END

#endif /* MetadataAccessor_h */
