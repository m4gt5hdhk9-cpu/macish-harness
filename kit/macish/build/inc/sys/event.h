/* kqueue stand-in: tail -f / -F is NOT supported in the harness (calls fail). */
#include <stdint.h>
#include <errno.h>
struct kevent { uintptr_t ident; short filter; unsigned short flags; unsigned fflags; intptr_t data; void *udata; };
#define EVFILT_READ (-1)
#define EVFILT_VNODE (-4)
#define EV_ADD 1
#define EV_ENABLE 4
#define EV_CLEAR 0x20
#define EV_DELETE 2
#define NOTE_DELETE 1
#define NOTE_RENAME 0x20
#define EV_SET(kevp, a, b, c, d, e, f) do { (kevp)->ident=(a); (kevp)->filter=(b); (kevp)->flags=(c); (kevp)->fflags=(d); (kevp)->data=(e); (kevp)->udata=(void*)(f);} while(0)
static inline int kqueue(void){ errno = ENOSYS; return -1; }
static inline int kevent(int k, const struct kevent *c, int nc, struct kevent *e, int ne, const struct timespec *t){ errno = ENOSYS; return -1; }
