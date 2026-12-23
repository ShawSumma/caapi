module base.parallel;

import core.atomic : atomicLoad, atomicOp, atomicStore, cas;
import core.stdc.stdlib : calloc, free;
import base.clock : Deadline, nowMilliseconds;
import base.numbers : higherOf, lowerOf;

enum uint MAIN_WORKER = 0;
enum size_t CACHE_LINE = 64;
enum size_t GRAINS_PER_PARTICIPANT = 8;
enum uint MOST_OPEN_JOBS = 8;
enum size_t CLOSED = size_t(1) << (size_t.sizeof * 8 - 1);

version (WebAssembly) {
    void waitWhile(ref shared uint word, uint expected) {
    }

    void wake(ref shared uint word) {
    }

    void wakeSome(ref shared uint word, uint count) {
    }
} else version (Windows) {
    import core.sys.windows.winbase : CloseHandle, CreateThread, GetSystemInfo, INFINITE, SYSTEM_INFO, WaitForSingleObject;
    import core.sys.windows.windef : HANDLE;

    extern (Windows) nothrow @nogc {
        int WaitOnAddress(shared(void)* address, void* compared, size_t size, uint milliseconds);
        void WakeByAddressAll(shared(void)* address);
        void WakeByAddressSingle(shared(void)* address);
    }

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

    void shareWorkerHeap() {
    }

    alias ThreadHandle = HANDLE;

    long onlineCores() {
        SYSTEM_INFO info;
        GetSystemInfo(&info);
        return info.dwNumberOfProcessors;
    }

    void startThread(ThreadHandle* thread, WorkerStart* start) {
        *thread = CreateThread(null, 0, &workerMain, start, 0, null);
    }

    void joinThread(ThreadHandle thread) {
        WaitForSingleObject(thread, INFINITE);
        CloseHandle(thread);
    }

    extern (Windows) uint workerMain(void* argument) {
        serveFrom(argument);
        return 0;
    }
} else version (OSX) {
    enum uint OS_SYNC_NONE = 0;

    extern (C) int os_sync_wait_on_address(shared(void)* address, ulong value, size_t size, uint flags) nothrow @nogc;
    extern (C) int os_sync_wake_by_address_all(shared(void)* address, size_t size, uint flags) nothrow @nogc;

    void waitWhile(ref shared uint word, uint expected) {
        os_sync_wait_on_address(&word, expected, uint.sizeof, OS_SYNC_NONE);
    }

    void wake(ref shared uint word) {
        os_sync_wake_by_address_all(&word, uint.sizeof, OS_SYNC_NONE);
    }

    void wakeSome(ref shared uint word, uint count) {
        os_sync_wake_by_address_all(&word, uint.sizeof, OS_SYNC_NONE);
    }

    void shareWorkerHeap() {
    }
} else {
    import bindings.kernel : CALL_FUTEX, FUTEX_WAIT_HERE, FUTEX_WAKE_HERE;

    enum int WAKE_ALL = int.max;

    extern (C) long syscall(long number, ...) nothrow @nogc;

    void waitWhile(ref shared uint word, uint expected) {
        syscall(CALL_FUTEX, &word, FUTEX_WAIT_HERE, expected, null, null, 0);
    }

    void wake(ref shared uint word) {
        syscall(CALL_FUTEX, &word, FUTEX_WAKE_HERE, WAKE_ALL, null, null, 0);
    }

    void wakeSome(ref shared uint word, uint count) {
        syscall(CALL_FUTEX, &word, FUTEX_WAKE_HERE, cast(int) count, null, null, 0);
    }

    enum int M_ARENA_MAX = -8;
    enum int MAIN_AND_WORKER_ARENAS = 2;

    extern (C) int mallopt(int param, int value) nothrow @nogc;

    void shareWorkerHeap() {
        mallopt(M_ARENA_MAX, MAIN_AND_WORKER_ARENAS);
    }
}

version (Posix) {
    import core.sys.posix.pthread : pthread_create, pthread_join, pthread_t;

    import core.sys.posix.unistd : _SC_NPROCESSORS_ONLN, sysconf;

    alias ThreadHandle = pthread_t;

    long onlineCores() {
        return sysconf(_SC_NPROCESSORS_ONLN);
    }

    void startThread(ThreadHandle* thread, WorkerStart* start) {
        pthread_create(thread, null, &workerMain, start);
    }

    void joinThread(ThreadHandle thread) {
        pthread_join(thread, null);
    }

    extern (C) void* workerMain(void* argument) {
        serveFrom(argument);
        return null;
    }
}

enum uint MOST_CORES = 8;

version (WebAssembly) {
} else {
    uint usableCores() {
        return cast(uint) lowerOf(onlineCores(), cast(long) MOST_CORES);
    }
}

