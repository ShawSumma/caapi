module check.running;

import core.stdc.stdio : FILE, fclose, fflush, fprintf, fread, ftell, fwrite, rewind, tmpfile;
import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : nowSeconds;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import caapi.content : Content;
import check.claims : Claim, Kept, Ledger, Outcome, Passage, Tested, writeClaimLines;
import check.script : NamedScript, Script;
import check.walk : nameOf;
import client.arguments : ExitStatus, sliceOf;
import client.structures : StructureProblem;
import common.worldgen.generation : Worldgen;
import plugins.controls.config : ClientConfig;
import plugins.session.game : ChunkSupply, Game;
import plugins.session.restart : placeStructure;

enum uint TEST_HANG_SECONDS = 300;
enum uint TEST_WORKERS = 1;
enum Length EYE_ROOM = Length(0.01f);
enum string NO_RESULT = "no result: the process running this test died";
enum size_t SLOWEST_SHOWN = 5;

enum Reports : ubyte {
    all,
    failed,
}

struct Ran {
    double seconds = 0;
    ExitStatus status;
}

enum Eye : ubyte {
    unchecked,
    clear,
}

enum ClaimLines : ubyte {
    hidden,
    shown,
}

enum Arrival : ubyte {
    awaited,
    arrived,
}

struct Counts {
    uint passed;
    uint failed;

    void count(ExitStatus status) {
        if (status == ExitStatus.ok) {
            passed += 1;
        } else {
            failed += 1;
        }
    }

    void join(Counts other) {
        passed += other.passed;
        failed += other.failed;
    }
}

struct Result {
    Tested tested;
    uint order;
    uint claims;
    uint measures;
    uint passages;
    uint text;
    uint report;
    double seconds;
    ExitStatus status;

    size_t bytes() const {
        return Result.sizeof + claims * Claim.sizeof + measures * Kept.sizeof + passages * Passage.sizeof + text + report;
    }
}

struct Slot {
    Array!ubyte bytes;
    Arrival arrival;
}

immutable(char)* sessionSuffix(ExitStatus status) {
    if (status == ExitStatus.ok) {
        return "";
    } else {
        return " error";
    }
}

Outcome outcomeOf(ExitStatus status) {
    if (status == ExitStatus.ok) {
        return Outcome.passed;
    } else {
        return Outcome.failed;
    }
}

ExitStatus runTest(ref const NamedScript test, Content* content, ref Ledger ledger, Worldgen worldgen, FILE* report, Eye eye) {
    double start = nowSeconds();
    fprintf(report, "== %.*s\n", cast(int) test.name.length, test.name.ptr);
    ClientConfig config;
    Game game = Game.make(worldgen, config.reach, &content.worlds, &content.linkage, TEST_WORKERS);
    game.supply = ChunkSupply.onDemand;
    StructureProblem problem = game.placeStructure();
    ExitStatus status = ExitStatus.failed;
    ledger.begin(test.name);
    if (problem.isPresent) {
        fprintf(report, "%s\n", problem.text.ptr);
        ledger.end(Outcome.failed, sliceOf(problem.text.ptr));
    } else {
        Script script = Script.make(content, &game, report, &ledger);
        status = script.run(test.run);
        if (status == ExitStatus.ok && eye == Eye.clear && !script.isClearAhead(EYE_ROOM)) {
            const(char)[] hit = nameOf(script, script.targetMaterial());
            fprintf(report, "script error: the camera ends inside a block of %.*s, which the near plane hides\n", cast(int) hit.length, hit.ptr);
            status = ExitStatus.failed;
        }
        fprintf(report, "session: steps=%u time=%.2f traveled=%.2f wall=%.1fs%s\n", script.steps, cast(double) game.time.value, cast(double) game.traveled.value, nowSeconds() - start, sessionSuffix(status));
        ledger.end(outcomeOf(status), sliceOf(script.failure.ptr));
    }
    game.release();
    return status;
}

void appendBytes(ref Array!ubyte into, const(void)[] bytes) {
    into.appendAll((cast(const(ubyte)*) bytes.ptr)[0 .. bytes.length]);
}

void perform(uint order, const(NamedScript)[] scripts, const(uint)[] chosen, Content* content, ref Ledger ledger, Worldgen worldgen, Eye eye, ref Array!ubyte into) {
    FILE* report = tmpfile();
    assert(report !is null);
    ledger.clear();
    double start = nowSeconds();
    ExitStatus status = runTest(scripts[chosen[order]], content, ledger, worldgen, report, eye);
    Array!char text;
    text.resize(ftell(report));
    rewind(report);
    text.length = fread(text.ptr, 1, text.length, report);
    fclose(report);
    Result result = Result(ledger.tests.ptr[0], order, cast(uint) ledger.claims.length, cast(uint) ledger.measures.length, cast(uint) ledger.passages.length, cast(uint) ledger.text.length, cast(uint) text.length, nowSeconds() - start, status);
    into.appendBytes((&result)[0 .. 1]);
    into.appendBytes(ledger.claims.slice());
    into.appendBytes(ledger.measures.slice());
    into.appendBytes(ledger.passages.slice());
    into.appendBytes(ledger.text.slice());
    into.appendBytes(text.slice());
    text.release();
}

