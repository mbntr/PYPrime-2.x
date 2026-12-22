/* PYPrimeCalcGen.c — calc() extracted VERBATIM from the Cython-generated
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

static __pyx_t_7PYPrime_ull __pyx_f_7PYPrime_calc(__Pyx_memviewslice __pyx_v_sieve, __pyx_t_7PYPrime_ull __pyx_v_limit, __pyx_t_7PYPrime_ull __pyx_v_sqrtlimit, __pyx_t_7PYPrime_ull __pyx_v_start_time) {
  __pyx_t_7PYPrime_ull __pyx_v_limit1;
  __pyx_t_7PYPrime_ull __pyx_v_sqrtlimit1;
  __pyx_t_7PYPrime_ull __pyx_v_loopstep;
  __pyx_t_7PYPrime_ull __pyx_v_nextstep;
  __pyx_t_7PYPrime_ull __pyx_v_x;
  __pyx_t_7PYPrime_ull __pyx_v_x2;
  __pyx_t_7PYPrime_ull __pyx_v_x2b3;
  __pyx_t_7PYPrime_ull __pyx_v_x2b4;
  __pyx_t_7PYPrime_ull __pyx_v_y;
  __pyx_t_7PYPrime_ull __pyx_v_y2;
  __pyx_t_7PYPrime_ull __pyx_v_n;
  __pyx_t_7PYPrime_ull __pyx_v_m;
  __pyx_t_7PYPrime_ull __pyx_v_o;
  __pyx_t_7PYPrime_ull __pyx_v_nd;
  __pyx_t_7PYPrime_ull __pyx_v_md;
  int __pyx_v_loop;
  __pyx_t_7PYPrime_ull __pyx_r;
  int __pyx_t_1;
  int __pyx_t_2;
  __pyx_t_7PYPrime_ull __pyx_t_3;

  /* "PYPrime.pyx":89
 * 
 * cdef ull calc(unsigned char [::1] sieve, ull limit, ull sqrtlimit, ull start_time) nogil:
 *     cdef ull limit1, sqrtlimit1, loopstep, nextstep, x, x2, x2b3, x2b4, y, y2, n, m, o, nd, md             # <<<<<<<<<<<<<<
 *     cdef int loop = 0
 * 
 */
  /*try:*/ {

    /* "PYPrime.pyx":90
 * cdef ull calc(unsigned char [::1] sieve, ull limit, ull sqrtlimit, ull start_time) nogil:
 *     cdef ull limit1, sqrtlimit1, loopstep, nextstep, x, x2, x2b3, x2b4, y, y2, n, m, o, nd, md
 *     cdef int loop = 0             # <<<<<<<<<<<<<<
 * 
 *     # Calculation
 */
    __pyx_v_loop = 0;

    /* "PYPrime.pyx":93
 * 
 *     # Calculation
 *     limit1 = limit + 1             # <<<<<<<<<<<<<<
 *     sqrtlimit1 = sqrtlimit + 1
 * 
 */
    __pyx_v_limit1 = (__pyx_v_limit + 1);

    /* "PYPrime.pyx":94
 *     # Calculation
 *     limit1 = limit + 1
 *     sqrtlimit1 = sqrtlimit + 1             # <<<<<<<<<<<<<<
 * 
 *     loopstep = sqrtlimit / 10
 */
    __pyx_v_sqrtlimit1 = (__pyx_v_sqrtlimit + 1);

    /* "PYPrime.pyx":96
 *     sqrtlimit1 = sqrtlimit + 1
 * 
 *     loopstep = sqrtlimit / 10             # <<<<<<<<<<<<<<
 *     nextstep = loopstep
 * 
 */
    __pyx_v_loopstep = (__pyx_v_sqrtlimit / 10);

    /* "PYPrime.pyx":97
 * 
 *     loopstep = sqrtlimit / 10
 *     nextstep = loopstep             # <<<<<<<<<<<<<<
 * 
 *     # for x in range(1, sqrtlimit + 1):
 */
    __pyx_v_nextstep = __pyx_v_loopstep;

    /* "PYPrime.pyx":100
 * 
 *     # for x in range(1, sqrtlimit + 1):
 *     x = 1             # <<<<<<<<<<<<<<
 *     while x < sqrtlimit1:
 *         x2 = x ** 2
 */
    __pyx_v_x = 1;

    /* "PYPrime.pyx":101
 *     # for x in range(1, sqrtlimit + 1):
 *     x = 1
 *     while x < sqrtlimit1:             # <<<<<<<<<<<<<<
 *         x2 = x ** 2
 *         x2b3 = x2 * 3
 */
    while (1) {
      __pyx_t_1 = ((__pyx_v_x < __pyx_v_sqrtlimit1) != 0);
      if (!__pyx_t_1) break;
      if (pp_gen_cancel && *pp_gen_cancel) return 0;

      /* "PYPrime.pyx":102
 *     x = 1
 *     while x < sqrtlimit1:
 *         x2 = x ** 2             # <<<<<<<<<<<<<<
 *         x2b3 = x2 * 3
 *         x2b4 = x2b3 + x2
 */
      __pyx_v_x2 = __Pyx_pow___pyx_t_7PYPrime_ull(__pyx_v_x, 2);

      /* "PYPrime.pyx":103
 *     while x < sqrtlimit1:
 *         x2 = x ** 2
 *         x2b3 = x2 * 3             # <<<<<<<<<<<<<<
 *         x2b4 = x2b3 + x2
 * 
 */
      __pyx_v_x2b3 = (__pyx_v_x2 * 3);

      /* "PYPrime.pyx":104
 *         x2 = x ** 2
 *         x2b3 = x2 * 3
 *         x2b4 = x2b3 + x2             # <<<<<<<<<<<<<<
 * 
 *         # for y in range(1, sqrtlimit + 1):
 */
      __pyx_v_x2b4 = (__pyx_v_x2b3 + __pyx_v_x2);

      /* "PYPrime.pyx":107
 * 
 *         # for y in range(1, sqrtlimit + 1):
 *         y = 1             # <<<<<<<<<<<<<<
 *         while y < sqrtlimit1:
 *             y2 = y ** 2
 */
      __pyx_v_y = 1;

      /* "PYPrime.pyx":108
 *         # for y in range(1, sqrtlimit + 1):
 *         y = 1
 *         while y < sqrtlimit1:             # <<<<<<<<<<<<<<
 *             y2 = y ** 2
 * 
 */
      while (1) {
        __pyx_t_1 = ((__pyx_v_y < __pyx_v_sqrtlimit1) != 0);
        if (!__pyx_t_1) break;

        /* "PYPrime.pyx":109
 *         y = 1
 *         while y < sqrtlimit1:
 *             y2 = y ** 2             # <<<<<<<<<<<<<<
 * 
 *             n = x2b4 + y2
 */
        __pyx_v_y2 = __Pyx_pow___pyx_t_7PYPrime_ull(__pyx_v_y, 2);

        /* "PYPrime.pyx":111
 *             y2 = y ** 2
 * 
 *             n = x2b4 + y2             # <<<<<<<<<<<<<<
 *             nd = n % 12
 * 
 */
        __pyx_v_n = (__pyx_v_x2b4 + __pyx_v_y2);

        /* "PYPrime.pyx":112
 * 
 *             n = x2b4 + y2
 *             nd = n % 12             # <<<<<<<<<<<<<<
 * 
 *             if n <= limit and (nd == 1 or nd == 5):
 */
        __pyx_v_nd = (__pyx_v_n % 12);

        /* "PYPrime.pyx":114
 *             nd = n % 12
 * 
 *             if n <= limit and (nd == 1 or nd == 5):             # <<<<<<<<<<<<<<
 *                 sieve[n / 8] ^= 1 << (n % 8)
 * 
 */
        __pyx_t_2 = ((__pyx_v_n <= __pyx_v_limit) != 0);
        if (__pyx_t_2) {
        } else {
          __pyx_t_1 = __pyx_t_2;
          goto __pyx_L11_bool_binop_done;
        }
        switch (__pyx_v_nd) {
          case 1:
          case 5:
          __pyx_t_2 = 1;
          break;
          default:
          __pyx_t_2 = 0;
          break;
        }
        __pyx_t_1 = __pyx_t_2;
        __pyx_L11_bool_binop_done:;
        if (__pyx_t_1) {

          /* "PYPrime.pyx":115
 * 
 *             if n <= limit and (nd == 1 or nd == 5):
 *                 sieve[n / 8] ^= 1 << (n % 8)             # <<<<<<<<<<<<<<
 * 
 *             m = x2b3 + y2
 */
          __pyx_t_3 = (__pyx_v_n / 8);
          *((unsigned char *) ( /* dim=0 */ ((char *) (((unsigned char *) __pyx_v_sieve.data) + __pyx_t_3)) )) ^= (1 << (__pyx_v_n % 8));

          /* "PYPrime.pyx":114
 *             nd = n % 12
 * 
 *             if n <= limit and (nd == 1 or nd == 5):             # <<<<<<<<<<<<<<
 *                 sieve[n / 8] ^= 1 << (n % 8)
 * 
 */
        }

        /* "PYPrime.pyx":117
 *                 sieve[n / 8] ^= 1 << (n % 8)
 * 
 *             m = x2b3 + y2             # <<<<<<<<<<<<<<
 *             md = m % 12
 * 
 */
        __pyx_v_m = (__pyx_v_x2b3 + __pyx_v_y2);

        /* "PYPrime.pyx":118
 * 
 *             m = x2b3 + y2
 *             md = m % 12             # <<<<<<<<<<<<<<
 * 
 *             if m <= limit and md == 7:
 */
        __pyx_v_md = (__pyx_v_m % 12);

        /* "PYPrime.pyx":120
 *             md = m % 12
 * 
 *             if m <= limit and md == 7:             # <<<<<<<<<<<<<<
 *                 sieve[m / 8] ^= 1 << (m % 8)
 * 
 */
        __pyx_t_2 = ((__pyx_v_m <= __pyx_v_limit) != 0);
        if (__pyx_t_2) {
        } else {
          __pyx_t_1 = __pyx_t_2;
          goto __pyx_L14_bool_binop_done;
        }
        __pyx_t_2 = ((__pyx_v_md == 7) != 0);
        __pyx_t_1 = __pyx_t_2;
        __pyx_L14_bool_binop_done:;
        if (__pyx_t_1) {

          /* "PYPrime.pyx":121
 * 
 *             if m <= limit and md == 7:
 *                 sieve[m / 8] ^= 1 << (m % 8)             # <<<<<<<<<<<<<<
 * 
 *             o = x2b3 - y2
 */
          __pyx_t_3 = (__pyx_v_m / 8);
          *((unsigned char *) ( /* dim=0 */ ((char *) (((unsigned char *) __pyx_v_sieve.data) + __pyx_t_3)) )) ^= (1 << (__pyx_v_m % 8));

          /* "PYPrime.pyx":120
 *             md = m % 12
 * 
 *             if m <= limit and md == 7:             # <<<<<<<<<<<<<<
 *                 sieve[m / 8] ^= 1 << (m % 8)
 * 
 */
        }

        /* "PYPrime.pyx":123
 *                 sieve[m / 8] ^= 1 << (m % 8)
 * 
 *             o = x2b3 - y2             # <<<<<<<<<<<<<<
 * 
 *             if x > y and o <= limit and o % 12 == 11:
 */
        __pyx_v_o = (__pyx_v_x2b3 - __pyx_v_y2);

        /* "PYPrime.pyx":125
 *             o = x2b3 - y2
 * 
 *             if x > y and o <= limit and o % 12 == 11:             # <<<<<<<<<<<<<<
 *                 sieve[o / 8] ^= 1 << (o % 8)
 * 
 */
        __pyx_t_2 = ((__pyx_v_x > __pyx_v_y) != 0);
        if (__pyx_t_2) {
        } else {
          __pyx_t_1 = __pyx_t_2;
          goto __pyx_L17_bool_binop_done;
        }
        __pyx_t_2 = ((__pyx_v_o <= __pyx_v_limit) != 0);
        if (__pyx_t_2) {
        } else {
          __pyx_t_1 = __pyx_t_2;
          goto __pyx_L17_bool_binop_done;
        }
        __pyx_t_2 = (((__pyx_v_o % 12) == 11) != 0);
        __pyx_t_1 = __pyx_t_2;
        __pyx_L17_bool_binop_done:;
        if (__pyx_t_1) {

          /* "PYPrime.pyx":126
 * 
 *             if x > y and o <= limit and o % 12 == 11:
 *                 sieve[o / 8] ^= 1 << (o % 8)             # <<<<<<<<<<<<<<
 * 
 *             y += 1
 */
          __pyx_t_3 = (__pyx_v_o / 8);
          *((unsigned char *) ( /* dim=0 */ ((char *) (((unsigned char *) __pyx_v_sieve.data) + __pyx_t_3)) )) ^= (1 << (__pyx_v_o % 8));

          /* "PYPrime.pyx":125
 *             o = x2b3 - y2
 * 
 *             if x > y and o <= limit and o % 12 == 11:             # <<<<<<<<<<<<<<
 *                 sieve[o / 8] ^= 1 << (o % 8)
 * 
 */
        }

        /* "PYPrime.pyx":128
 *                 sieve[o / 8] ^= 1 << (o % 8)
 * 
 *             y += 1             # <<<<<<<<<<<<<<
 * 
 *         if loop < 9 and x > nextstep:
 */
        __pyx_v_y = (__pyx_v_y + 1);
      }

      /* "PYPrime.pyx":130
 *             y += 1
 * 
 *         if loop < 9 and x > nextstep:             # <<<<<<<<<<<<<<
 *             nextstep += loopstep
 *             loop += 1
 */
      __pyx_t_2 = ((__pyx_v_loop < 9) != 0);
      if (__pyx_t_2) {
      } else {
        __pyx_t_1 = __pyx_t_2;
        goto __pyx_L21_bool_binop_done;
      }
      __pyx_t_2 = ((__pyx_v_x > __pyx_v_nextstep) != 0);
      __pyx_t_1 = __pyx_t_2;
      __pyx_L21_bool_binop_done:;
      if (__pyx_t_1) {

        /* "PYPrime.pyx":131
 * 
 *         if loop < 9 and x > nextstep:
 *             nextstep += loopstep             # <<<<<<<<<<<<<<
 *             loop += 1
 * 
 */
        __pyx_v_nextstep = (__pyx_v_nextstep + __pyx_v_loopstep);

        /* "PYPrime.pyx":132
 *         if loop < 9 and x > nextstep:
 *             nextstep += loopstep
 *             loop += 1             # <<<<<<<<<<<<<<
 * 
 *             with gil:
 */
        __pyx_v_loop = (__pyx_v_loop + 1);

        /* "PYPrime.pyx":134
 *             loop += 1
 * 
 *             with gil:             # <<<<<<<<<<<<<<
 *                 print_status(loop, start_time)
 * 
 */
        if (pp_gen_progress) pp_gen_progress(__pyx_v_loop, pp_gen_elapsed_s(), pp_gen_ctx);

        /* "PYPrime.pyx":130
 *             y += 1
 * 
 *         if loop < 9 and x > nextstep:             # <<<<<<<<<<<<<<
 *             nextstep += loopstep
 *             loop += 1
 */
      }

      /* "PYPrime.pyx":137
 *                 print_status(loop, start_time)
 * 
 *         x += 1             # <<<<<<<<<<<<<<
 * 
 *     # for x in range(5, sqrtlimit):
 */
      __pyx_v_x = (__pyx_v_x + 1);
    }

    /* "PYPrime.pyx":140
 * 
 *     # for x in range(5, sqrtlimit):
 *     x = 5             # <<<<<<<<<<<<<<
 *     while x < sqrtlimit:
 *         if sieve[x]:
 */
    __pyx_v_x = 5;

    /* "PYPrime.pyx":141
 *     # for x in range(5, sqrtlimit):
 *     x = 5
 *     while x < sqrtlimit:             # <<<<<<<<<<<<<<
 *         if sieve[x]:
 *             x2 = x ** 2
 */
    while (1) {
      __pyx_t_1 = ((__pyx_v_x < __pyx_v_sqrtlimit) != 0);
      if (!__pyx_t_1) break;
      if (pp_gen_cancel && *pp_gen_cancel) return 0;

      /* "PYPrime.pyx":142
 *     x = 5
 *     while x < sqrtlimit:
 *         if sieve[x]:             # <<<<<<<<<<<<<<
 *             x2 = x ** 2
 * 
 */
      __pyx_t_3 = __pyx_v_x;
      __pyx_t_1 = ((*((unsigned char *) ( /* dim=0 */ ((char *) (((unsigned char *) __pyx_v_sieve.data) + __pyx_t_3)) ))) != 0);
      if (__pyx_t_1) {

        /* "PYPrime.pyx":143
 *     while x < sqrtlimit:
 *         if sieve[x]:
 *             x2 = x ** 2             # <<<<<<<<<<<<<<
 * 
 *             # for y in range(x2, limit + 1, x2):
 */
        __pyx_v_x2 = __Pyx_pow___pyx_t_7PYPrime_ull(__pyx_v_x, 2);

        /* "PYPrime.pyx":146
 * 
 *             # for y in range(x2, limit + 1, x2):
 *             y = x2             # <<<<<<<<<<<<<<
 *             while y < limit1:
 *                 sieve[y / 8] &= ~(1 << (y % 8));
 */
        __pyx_v_y = __pyx_v_x2;

        /* "PYPrime.pyx":147
 *             # for y in range(x2, limit + 1, x2):
 *             y = x2
 *             while y < limit1:             # <<<<<<<<<<<<<<
 *                 sieve[y / 8] &= ~(1 << (y % 8));
 * 
 */
        while (1) {
          __pyx_t_1 = ((__pyx_v_y < __pyx_v_limit1) != 0);
          if (!__pyx_t_1) break;

          /* "PYPrime.pyx":148
 *             y = x2
 *             while y < limit1:
 *                 sieve[y / 8] &= ~(1 << (y % 8));             # <<<<<<<<<<<<<<
 * 
 *                 y += x2
 */
          __pyx_t_3 = (__pyx_v_y / 8);
          *((unsigned char *) ( /* dim=0 */ ((char *) (((unsigned char *) __pyx_v_sieve.data) + __pyx_t_3)) )) &= (~(1 << (__pyx_v_y % 8)));

          /* "PYPrime.pyx":150
 *                 sieve[y / 8] &= ~(1 << (y % 8));
 * 
 *                 y += x2             # <<<<<<<<<<<<<<
 * 
 *         x += 1
 */
          __pyx_v_y = (__pyx_v_y + __pyx_v_x2);
        }

        /* "PYPrime.pyx":142
 *     x = 5
 *     while x < sqrtlimit:
 *         if sieve[x]:             # <<<<<<<<<<<<<<
 *             x2 = x ** 2
 * 
 */
      }

      /* "PYPrime.pyx":152
 *                 y += x2
 * 
 *         x += 1             # <<<<<<<<<<<<<<
 * 
 *     # for p in range(limit, 5, -1):
 */
      __pyx_v_x = (__pyx_v_x + 1);
    }

    /* "PYPrime.pyx":155
 * 
 *     # for p in range(limit, 5, -1):
 *     x = limit // 8             # <<<<<<<<<<<<<<
 *     while x > 0:
 *         if sieve[x] == 0:
 */
    __pyx_v_x = (__pyx_v_limit / 8);

    /* "PYPrime.pyx":156
 *     # for p in range(limit, 5, -1):
 *     x = limit // 8
 *     while x > 0:             # <<<<<<<<<<<<<<
 *         if sieve[x] == 0:
 *             x -= 1
 */
    while (1) {
      __pyx_t_1 = ((__pyx_v_x > 0) != 0);
      if (!__pyx_t_1) break;

      /* "PYPrime.pyx":157
 *     x = limit // 8
 *     while x > 0:
 *         if sieve[x] == 0:             # <<<<<<<<<<<<<<
 *             x -= 1
 *             continue
 */
      __pyx_t_3 = __pyx_v_x;
      __pyx_t_1 = (((*((unsigned char *) ( /* dim=0 */ ((char *) (((unsigned char *) __pyx_v_sieve.data) + __pyx_t_3)) ))) == 0) != 0);
      if (__pyx_t_1) {

        /* "PYPrime.pyx":158
 *     while x > 0:
 *         if sieve[x] == 0:
 *             x -= 1             # <<<<<<<<<<<<<<
 *             continue
 * 
 */
        __pyx_v_x = (__pyx_v_x - 1);

        /* "PYPrime.pyx":159
 *         if sieve[x] == 0:
 *             x -= 1
 *             continue             # <<<<<<<<<<<<<<
 * 
 *         break
 */
        goto __pyx_L33_continue;

        /* "PYPrime.pyx":157
 *     x = limit // 8
 *     while x > 0:
 *         if sieve[x] == 0:             # <<<<<<<<<<<<<<
 *             x -= 1
 *             continue
 */
      }

      /* "PYPrime.pyx":161
 *             continue
 * 
 *         break             # <<<<<<<<<<<<<<
 * 
 *     return x
 */
      goto __pyx_L34_break;
      __pyx_L33_continue:;
    }
    __pyx_L34_break:;

    /* "PYPrime.pyx":163
 *         break
 * 
 *     return x             # <<<<<<<<<<<<<<
 * 
 * cdef benchmark(ull limit):
 */
    __pyx_r = __pyx_v_x;
    goto __pyx_L3_return;
  }

  /* "PYPrime.pyx":89
 * 
 * cdef ull calc(unsigned char [::1] sieve, ull limit, ull sqrtlimit, ull start_time) nogil:
 *     cdef ull limit1, sqrtlimit1, loopstep, nextstep, x, x2, x2b3, x2b4, y, y2, n, m, o, nd, md             # <<<<<<<<<<<<<<
 *     cdef int loop = 0
 * 
 */
  __pyx_L3_return:
  return __pyx_r;
}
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

