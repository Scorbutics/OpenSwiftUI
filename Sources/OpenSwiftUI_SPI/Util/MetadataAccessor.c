//
//  MetadataAccessor.c
//  OpenSwiftUI_SPI
//
//  Status: OpenSwiftUI addition.

#include "MetadataAccessor.h"
#include <stddef.h>

/// swift::MetadataResponse: the metadata and its state.
typedef struct {
    const void *metadata;
    size_t state;
} OpenSwiftUIMetadataResponse;

#if __has_attribute(swiftcall)
typedef OpenSwiftUIMetadataResponse (*OpenSwiftUIMetadataAccessor2)(size_t request, const void *, const void *)
    __attribute__((swiftcall));
#else
typedef OpenSwiftUIMetadataResponse (*OpenSwiftUIMetadataAccessor2)(size_t request, const void *, const void *);
#endif

const void *_OpenSwiftUI_callMetadataAccessor2(const void *accessor, const void *argument0, const void *argument1) {
    // Request 0: complete metadata, blocking.
    return ((OpenSwiftUIMetadataAccessor2)accessor)(0, argument0, argument1).metadata;
}
