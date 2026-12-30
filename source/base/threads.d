module base.threads;

version (WebAssembly) {
    enum bool THREADED = false;
} else {
    enum bool THREADED = true;
}

version (Windows) {
    import core.sys.windows.winbase : CloseHandle, CreateThread, GetSystemInfo, INFINITE, SYSTEM_INFO, WaitForSingleObject;
    import core.sys.windows.windef : HANDLE;

    extern (Windows) nothrow @nogc {
        int WaitOnAddress(shared(void)* address, void* compared, size_t size, uint milliseconds);
        void WakeByAddressAll(shared(void)* address);
        void WakeByAddressSingle(shared(void)* address);
    }

    alias ThreadHandle = HANDLE;

    void waitWhile(ref shared uint word, uint expected) {
        WaitOnAddress(&word, &expected, uint.sizeof, INFINITE);
    }

    void wake(ref shared uint word) {
        WakeByAddressAll(&word);
    }

    void wakeSome(ref shared uint word, uint count) {
        foreach (_; 0 .. count) {
            WakeByAddressSingle(&word);
        }
    }

    long onlineCores() {
        SYSTEM_INFO info;
        GetSystemInfo(&info);
        return info.dwNumberOfProcessors;
    }

    extern (Windows) uint threadMain(alias serve)(void* argument) {
        serve(argument);
        return 0;
    }

    ThreadHandle startThread(alias serve)(void* argument) {
        return CreateThread(null, 0, &threadMain!serve, argument, 0, null);
    }

    void joinThread(ThreadHandle thread) {
        WaitForSingleObject(thread, INFINITE);
        CloseHandle(thread);
    }
}

version (OSX) {
    enum uint OS_SYNC_NONE = 0;

    extern (C) nothrow @nogc {
        int os_sync_wait_on_address(shared(void)* address, ulong value, size_t size, uint flags);
        int os_sync_wake_by_address_all(shared(void)* address, size_t size, uint flags);
    }

    void waitWhile(ref shared uint word, uint expected) {
        os_sync_wait_on_address(&word, expected, uint.sizeof, OS_SYNC_NONE);
    }

    void wake(ref shared uint word) {
        os_sync_wake_by_address_all(&word, uint.sizeof, OS_SYNC_NONE);
    }

    void wakeSome(ref shared uint word, uint count) {
        wake(word);
    }
}

version (linux) {
    import bindings.kernel : CALL_FUTEX, FUTEX_WAIT_HERE, FUTEX_WAKE_HERE, MALLOC_ARENA_LIMIT, mallopt, syscall;

    enum int WAKE_ALL = int.max;

    void waitWhile(ref shared uint word, uint expected) {
        syscall(CALL_FUTEX, &word, FUTEX_WAIT_HERE, expected, null, null, 0);
    }

    void wake(ref shared uint word) {
        syscall(CALL_FUTEX, &word, FUTEX_WAKE_HERE, WAKE_ALL, null, null, 0);
    }

    void wakeSome(ref shared uint word, uint count) {
        syscall(CALL_FUTEX, &word, FUTEX_WAKE_HERE, cast(int) count, null, null, 0);
    }

    void limitMallocArenas(uint most) {
        mallopt(MALLOC_ARENA_LIMIT, cast(int) most);
    }
}

version (Posix) {
    import core.sys.posix.pthread : pthread_create, pthread_join, pthread_t;
    import core.sys.posix.unistd : _SC_NPROCESSORS_ONLN, sysconf;

    alias ThreadHandle = pthread_t;

    long onlineCores() {
        return sysconf(_SC_NPROCESSORS_ONLN);
    }

    extern (C) void* threadMain(alias serve)(void* argument) {
        serve(argument);
        return null;
    }

    ThreadHandle startThread(alias serve)(void* argument) {
        ThreadHandle started;
        pthread_create(&started, null, &threadMain!serve, argument);
        return started;
    }

    void joinThread(ThreadHandle thread) {
        pthread_join(thread, null);
    }
}
