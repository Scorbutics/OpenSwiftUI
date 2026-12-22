//
//  OpenSwiftUI_CSymbols.c
//  OpenSwiftUI_SPI

#include "OpenSwiftUI_CSymbols.h"

#if defined(__wasi__)

// WebAssembly has no dynamic loader: no symbol has an image path.
const char * getSymbolPathName(const void *address) {
    return NULL;
}

#else

#include <dlfcn.h>

const char * getSymbolPathName(const void *address) {
    Dl_info info;
    int result = dladdr(address, &info);
    if (result == 0) {
        return NULL;
    }
    return info.dli_fname;
}

#endif
