module base.crash;

version (Windows) {
    import core.atomic : atomicLoad, atomicStore;
    import core.stdc.stdio : fflush, fprintf, stderr;
    import core.stdc.stdlib : _Exit;
    import core.sys.windows.winbase : CreateThread, SetUnhandledExceptionFilter, Sleep;
    import core.sys.windows.winnt : EXCEPTION_POINTERS;
    import base.clock : MILLISECONDS_PER_SECOND, nowSeconds;

    enum int CRASH_STATUS = 128;
    enum uint WATCH_MILLISECONDS = 250;

    shared double hangDeadline = double.infinity;
    __gshared void* watcher;

    void reportCrashes() {
        SetUnhandledExceptionFilter(&printCrash);
    }

    void reportHangAfter(uint seconds) {
        atomicStore(hangDeadline, nowSeconds() + seconds);
        if (watcher is null) {
            watcher = CreateThread(null, 0, &watchForHang, null, 0, null);
        }
    }

    extern (Windows) int printCrash(EXCEPTION_POINTERS* raised) nothrow @nogc {
        fprintf(stderr, "crashed: exception %08x at %p\n", raised.ExceptionRecord.ExceptionCode, raised.ExceptionRecord.ExceptionAddress);
        fflush(stderr);
        _Exit(CRASH_STATUS);
        return 0;
    }

    extern (Windows) uint watchForHang(void* argument) {
        while (nowSeconds() < atomicLoad(hangDeadline)) {
            Sleep(WATCH_MILLISECONDS);
        }
        fprintf(stderr, "hung past its time limit\n");
        fflush(stderr);
        _Exit(CRASH_STATUS);
        return 0;
    }
} else {
    import core.stdc.signal : SIGABRT, SIGFPE, SIGILL, SIGSEGV;
    import core.stdc.stdlib : _Exit;
    version (OSX) {
        import core.sys.darwin.execinfo : backtrace, backtrace_symbols_fd;
    } else {
        import core.sys.linux.execinfo : backtrace, backtrace_symbols_fd;
    }
    import core.sys.posix.signal : SA_RESETHAND, SIGALRM, SIGBUS, SIGTRAP, sigaction, sigaction_t, sigemptyset;
    import core.sys.posix.unistd : STDERR_FILENO, alarm, write;

    enum uint CRASH_FRAMES = 64;
    enum int CRASH_STATUS = 128;
    immutable int[6] CRASH_SIGNALS = [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE, SIGABRT];

    void reportCrashes() {
        void*[1] warm;
        backtrace(warm.ptr, 1);
        foreach (signal; CRASH_SIGNALS) {
            reportOn(signal);
        }
    }

    void reportHangAfter(uint seconds) {
        reportOn(SIGALRM);
        alarm(seconds);
    }

    void reportOn(int signal) {
        sigaction_t action;
        action.sa_handler = &printCrash;
        sigemptyset(&action.sa_mask);
        action.sa_flags = SA_RESETHAND;
        sigaction(signal, &action, null);
    }

    extern (C) void printCrash(int signal) nothrow @nogc {
        string heading = "crashed, backtrace:\n";
        if (signal == SIGALRM) {
            heading = "hung past its time limit, backtrace:\n";
        }
        write(STDERR_FILENO, heading.ptr, heading.length);
        void*[CRASH_FRAMES] frames;
        int depth = backtrace(frames.ptr, CRASH_FRAMES);
        backtrace_symbols_fd(frames.ptr, depth, STDERR_FILENO);
        _Exit(CRASH_STATUS + signal);
    }
}
