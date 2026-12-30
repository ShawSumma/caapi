module base.crash;

version (Windows) {
    import core.stdc.stdio : fflush, fprintf, stderr;
    import core.stdc.stdlib : _Exit;
    import core.sys.windows.winbase : SetUnhandledExceptionFilter;
    import core.sys.windows.winnt : EXCEPTION_POINTERS;

    enum int CRASH_STATUS = 128;

    void reportCrashes() {
        SetUnhandledExceptionFilter(&printCrash);
    }

    extern (Windows) int printCrash(EXCEPTION_POINTERS* raised) nothrow @nogc {
        fprintf(stderr, "crashed: exception %08x at %p\n", raised.ExceptionRecord.ExceptionCode, raised.ExceptionRecord.ExceptionAddress);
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
    import core.sys.posix.signal : SA_RESETHAND, SIGBUS, SIGTRAP, sigaction, sigaction_t, sigemptyset;
    import core.sys.posix.unistd : STDERR_FILENO, write;

    enum uint CRASH_FRAMES = 64;
    enum int CRASH_STATUS = 128;
    enum string CRASH_HEADING = "crashed, backtrace:\n";
    immutable int[6] CRASH_SIGNALS = [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE, SIGABRT];

    void reportCrashes() {
        void*[1] warm;
        backtrace(warm.ptr, 1);
        foreach (signal; CRASH_SIGNALS) {
            sigaction_t action;
            action.sa_handler = &printCrash;
            sigemptyset(&action.sa_mask);
            action.sa_flags = SA_RESETHAND;
            sigaction(signal, &action, null);
        }
    }

    extern (C) void printCrash(int signal) nothrow @nogc {
        write(STDERR_FILENO, CRASH_HEADING.ptr, CRASH_HEADING.length);
        void*[CRASH_FRAMES] frames;
        int depth = backtrace(frames.ptr, CRASH_FRAMES);
        backtrace_symbols_fd(frames.ptr, depth, STDERR_FILENO);
        _Exit(CRASH_STATUS + signal);
    }
}
