/*
 * MyDouyin macOS 11 compatibility shim
 *
 * MyDouyin 0.3.x (built for macOS 13) calls SecTrustCopyCertificateChain,
 * a Security.framework symbol introduced in macOS 12. On macOS 11 dyld
 * refuses to launch the binary with:
 *
 *   dyld: Symbol not found: _SecTrustCopyCertificateChain
 *
 * This shim provides that symbol using older public Security APIs, and
 * intercepts dlopen() so that the Go runtime (purego), which resolves the
 * symbol at runtime via dlopen(.../Security.framework) + dlsym(), receives
 * this shim instead of the stock framework.
 *
 * Build:
 *   clang -shared -fPIC -o libmydouyin_shim.dylib mydouyin_shim.c
 *       -framework CoreFoundation -framework Security
 *
 * Launch:
 *   DYLD_INSERT_LIBRARIES=/path/to/libmydouyin_shim.dylib
 *   DYLD_FORCE_FLAT_NAMESPACE=1
 *   /Applications/MyDouyin.app/Contents/MacOS/MyDouyin.bin
 *
 * License: MIT
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <string.h>
#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>

/*
 * Rebuild the certificate chain from APIs available on macOS 11.
 * Semantics match SecTrustCopyCertificateChain closely enough for the
 * TLS/certificate validation paths used by MyDouyin.
 */
CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) {
    if (trust == NULL) return NULL;

    CFIndex count = SecTrustGetCertificateCount(trust);
    CFMutableArrayRef chain =
        CFArrayCreateMutable(kCFAllocatorDefault, count, &kCFTypeArrayCallBacks);

    for (CFIndex i = 0; i < count; i++) {
        SecCertificateRef cert = SecTrustGetCertificateAtIndex(trust, i);
        if (cert != NULL) CFArrayAppendValue(chain, cert);
    }

    return chain;
}

/*
 * Intercept dlopen(): when the Go runtime asks for Security.framework,
 * hand it this shim dylib. The shim is itself linked against the real
 * Security.framework, so all other symbols resolve through its dependency
 * chain normally.
 */
void* dlopen(const char* path, int mode) {
    static void* (*real_dlopen)(const char*, int) = NULL;

    if (real_dlopen == NULL) {
        real_dlopen =
            (void* (*)(const char*, int))dlsym(RTLD_NEXT, "dlopen");
    }

    if (path != NULL && strstr(path, "Security.framework") != NULL) {
        /* Override this path when deploying (see install.sh). */
        return real_dlopen(
            "/Applications/MyDouyin.app/Contents/Frameworks/"
            "libmydouyin_shim.dylib",
            mode);
    }

    return real_dlopen(path, mode);
}
