#include "PYPrimeCore.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
static volatile int g_cancel = 0;
static void *watchdog(void *arg) { sleep((unsigned)atoi((char *)arg)); g_cancel = 1; return NULL; }
static void prog(int step, double el, void *ctx) { printf("  progress step=%d elapsed=%.3f\n", step, el); fflush(stdout); }
int main(int argc, char **argv) {
    const char *want = argc > 1 ? argv[1] : "2B";
    int cancel_after = argc > 2 ? atoi(argv[2]) : 0; /* seconds, 0 = never */
    const pp_size_t *s = NULL;
    for (size_t i = 0; i < pp_size_count; i++) if (!strcmp(pp_sizes[i].label, want)) s = &pp_sizes[i];
    if (!s) return 2;
    if (cancel_after > 0) { char buf[16]; snprintf(buf, sizeof buf, "%d", cancel_after); pthread_t th; pthread_create(&th, NULL, watchdog, buf); }
    pp_result_t out;
    int rc = pp_benchmark(s->limit, s->expected, cancel_after ? &g_cancel : NULL, prog, NULL, &out);
    printf("rc=%d %s prime=%llu time=%.3f\n", rc, rc == 0 ? (out.valid ? "VALID" : "INVALID") : "?", (unsigned long long)out.result, out.seconds);
    return rc == 0 ? 0 : 1;
}
