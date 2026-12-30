module client.system;

import core.stdc.stdio : snprintf;
import core.stdc.stdlib : getenv;
import core.stdc.string : strlen;

enum size_t PATTERN_CAPACITY = 4096;
enum string DATA_FOLDER = "caapi";

version (Windows) {
    void dataPathOf(const(char)* folder, char[] into) {
        snprintf(into.ptr, into.length, "%s/%s/%s", getenv("LOCALAPPDATA"), DATA_FOLDER.ptr, folder);
    }
} else version (OSX) {
    void dataPathOf(const(char)* folder, char[] into) {
        snprintf(into.ptr, into.length, "%s/Library/Application Support/%s/%s", getenv("HOME"), DATA_FOLDER.ptr, folder);
    }
} else {
    void dataPathOf(const(char)* folder, char[] into) {
        const(char)* chosen = getenv("XDG_DATA_HOME");
        if (chosen !is null && chosen[0] == '/') {
            snprintf(into.ptr, into.length, "%s/%s/%s", chosen, DATA_FOLDER.ptr, folder);
        } else {
            snprintf(into.ptr, into.length, "%s/.local/share/%s/%s", getenv("HOME"), DATA_FOLDER.ptr, folder);
        }
    }
}

void makeParentDirectories(const(char)* path) {
    char[PATTERN_CAPACITY] prefix = 0;
    size_t index = 0;
    while (path[index] != '\0' && index + 1 < prefix.length) {
        if (path[index] == '/' && index > 0) {
            makeDirectory(prefix.ptr);
        }
        prefix[index] = path[index];
        index += 1;
    }
}

version (Windows) {
    import core.sys.windows.winbase : CloseHandle, CreateDirectoryA, CreateEventA, FindClose, FindFirstFileA, FindNextFileA, GetCurrentProcessId, INVALID_HANDLE_VALUE, MOVEFILE_REPLACE_EXISTING, MoveFileExA, OpenEventA, SetEvent, Sleep, WAIT_OBJECT_0, WIN32_FIND_DATAA, WaitForSingleObject;
    import core.sys.windows.wincon : SetConsoleCtrlHandler;
    import core.sys.windows.windef : HANDLE;
    import core.sys.windows.winnt : EVENT_MODIFY_STATE;

    enum double MILLISECONDS = 1000;
    enum size_t EVENT_NAME_CAPACITY = 64;

    bool replaceFile(const(char)* from, const(char)* to) {
        return MoveFileExA(from, to, MOVEFILE_REPLACE_EXISTING) != 0;
    }

    void makeDirectory(const(char)* path) {
        CreateDirectoryA(path, null);
    }

    void pauseFor(double seconds) {
        Sleep(cast(uint)(seconds * MILLISECONDS));
    }

    void visitFiles(const(char)* directory, scope void delegate(const(char)[] name) visit) {
        char[PATTERN_CAPACITY] pattern = 0;
        snprintf(pattern.ptr, pattern.length, "%s/*", directory);
        WIN32_FIND_DATAA found;
        HANDLE search = FindFirstFileA(pattern.ptr, &found);
        if (search != INVALID_HANDLE_VALUE) {
            int more = 1;
            while (more != 0) {
                visit(found.cFileName.ptr[0 .. strlen(found.cFileName.ptr)]);
                more = FindNextFileA(search, &found);
            }
            FindClose(search);
        }
    }

    void nameStopEvent(char[] into) nothrow {
        snprintf(into.ptr, into.length, "Local\\caapi-stop-%u", GetCurrentProcessId());
    }

    extern (Windows) int askToStop(uint kind) nothrow {
        char[EVENT_NAME_CAPACITY] name = 0;
        nameStopEvent(name[]);
        HANDLE asked = OpenEventA(EVENT_MODIFY_STATE, 0, name.ptr);
        if (asked is null) {
            return 0;
        } else {
            SetEvent(asked);
            CloseHandle(asked);
            return 1;
        }
    }

    struct StopSignals {
        HANDLE asked;

        static StopSignals hold() {
            char[EVENT_NAME_CAPACITY] name = 0;
            nameStopEvent(name[]);
            StopSignals made = StopSignals(CreateEventA(null, 1, 0, name.ptr));
            SetConsoleCtrlHandler(&askToStop, 1);
            return made;
        }

        bool takeStop() {
            return WaitForSingleObject(asked, 0) == WAIT_OBJECT_0;
        }
    }
} else {
    import core.sys.posix.dirent : DIR, closedir, dirent, opendir, readdir;
    import core.stdc.stdio : rename;
    import core.sys.posix.signal : SIGINT, SIGTERM, SIG_BLOCK, SIG_UNBLOCK, pthread_sigmask, sigaddset, sigemptyset, sigismember, sigpending, sigset_t, sigwait;
    import core.sys.posix.sys.stat : mkdir;
    import core.sys.posix.time : nanosleep, timespec;

    enum uint DIRECTORY_MODE = 0x1ED;
    enum double NANOSECONDS = 1e9;
    immutable int[2] STOP_SIGNALS = [SIGINT, SIGTERM];

    bool replaceFile(const(char)* from, const(char)* to) {
        return rename(from, to) == 0;
    }

    void makeDirectory(const(char)* path) {
        mkdir(path, DIRECTORY_MODE);
    }

    void pauseFor(double seconds) {
        long whole = cast(long) seconds;
        timespec pause = timespec(whole, cast(long)((seconds - whole) * NANOSECONDS));
        nanosleep(&pause, null);
    }

    void visitFiles(const(char)* directory, scope void delegate(const(char)[] name) visit) {
        DIR* opened = opendir(directory);
        if (opened !is null) {
            dirent* found = readdir(opened);
            while (found !is null) {
                visit(found.d_name.ptr[0 .. strlen(found.d_name.ptr)]);
                found = readdir(opened);
            }
            closedir(opened);
        }
    }

    struct StopSignals {
        sigset_t held;

        static StopSignals hold() {
            StopSignals made;
            sigemptyset(&made.held);
            foreach (stop; STOP_SIGNALS) {
                sigaddset(&made.held, stop);
            }
            pthread_sigmask(SIG_BLOCK, &made.held, null);
            return made;
        }

        bool takeStop() {
            sigset_t waiting;
            sigpending(&waiting);
            size_t index = 0;
            while (index < STOP_SIGNALS.length && sigismember(&waiting, STOP_SIGNALS[index]) != 1) {
                index += 1;
            }
            if (index < STOP_SIGNALS.length) {
                int taken;
                sigwait(&held, &taken);
                pthread_sigmask(SIG_UNBLOCK, &held, null);
                return true;
            } else {
                return false;
            }
        }
    }
}