enum Pace : ubyte {
    onTime,
    late,
}

enum PoolLife : ubyte {
    serving,
    stopping,
}

enum Help : ubyte {
    given,
    withheld,
}

enum Joining : ubyte {
    serving,
    helping,
}

enum Rank : ubyte {
    awaited,
    background,
}

struct ParallelJob {
    void function(void* context, size_t index, uint worker) run;
    void* context;
    Deadline deadline;
    size_t count;
    size_t grain = 1;
    shared size_t claimed;
    shared Pace pace;
    Help help;
    shared size_t done;
    shared uint progress;
    shared uint watched;
    shared Rank rank;
    const(shared(uint))* yieldTo;

    bool isYielding() const {
        return atomicLoad(rank) == Rank.background && yieldTo !is null && atomicLoad(*yieldTo) != 0;
    }

    size_t claim() {
        size_t seen = atomicLoad(claimed);
        while ((seen & CLOSED) == 0 && seen < count && !cas(&claimed, seen, seen + grain)) {
            seen = atomicLoad(claimed);
        }
        if ((seen & CLOSED) == 0 && seen < count) {
            return seen;
        } else {
            return count;
        }
    }

    void work(uint worker) {
        bool worked = workOnce(worker);
        while (worked && !isYielding()) {
            worked = workOnce(worker);
        }
    }

    bool workOnce(uint worker) {
        size_t first = claim();
        if (first < count) {
            size_t end = lowerOf(first + grain, count);
            foreach (index; first .. end) {
                run(context, index, worker);
            }
            if (deadline.isBounded) {
                double now = nowMilliseconds();
                if (deadline.hasPassed(now)) {
                    close();
                }
            }
            atomicOp!"+="(done, end - first);
            atomicOp!"+="(progress, 1);
            uint waiting = atomicLoad(watched);
            if (waiting != 0) {
                wake(progress);
            }
            return true;
        } else {
            return false;
        }
    }

    void close() {
        atomicOp!"|="(claimed, CLOSED);
        atomicStore(pace, Pace.late);
    }

    size_t taken() const {
        return lowerOf(atomicLoad(claimed) & ~CLOSED, count);
    }

    bool hasOpenWork() const {
        size_t seen = atomicLoad(claimed);
        return (seen & CLOSED) == 0 && seen < count;
    }

    bool isComplete() const {
        size_t seen = atomicLoad(claimed);
        size_t finished = atomicLoad(done);
        return ((seen & CLOSED) != 0 || seen >= count) && finished == lowerOf(seen & ~CLOSED, count);
    }

    void awaitComplete() {
        atomicStore(watched, 1);
        bool complete = isComplete();
        while (!complete) {
            uint seen = atomicLoad(progress);
            complete = isComplete();
            if (!complete) {
                waitWhile(progress, seen);
                complete = isComplete();
            }
        }
        atomicStore(watched, 0);
    }

    void finish() {
        count = taken();
    }
}

struct Hazard {
    double idleMs = 0;
    shared size_t job;
    ubyte[CACHE_LINE - double.sizeof - size_t.sizeof] padding;
}

struct TaskSource {
    bool function(void* context, uint worker) take;
    void* context;
}

struct WorkerStart {
    WorkerPool* pool;
    uint worker;
}

struct WorkerPool {
    TaskSource source;
    version (WebAssembly) {
    } else {
        ThreadHandle* threads;
        WorkerStart* starts;
    }
    shared size_t[MOST_OPEN_JOBS] open;
    Hazard* hazards;
    shared uint awaitedOpen;
    shared uint epoch;
    shared uint sleepers;
    shared PoolLife life;
    uint workerCount;
    uint runs;
    double waitedMs = 0;

    static WorkerPool* make(uint workers, TaskSource source) {
        WorkerPool* pool = cast(WorkerPool*) calloc(1, WorkerPool.sizeof);
        pool.source = source;
        pool.workerCount = workers;
        pool.hazards = cast(Hazard*) calloc(workers + 1, Hazard.sizeof);
        version (WebAssembly) {
            assert(workers == 0);
        } else {
            pool.threads = cast(ThreadHandle*) calloc(workers, ThreadHandle.sizeof);
            pool.starts = cast(WorkerStart*) calloc(workers, WorkerStart.sizeof);
            shareWorkerHeap();
            foreach (index; 0 .. workers) {
                pool.starts[index] = WorkerStart(pool, index + 1);
                startThread(&pool.threads[index], &pool.starts[index]);
            }
        }
        return pool;
    }

    uint participants() const {
        return workerCount + 1;
    }

