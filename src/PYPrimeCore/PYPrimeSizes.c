#include "PYPrimeCore.h"

/* Accessor so Swift can read the size table: a bare `extern const pp_size_t
 * pp_sizes[]` does not import into Swift. */
const pp_size_t *pp_sizes_ptr(void) { return pp_sizes; }
