#pragma once
// Whether this PC can run voice typing. The speech runtime chooses its AVX-512 code by asking
// the processor, but takes FMA and half floats for granted wherever it finds AVX2, and nobody has
// tried it on a processor without AVX2. So voice typing needs both.
#ifdef _MSC_VER
#include <intrin.h>
#endif

namespace neptype::voice {
// The words of cpuid leaves 1 (ecx) and 7 (ebx), the highest leaf, and the low half of XCR0.
inline bool enough_processor(unsigned highest, unsigned leaf1_ecx, unsigned leaf7_ebx, unsigned xcr0) {
    constexpr unsigned fma = 1u << 12, half = 1u << 29, xsave = 1u << 27, avx = 1u << 28, avx2 = 1u << 5;
    constexpr unsigned needed = fma | half | xsave | avx;
    return highest >= 7 && (leaf1_ecx & needed) == needed && (xcr0 & 6) == 6 && (leaf7_ebx & avx2) != 0;
}
inline bool processor_supported() {
#if defined(_MSC_VER) && (defined(_M_X64) || defined(_M_IX86))
    int info[4]{};
    __cpuid(info, 0);
    const auto highest = static_cast<unsigned>(info[0]);
    if (highest < 7) return false;
    __cpuid(info, 1);
    const auto ecx = static_cast<unsigned>(info[2]);
    if (!(ecx & (1u << 27))) return false; // xgetbv would fault
    __cpuidex(info, 7, 0);
    return enough_processor(highest, ecx, static_cast<unsigned>(info[1]), static_cast<unsigned>(_xgetbv(0)));
#else
    return false;
#endif
}
}
