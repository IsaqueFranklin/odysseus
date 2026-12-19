#include "value.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc > 1 && strcmp(argv[1], "--bad-command") == 0) {
        fprintf(stderr, "Unknown argument\n");
        return 2;
    }
    if (argc > 1 && strcmp(argv[1], "--help") == 0) {
        puts("help, not a test run");
        return 0;
    }
    if (VALUE == 3) { for (;;) sleep(1); }
    if (VALUE == 4) { fprintf(stderr, "unexplained failure\n"); return 7; }
    if (VALUE != 1 && VALUE != 5) {
        fprintf(stderr, "tests.c:23: test condition failed: VALUE == 1\n");
        abort();
    }
    puts("no problems found");
    return 0;
}
