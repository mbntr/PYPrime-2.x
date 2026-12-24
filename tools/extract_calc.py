#!/usr/bin/env python3
"""Extract the Cython-generated calc() from the shipped macOS PYPrime.c
into a standalone C file, keeping the generated arithmetic/loop code
byte-for-byte. Only these Python/Windows-only parts are replaced:
  * print_status() GIL block  -> pp_gen_progress callback
  * Python function-exit scaffolding (finally/__pyx_L1_error) -> return
  * two one-line cancel checks at the outer loop headers
Everything else (loop structure, %12 handling, pow switch) is verbatim."""
import re, sys

SRC = "/tmp/pyprime-ref/mac/src/PYPrime.c"
DST = "src/PYPrimeCore/PYPrimeCalcGen.c"

text = open(SRC, encoding="utf-8", errors="replace").read()
start = text.index("static __pyx_t_7PYPrime_ull __pyx_f_7PYPrime_calc(__Pyx_memviewslice __pyx_v_sieve")
# Function ends at the first "  return __pyx_r;\n}" after start.
end_marker = "  return __pyx_r;\n}"
end = text.index(end_marker, start) + len(end_marker)
body = text[start:end]

# --- sanity: only .data accesses, no other Python calls in the core loop ---
assert body.count("__pyx_v_sieve.") == body.count("__pyx_v_sieve.data"), "unexpected sieve access"
assert body.count("__pyx_f_7PYPrime_print_status(__pyx_v_loop") == 1, "expected exactly one print_status call"
assert body.count("__pyx_L4_error") <= 3, "unexpected error-path references"

# --- prologue cleanup ---
body = body.replace("  __Pyx_RefNannyDeclarations\n", "")
body = body.replace("  PyObject *__pyx_t_4 = NULL;\n", "")
body = body.replace('  __Pyx_RefNannySetupContext("calc", 1);\n', "")
body = body.replace("  int __pyx_lineno = 0;\n  const char *__pyx_filename = NULL;\n  int __pyx_clineno = 0;\n", "")
body = body.replace("  #ifdef WITH_THREAD\n  PyGILState_STATE __pyx_gilstate_save;\n  #endif\n", "")

# --- replace the `with gil: print_status(...)` block with a callback ---
pat = re.compile(
    r"        \{\n            #ifdef WITH_THREAD.*?__pyx_L27:;\n            \}\n        \}\n",
    re.S)
body, n = pat.subn(
    "        if (pp_gen_progress) pp_gen_progress(__pyx_v_loop, pp_gen_elapsed_s(), pp_gen_ctx);\n", body, count=1)
assert n == 1, f"print_status block not replaced (n={n})"

# --- replace Python exit scaffolding with a plain return ---
pat2 = re.compile(r"  /\*finally:\*/ \{.*?  __pyx_L0:;.*?  return __pyx_r;\n\}", re.S)
body, n = pat2.subn("  __pyx_L3_return:\n  return __pyx_r;\n}", body, count=1)
assert n == 1, f"exit scaffolding not replaced (n={n})"
assert "__pyx_L4_error" not in body and "__pyx_L1_error" not in body, "error paths remain"
assert "PyGIL" not in body and "PyObject" not in body, "Python remnants remain"

# --- cancel checks at the two outer loop headers (arithmetic untouched) ---
body = body.replace(
    "      __pyx_t_1 = ((__pyx_v_x < __pyx_v_sqrtlimit1) != 0);\n      if (!__pyx_t_1) break;",
    "      __pyx_t_1 = ((__pyx_v_x < __pyx_v_sqrtlimit1) != 0);\n      if (!__pyx_t_1) break;\n      if (pp_gen_cancel && *pp_gen_cancel) return 0;", 1)
body = body.replace(
    "      __pyx_t_1 = ((__pyx_v_x < __pyx_v_sqrtlimit) != 0);\n      if (!__pyx_t_1) break;",
    "      __pyx_t_1 = ((__pyx_v_x < __pyx_v_sqrtlimit) != 0);\n      if (!__pyx_t_1) break;\n      if (pp_gen_cancel && *pp_gen_cancel) return 0;", 1)
assert body.count("if (pp_gen_cancel") == 2, "cancel checks not both inserted"

