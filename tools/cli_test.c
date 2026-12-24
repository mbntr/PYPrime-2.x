#include "PYPrimeCore.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv) {
    const char *want = argc > 1 ? argv[1] : "2B";
    int runs = argc > 2 ? atoi(argv[2]) : 1;
    const pp_size_t *s = NULL;
    for (size_t i = 0; i < pp_size_count; i++) if (!strcmp(pp_sizes[i].label, want)) s = &pp_sizes[i];
    if (!s) { fprintf(stderr, "unknown size %s\n", want); return 2; }
    printf("PYPrime native core: %s up to %llu, expected %llu, sieve %zu bytes\n",
           s->label, (unsigned long long)s->limit, (unsigned long long)s->expected, pp_sieve_bytes(s->limit));
    for (int r = 0; r < runs; r++) {
        pp_result_t out; int rc = pp_benchmark(s->limit, s->expected, NULL, NULL, NULL, &out);
        if (rc) { printf("run %d: rc=%d\n", r+1, rc); return 1; }
        printf("run %d: %s prime=%llu expected=%llu time=%.3f s\n", r+1, out.valid?"VALID":"INVALID",
               (unsigned long long)out.result, (unsigned long long)s->expected, out.seconds);
    }
    return 0;
}
