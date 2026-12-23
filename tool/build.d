module build;

import core.stdc.stdio : FILE, fgets, fprintf, stderr;
import core.sys.posix.stdio : pclose, popen;
import core.stdc.stdlib : exit, malloc;
import core.stdc.string : memcpy, strlen;
import core.sys.posix.dirent : DIR, closedir, dirent, opendir, readdir;
import core.sys.posix.sys.stat : S_IFDIR, S_IFMT, S_IFREG, stat, stat_t;
import core.sys.posix.sys.wait : waitpid;
import core.sys.posix.unistd : execvp, fork, pid_t;
import base.array : Array;

enum int TERM_SIGNAL_BITS = 0x7f;
enum int EXIT_STATUS_BITS = 0xff00;
enum size_t LINE_CAPACITY = 4096;
enum size_t BATCHES = 8;
enum int USAGE_STATUS = 2;
enum size_t DESCRIBED = 9;
enum uint IMPORT_DEPTH = 2;
enum string OBJECTS = "build/obj/";
enum string PLUGINS = "dub build -q -b release --compiler=ldc2 -c plugins";
enum string DESCRIBE = "dub describe -q -b release --compiler=ldc2 --data=dflags --data=versions --data=import-paths --data=string-import-paths --data=lflags --data=libs --data=target-path --data=target-name --data=source-files --data=pre-build-commands --data-list -c ";
immutable string[5] RELEASE_FLAGS = ["-betterC", "-release", "-O3", "-enable-inlining", "-c"];

enum Outcome : int {
    done,
    failed,
}

char* zeroed(const(char)[] text) {
    char* made = cast(char*) malloc(text.length + 1);
    memcpy(made, text.ptr, text.length);
    made[text.length] = 0;
    return made;
}

char* joined(const(char)[] first, const(char)[] second) {
    char* made = cast(char*) malloc(first.length + second.length + 1);
    memcpy(made, first.ptr, first.length);
    memcpy(made + first.length, second.ptr, second.length);
    made[first.length + second.length] = 0;
    return made;
}

const(char)[] sliceOf(const(char)* text) {
    return text[0 .. strlen(text)];
}

struct Groups {
    Array!(const(char)[]) items;
    Array!size_t starts;

    const(char[])[] group(size_t index) const {
        if (index >= starts.length) {
            return items.slice()[0 .. 0];
        } else if (index + 1 < starts.length) {
            return items.slice()[starts.ptr[index] .. starts.ptr[index + 1]];
        } else {
            return items.slice()[starts.ptr[index] .. $];
        }
    }
}

Outcome describe(const(char)* command, ref Groups groups) {
    FILE* pipe = popen(command, "r");
    if (pipe is null) {
        return Outcome.failed;
    } else {
        char[LINE_CAPACITY] line;
        groups.starts.append(0);
        while (fgets(line.ptr, cast(int) line.length, pipe) !is null) {
            size_t length = strlen(line.ptr);
            while (length > 0 && (line[length - 1] == '\n' || line[length - 1] == '\r')) {
                length -= 1;
            }
            if (length == 0) {
                groups.starts.append(groups.items.length);
            } else {
                groups.items.append(sliceOf(zeroed(line[0 .. length])));
            }
        }
        if (pclose(pipe) != 0 || groups.starts.length < DESCRIBED) {
            return Outcome.failed;
        } else {
            return Outcome.done;
        }
    }
}

long modifiedAt(const(char)[] path) {
    stat_t info;
    if (stat(zeroed(path), &info) != 0) {
        return -1;
    } else {
        return info.st_mtime;
    }
}

long sizeOf(const(char)[] path) {
    stat_t info;
    if (stat(zeroed(path), &info) != 0) {
        return 0;
    } else {
        return info.st_size;
    }
}