header = '''/* PYPrimeCalcGen.c — calc() extracted VERBATIM from the Cython-generated
 * PYPrime.c shipped in the original macOS PYPrime build (BenchMate branch),
 * by tools/extract_calc.py. The sieve arithmetic, loop structure and the
 * __Pyx_pow switch are byte-for-byte the original generated code.
 * Only these adaptations were made, all marked in the source:
 *   - print_status() (Windows QPC + Python print) -> pp_gen_progress callback
 *   - Python function-exit scaffolding -> plain return
 *   - two cancel checks at the outer loop headers (no arithmetic change)
 *   - __Pyx_memviewslice shimmed to a struct whose first member is `data`
 *     (the generated calc only ever touches __pyx_v_sieve.data).
 * Do not hand-edit the generated body; re-run the extractor instead. */
#include "PYPrimeCore.h"
#include <math.h>
#include <stdlib.h>
#include <mach/mach_time.h>

typedef unsigned long long __pyx_t_7PYPrime_ull;
typedef struct { void *data; } __Pyx_memviewslice;
#define CYTHON_INLINE inline
#define unlikely(x) __builtin_expect(!!(x), 0)
#define likely(x) __builtin_expect(!!(x), 1)
#define CYTHON_FALLTHROUGH __attribute__((fallthrough))

/* Progress / cancel hooks installed by pp_benchmark before each run. */
static pp_progress_fn pp_gen_progress = NULL;
static void *pp_gen_ctx = NULL;
static volatile int *pp_gen_cancel = NULL;
static double pp_gen_start_s = 0.0;
static double pp_gen_now_s(void) {
    static mach_timebase_info_data_t info = { 0, 0 };
    if (info.denom == 0) { (void)mach_timebase_info(&info); if (info.denom == 0) { info.numer = 1; info.denom = 1000000000; } }
    return (double)mach_absolute_time() * (double)info.numer / (double)info.denom / 1e9;
}
static double pp_gen_elapsed_s(void) { return pp_gen_now_s() - pp_gen_start_s; }

/* __Pyx_pow___pyx_t_7PYPrime_ull — verbatim from the generated PYPrime.c. */
static CYTHON_INLINE __pyx_t_7PYPrime_ull __Pyx_pow___pyx_t_7PYPrime_ull(__pyx_t_7PYPrime_ull b, __pyx_t_7PYPrime_ull e) {
    __pyx_t_7PYPrime_ull t = b;
    switch (e) {
        case 3: t *= b; CYTHON_FALLTHROUGH;
        case 2: t *= b; CYTHON_FALLTHROUGH;
        case 1: return t;
        case 0: return 1;
    }
    t = 1;
    while (likely(e)) { t *= (b * (e & 1)) | ((~e) & 1); b *= b; e >>= 1; }
    return t;
}

'''

wrapper = '''
/* ---- pp_benchmark wrapper (original benchmate scoring, macOS timer) ---- */
const pp_size_t pp_sizes[] = {
    { "1M",     1000000ULL,     999983ULL },
    { "2M",     2000000ULL,     1999993ULL },
    { "4M",     4000000ULL,     3999971ULL },
    { "8M",     8000000ULL,     7999993ULL },
    { "16M",    20000000ULL,    19999999ULL },
    { "32M",    32000000ULL,    31999939ULL },
    { "64M",    64000000ULL,    63999979ULL },
    { "128M",   128000000ULL,   127999981ULL },
    { "256M",   256000000ULL,   255999983ULL },
    { "512M",   512000000ULL,   511999979ULL },
    { "1B",     1024000000ULL,  1023999989ULL },
    { "2B",     2048000000ULL,  2047999957ULL },
    { "4B",     4096000000ULL,  4095999983ULL },
    { "8B",     8192000000ULL,  8191999993ULL },
    { "16B",    16384000000ULL, 16383999977ULL },
    { "32B",    32768000000ULL, 32767999997ULL },
};
const size_t pp_size_count = sizeof(pp_sizes) / sizeof(pp_sizes[0]);

size_t pp_sieve_bytes(pp_ull limit) { return (size_t)(limit / 8) + 1; }

int pp_benchmark(pp_ull limit, pp_ull expected, volatile int *cancel,
                 pp_progress_fn progress, void *progress_ctx, pp_result_t *out) {
    if (!out || limit == 0) return 1;
    out->result = 0; out->valid = 0; out->seconds = 0.0;
    const size_t sieve_len = pp_sieve_bytes(limit);
    out->bytes = sieve_len;
    /* calloc, as cvarray: the shipped build reused unzeroed memory and
     * returned INVALID from the second run in a process. */
    unsigned char *sieve = (unsigned char *)calloc(sieve_len, 1);
    if (!sieve) return 1;
    __Pyx_memviewslice view; view.data = sieve;
    pp_gen_progress = progress; pp_gen_ctx = progress_ctx; pp_gen_cancel = cancel;
    pp_gen_start_s = pp_gen_now_s();
    const pp_ull resultx = __pyx_f_7PYPrime_calc(view, limit, (pp_ull)sqrt((double)limit), 0);
    const double seconds = pp_gen_now_s() - pp_gen_start_s;
    pp_gen_progress = NULL; pp_gen_ctx = NULL; pp_gen_cancel = NULL;
    if ((cancel && *cancel) || resultx == 0) { free(sieve); return -1; }
    const unsigned char top = sieve[resultx];
    const pp_ull result = (pp_ull)(31 - __builtin_clz((unsigned)top)) + resultx * 8;
    free(sieve);
    out->result = result;
    out->valid = (result == expected);
    out->seconds = llround(seconds * 1000.0) / 1000.0;
    return 0;
}
'''

open(DST, "w", encoding="utf-8").write(header + body + wrapper + "\n")
print("wrote", DST, len(body.splitlines()), "generated lines")
