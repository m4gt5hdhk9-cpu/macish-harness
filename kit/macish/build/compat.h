/* compat.h: lets Apple's open-source BSD command sources compile on Linux (glibc + libbsd).
 * It ONLY fills in missing declarations. It does not change what a command does, except where a
 * stub is named in stubs.c (those features are NOT faithful: BSD file flags, ACLs, extended
 * attributes, device names, st_gen). */
#ifndef MACISH_COMPAT_H
#define MACISH_COMPAT_H
#define _GNU_SOURCE
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <limits.h>
#include <signal.h>
#include <regex.h>
#include <bsd/bsd.h>
#include <bsd/stdio.h>
#include <bsd/stdlib.h>
#include <bsd/string.h>
#include <bsd/unistd.h>
#include <bsd/sys/cdefs.h>
#ifndef __FBSDID
#define __FBSDID(x)
#endif
#ifndef __dead2
#define __dead2 __attribute__((noreturn))
#endif
#ifndef __printflike
#define __printflike(a,b)
#endif
#ifndef __unused
#define __unused __attribute__((unused))
#endif
#ifndef __unreachable
#define __unreachable() __builtin_unreachable()
#endif
#ifndef REG_BASIC
#define REG_BASIC 0
#endif
#ifndef SIGINFO
#define SIGINFO SIGUSR1
#endif
#define nitems(x) (sizeof(x)/sizeof((x)[0]))
#define st_birthtime st_ctime
#define st_birthtim st_ctim
#define st_birthtimespec st_ctim
#define st_atimespec st_atim
#define st_mtimespec st_mtim
#define st_ctimespec st_ctim
#define st_gen st_nlink
#define st_flags st_mode
#define S_IFWHT 0160000
#define S_ISWHT(m) (((m) & S_IFMT) == S_IFWHT)
#define MAXLOGNAME 33
#define SPECNAMELEN 255
#define MAXPHYS 131072
#define MAXBSIZE 65536
#define MNT_LOCAL 0
#define OFF_MAX LLONG_MAX
#define QUAD_MAX LLONG_MAX
#define MAP_NOCORE 0
#define MAP_NOSYNC 0
#define EXTATTR_NAMESPACE_NAMES {"empty","user","system"}
#define EXTATTR_NAMESPACE_EMPTY 0
/* BSD file flag values: Apple xnu bsd/sys/stat.h, tag xnu-12377.121.6 (macOS 26.5):
 * https://github.com/apple-oss-distributions/xnu/blob/xnu-12377.121.6/bsd/sys/stat.h#L471-L520 */
#define UF_SETTABLE 0x0000ffff
#define UF_NODUMP 0x00000001
#define UF_IMMUTABLE 0x00000002
#define UF_APPEND 0x00000004
#define UF_OPAQUE 0x00000008
#define UF_COMPRESSED 0x00000020
#define UF_TRACKED 0x00000040
#define UF_DATAVAULT 0x00000080
#define UF_HIDDEN 0x00008000
#define SF_SETTABLE 0x3fff0000
#define SF_ARCHIVED 0x00010000
#define SF_IMMUTABLE 0x00020000
#define SF_APPEND 0x00040000
#define SF_RESTRICTED 0x00080000
#define SF_NOUNLINK 0x00100000
#define SF_DATALESS 0x40000000
typedef struct { int dummy; } fhandle_t;
uint32_t macish_flags_num(const char *path);
struct _ftsent; uint32_t macish_flags_fts(const struct _ftsent *);
char *fflagstostr(unsigned long);
int strtofflags(char **, unsigned long *, unsigned long *);
int lchflags(const char *, unsigned long);
int chflags(const char *, unsigned long);
#include <wchar.h>
const char *user_from_uid(uid_t, int);
const char *group_from_gid(gid_t, int);
char *devname(dev_t, mode_t);
char *fdevname_r(int, char *, int);
int fhstat(const void *, void *);
int ishexnumber(int);
wchar_t *fgetwln(FILE *, size_t *);
#include <sys/xattr.h>
#define ENEEDAUTH 81
#define D_MD_ORDER 0
extern _Bool unix2003_compat;
int sysctlbyname(const char *, void *, size_t *, void *, size_t);
#define FTS_COMFOLLOWDIR 0x400
#define XATTR_NOFOLLOW 0x1
#define listxattr(p,b,s,o) macish_listxattr((p),(b),(s),(o))
#define getxattr(p,n,v,s,pos,o) macish_getxattr((p),(n),(v),(s),(pos),(o))
ssize_t macish_listxattr(const char *, char *, size_t, int);
ssize_t macish_getxattr(const char *, const char *, void *, size_t, unsigned, int);
typedef wchar_t __darwin_wchar_t;
#include <locale.h>
#define LC_GLOBAL_LOCALE ((locale_t)-1L)
void __collate_lookup_l(const wchar_t *, int *, int *, int *, locale_t);
#include <ctype.h>
#include <time.h>
#ifndef __used
#define __used __attribute__((used))
#endif
#ifndef __weak_symbol
#define __weak_symbol
#endif
typedef int cap_rights_t;
#define cap_rights_init(...) 0
#define cap_rights_limit(...) 0
#define cap_rights_set(...) 0
#define cap_enter() 0
#define caph_limit_stdio() 0
#define caph_limit_stdin() 0
#define caph_limit_stdout() 0
#define caph_limit_stderr() 0
#define caph_enter() 0
#define caph_rights_limit(...) 0
#define caph_cache_catpages()
#define CAP_READ 0
#define CAP_WRITE 0
#define CAP_FSTAT 0
#define CAP_SEEK 0
#define CAP_FCNTL 0
#define CAP_MMAP_R 0
#define CAP_IOCTL 0
#define CAP_EVENT 0
#define CAP_FSYNC 0
#define CAP_LOOKUP 0
#define CAP_FTRUNCATE 0
#define CAP_FLOCK 0
#define CAPH_IGNORE_EBADF 0
#endif
