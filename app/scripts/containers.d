module app.scripts.containers;

import core.atomic : atomicLoad, atomicOp, atomicStore, cas;
import core.stdc.stdlib : calloc, free;
import base.array : Array, Readers;
import base.clock : Deadline, nowMilliseconds;
import base.hashmap : HashMap;
import base.limbo : Limbo;
import base.parallel : Executor, MOST_OPEN_JOBS, ParallelJob, Rank, TaskSource, WorkerPool;
import base.splitmix : SplitMix;
import app.script : Script;

enum uint DRIVEN_KEYS = 200_000;
enum uint KEY_STRIDE = 7919;
enum uint KEY_GROUP = 4;
enum uint KEPT_EIGHTHS = 1;
enum uint REINSERTED_EIGHTHS = 2;
enum uint SHARED_STABLE = 50_000;
enum uint SHARED_CHURN_PER_STABLE = 4;
enum uint READERS = 4;
enum uint ARRAY_ITEMS = 100_000;
enum uint ARRAY_CHUNK = 37;
enum ulong ITEM_FACTOR = 7;

struct Key {
    uint value;

    size_t toHash() const {
        return value / KEY_GROUP;
    }
}

alias Map = HashMap!(Key, ulong);

ulong valueOf(uint key, uint round) {
    return (cast(ulong) key << 8) | (round + 1);
}

ulong itemAt(size_t index) {
    return index * ITEM_FACTOR + 1;
}

struct Reference {
    ulong[] values;

    static Reference make(size_t count) {
        return Reference((cast(ulong*) calloc(count, ulong.sizeof))[0 .. count]);
    }

    void release() {
        free(values.ptr);
        values = null;
    }
}

struct Mismatches {
    uint lookups;
    uint visits;
    uint counted;
}

Mismatches compare(ref Map map, ref const Reference expected) {
    Mismatches found;
    size_t present = 0;
    foreach (key, value; expected.values) {
        const(ulong)* at = map.find(Key(cast(uint) key));
        if (value == 0) {
            if (at !is null) {
                found.lookups += 1;
            }
        } else {
            present += 1;
            if (at is null || *at != value) {
                found.lookups += 1;
            }
        }
    }
    size_t visited = 0;
    foreach (ref const key, ref const value; map) {
        visited += 1;
        if (key.value >= expected.values.length || expected.values[key.value] != value) {
            found.visits += 1;
        }
    }
    if (visited != present) {
        found.counted += 1;
    }
    return found;
}

void checkPhase(ref Script world, ref Map map, ref const Reference expected, const(char)* mode, const(char)* phase) {
    Mismatches found = compare(map, expected);
    world.check(found.lookups == 0 && found.visits == 0 && found.counted == 0, "a hash map with %s readers disagrees with its reference after %s: %u lookups, %u visited entries and %u counts differ", mode, phase, found.lookups, found.visits, found.counted);
}

uint keyAt(uint index) {
    return cast(uint)((cast(ulong) index * KEY_STRIDE) % DRIVEN_KEYS);
}

void bumpThroughFind(ref Map map, ref Reference expected, uint key) {
    ulong* at = map.find(Key(key));
    if (at !is null) {
        *at += 1;
        expected.values[key] += 1;
    }
}

void driveMap(ref Script world, Readers readers, const(char)* mode) {
    Limbo limbo;
    Map map;
    if (readers == Readers.concurrent) {
        map.admitReaders(&limbo);
    }
    Reference expected = Reference.make(DRIVEN_KEYS);
    SplitMix random = SplitMix(DRIVEN_KEYS);
    foreach (index; 0 .. DRIVEN_KEYS) {
        uint key = keyAt(index);
        map.insert(Key(key), valueOf(key, 0));
        expected.values[key] = valueOf(key, 0);
        bumpThroughFind(map, expected, keyAt(cast(uint)(random.next() % (index + 1))));
    }
    checkPhase(world, map, expected, mode, "growth with writes through found values");
    foreach (index; 0 .. DRIVEN_KEYS) {
        uint key = keyAt(index);
        if (key % 8 >= KEPT_EIGHTHS) {
            map.remove(Key(key));
            expected.values[key] = 0;
        }
        bumpThroughFind(map, expected, cast(uint)(random.next() % DRIVEN_KEYS));
    }
    checkPhase(world, map, expected, mode, "removing seven eighths");
    foreach (index; 0 .. DRIVEN_KEYS) {
        uint key = keyAt(index);
        if (key % 8 >= KEPT_EIGHTHS && key % 8 < KEPT_EIGHTHS + REINSERTED_EIGHTHS) {
            map.insert(Key(key), valueOf(key, 1));
            expected.values[key] = valueOf(key, 1);
            map.remove(Key(key));
            map.remove(Key(key));
            map.insert(Key(key), valueOf(key, 2));
            expected.values[key] = valueOf(key, 2);
        }
    }
    checkPhase(world, map, expected, mode, "reinserting after tombstones");
    map.clear();
    expected.values[] = 0;
    checkPhase(world, map, expected, mode, "clear");
    foreach (index; 0 .. DRIVEN_KEYS / 8) {
        uint key = keyAt(index);
        map.insert(Key(key), valueOf(key, 3));
        expected.values[key] = valueOf(key, 3);
    }
    checkPhase(world, map, expected, mode, "growing again after clear");
    map.release();
    expected.release();
    limbo.release();
}

