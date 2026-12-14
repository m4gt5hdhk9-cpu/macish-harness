/* macOS's "C" locale treats every byte 0x00-0xFF as one character, so mbtowc never fails there. glibc's "C" locale
 * is ASCII only and fails on bytes >= 0x80. This wrapper makes Apple's awk behave like macOS in the "C" locale and
 * leaves UTF-8 locales alone. [Inferred: a script run with LC_ALL=C passed on a real macOS runner; the Apple libc source for the C locale was not read.] */
#ifndef MACISH_MB_H
#define MACISH_MB_H
#include <stdlib.h>
#include <string.h>
#include <locale.h>
/* implicit declaration would truncate the pointer fmtcheck returns and crash every printf */
const char *fmtcheck(const char *, const char *);
static inline int macish_mbtowc(wchar_t *pwc, const char *s, size_t n) {
  const char *l = setlocale(LC_CTYPE, NULL);
  if (s != NULL && l != NULL && (strcmp(l, "C") == 0 || strcmp(l, "POSIX") == 0)) {
    if (n < 1) return -1; if (pwc) *pwc = (unsigned char)*s; return *s ? 1 : 0; }
  return mbtowc(pwc, s, n);
}
#define mbtowc macish_mbtowc
#endif
