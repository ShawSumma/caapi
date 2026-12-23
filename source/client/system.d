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
    import core.stdc.signal : SIGINT, SIGTERM, signal;
    import core.sys.windows.winbase : CreateDirectoryA, FindClose, FindFirstFileA, FindNextFileA, INVALID_HANDLE_VALUE, Sleep, WIN32_FIND_DATAA;
    import core.sys.windows.windef : HANDLE;

    enum double MILLISECONDS = 1000;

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

    void handleStopSignals(Handler)(Handler handler) {
        signal(SIGINT, handler);
        signal(SIGTERM, handler);
    }
} else {
    import core.sys.posix.dirent : DIR, closedir, dirent, opendir, readdir;
    import core.sys.posix.signal : SA_RESETHAND, SIGINT, SIGTERM, sigaction, sigaction_t, sigemptyset;
    import core.sys.posix.sys.stat : mkdir;
    import core.sys.posix.time : nanosleep, timespec;

    enum uint DIRECTORY_MODE = 0x1ED;
    enum double NANOSECONDS = 1e9;
    immutable int[2] STOP_SIGNALS = [SIGINT, SIGTERM];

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

    void handleStopSignals(Handler)(Handler handler) {
        foreach (stop; STOP_SIGNALS) {
            sigaction_t action;
            action.sa_handler = handler;
            sigemptyset(&action.sa_mask);
            action.sa_flags = SA_RESETHAND;
            sigaction(stop, &action, null);
        }
    }
}
