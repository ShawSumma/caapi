module client.sampler;

enum Profiling : ubyte {
    off,
    on,
}

version (Windows) {
    import core.stdc.stdio : FILE, fprintf;

    struct Sampler {
        void start() {
        }

        void report(FILE* output, const(char)* title) {
            fprintf(output, "profile %s: there is no profiler on Windows\n", title);
        }

        void release() {
        }
    }
}

version (Posix):

import core.atomic : atomicLoad, atomicOp, atomicStore;
import core.stdc.stdio : FILE, fprintf, snprintf;
import core.stdc.stdlib : calloc, free;
import core.sys.posix.pthread : pthread_equal, pthread_self, pthread_t;
import core.sys.posix.signal : SA_RESTART, SIGPROF, sigaction, sigaction_t, sigemptyset;
import core.sys.posix.sys.time : itimerval, setitimer, timeval;
import base.array : Array;
import base.bits : Bits;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap;
import base.maybe : Maybe;
import base.numbers : lowerOf;

enum uint SAMPLE_FRAMES = 48;
enum uint SAMPLE_CAPACITY = 1 << 18;
enum uint SIGNAL_FRAMES = 2;
enum int SAMPLE_MICROSECONDS = 4000;
enum uint LISTED_FUNCTIONS = 60;
enum uint LISTED_CALLEES = 30;
enum uint LISTED_CALLERS = 4;
enum double SHARED_FRAME_PERCENT = 90.0;
enum size_t NAME_CAPACITY = 160;
enum long NANOSECONDS_PER_MICROSECOND = 1000;
enum size_t BACK_REFERENCE_BASE = 26;

version (OSX) {
    import core.sys.darwin.dlfcn : Dl_info, dladdr;
    import core.sys.darwin.execinfo : backtrace;

    enum int ITIMER_PROF = 2;
    enum long MAIN_SAMPLE_NANOSECONDS = SAMPLE_MICROSECONDS * NANOSECONDS_PER_MICROSECOND;

    extern (C) int* __error() nothrow @nogc;

    alias errnoLocation = __error;
} else {
    import core.sys.linux.dlfcn : Dl_info, dladdr;
    import core.sys.linux.execinfo : backtrace;
    import core.sys.posix.signal : sigevent;
    import core.sys.posix.sys.time : ITIMER_PROF;
    import core.sys.posix.time : CLOCK_THREAD_CPUTIME_ID, itimerspec, timer_create, timer_delete, timer_settime, timer_t, timespec;
    import base.parallel : syscall;
    import bindings.kernel : CALL_GETTID, SIGNAL_ONE_THREAD;

    enum long MAIN_SAMPLE_NANOSECONDS = 500_000;

    extern (C) int* __errno_location() nothrow @nogc;
    extern (C) int __libc_current_sigrtmin() nothrow @nogc;

    alias errnoLocation = __errno_location;
}

enum SampledThread : ubyte {
    worker,
    main,
}

enum SamplerState : ubyte {
    stopped,
    running,
}

struct Sample {
    void*[SAMPLE_FRAMES] frames;
    int depth;
    SampledThread thread;
}

__gshared Sample* samples;
__gshared pthread_t mainThread;
shared uint sampleCount;

extern (C) void recordWorkerSample(int signal) {
    int onMain = pthread_equal(pthread_self(), mainThread);
    if (onMain == 0) {
        record(SampledThread.worker);
    }
}

extern (C) void recordMainSample(int signal) {
    record(SampledThread.main);
}

extern (C) void recordAnySample(int signal) {
    int onMain = pthread_equal(pthread_self(), mainThread);
    if (onMain != 0) {
        record(SampledThread.main);
    } else {
        record(SampledThread.worker);
    }
}

void record(SampledThread thread) {
    int saved = *errnoLocation();
    uint index = atomicOp!"+="(sampleCount, 1) - 1;
    if (index < SAMPLE_CAPACITY) {
        Sample* sample = &samples[index];
        sample.depth = backtrace(sample.frames.ptr, SAMPLE_FRAMES);
        sample.thread = thread;
    }
    *errnoLocation() = saved;
}

struct AddressKey {
    size_t address;

    size_t toHash() const {
        return address * FIBONACCI_MULTIPLIER;
    }
}