    double idleMilliseconds() const {
        double idle = 0;
        foreach (ref hazard; hazards[0 .. participants()]) {
            idle += hazard.idleMs;
        }
        return idle;
    }

    void signal() {
        atomicOp!"+="(epoch, 1);
        uint sleeping = atomicLoad(sleepers);
        if (sleeping > 0) {
            wake(epoch);
        }
    }

    void serve(uint worker) {
        PoolLife current = atomicLoad(life);
        while (current == PoolLife.serving) {
            uint seen = atomicLoad(epoch);
            bool worked = joinJobs(worker, Joining.serving);
            if (!worked) {
                worked = source.take(source.context, worker);
            }
            if (!worked) {
                atomicOp!"+="(sleepers, 1);
                uint latest = atomicLoad(epoch);
                PoolLife standing = atomicLoad(life);
                if (latest == seen && standing == PoolLife.serving) {
                    double start = nowMilliseconds();
                    waitWhile(epoch, seen);
                    hazards[worker].idleMs += nowMilliseconds() - start;
                }
                atomicOp!"-="(sleepers, 1);
            }
            current = atomicLoad(life);
        }
    }

    bool joinJobs(uint worker, Joining joining) {
        bool worked = joinRanked(worker, joining, Rank.awaited);
        if (!worked && joining == Joining.serving) {
            worked = joinRanked(worker, joining, Rank.background);
        }
        return worked;
    }

    bool joinRanked(uint worker, Joining joining, Rank rank) {
        bool worked = false;
        foreach (index; 0 .. MOST_OPEN_JOBS) {
            size_t bits = atomicLoad(open[index]);
            if (bits != 0) {
                atomicStore(hazards[worker].job, bits);
                size_t still = atomicLoad(open[index]);
                if (still == bits) {
                    ParallelJob* parallel = cast(ParallelJob*) bits;
                    if (atomicLoad(parallel.rank) == rank && parallel.hasOpenWork() && (joining == Joining.serving || parallel.help == Help.given)) {
                        parallel.work(worker);
                        worked = true;
                    }
                }
                atomicStore(hazards[worker].job, 0);
            }
        }
        return worked;
    }

    bool workAhead() {
        bool worked = false;
        uint index = 0;
        while (index < MOST_OPEN_JOBS && !worked) {
            ParallelJob* parallel = cast(ParallelJob*) atomicLoad(open[index]);
            if (parallel !is null && atomicLoad(parallel.rank) == Rank.background) {
                worked = parallel.workOnce(MAIN_WORKER);
            }
            index += 1;
        }
        return worked;
    }

    void helpWithJob(uint worker) {
        joinJobs(worker, Joining.helping);
    }

    void retract(ParallelJob* parallel) {
        size_t bits = cast(size_t) parallel;
        foreach (index; 0 .. MOST_OPEN_JOBS) {
            if (atomicLoad(open[index]) == bits) {
                atomicStore(open[index], 0);
                if (atomicLoad(parallel.rank) == Rank.awaited) {
                    atomicOp!"-="(awaitedOpen, 1);
                }
            }
        }
        foreach (worker; 0 .. participants()) {
            size_t held = atomicLoad(hazards[worker].job);
            while (held == bits) {
                held = atomicLoad(hazards[worker].job);
            }
        }
    }

    void call(size_t helpers) {
        atomicOp!"+="(epoch, 1);
        uint sleeping = atomicLoad(sleepers);
        if (sleeping > 0 && helpers > 0) {
            wakeSome(epoch, cast(uint) lowerOf(helpers, cast(size_t) sleeping));
        }
    }

    void run(ParallelJob* parallel) {
        if (parallel.count <= 1) {
            parallel.work(MAIN_WORKER);
            parallel.finish();
            runs += 1;
        } else {
            start(parallel);
            join(parallel);
        }
    }

    void start(ParallelJob* parallel) {
        settleGrain(parallel);
        size_t index = 0;
        while (index < MOST_OPEN_JOBS && atomicLoad(open[index]) != 0) {
            index += 1;
        }
        assert(index < MOST_OPEN_JOBS);
        final switch (atomicLoad(parallel.rank)) {
            case Rank.awaited:
                atomicOp!"+="(awaitedOpen, 1);
                break;
            case Rank.background:
                parallel.yieldTo = &awaitedOpen;
                break;
        }
        atomicStore(open[index], cast(size_t) parallel);
        call((parallel.count + parallel.grain - 1) / parallel.grain);
    }

    void promote(ParallelJob* parallel) {
        if (atomicLoad(parallel.rank) == Rank.background) {
            atomicStore(parallel.rank, Rank.awaited);
            atomicOp!"+="(awaitedOpen, 1);
        }
    }

