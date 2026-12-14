/* stubs.c: Linux has no BSD file flags, extended-attribute API, device names or file handles.
 * Each stub fails or returns empty. Anything that depends on them is NOT faithful (see report). */
#include <sys/types.h>
#include <errno.h>
#include <stddef.h>
#include <string.h>
#include <ctype.h>
ssize_t extattr_get_file(const char*p,int n,const char*a,void*d,size_t s){errno=ENOTSUP;return -1;}
ssize_t extattr_get_link(const char*p,int n,const char*a,void*d,size_t s){errno=ENOTSUP;return -1;}
ssize_t extattr_list_file(const char*p,int n,void*d,size_t s){errno=ENOTSUP;return -1;}
ssize_t extattr_list_link(const char*p,int n,void*d,size_t s){errno=ENOTSUP;return -1;}
char *devname(dev_t d, mode_t t){ return (char*)"?"; }
char *fdevname_r(int fd,char*b,int n){return 0;}
int fhstat(const void*a, void*b){ return -1; }
int ishexnumber(int c){ return isxdigit(c); }
/* chflags: stores the flags in the user.macish.flags attribute (the same place ls/stat read). Like macOS, the
 * read-only "dataless" flag cannot be set from user space [Doc: chflags(2), SF_DATALESS]. */
#include <sys/xattr.h>
#include <stdio.h>
int chflags(const char *p, unsigned long f){
  if (f & 0x40000000) { errno = EPERM; return -1; }
  char b[24]; snprintf(b, sizeof b, "0x%lx", f);
  return lsetxattr(p, "user.macish.flags", b, strlen(b), 0);
}
int lchflags(const char *p, unsigned long f){ return chflags(p, f); }
#include <wchar.h>
#include <locale.h>
/* Apple libc private collate lookup: stub = code point as primary weight; only matters for [=x=] / [.x.] classes */
void __collate_lookup_l(const wchar_t *c, int *len, int *prim, int *sec, locale_t l){ *prim = (int)c[0]; *sec = 0; }
int sysctlbyname(const char *n, void *o, size_t *l, void *nw, size_t nl){ errno = ENOENT; return -1; }