version (Posix) {
    import core.sys.posix.poll : POLLIN, poll, pollfd;
    import core.sys.posix.sys.wait : waitpid;
    import core.sys.posix.unistd : _exit, alarm, close, fork, pipe, read, write;
    import base.parallel : usableCores;

    version (linux) {
        import core.sys.linux.sys.prctl : PR_SET_PDEATHSIG, prctl;
        import core.sys.posix.signal : SIGKILL;

        void endWithParent() {
            prctl(PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0);
        }
    } else {
        void endWithParent() {
        }
    }

    enum size_t READ_BYTES = 1 << 16;
    enum int NO_DESCRIPTOR = -1;
    enum int WAIT_FOREVER = -1;

    struct Worker {
        Array!ubyte got;
        size_t parsed;
        int process;
    }

    void send(int descriptor, const(void)[] bytes) {
        size_t sent = 0;
        while (sent < bytes.length) {
            ptrdiff_t wrote = write(descriptor, bytes.ptr + sent, bytes.length - sent);
            if (wrote <= 0) {
                _exit(1);
            }
            sent += wrote;
        }
    }

    void work(int jobs, int results, const(NamedScript)[] scripts, const(uint)[] chosen, Content* content, Worldgen worldgen, Eye eye) {
        Ledger ledger;
        Array!ubyte made;
        uint order;
        while (read(jobs, &order, uint.sizeof) == uint.sizeof) {
            made.clear();
            alarm(TEST_HANG_SECONDS);
            perform(order, scripts, chosen, content, ledger, worldgen, eye, made);
            send(results, made.slice());
        }
        _exit(0);
    }

    bool hasWholeResult(ref const Worker worker) {
        size_t left = worker.got.length - worker.parsed;
        if (left < Result.sizeof) {
            return false;
        } else {
            Result result;
            memcpy(&result, worker.got.ptr + worker.parsed, Result.sizeof);
            return left >= result.bytes();
        }
    }

    void takeResults(ref Worker worker, ref Array!Slot slots) {
        while (hasWholeResult(worker)) {
            Result result;
            memcpy(&result, worker.got.ptr + worker.parsed, Result.sizeof);
            Slot* slot = &slots.ptr[result.order];
            slot.bytes.appendAll(worker.got.ptr[worker.parsed .. worker.parsed + result.bytes()]);
            slot.arrival = Arrival.arrived;
            worker.parsed += result.bytes();
        }
        if (worker.parsed == worker.got.length) {
            worker.got.clear();
            worker.parsed = 0;
        }
    }

    void performAll(const(NamedScript)[] scripts, const(uint)[] chosen, Content* content, Worldgen worldgen, Eye eye, ref Array!Slot slots, scope void delegate() arrived) {
        int[2] jobs;
        if (pipe(jobs) != 0) {
            assert(false);
        }
        uint count = lowerOf(higherOf(usableCores() / (1 + TEST_WORKERS), 1u), cast(uint) chosen.length);
        Array!Worker workers;
        Array!pollfd watched;
        foreach (_; 0 .. count) {
            int[2] results;
            if (pipe(results) != 0) {
                assert(false);
            }
            int process = fork();
            if (process < 0) {
                assert(false);
            }
            if (process == 0) {
                endWithParent();
                close(jobs[1]);
                close(results[0]);
                work(jobs[0], results[1], scripts, chosen, content, worldgen, eye);
            }
            close(results[1]);
            workers.append(Worker(Array!ubyte.init, 0, process));
            watched.append(pollfd(results[0], POLLIN, 0));
        }
        close(jobs[0]);
        foreach (order; 0 .. cast(uint) chosen.length) {
            send(jobs[1], (&order)[0 .. 1]);
        }
        close(jobs[1]);
        uint open = count;
        ubyte[READ_BYTES] buffer;
        while (open > 0) {
            poll(watched.ptr, cast(uint) watched.length, WAIT_FOREVER);
            foreach (index, ref watch; watched.slice()) {
                if (watch.revents != 0) {
                    ptrdiff_t got = read(watch.fd, buffer.ptr, buffer.length);
                    if (got > 0) {
                        workers.ptr[index].got.appendAll(buffer[0 .. got]);
                        takeResults(workers.ptr[index], slots);
                    } else {
                        close(watch.fd);
                        watch.fd = NO_DESCRIPTOR;
                        watch.revents = 0;
                        int ended;
                        waitpid(workers.ptr[index].process, &ended, 0);
                        open -= 1;
                    }
                }
            }
            arrived();
        }
        foreach (ref worker; workers.slice()) {
            worker.got.release();
        }
        workers.release();
        watched.release();
    }
} else {
    void performAll(const(NamedScript)[] scripts, const(uint)[] chosen, Content* content, Worldgen worldgen, Eye eye, ref Array!Slot slots, scope void delegate() arrived) {
        Ledger ledger;
        foreach (order; 0 .. cast(uint) chosen.length) {
            Slot* slot = &slots.ptr[order];
            perform(order, scripts, chosen, content, ledger, worldgen, eye, slot.bytes);
            slot.arrival = Arrival.arrived;
            arrived();
        }
        ledger.release();
    }
}