struct FunctionCounts {
    char[NAME_CAPACITY] name;
    uint selfMain;
    uint totalMain;
    uint selfWorker;
    uint totalWorker;
    uint lastSample;
}

struct CallKey {
    uint callee;
    uint caller;

    size_t toHash() const {
        return (cast(size_t) callee << 32 | caller) * FIBONACCI_MULTIPLIER;
    }
}

struct CallCounts {
    CallKey key;
    uint main;
    uint lastSample;
}

struct Sampler {
    version (OSX) {
    } else {
        timer_t mainTimer;
    }
    SamplerState state;

    void start() {
        if (samples is null) {
            samples = cast(Sample*) calloc(SAMPLE_CAPACITY, Sample.sizeof);
            void*[1] warm;
            backtrace(warm.ptr, 1);
        }
        mainThread = pthread_self();
        atomicStore(sampleCount, 0);
        version (OSX) {
            handle(SIGPROF, &recordAnySample);
        } else {
            handle(SIGPROF, &recordWorkerSample);
            handle(__libc_current_sigrtmin(), &recordMainSample);
            sigevent event;
            event.sigev_notify = SIGNAL_ONE_THREAD;
            event.sigev_signo = __libc_current_sigrtmin();
            event._tid = cast(int) syscall(CALL_GETTID);
            timer_create(CLOCK_THREAD_CPUTIME_ID, &event, &mainTimer);
            itimerspec mainPeriod = itimerspec(timespec(0, MAIN_SAMPLE_NANOSECONDS), timespec(0, MAIN_SAMPLE_NANOSECONDS));
            timer_settime(mainTimer, 0, &mainPeriod, null);
        }
        itimerval timer = itimerval(timeval(0, SAMPLE_MICROSECONDS), timeval(0, SAMPLE_MICROSECONDS));
        setitimer(ITIMER_PROF, &timer, null);
        state = SamplerState.running;
    }

    void handle(int signal, typeof(sigaction_t.sa_handler) handler) {
        sigaction_t action;
        action.sa_handler = handler;
        sigemptyset(&action.sa_mask);
        action.sa_flags = SA_RESTART;
        sigaction(signal, &action, null);
    }

    void stop() {
        itimerval timer;
        setitimer(ITIMER_PROF, &timer, null);
        version (OSX) {
        } else {
            timer_delete(mainTimer);
        }
        state = SamplerState.stopped;
    }

    void report(FILE* output, const(char)* title) {
        stop();
        uint taken = atomicLoad(sampleCount);
        uint count = lowerOf(taken, SAMPLE_CAPACITY);
        HashMap!(AddressKey, uint) byAddress;
        HashMap!(AddressKey, uint) byStart;
        HashMap!(CallKey, uint) callIndex;
        Array!FunctionCounts functions;
        Array!CallCounts calls;
        uint mainSamples = 0;
        uint workerSamples = 0;
        foreach (index; 0 .. count) {
            Sample* sample = &samples[index];
            if (sample.thread == SampledThread.main) {
                mainSamples += 1;
            } else {
                workerSamples += 1;
            }
            Maybe!uint callee;
            foreach (depth; SIGNAL_FRAMES .. sample.depth) {
                uint current = functionOf(sample.frames[depth], byAddress, byStart, functions);
                FunctionCounts* counts = &functions.ptr[current];
                uint lastSeen = counts.lastSample;
                counts.lastSample = index + 1;
                if (sample.thread == SampledThread.main) {
                    if (depth == SIGNAL_FRAMES) {
                        counts.selfMain += 1;
                    }
                    if (lastSeen != index + 1) {
                        counts.totalMain += 1;
                    }
                    if (callee.exists && callee.value != current) {
                        countCall(CallKey(callee.value, current), index, callIndex, calls);
                    }
                } else {
                    if (depth == SIGNAL_FRAMES) {
                        counts.selfWorker += 1;
                    }
                    if (lastSeen != index + 1) {
                        counts.totalWorker += 1;
                    }
                }
                callee = Maybe!uint.of(current);
            }
        }
        fprintf(output, "profile %s: main %u samples of %ldus of its cpu, workers %u samples of %dus of process cpu (%u dropped)\n", title, mainSamples, MAIN_SAMPLE_NANOSECONDS / NANOSECONDS_PER_MICROSECOND, workerSamples, SAMPLE_MICROSECONDS, taken - count);
        listTop(output, "main by total", functions, mainSamples, Column.totalMain, Column.selfMain, Column.totalMain);
        listTop(output, "main by self", functions, mainSamples, Column.selfMain, Column.selfMain, Column.totalMain);
        listTop(output, "workers by total", functions, workerSamples, Column.totalWorker, Column.selfWorker, Column.totalWorker);
        listTop(output, "workers by self", functions, workerSamples, Column.selfWorker, Column.selfWorker, Column.totalWorker);
        listCallers(output, functions, calls, mainSamples);
        byAddress.release();
        byStart.release();
        callIndex.release();
        functions.release();
        calls.release();
    }

