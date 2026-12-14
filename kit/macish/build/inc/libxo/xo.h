/* Minimal stand-in for libxo (text output only), enough for Apple's wc. Field syntax {:name/%7ju/%ju}
 * prints with the first printf format; everything else prints as is. NOT a general libxo. */
#ifndef MACISH_XO_H
#define MACISH_XO_H
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <err.h>
typedef void *xo_handle_t;
#define xo_open_container(n)
#define xo_close_container(n)
#define xo_open_list(n)
#define xo_close_list(n)
#define xo_open_instance(n)
#define xo_close_instance(n)
#define xo_finish() (fflush(stdout), 0)
#define xo_set_flags(...) 0
#define XO_STYLE_TEXT 0
#define xo_set_style(...) 0
#define MNT_LOCAL 0
#define xo_parse_args(argc, argv) (argc)
#define xo_err err
#define xo_warn warn
#define xo_errx errx
#define xo_warnx warnx
#define xo_error(...) fprintf(stderr, __VA_ARGS__)
#define xo_create(...) ((void*)0)
#define xo_create_to_file(...) ((void*)0)
#define xo_destroy(...)
#define xo_set_options(...) 0
#define xo_emit_h(h, ...) macish_xo_emit(__VA_ARGS__)
#define xo_emit(...) macish_xo_emit(__VA_ARGS__)
static inline int macish_xo_emit(const char *fmt, ...) {
  va_list ap; va_start(ap, fmt); const char *p = fmt;
  while (*p) {
    if (p[0] == '{' && p[1] == ':') {
      const char *s1 = strchr(p, '/'); const char *end = strchr(p, '}');
      if (!s1 || !end) break;
      s1++; const char *s2 = strchr(s1, '/'); if (!s2 || s2 > end) s2 = end;
      char f[64]; size_t n = (size_t)(s2 - s1); if (n >= sizeof f) n = sizeof f - 1; memcpy(f, s1, n); f[n] = 0;
      if (f[n-1] == 's') printf(f, va_arg(ap, char *)); else printf(f, va_arg(ap, uintmax_t));
      p = end + 1;
    } else { putchar(*p++); }
  }
  va_end(ap); return 0;
}
#endif