Ran adopt(ref Ledger ledger, ref Slot slot, FILE* progress, ClaimLines lines, const(const(char)[])[] selectors, Reports reports) {
    const(ubyte)* at = slot.bytes.ptr;
    Result result;
    memcpy(&result, at, Result.sizeof);
    at += Result.sizeof;
    uint test = cast(uint) ledger.tests.length;
    uint claimBase = cast(uint) ledger.claims.length;
    uint measureBase = cast(uint) ledger.measures.length;
    uint textBase = cast(uint) ledger.text.length;
    Tested tested = result.tested;
    tested.firstClaim = claimBase;
    tested.failureStart += textBase;
    ledger.tests.append(tested);
    foreach (_; 0 .. result.claims) {
        Claim claim;
        memcpy(&claim, at, Claim.sizeof);
        at += Claim.sizeof;
        claim.test = test;
        claim.firstMeasure += measureBase;
        ledger.claims.append(claim);
    }
    foreach (_; 0 .. result.measures) {
        Kept kept;
        memcpy(&kept, at, Kept.sizeof);
        at += Kept.sizeof;
        kept.textStart += textBase;
        ledger.measures.append(kept);
    }
    foreach (_; 0 .. result.passages) {
        Passage passage;
        memcpy(&passage, at, Passage.sizeof);
        at += Passage.sizeof;
        passage.test = test;
        passage.sceneStart += textBase;
        ledger.passages.append(passage);
    }
    ledger.keepText((cast(const(char)*) at)[0 .. result.text]);
    at += result.text;
    if (reports == Reports.all || result.status != ExitStatus.ok) {
        fwrite(at, 1, result.report, progress);
    }
    if (lines == ClaimLines.shown) {
        writeClaimLines(progress, ledger, test, selectors);
    }
    slot.bytes.release();
    return Ran(result.seconds, result.status);
}

Ran lose(ref Ledger ledger, string name, FILE* progress) {
    ledger.begin(name);
    ledger.end(Outcome.failed, NO_RESULT);
    fprintf(progress, "== %.*s\n%.*s\n", cast(int) name.length, name.ptr, cast(int) NO_RESULT.length, NO_RESULT.ptr);
    return Ran(0, ExitStatus.failed);
}

Ran settle(ref Ledger ledger, ref Slot slot, string name, FILE* progress, ClaimLines lines, const(const(char)[])[] selectors, Reports reports) {
    if (slot.arrival == Arrival.arrived) {
        return adopt(ledger, slot, progress, lines, selectors, reports);
    } else {
        return lose(ledger, name, progress);
    }
}

void writeBrief(const(NamedScript)[] scripts, const(uint)[] chosen, ref Array!Ran ran, FILE* progress) {
    foreach (order, ref one; ran.slice()) {
        if (one.status != ExitStatus.ok) {
            string name = scripts[chosen[order]].name;
            fprintf(progress, "failed: %.*s\n", cast(int) name.length, name.ptr);
        }
    }
    foreach (_; 0 .. lowerOf(SLOWEST_SHOWN, ran.length)) {
        size_t slowest = 0;
        foreach (order, ref one; ran.slice()) {
            if (one.seconds > ran.ptr[slowest].seconds) {
                slowest = order;
            }
        }
        string name = scripts[chosen[slowest]].name;
        fprintf(progress, "slow: %.*s %.1fs\n", cast(int) name.length, name.ptr, ran.ptr[slowest].seconds);
        ran.ptr[slowest].seconds = -double.infinity;
    }
}

Counts runAll(Content* content, ref Ledger ledger, const(NamedScript)[] scripts, const(uint)[] chosen, Worldgen worldgen, Eye eye, FILE* progress, ClaimLines lines, const(const(char)[])[] selectors, Reports reports = Reports.all) {
    Array!Slot slots;
    slots.resize(chosen.length);
    foreach (ref slot; slots.slice()) {
        slot = Slot.init;
    }
    Counts counts;
    Array!Ran ran;
    uint next = 0;
    void adoptArrived() {
        while (next < chosen.length && slots.ptr[next].arrival == Arrival.arrived) {
            ran.append(adopt(ledger, slots.ptr[next], progress, lines, selectors, reports));
            counts.count(ran.ptr[next].status);
            fflush(progress);
            next += 1;
        }
    }
    performAll(scripts, chosen, content, worldgen, eye, slots, &adoptArrived);
    while (next < chosen.length) {
        ran.append(settle(ledger, slots.ptr[next], scripts[chosen[next]].name, progress, lines, selectors, reports));
        counts.count(ran.ptr[next].status);
        next += 1;
    }
    if (reports == Reports.failed) {
        writeBrief(scripts, chosen, ran, progress);
    }
    ran.release();
    fflush(progress);
    slots.release();
    return counts;
}
