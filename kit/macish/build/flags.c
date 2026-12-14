/* macish_flags_num: Linux has no BSD file flags (st_flags). The harness keeps them in the extended
 * attribute user.macish.flags (decimal or 0x-hex number). A file with no such attribute has flags 0.
 * Real macOS: flags come from the filesystem; "dataless" (SF_DATALESS) cannot be set from user space
 * there (chflags(2)), so this stand-in is how the harness simulates cloud-only files. */
#include <stdint.h>
#include <stdlib.h>
#include <sys/xattr.h>
uint32_t macish_flags_num(const char *path) {
  char b[32]; ssize_t n = lgetxattr(path, "user.macish.flags", b, sizeof b - 1);
  if (n <= 0) return 0;
  b[n] = 0; return (uint32_t)strtoul(b, NULL, 0);
}

/* Apple's listxattr/getxattr have extra arguments; these map them onto Linux. Names of the harness's own
 * attribute (user.macish.*) are hidden, so a "flagged" file does not look like it has extended attributes. */
#include <string.h>
#include <stdio.h>
ssize_t macish_listxattr(const char *p, char *b, size_t s, int o) {
  char tmp[65536]; ssize_t n = llistxattr(p, tmp, sizeof tmp); if (n <= 0) return n;
  size_t out = 0; for (char *q = tmp; q < tmp + n; q += strlen(q) + 1) {
    if (strncmp(q, "user.macish.", 12) == 0 || strncmp(q, "user.filename", 13) == 0) continue;
    size_t l = strlen(q) + 1; if (b) { if (out + l > s) return -1; memcpy(b + out, q, l); } out += l; }
  return (ssize_t)out;
}
ssize_t macish_getxattr(const char *p, const char *n, void *v, size_t s, unsigned pos, int o) { return lgetxattr(p, n, v, s); }
/* For ls: an fts entry's path. Children listed by fts_children() carry the parent's path in fts_path,
 * so build parent/name for them; root entries (level 0) use fts_path as is. */
#include <fts.h>
uint32_t macish_flags_fts(const FTSENT *p) {
  char buf[4096];
  if (p->fts_level == 0 || p->fts_parent == NULL || p->fts_parent->fts_level < 0) return macish_flags_num(p->fts_accpath);
  snprintf(buf, sizeof buf, "%s/%s", p->fts_parent->fts_path, p->fts_name);
  return macish_flags_num(buf);
}
