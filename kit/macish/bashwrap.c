/* bashwrap.c: starts the pinned bash 3.2.57 (Alpine/musl build of GNU bash 3.2.57, from get-bash32-v2.sh)
 * under its own musl loader. Built twice: as "bash" and as "sh" (-DAS_SH adds --posix, like macOS /bin/sh).
 * Any BASH_ENV file (see etc/bashenv) is how OSTYPE/MACHTYPE are made to read like macOS. */
#include <unistd.h>
#include <stdlib.h>
#include <stdio.h>
int main(int argc, char **argv) {
  char *av[argc + 8]; int n = 0;
  av[n++] = "ld-musl-x86_64.so.1";
  av[n++] = "--library-path"; av[n++] = "/opt/macish/b32/root/usr/lib:/opt/macish/b32/root/lib";
  av[n++] = "/opt/macish/b32/root/usr/local/bin/bash";
#ifdef AS_SH
  av[n++] = "--posix";
#endif
  for (int i = 1; i < argc; i++) av[n++] = argv[i];
  av[n] = 0;
  /* bash 3.2 only sets OSTYPE/MACHTYPE/HOSTTYPE itself when they are not in the environment, so this works for -c, scripts and
   * interactive use alike (BASH_ENV is skipped when stdin is a socket, which is how some tools start shells). */
  setenv("OSTYPE", "darwin26", 1); setenv("MACHTYPE", "arm64-apple-darwin26", 1); setenv("HOSTTYPE", "arm64", 1);
  execv("/opt/macish/b32/root/lib/ld-musl-x86_64.so.1", av);
  perror("macish bash wrapper"); return 127;
}