void driveArray(ref Script world, Readers readers, const(char)* mode) {
    Limbo limbo;
    Array!ulong items;
    if (readers == Readers.concurrent) {
        items.admitReaders(&limbo);
    }
    Reference expected = Reference.make(ARRAY_ITEMS);
    size_t count = 0;
    ulong[ARRAY_CHUNK] chunk;
    uint wrong = 0;
    while (count + ARRAY_CHUNK <= ARRAY_ITEMS / 2) {
        items.append(itemAt(count));
        expected.values[count] = itemAt(count);
        count += 1;
        foreach (index, ref item; chunk) {
            item = itemAt(count + index);
            expected.values[count + index] = item;
        }
        items.appendAll(chunk[]);
        count += ARRAY_CHUNK;
    }
    items.resize(ARRAY_ITEMS);
    foreach (index; count .. ARRAY_ITEMS) {
        expected.values[index] = 0;
    }
    count = ARRAY_ITEMS;
    if (items.length != count) {
        wrong += 1;
    }
    foreach (index, item; items.slice()) {
        if (item != expected.values[index]) {
            wrong += 1;
        }
    }
    items.resize(count / 3);
    items.shrink();
    count = count / 3;
    if (items.length != count || items.capacity != count) {
        wrong += 1;
    }
    foreach (index, item; items.slice()) {
        if (item != expected.values[index]) {
            wrong += 1;
        }
    }
    items.clear();
    items.append(itemAt(0));
    if (items.length != 1 || items.slice()[0] != itemAt(0)) {
        wrong += 1;
    }
    items.clear();
    items.shrink();
    if (items.length != 0 || items.capacity != 0 || items.ptr !is null) {
        wrong += 1;
    }
    world.check(wrong == 0, "an array with %s readers disagrees with its reference in %u places", mode, wrong);
    items.release();
    expected.release();
    limbo.release();
}

struct Shared {
    Map* map;
    Array!ulong* items;
    shared uint stop;
    shared uint stable;
    shared ulong wrong;
    shared ulong reads;
}

bool takeNothing(void* context, uint worker) {
    return false;
}

ulong stableValue(uint key) {
    return valueOf(key, 0);
}

ulong churnValue(uint key) {
    return valueOf(key, 1);
}

void readShared(void* context, size_t index, uint worker) {
    Shared* held = cast(Shared*) context;
    SplitMix random = SplitMix(index + 1);
    while (atomicLoad(held.stop) == 0) {
        uint stable = atomicLoad(held.stable);
        if (stable > 0) {
            uint key = cast(uint)(random.next() % stable) * (SHARED_CHURN_PER_STABLE + 1);
            const(ulong)* found = (cast(const(Map)*) held.map).find(Key(key));
            if (found is null || *found != stableValue(key)) {
                atomicOp!"+="(held.wrong, 1);
            }
            uint churn = key + 1 + cast(uint)(random.next() % SHARED_CHURN_PER_STABLE);
            const(ulong)* churned = (cast(const(Map)*) held.map).find(Key(churn));
            if (churned !is null && *churned != churnValue(churn)) {
                atomicOp!"+="(held.wrong, 1);
            }
            const(ulong)[] seen = (cast(const(Array!ulong)*) held.items).slice();
            if (seen.length > 0) {
                size_t at = random.next() % seen.length;
                if (seen[at] != itemAt(at)) {
                    atomicOp!"+="(held.wrong, 1);
                }
            }
            atomicOp!"+="(held.reads, 1);
        }
    }
}

