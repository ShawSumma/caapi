module base.clock;

import core.atomic : atomicLoad, cas;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;

enum double NANOSECONDS_PER_SECOND = 1e9;
enum double NANOSECONDS_PER_MILLISECOND = 1e6;
enum double MILLISECONDS_PER_SECOND = 1e3;
enum uint SMOOTHED_FRAMES = 8;

version (WebAssembly) {
    extern (C) double web_now() nothrow @nogc;
    extern (C) double web_wall() nothrow @nogc;

    double wallSeconds() {
        return web_wall() / MILLISECONDS_PER_SECOND;
    }

    double nowSeconds() {
        return web_now() / MILLISECONDS_PER_SECOND;
    }

    double nowMilliseconds() {
        return web_now();
    }

    double threadCpuMilliseconds() {
        return web_now();
    }
} else version (Windows) {
    import core.stdc.time : time;
    import core.sys.windows.winbase : FILETIME, GetCurrentThread, GetThreadTimes, QueryPerformanceCounter, QueryPerformanceFrequency;
    import core.sys.windows.winnt : LARGE_INTEGER;

    enum double FILETIME_TICKS_PER_MILLISECOND = 1e4;
    enum uint WORD_BITS = 32;

    double wallSeconds() {
        return cast(double) time(null);
    }

    double nowSeconds() {
        LARGE_INTEGER count;
        LARGE_INTEGER frequency;
        QueryPerformanceCounter(&count);
        QueryPerformanceFrequency(&frequency);
        return cast(double) count.QuadPart / frequency.QuadPart;
    }

    double nowMilliseconds() {
        return nowSeconds() * MILLISECONDS_PER_SECOND;
    }

    double ticksOf(FILETIME used) {
        return cast(double)(cast(ulong) used.dwHighDateTime << WORD_BITS | used.dwLowDateTime);
    }

    double threadCpuMilliseconds() {
        FILETIME created;
        FILETIME exited;
        FILETIME kernel;
        FILETIME user;
        GetThreadTimes(GetCurrentThread(), &created, &exited, &kernel, &user);
        return (ticksOf(kernel) + ticksOf(user)) / FILETIME_TICKS_PER_MILLISECOND;
    }
} else {
    version (OSX) {
        import core.sys.posix.time : timespec;

        enum int CLOCK_MONOTONIC = 6;
        enum int CLOCK_THREAD_CPUTIME_ID = 16;

        extern (C) int clock_gettime(int clock, timespec* time) nothrow @nogc;
    } else {
        import core.sys.posix.time : CLOCK_MONOTONIC, CLOCK_THREAD_CPUTIME_ID, clock_gettime, timespec;
    }
    import core.stdc.time : time;

    double wallSeconds() {
        return cast(double) time(null);
    }

    double nowSeconds() {
        timespec now;
        clock_gettime(CLOCK_MONOTONIC, &now);
        return now.tv_sec + now.tv_nsec / NANOSECONDS_PER_SECOND;
    }

    double nowMilliseconds() {
        timespec now;
        clock_gettime(CLOCK_MONOTONIC, &now);
        return now.tv_sec * MILLISECONDS_PER_SECOND + now.tv_nsec / NANOSECONDS_PER_MILLISECOND;
    }

    double threadCpuMilliseconds() {
        timespec used;
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &used);
        return used.tv_sec * MILLISECONDS_PER_SECOND + used.tv_nsec / NANOSECONDS_PER_MILLISECOND;
    }
}

struct Deadline {
    Maybe!double milliseconds;
    shared(uint)* checksLeft;

    static Deadline at(double chosen) {
        return Deadline(Maybe!double.of(chosen));
    }

    static Deadline counted(uint* left) {
        return Deadline(Maybe!double.init, cast(shared(uint)*) left);
    }

    bool isBounded() const {
        return milliseconds.exists || checksLeft !is null;
    }

    Allowance allowanceOf(double planned, size_t counted) const {
        if (checksLeft !is null) {
            return Allowance(planned, Maybe!size_t.of(counted));
        } else {
            return Allowance(planned);
        }
    }

    bool isOverdue(double now) const {
        return milliseconds.exists && now >= milliseconds.value;
    }

    bool hasPassed(double now) {
        if (checksLeft !is null) {
            uint left = atomicLoad(*checksLeft);
            while (left > 0 && !cas(checksLeft, left, left - 1)) {
                left = atomicLoad(*checksLeft);
            }
            return left == 0;
        } else {
            return milliseconds.exists && now >= milliseconds.value;
        }
    }
}

enum size_t COUNTED_PAINT_TASKS = 256;

struct Allowance {
    double milliseconds = 0;
    Maybe!size_t tasks;
}

struct PhaseTimes {
    double totalMs = 0;
    double worstMs = 0;
    double lastMs = 0;
    uint count;

    void add(double ms) {
        totalMs += ms;
        lastMs = ms;
        count += 1;
        worstMs = higherOf(ms, worstMs);
    }

    double averageMs() const {
        if (count > 0) {
            return totalMs / count;
        } else {
            return 0;
        }
    }
}

struct FrameClock {
    double[SMOOTHED_FRAMES] intervals = 0;
    double last = 0;
    double worst = 0;
    uint count;

    static FrameClock startingAt(double now) {
        FrameClock clock;
        clock.last = now;
        return clock;
    }

    double tick(double now, double most) {
        double interval = now - last;
        last = now;
        worst = higherOf(lowerOf(interval, most), worst);
        if (!(interval > most)) {
            intervals[count % SMOOTHED_FRAMES] = interval;
            count += 1;
        }
        uint used = lowerOf(count, SMOOTHED_FRAMES);
        if (used == 0) {
            return most;
        } else {
            double total = 0;
            foreach (recent; intervals[0 .. used]) {
                total += recent;
            }
            return total / used;
        }
    }
}