    void release() {
        if (state == SamplerState.running) {
            stop();
        }
        free(samples);
        samples = null;
    }
}

uint functionOf(void* frame, ref HashMap!(AddressKey, uint) byAddress, ref HashMap!(AddressKey, uint) byStart, ref Array!FunctionCounts functions) {
    AddressKey address = AddressKey(cast(size_t) frame);
    const(uint)* known = byAddress.find(address);
    if (known !is null) {
        return *known;
    } else {
        Dl_info info;
        AddressKey start = address;
        const(char)* symbol = null;
        int found = dladdr(frame, &info);
        if (found != 0 && info.dli_saddr !is null) {
            start = AddressKey(cast(size_t) info.dli_saddr);
            symbol = info.dli_sname;
        }
        const(uint)* existing = byStart.find(start);
        uint index = void;
        if (existing !is null) {
            index = *existing;
        } else {
            index = cast(uint) functions.length;
            functions.append(FunctionCounts.init);
            readableName(symbol, start.address, functions.ptr[index].name);
            byStart.insert(start, index);
        }
        byAddress.insert(address, index);
        return index;
    }
}

void readableName(const(char)* symbol, size_t start, ref char[NAME_CAPACITY] name) {
    if (symbol is null) {
        snprintf(name.ptr, NAME_CAPACITY, "?%zx", start);
    } else if (symbol[0] == '_' && symbol[1] == 'D' && symbol[2] >= '0' && symbol[2] <= '9') {
        size_t written = 0;
        const(char)* cursor = symbol + 2;
        char joined = '.';
        while (joined != '!' && written + 1 < NAME_CAPACITY && (isDigit(*cursor) || isTemplateMark(cursor) || isBackReference(cursor))) {
            char joiner = '.';
            if (isTemplateMark(cursor)) {
                joiner = '!';
                cursor += 3;
            }
            const(char)* named = cursor;
            if (isBackReference(cursor)) {
                const(char)* reference = cursor;
                cursor += 1;
                size_t back = 0;
                while (*cursor >= 'A' && *cursor <= 'Z') {
                    back = back * BACK_REFERENCE_BASE + (*cursor - 'A');
                    cursor += 1;
                }
                back = back * BACK_REFERENCE_BASE + (*cursor - 'a');
                cursor += 1;
                named = reference - back;
            }
            size_t length = 0;
            while (isDigit(*named)) {
                length = length * 10 + (*named - '0');
                named += 1;
            }
            if (written > 0) {
                name[written] = joiner;
                written += 1;
            }
            foreach (_; 0 .. length) {
                if (*named != 0 && written + 1 < NAME_CAPACITY) {
                    name[written] = *named;
                    written += 1;
                }
                if (*named != 0) {
                    named += 1;
                }
            }
            if (cursor < named) {
                cursor = named;
            }
            joined = joiner;
        }
        name[written] = 0;
    } else {
        snprintf(name.ptr, NAME_CAPACITY, "%s", symbol);
    }
}

void countCall(CallKey key, uint sample, ref HashMap!(CallKey, uint) callIndex, ref Array!CallCounts calls) {
    const(uint)* known = callIndex.find(key);
    uint index = void;
    if (known !is null) {
        index = *known;
    } else {
        index = cast(uint) calls.length;
        calls.append(CallCounts(key, 0, 0));
        callIndex.insert(key, index);
    }
    CallCounts* counts = &calls.ptr[index];
    if (counts.lastSample != sample + 1) {
        counts.lastSample = sample + 1;
        counts.main += 1;
    }
}