void readWhileGrowing(ref Script world) {
    Limbo limbo;
    Map map;
    map.admitReaders(&limbo);
    Array!ulong items;
    items.admitReaders(&limbo);
    Shared held;
    held.map = &map;
    held.items = &items;
    WorkerPool* pool = WorkerPool.make(READERS, TaskSource(&takeNothing, null));
    ParallelJob job;
    job.run = &readShared;
    job.context = &held;
    job.count = READERS;
    pool.start(&job);
    uint stride = SHARED_CHURN_PER_STABLE + 1;
    foreach (index; 0 .. SHARED_STABLE) {
        uint key = index * stride;
        map.insert(Key(key), stableValue(key));
        atomicStore(held.stable, index + 1);
        foreach (churn; 1 .. stride) {
            map.insert(Key(key + churn), churnValue(key + churn));
        }
        items.append(itemAt(items.length));
        if (index % 2 == 1) {
            uint earlier = (index / 2) * stride;
            foreach (churn; 1 .. stride) {
                map.remove(Key(earlier + churn));
            }
        }
    }
    foreach (index; 0 .. SHARED_STABLE) {
        foreach (churn; 1 .. stride) {
            map.remove(Key(index * stride + churn));
        }
    }
    foreach (index; 0 .. SHARED_STABLE) {
        foreach (churn; 1 .. stride) {
            map.insert(Key(index * stride + churn), churnValue(index * stride + churn));
        }
        foreach (churn; 1 .. stride) {
            map.remove(Key(index * stride + churn));
        }
    }
    atomicStore(held.stop, 1);
    pool.join(&job);
    ulong reads = atomicLoad(held.reads);
    ulong wrong = atomicLoad(held.wrong);
    pool.release();
    free(pool);
    world.check(wrong == 0, "readers of a hash map and an array growing, losing entries and compacting under them saw %llu wrong values in %llu reads", wrong, reads);
    world.check(reads > 0, "no reader ran while the map and the array grew");
    uint missing = 0;
    foreach (index; 0 .. SHARED_STABLE) {
        const(ulong)* found = map.find(Key(index * stride));
        if (found is null || *found != stableValue(index * stride)) {
            missing += 1;
        }
    }
    world.check(missing == 0 && map.live == SHARED_STABLE, "after the readers stopped %u stable entries were wrong and %llu entries were live of %u", missing, cast(ulong) map.live, SHARED_STABLE);
    map.release();
    items.release();
    limbo.release();
}

void containers(ref Script world) {
    driveMap(world, Readers.owner, "no");
    driveMap(world, Readers.concurrent, "concurrent");
    driveArray(world, Readers.owner, "no");
    driveArray(world, Readers.concurrent, "concurrent");
    readWhileGrowing(world);
}

enum uint POOL_WORKERS = 6;
enum uint POOL_ROUNDS = 40000;
enum uint MOST_POOL_ITEMS = 384;
enum uint ITEM_SPIN = 64;
enum uint TASKS_PER_ROUND = 6;
enum uint TASK_STEPS = 12;
enum uint PASSES_PER_ROUND = 3;
enum double SHORT_PASS_MILLISECONDS = 0.02;
enum uint COUNTED_CHECKS = 4;
enum uint HARVEST_TRIES = 64;

enum PassDeadline : ubyte {
    none,
    clock,
    counted,
}

struct ItemTally {
    shared uint[MOST_POOL_ITEMS] runs;
    shared ulong sink;
}

struct DrivenTasks {
    WorkerPool* pool;
    shared uint left;
    shared ulong sink;
}

struct PoolCounts {
    uint miscounted;
    uint unfinished;
    uint overrun;
    uint stuck;
}

ulong spun(ulong seed) {
    SplitMix random = SplitMix(seed);
    ulong sum = 0;
    foreach (step; 0 .. ITEM_SPIN) {
        sum += random.next() >> (step % 8);
    }
    return sum;
}

void countRun(void* context, size_t index, uint worker) {
    ItemTally* tally = cast(ItemTally*) context;
    atomicOp!"+="(tally.runs[index], 1);
    atomicOp!"+="(tally.sink, spun(index) & 1);
}

bool takeDriven(void* context, uint worker) {
    DrivenTasks* tasks = cast(DrivenTasks*) context;
    uint left = atomicLoad(tasks.left);
    while (left > 0 && !cas(&tasks.left, left, left - 1)) {
        left = atomicLoad(tasks.left);
    }
    if (left == 0) {
        return false;
    } else {
        foreach (step; 0 .. TASK_STEPS) {
            atomicOp!"+="(tasks.sink, spun(step + worker) & 1);
            tasks.pool.helpWithJob(worker);
        }
        return true;
    }
}

uint miscounted(ref ItemTally tally, size_t taken, size_t count) {
    uint wrong = 0;
    foreach (index; 0 .. count) {
        uint runs = atomicLoad(tally.runs[index]);
        if ((index < taken && runs != 1) || (index >= taken && runs != 0)) {
            wrong += 1;
        }
        atomicStore(tally.runs[index], 0);
    }
    return wrong;
}