    void settleGrain(ParallelJob* parallel) {
        if (!parallel.deadline.isBounded && atomicLoad(parallel.rank) == Rank.awaited) {
            parallel.grain = grainFor(parallel.count, participants());
        }
    }

    void join(ParallelJob* parallel) {
        parallel.work(MAIN_WORKER);
        double start = nowMilliseconds();
        parallel.awaitComplete();
        retract(parallel);
        parallel.finish();
        runs += 1;
        waitedMs += nowMilliseconds() - start;
    }

    bool harvest(ParallelJob* parallel) {
        if (workerCount == 0) {
            parallel.work(MAIN_WORKER);
        }
        if (parallel.isComplete()) {
            retract(parallel);
            parallel.finish();
            runs += 1;
            return true;
        } else {
            return false;
        }
    }

    void release() {
        atomicStore(life, PoolLife.stopping);
        signal();
        wake(epoch);
        version (WebAssembly) {
        } else {
            foreach (index; 0 .. workerCount) {
                joinThread(threads[index]);
            }
            free(threads);
            free(starts);
        }
        free(hazards);
        hazards = null;
    }
}

size_t grainFor(size_t count, uint participants) {
    return higherOf(count / (cast(size_t) participants * GRAINS_PER_PARTICIPANT), size_t(1));
}

void serveFrom(void* argument) {
    WorkerStart* start = cast(WorkerStart*) argument;
    start.pool.serve(start.worker);
}

struct Executor {
    WorkerPool* pool;

    uint workers() const {
        if (pool is null) {
            return 1;
        } else {
            return pool.participants();
        }
    }

    void run(ParallelJob* job) {
        if (pool is null) {
            job.work(MAIN_WORKER);
            job.finish();
        } else {
            pool.run(job);
        }
    }

    void start(ParallelJob* job) {
        if (pool !is null) {
            pool.start(job);
        }
    }

    void join(ParallelJob* job) {
        if (pool is null) {
            job.work(MAIN_WORKER);
            job.finish();
        } else {
            pool.join(job);
        }
    }

    void joinClaimed(ParallelJob* job) {
        stop(job);
        join(job);
    }

    void await(ParallelJob* job) {
        if (pool !is null) {
            pool.promote(job);
        }
        join(job);
    }

    bool harvest(ParallelJob* job) {
        if (pool is null) {
            job.work(MAIN_WORKER);
            job.finish();
            return true;
        } else {
            return pool.harvest(job);
        }
    }

    void stop(ParallelJob* job) {
        if (pool !is null && pool.workerCount > 0) {
            job.close();
        }
    }
}

struct QueueCell(T) {
    shared size_t sequence;
    T value;
}

struct ConcurrentQueue(T) {
    QueueCell!T* cells;
    size_t mask;
    ubyte[CACHE_LINE] beforeHead;
    shared size_t head;
    ubyte[CACHE_LINE] beforeTail;
    shared size_t tail;
    ubyte[CACHE_LINE] afterTail;

    static ConcurrentQueue make(size_t capacity) {
        assert((capacity & (capacity - 1)) == 0);
        ConcurrentQueue queue;
        queue.cells = cast(QueueCell!T*) calloc(capacity, QueueCell!T.sizeof);
        queue.mask = capacity - 1;
        foreach (index; 0 .. capacity) {
            atomicStore(queue.cells[index].sequence, index);
        }
        return queue;
    }

    ptrdiff_t aheadBy(size_t position, size_t sequence) const {
        return cast(ptrdiff_t)(atomicLoad(cells[position & mask].sequence) - sequence);
    }

    bool push(T value) {
        size_t position = atomicLoad(head);
        ptrdiff_t ahead = aheadBy(position, position);
        while (ahead > 0 || (ahead == 0 && !cas(&head, position, position + 1))) {
            position = atomicLoad(head);
            ahead = aheadBy(position, position);
        }
        if (ahead == 0) {
            QueueCell!T* cell = &cells[position & mask];
            cell.value = value;
            atomicStore(cell.sequence, position + 1);
            return true;
        } else {
            return false;
        }
    }

    bool pop(ref T value) {
        size_t position = atomicLoad(tail);
        ptrdiff_t ahead = aheadBy(position, position + 1);
        while (ahead > 0 || (ahead == 0 && !cas(&tail, position, position + 1))) {
            position = atomicLoad(tail);
            ahead = aheadBy(position, position + 1);
        }
        if (ahead == 0) {
            QueueCell!T* cell = &cells[position & mask];
            value = cell.value;
            atomicStore(cell.sequence, position + mask + 1);
            return true;
        } else {
            return false;
        }
    }

    void release() {
        free(cells);
        cells = null;
    }
}