long newestIn(const(char)[] directory) {
    long newest = -1;
    DIR* listing = opendir(zeroed(directory));
    if (listing !is null) {
        dirent* entry = readdir(listing);
        while (entry !is null) {
            stat_t info;
            if (stat(joined(directory, sliceOf(entry.d_name.ptr)), &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG && info.st_mtime > newest) {
                newest = info.st_mtime;
            }
            entry = readdir(listing);
        }
        closedir(listing);
    }
    return newest;
}

long higherOf(long a, long b) {
    if (a > b) {
        return a;
    } else {
        return b;
    }
}

const(char)[] parentOf(const(char)[] directory) {
    size_t end = directory.length;
    if (end > 0 && directory[end - 1] == '/') {
        end -= 1;
    }
    while (end > 0 && directory[end - 1] != '/') {
        end -= 1;
    }
    return directory[0 .. end];
}

bool isSourceName(const(char)[] name) {
    return name.length > 2 && name[$ - 2 .. $] == ".d";
}

long newestModuleUnder(const(char)[] directory, uint depth) {
    long newest = -1;
    DIR* listing = opendir(zeroed(directory));
    if (listing !is null) {
        dirent* entry = readdir(listing);
        while (entry !is null) {
            const(char)[] name = sliceOf(entry.d_name.ptr);
            stat_t info;
            const(char)* path = joined(directory, name);
            if (name[0] != '.' && stat(path, &info) == 0) {
                if ((info.st_mode & S_IFMT) == S_IFDIR && depth > 0) {
                    newest = higherOf(newest, newestModuleUnder(sliceOf(joined(sliceOf(path), "/")), depth - 1));
                } else if ((info.st_mode & S_IFMT) == S_IFREG && isSourceName(name) && info.st_mtime > newest) {
                    newest = info.st_mtime;
                }
            }
            entry = readdir(listing);
        }
        closedir(listing);
    }
    return newest;
}

long newestImported(const(char[])[] dflags) {
    long newest = -1;
    foreach (flag; dflags) {
        if (flag.length > 2 && flag[0 .. 2] == "-I") {
            newest = higherOf(newest, newestModuleUnder(sliceOf(joined(flag[2 .. $], "/")), IMPORT_DEPTH));
        }
    }
    return newest;
}

long newestSource(const(char[])[] sources, const(char[])[] strings) {
    long newest = -1;
    foreach (source; sources) {
        long at = modifiedAt(source);
        if (at > newest) {
            newest = at;
        }
    }
    foreach (directory; strings) {
        long at = higherOf(newestIn(directory), newestIn(parentOf(directory)));
        if (at > newest) {
            newest = at;
        }
    }
    return newest;
}

Outcome spawned(const(char)*[] arguments, ref pid_t child) {
    child = fork();
    if (child < 0) {
        return Outcome.failed;
    } else if (child == 0) {
        execvp(arguments[0], cast(char**) arguments.ptr);
        exit(127);
        return Outcome.failed;
    } else {
        return Outcome.done;
    }
}

Outcome waited(pid_t child) {
    int status;
    waitpid(child, &status, 0);
    if ((status & TERM_SIGNAL_BITS) == 0 && (status & EXIT_STATUS_BITS) == 0) {
        return Outcome.done;
    } else {
        return Outcome.failed;
    }
}

Outcome ran(const(char)*[] arguments) {
    pid_t child;
    if (spawned(arguments, child) == Outcome.failed) {
        return Outcome.failed;
    } else {
        return waited(child);
    }
}

struct Batch {
    Array!size_t files;
    long bytes;
}

size_t lightestOf(ref Batch[BATCHES] batches) {
    size_t lightest = 0;
    foreach (index; 1 .. BATCHES) {
        if (batches[index].bytes < batches[lightest].bytes) {
            lightest = index;
        }
    }
    return lightest;
}

void spread(const(char[])[] sources, ref Batch[BATCHES] batches) {
    Array!long sizes;
    foreach (source; sources) {
        sizes.append(sizeOf(source));
    }
    foreach (_; 0 .. sources.length) {
        size_t largest = 0;
        foreach (index; 1 .. sources.length) {
            if (sizes.ptr[index] > sizes.ptr[largest]) {
                largest = index;
            }
        }
        Batch* into = &batches[lightestOf(batches)];
        into.files.append(largest);
        into.bytes += sizes.ptr[largest];
        sizes.ptr[largest] = -1;
    }
    sizes.release();
}

void addEach(ref Array!(const(char)*) arguments, string prefix, const(char[])[] values) {
    foreach (value; values) {
        arguments.append(joined(prefix, value));
    }
}

Outcome compile(const(char[])[] sources, ref const Groups groups, const(char)[] folder, ref Array!(const(char)*) objects) {
    Array!(const(char)*) common;
    common.append(zeroed("ldc2"));
    foreach (flag; RELEASE_FLAGS) {
        common.append(zeroed(flag));
    }
    addEach(common, "", groups.group(0));
    addEach(common, "-d-version=", groups.group(1));
    addEach(common, "-I", groups.group(2));
    addEach(common, "-J", groups.group(3));
    Batch[BATCHES] batches;
    spread(sources, batches);
    pid_t[BATCHES] children;
    size_t started = 0;
    Outcome compiled = Outcome.done;
    foreach (index, ref batch; batches) {
        if (batch.files.length > 0 && compiled == Outcome.done) {
            char[2] letter = [cast(char)('a' + index), 0];
            char* object = joined(folder, joined(letter[0 .. 1], ".o")[0 .. 3]);
            objects.append(object);
            Array!(const(char)*) arguments;
            arguments.appendAll(common.slice());
            arguments.append(joined("-of=", sliceOf(object)));
            foreach (file; batch.files.slice()) {
                arguments.append(zeroed(sources[file]));
            }
            arguments.append(null);
            compiled = spawned(arguments.slice(), children[started]);
            if (compiled == Outcome.done) {
                started += 1;
            }
        }
    }
    foreach (child; children[0 .. started]) {
        if (waited(child) == Outcome.failed) {
            compiled = Outcome.failed;
        }
    }
    return compiled;
}

Outcome link(ref const Groups groups, const(char)[] target, ref Array!(const(char)*) objects) {
    Array!(const(char)*) arguments;
    arguments.append(zeroed("ldc2"));
    arguments.append(zeroed("-betterC"));
    arguments.append(joined("-of=", target));
    arguments.appendAll(objects.slice());
    addEach(arguments, "-L", groups.group(4));
    addEach(arguments, "-L-l", groups.group(5));
    arguments.append(null);
    return ran(arguments.slice());
}

Outcome ranInShell(const(char)[] step) {
    const(char)*[4] command = [zeroed("sh"), zeroed("-c"), zeroed(step), null];
    Outcome outcome = ran(command[]);
    if (outcome == Outcome.failed) {
        fprintf(stderr, "build: %s failed\n", command[2]);
    }
    return outcome;
}

Outcome prepare(const(char)[] folder, const(char[])[] steps) {
    const(char)*[4] making = [zeroed("mkdir"), zeroed("-p"), zeroed(folder), null];
    Outcome outcome = ran(making[]);
    size_t index = 0;
    while (outcome == Outcome.done && index < steps.length) {
        outcome = ranInShell(steps[index]);
        index += 1;
    }
    return outcome;
}

const(char)[] targetOf(ref const Groups groups) {
    return sliceOf(joined(groups.group(6)[0], groups.group(7)[0]));
}

bool isCurrent(ref const Groups groups) {
    long built = modifiedAt(targetOf(groups));
    return built >= 0 && built > higherOf(newestSource(groups.group(8), groups.group(3)), newestImported(groups.group(0)));
}

Outcome rebuild(const(char)[] configuration, ref const Groups groups) {
    const(char)[] folder = sliceOf(joined(joined(OBJECTS, configuration)[0 .. OBJECTS.length + configuration.length], "/"));
    Array!(const(char)*) objects;
    if (prepare(folder, groups.group(9)) == Outcome.failed) {
        return Outcome.failed;
    } else if (compile(groups.group(8), groups, folder, objects) == Outcome.failed) {
        fprintf(stderr, "build: compiling failed\n");
        return Outcome.failed;
    } else if (link(groups, targetOf(groups), objects) == Outcome.failed) {
        fprintf(stderr, "build: linking failed\n");
        return Outcome.failed;
    } else {
        return Outcome.done;
    }
}

Outcome build(const(char)[] configuration) {
    Groups groups;
    if (ranInShell(PLUGINS) == Outcome.failed) {
        return Outcome.failed;
    } else if (describe(joined(DESCRIBE, configuration), groups) == Outcome.failed) {
        fprintf(stderr, "build: dub describe failed\n");
        return Outcome.failed;
    } else if (isCurrent(groups)) {
        return Outcome.done;
    } else {
        return rebuild(configuration, groups);
    }
}

extern (C) int main(int count, const(char)** given) {
    if (count != 2) {
        fprintf(stderr, "usage: build <configuration>\n");
        return USAGE_STATUS;
    } else {
        return build(sliceOf(given[1]));
    }
}