Maybe!size_t heaviest(alias countOf, T)(const(T)[] items, ref const Bits listed) {
    Maybe!size_t best;
    foreach (index, ref item; items) {
        uint count = countOf(item);
        if (!listed.has(index) && count > 0 && (!best.exists || count > countOf(items[best.value]))) {
            best = Maybe!size_t.of(index);
        }
    }
    return best;
}

void listCallers(FILE* output, ref Array!FunctionCounts functions, ref Array!CallCounts calls, uint samples) {
    fprintf(output, "  main callers of the heaviest functions (total%%):\n");
    uint unsharedTotal(ref const FunctionCounts counts) {
        if (100.0 * counts.totalMain / samples < SHARED_FRAME_PERCENT) {
            return counts.totalMain;
        } else {
            return 0;
        }
    }
    Bits listed;
    listed.cover(functions.length);
    uint count = 0;
    Maybe!size_t best = heaviest!unsharedTotal(functions.slice(), listed);
    while (count < LISTED_CALLEES && best.exists) {
        listed.set(best.value);
        fprintf(output, "    %5.1f  %s\n", 100.0 * functions.ptr[best.value].totalMain / samples, functions.ptr[best.value].name.ptr);
        listCallersOf(output, functions, calls, cast(uint) best.value, samples);
        count += 1;
        best = heaviest!unsharedTotal(functions.slice(), listed);
    }
    listed.release();
}

void listCallersOf(FILE* output, ref Array!FunctionCounts functions, ref Array!CallCounts calls, uint callee, uint samples) {
    uint callsFromHere(ref const CallCounts counts) {
        if (counts.key.callee == callee) {
            return counts.main;
        } else {
            return 0;
        }
    }
    Bits listed;
    listed.cover(calls.length);
    uint count = 0;
    Maybe!size_t best = heaviest!callsFromHere(calls.slice(), listed);
    while (count < LISTED_CALLERS && best.exists) {
        listed.set(best.value);
        fprintf(output, "           %5.1f  from %s\n", 100.0 * calls.ptr[best.value].main / samples, functions.ptr[calls.ptr[best.value].key.caller].name.ptr);
        count += 1;
        best = heaviest!callsFromHere(calls.slice(), listed);
    }
    listed.release();
}

bool isDigit(char text) {
    return text >= '0' && text <= '9';
}

bool isBackReference(const(char)* text) {
    return text[0] == 'Q' && ((text[1] >= 'a' && text[1] <= 'z') || (text[1] >= 'A' && text[1] <= 'Z'));
}

bool isTemplateMark(const(char)* text) {
    return text[0] == '_' && text[1] == '_' && text[2] == 'T';
}

enum Column : ubyte {
    selfMain,
    totalMain,
    selfWorker,
    totalWorker,
}

uint countIn(ref const FunctionCounts counts, Column column) {
    final switch (column) {
        case Column.selfMain:
            return counts.selfMain;
        case Column.totalMain:
            return counts.totalMain;
        case Column.selfWorker:
            return counts.selfWorker;
        case Column.totalWorker:
            return counts.totalWorker;
    }
}

void listTop(FILE* output, const(char)* heading, ref Array!FunctionCounts functions, uint samples, Column rank, Column self, Column total) {
    fprintf(output, "  %s (total%% self%%):\n", heading);
    uint rankOf(ref const FunctionCounts counts) {
        return countIn(counts, rank);
    }
    Bits listed;
    listed.cover(functions.length);
    uint count = 0;
    Maybe!size_t best = heaviest!rankOf(functions.slice(), listed);
    while (count < LISTED_FUNCTIONS && best.exists) {
        listed.set(best.value);
        FunctionCounts* counts = &functions.ptr[best.value];
        fprintf(output, "    %5.1f %5.1f  %s\n", 100.0 * countIn(*counts, total) / samples, 100.0 * countIn(*counts, self) / samples, counts.name.ptr);
        count += 1;
        best = heaviest!rankOf(functions.slice(), listed);
    }
    listed.release();
}
