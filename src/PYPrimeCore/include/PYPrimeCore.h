#ifndef PYPRIME_CORE_H
#define PYPRIME_CORE_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Pure-C port of the Cython calc()/benchmark() from PYPrime.pyx.
 * Arithmetic, loop bounds, bit packing and the second phase are verbatim;
 * only the timer changed (QPC / perf_counter -> mach_absolute_time). */
typedef uint64_t pp_ull;
typedef void (*pp_progress_fn)(int step, double elapsed_s, void *ctx);
typedef struct { const char *label; pp_ull limit; pp_ull expected; } pp_size_t;
extern const pp_size_t pp_sizes[];
extern const size_t pp_size_count;
typedef struct { pp_ull result; int valid; double seconds; size_t bytes; } pp_result_t;
/* Returns 0 (check out->valid), 1 allocation/arg failure, -1 cancelled. */
int pp_benchmark(pp_ull limit, pp_ull expected, volatile int *cancel,
                 pp_progress_fn progress, void *progress_ctx, pp_result_t *out);
size_t pp_sieve_bytes(pp_ull limit);
const pp_size_t *pp_sizes_ptr(void);
#ifdef __cplusplus
}
#endif
#endif