Deadline passDeadline(PassDeadline kind, uint* checks) {
    final switch (kind) {
        case PassDeadline.none:
            return Deadline.init;
        case PassDeadline.clock:
            return Deadline.at(nowMilliseconds() + SHORT_PASS_MILLISECONDS);
        case PassDeadline.counted:
            *checks = COUNTED_CHECKS;
            return Deadline.counted(checks);
    }
}

bool isPoolQuiet(const(WorkerPool)* pool) {
    uint index = 0;
    while (index < MOST_OPEN_JOBS && atomicLoad(pool.open[index]) == 0) {
        index += 1;
    }
    return index == MOST_OPEN_JOBS && atomicLoad(pool.awaitedOpen) == 0;
}

void runPasses(Executor executor, ref SplitMix random, ref ItemTally tally, ref PoolCounts counts) {
    uint checks = 0;
    foreach (pass; 0 .. PASSES_PER_ROUND) {
        size_t count = 1 + random.next() % MOST_POOL_ITEMS;
        PassDeadline kind = cast(PassDeadline)(pass % (PassDeadline.max + 1));
        ParallelJob job = ParallelJob(&countRun, &tally, passDeadline(kind, &checks), count);
        executor.run(&job);
        counts.miscounted += miscounted(tally, job.count, count);
        if (kind == PassDeadline.none && job.count != count) {
            counts.unfinished += 1;
        }
        if (kind == PassDeadline.counted && job.count > COUNTED_CHECKS + executor.workers) {
            counts.overrun += 1;
        }
    }
}

void finishBackground(Executor executor, ref ParallelJob job, uint round) {
    bool done = false;
    if (round % 3 != 0) {
        uint tries = 0;
        while (!done && tries < HARVEST_TRIES) {
            done = executor.harvest(&job);
            tries += 1;
        }
    }
    if (!done) {
        executor.await(&job);
    }
}

void drivePool(ref Script world) {
    DrivenTasks* tasks = cast(DrivenTasks*) calloc(1, DrivenTasks.sizeof);
    WorkerPool* pool = WorkerPool.make(POOL_WORKERS, TaskSource(&takeDriven, tasks));
    tasks.pool = pool;
    Executor executor = Executor(pool);
    ItemTally* tallies = cast(ItemTally*) calloc(3, ItemTally.sizeof);
    ParallelJob ahead;
    ParallelJob background;
    SplitMix random = SplitMix(POOL_ROUNDS);
    PoolCounts counts;
    foreach (round; 0 .. POOL_ROUNDS) {
        size_t aheadCount = 1 + random.next() % MOST_POOL_ITEMS;
        size_t backCount = 1 + random.next() % MOST_POOL_ITEMS;
        ahead = ParallelJob(&countRun, &tallies[0], Deadline.at(double.infinity), aheadCount);
        executor.start(&ahead);
        background = ParallelJob(&countRun, &tallies[1], Deadline.init, backCount);
        background.rank = Rank.background;
        executor.start(&background);
        atomicOp!"+="(tasks.left, TASKS_PER_ROUND);
        pool.signal();
        runPasses(executor, random, tallies[2], counts);
        if (round % 2 == 0) {
            executor.joinClaimed(&ahead);
        } else {
            executor.join(&ahead);
            if (ahead.count != aheadCount) {
                counts.unfinished += 1;
            }
        }
        counts.miscounted += miscounted(tallies[0], ahead.count, aheadCount);
        finishBackground(executor, background, round);
        if (background.count != backCount) {
            counts.unfinished += 1;
        }
        counts.miscounted += miscounted(tallies[1], background.count, backCount);
        if (!isPoolQuiet(pool)) {
            counts.stuck += 1;
        }
    }
    pool.release();
    free(pool);
    free(tallies);
    free(tasks);
    world.check(counts.miscounted == 0, "%u items of %u rounds of jobs on a pool of %u workers ran other than once if claimed and never if not", counts.miscounted, POOL_ROUNDS, POOL_WORKERS);
    world.check(counts.unfinished == 0, "%u jobs without a deadline, joined, awaited or harvested, ended before all their items ran", counts.unfinished);
    world.check(counts.overrun == 0, "%u jobs with a deadline of %u counted checks ran more items than the checks and the participants allow", counts.overrun, COUNTED_CHECKS);
    world.check(counts.stuck == 0, "after %u rounds a job was still open or an awaited count still held", counts.stuck);
}
