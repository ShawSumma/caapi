#ifdef __linux__

#undef __SIZEOF_INT128__
#include <linux/futex.h>
#include <malloc.h>
#include <signal.h>
#include <sys/syscall.h>
#include <unistd.h>

enum {
    CALL_FUTEX = SYS_futex,
    CALL_GETTID = SYS_gettid,
    FUTEX_WAIT_HERE = FUTEX_WAIT_PRIVATE,
    FUTEX_WAKE_HERE = FUTEX_WAKE_PRIVATE,
    MALLOC_ARENA_LIMIT = M_ARENA_MAX,
    SIGNAL_ONE_THREAD = SIGEV_THREAD_ID,
};

#endif
