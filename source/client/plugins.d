module client.plugins;

import core.stdc.string : strlen;
import base.flags : Readiness;
import base.stdio : fprintf, snprintf, stderr;
import core.stdc.stdlib : malloc;
import core.stdc.string : memcpy;
import base.array : Array;
import common.content.content : USER_SETTINGS;
import common.content.load : loadContent;
import common.content.mods : ModOrder, describe, orderMods;
import common.worldgen.palette : NamedForm, palette;
import plugins.api.api : ENTRY, Entry, Form, MOST_PARAMETERS, Parameter, Registry, RisingKind, RoomRule, Structure, VoidEdge, tagNamed;
import plugins.api.content : Manifest;

enum size_t MAX_PLUGINS = 64;
enum size_t MESSAGE_CAPACITY = 256;
enum size_t MAX_STRUCTURES = 64;
enum size_t MAX_REFUSED = 16;
enum size_t MAX_KINDS = 32;
enum size_t MAX_LANDMARKS = 32;
enum size_t MAX_FORMS = 32;
enum size_t MAX_VOIDS = 32;
enum size_t MAX_ROOM_RULES = 16;
enum size_t PATH_CAPACITY = 4096;
enum string PLUGIN_DIRECTORY = "lib";
enum size_t READ_CHUNK = 4096;

uint worldCount() {
    return cast(uint) registry().allNames().length;
}

const(char)[] worldNameAt(uint index) {
    return registry().allNames()[index];
}

const(char)[] worldTitleAt(uint index) {
    return registry().structures[index].title;
}

uint sceneCount() {
    return cast(uint) registry().allDebugNames().length;
}

const(char)[] sceneNameAt(uint index) {
    return registry().allDebugNames()[index];
}

const(char)[] sceneTitleAt(uint index) {
    return registry().debugStructures[index].title;
}

const(Parameter)[] sceneParametersAt(uint index) {
    return registry().debugStructures[index].parameters;
}

struct Listed {
    Structure structure;
    string title;
    const(Parameter)[] parameters;
}

struct NamedVoid {
    uint tag;
    VoidEdge edge;
    VoidEdge lamps;
}

struct NamedRooms {
    uint ground;
    RoomRule rule;
}

struct Linked {
    string name;
    Entry entry;
}

version (WebAssembly) {
} else version (Windows) {
    import core.stdc.stdio : FILE, fclose, fopen, fread;
    import core.sys.windows.winbase : FindClose, FindFirstFileA, FindNextFileA, GetLastError, GetModuleFileNameA, GetProcAddress, INVALID_HANDLE_VALUE, LoadLibraryA, WIN32_FIND_DATAA;
    import core.sys.windows.windef : HANDLE, HMODULE;

    enum string LIBRARY_SUFFIX = ".dll";

    size_t executablePath(ref char[PATH_CAPACITY] path) {
        uint length = GetModuleFileNameA(null, path.ptr, cast(uint) path.length);
        if (length == path.length) {
            return 0;
        } else {
            foreach (ref character; path[0 .. length]) {
                if (character == '\\') {
                    character = '/';
                }
            }
            return length;
        }
    }
} else version (OSX) {
    import core.stdc.stdio : FILE, fclose, fopen, fread;
    import core.sys.posix.dirent : DIR, closedir, dirent, opendir, readdir;
    import core.sys.posix.dlfcn : RTLD_NOW, dlerror, dlopen, dlsym;
    import core.sys.posix.stdlib : realpath;

    enum string LIBRARY_SUFFIX = ".dylib";

    extern (C) int _NSGetExecutablePath(char* buffer, uint* size) nothrow @nogc;

    size_t executablePath(ref char[PATH_CAPACITY] resolved) {
        char[PATH_CAPACITY] path = 0;
        uint size = cast(uint) path.length;
        int status = _NSGetExecutablePath(path.ptr, &size);
        if (status != 0) {
            return 0;
        } else {
            const(char)* found = realpath(path.ptr, resolved.ptr);
            if (found is null) {
                return 0;
            } else {
                return strlen(resolved.ptr);
            }
        }
    }
} else {
    import core.stdc.stdio : FILE, fclose, fopen, fread;
    import core.sys.posix.dirent : DIR, closedir, dirent, opendir, readdir;
    import core.sys.posix.dlfcn : RTLD_NOW, dlerror, dlopen, dlsym;
    import core.sys.posix.unistd : readlink;

    enum string LIBRARY_SUFFIX = ".so";

    size_t executablePath(ref char[PATH_CAPACITY] path) {
        ptrdiff_t length = readlink("/proc/self/exe", path.ptr, path.length);
        if (length <= 0 || length == path.length) {
            return 0;
        } else {
            return cast(size_t) length;
        }
    }
}

void sortByName(T)(string[] names, T[] items, uint[] owners) {
    foreach (index; 1 .. names.length) {
        string name = names[index];
        T item = items[index];
        uint owner = owners[index];
        size_t at = index;
        while (at > 0 && isOrderedAfter(names[at - 1], name)) {
            names[at] = names[at - 1];
            items[at] = items[at - 1];
            owners[at] = owners[at - 1];
            at -= 1;
        }
        names[at] = name;
        items[at] = item;
        owners[at] = owner;
    }
}

bool isOrderedAfter(const(char)[] a, const(char)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && a[index] == b[index]) {
        index += 1;
    }
    if (index == a.length || index == b.length) {
        return a.length > b.length;
    } else {
        return a[index] > b[index];
    }
}

void moveToFront(T)(const(char)[] name, string[] names, T[] items, uint[] owners) {
    size_t at = 0;
    while (at < names.length && names[at] != name) {
        at += 1;
    }
    if (at < names.length) {
        string found = names[at];
        T item = items[at];
        uint owner = owners[at];
        while (at > 0) {
            names[at] = names[at - 1];
            items[at] = items[at - 1];
            owners[at] = owners[at - 1];
            at -= 1;
        }
        names[0] = found;
        items[0] = item;
        owners[0] = owner;
    }
}

struct Worlds {
    string[MAX_STRUCTURES] names;
    Listed[MAX_STRUCTURES] structures;
    uint[MAX_STRUCTURES] structureOwners;
    size_t count;
    string[MAX_STRUCTURES] debugNames;
    Listed[MAX_STRUCTURES] debugStructures;
    uint[MAX_STRUCTURES] debugOwners;
    size_t debugCount;
    string[MAX_KINDS] kindNames;
    RisingKind[MAX_KINDS] risingKinds;
    uint[MAX_KINDS] kindOwners;
    size_t kindCount;
    string[MAX_LANDMARKS] landmarkNames;
    Structure[MAX_LANDMARKS] landmarks;
    uint[MAX_LANDMARKS] landmarkOwners;
    size_t landmarkCount;
    string[MAX_REFUSED] refusedNames;
    Listed[MAX_REFUSED] refused;
    uint[MAX_REFUSED] refusedOwners;
    size_t refusedCount;
    NamedForm[MAX_FORMS] forms;
    size_t formCount;
    string[MAX_VOIDS] voidNames;
    NamedVoid[MAX_VOIDS] voids;
    uint[MAX_VOIDS] voidOwners;
    size_t voidCount;
    string[MAX_ROOM_RULES] roomNames;
    NamedRooms[MAX_ROOM_RULES] rooms;
    uint[MAX_ROOM_RULES] roomOwners;
    size_t roomCount;
    Manifest[MAX_PLUGINS] manifests;
    const(char)[][MAX_PLUGINS] files;
    size_t pluginCount;
    ModOrder order;

    void enter(const(char)[] file) {
        assert(pluginCount < MAX_PLUGINS);
        manifests[pluginCount] = Manifest.init;
        files[pluginCount] = file;
        pluginCount += 1;
    }

    uint current() const {
        return cast(uint) pluginCount - 1;
    }

    void dropRefused() {
        count = keptOf(order, names[0 .. count], structures[0 .. count], structureOwners[0 .. count]);
        debugCount = keptOf(order, debugNames[0 .. debugCount], debugStructures[0 .. debugCount], debugOwners[0 .. debugCount]);
        kindCount = keptOf(order, kindNames[0 .. kindCount], risingKinds[0 .. kindCount], kindOwners[0 .. kindCount]);
        landmarkCount = keptOf(order, landmarkNames[0 .. landmarkCount], landmarks[0 .. landmarkCount], landmarkOwners[0 .. landmarkCount]);
        voidCount = keptOf(order, voidNames[0 .. voidCount], voids[0 .. voidCount], voidOwners[0 .. voidCount]);
        roomCount = keptOf(order, roomNames[0 .. roomCount], rooms[0 .. roomCount], roomOwners[0 .. roomCount]);
        refusedCount = keptOf(order, refusedNames[0 .. refusedCount], refused[0 .. refusedCount], refusedOwners[0 .. refusedCount]);
    }

    void settle(const(char)[] overrides) {
        order = orderMods(manifests[0 .. pluginCount]);
        loadContent(manifests[0 .. pluginCount], order, overrides, forms[0 .. formCount]);
        foreach (refusal; order.refused.slice()) {
            char[MESSAGE_CAPACITY] buffer;
            const(char)[] message = describe(manifests[0 .. pluginCount], refusal, buffer[]);
            const(char)[] file = files[refusal.mod];
            fprintf(stderr, "%.*s: %.*s\n", cast(int) file.length, file.ptr, cast(int) message.length, message.ptr);
        }
        dropRefused();
    }

    void sort() {
        sortByName(names[0 .. count], structures[0 .. count], structureOwners[0 .. count]);
        moveToFront(palette.world, names[0 .. count], structures[0 .. count], structureOwners[0 .. count]);
        sortByName(debugNames[0 .. debugCount], debugStructures[0 .. debugCount], debugOwners[0 .. debugCount]);
        sortByName(kindNames[0 .. kindCount], risingKinds[0 .. kindCount], kindOwners[0 .. kindCount]);
        sortByName(landmarkNames[0 .. landmarkCount], landmarks[0 .. landmarkCount], landmarkOwners[0 .. landmarkCount]);
    }

    void enterLinked(const(Linked)[] linked) {
        Registry registry = Registry(&this, &add, &addKind, &addLandmark, &declare, &addDebug, &addForm, &addVoid, &addParametric, &addRefused, &addVoidLamps, &addRooms);
        foreach (ref plugin; linked) {
            enter(plugin.name);
            plugin.entry(&registry);
        }
    }

    version (WebAssembly) {
        void gather(const(Linked)[] linked) {
            enterLinked(linked);
            settle(null);
            sort();
        }
    } else {
        void gather(const(Linked)[] linked) {
            char[PATH_CAPACITY] directory = 0;
            size_t length = executablePath(directory);
            while (length > 0 && directory[length - 1] != '/') {
                length -= 1;
            }
            enterLinked(linked);
            if (length == 0) {
                fprintf(stderr, "cannot find the executable's own path, so only the linked plugins are loaded\n");
                settle(null);
                sort();
            } else {
                snprintf(directory.ptr + length, directory.length - length, "%s", USER_SETTINGS.ptr);
                Array!char overrides;
                readWhole(directory.ptr, overrides);
                snprintf(directory.ptr + length, directory.length - length, "%s", PLUGIN_DIRECTORY.ptr);
                gatherFrom(directory.ptr);
                settle(overrides.slice());
                sort();
            }
        }

        void readWhole(const(char)* path, ref Array!char into) {
            FILE* file = fopen(path, "rb");
            if (file !is null) {
                char[READ_CHUNK] chunk;
                size_t got = fread(chunk.ptr, 1, chunk.length, file);
                while (got > 0) {
                    into.appendAll(chunk[0 .. got]);
                    got = fread(chunk.ptr, 1, chunk.length, file);
                }
                fclose(file);
            }
        }

        version (Windows) {
            void gatherFrom(const(char)* path) {
                char[PATH_CAPACITY] pattern = 0;
                snprintf(pattern.ptr, pattern.length, "%s/*%s", path, LIBRARY_SUFFIX.ptr);
                WIN32_FIND_DATAA found;
                HANDLE search = FindFirstFileA(pattern.ptr, &found);
                if (search == INVALID_HANDLE_VALUE) {
                    fprintf(stderr, "found no plugins in '%s'\n", path);
                } else {
                    int more = 1;
                    while (more != 0) {
                        load(path, found.cFileName.ptr[0 .. strlen(found.cFileName.ptr)]);
                        more = FindNextFileA(search, &found);
                    }
                    FindClose(search);
                }
            }

            void load(const(char)* directory, const(char)[] file) {
                char[PATH_CAPACITY] path = 0;
                snprintf(path.ptr, path.length, "%s/%.*s", directory, cast(int) file.length, file.ptr);
                HMODULE library = LoadLibraryA(path.ptr);
                if (library is null) {
                    fprintf(stderr, "cannot load the plugin '%s': error %u\n", path.ptr, GetLastError());
                } else {
                    enterLoaded(path.ptr, file, cast(Entry) GetProcAddress(library, ENTRY.ptr));
                }
            }
        } else {
            void gatherFrom(const(char)* path) {
                DIR* directory = opendir(path);
                if (directory is null) {
                    fprintf(stderr, "cannot open the plugin directory '%s'\n", path);
                } else {
                    dirent* entry = readdir(directory);
                    while (entry !is null) {
                        const(char)[] name = entry.d_name.ptr[0 .. strlen(entry.d_name.ptr)];
                        if (name.length > LIBRARY_SUFFIX.length && name[$ - LIBRARY_SUFFIX.length .. $] == LIBRARY_SUFFIX) {
                            load(path, name);
                        }
                        entry = readdir(directory);
                    }
                    closedir(directory);
                }
            }

            void load(const(char)* directory, const(char)[] file) {
                char[PATH_CAPACITY] path = 0;
                snprintf(path.ptr, path.length, "%s/%.*s", directory, cast(int) file.length, file.ptr);
                void* library = dlopen(path.ptr, RTLD_NOW);
                if (library is null) {
                    fprintf(stderr, "cannot load the plugin '%s': %s\n", path.ptr, dlerror());
                } else {
                    enterLoaded(path.ptr, file, cast(Entry) dlsym(library, ENTRY.ptr));
                }
            }
        }

        void enterLoaded(const(char)* path, const(char)[] file, Entry plugin) {
            if (plugin is null) {
                fprintf(stderr, "the plugin '%s' has no '%s'; it may have been built against another version of the API\n", path, ENTRY.ptr);
            } else {
                Registry registry = Registry(&this, &add, &addKind, &addLandmark, &declare, &addDebug, &addForm, &addVoid, &addParametric, &addRefused, &addVoidLamps, &addRooms);
                enter(keptName(file));
                plugin(&registry);
            }
        }
    }

    const(string)[] allNames() const return {
        return names[0 .. count];
    }

    const(string)[] allDebugNames() const return {
        return debugNames[0 .. debugCount];
    }

    Structure findWorld(const(char)[] name) const {
        return structureNamed(names[0 .. count], structures[0 .. count], name);
    }

    Structure findDebug(const(char)[] name) const {
        Structure scene = structureNamed(debugNames[0 .. debugCount], debugStructures[0 .. debugCount], name);
        if (scene !is null) {
            return scene;
        } else {
            return structureNamed(refusedNames[0 .. refusedCount], refused[0 .. refusedCount], name);
        }
    }

    const(Parameter)[] parametersOf(const(char)[] name) const return {
        size_t index = 0;
        while (index < debugCount && debugNames[index] != name) {
            index += 1;
        }
        if (index < debugCount) {
            return debugStructures[index].parameters;
        } else {
            return null;
        }
    }

    const(NamedVoid)* findVoid(uint tag) const return {
        size_t index = 0;
        while (index < voidCount && voids[index].tag != tag) {
            index += 1;
        }
        if (index < voidCount) {
            return &voids[index];
        } else {
            return null;
        }
    }

    RoomRule roomsOf(uint ground) const {
        size_t index = 0;
        while (index < roomCount && rooms[index].ground != ground) {
            index += 1;
        }
        if (index < roomCount) {
            return rooms[index].rule;
        } else {
            return null;
        }
    }

    Structure find(const(char)[] name) const {
        Structure world = findWorld(name);
        if (world !is null) {
            return world;
        } else {
            return findDebug(name);
        }
    }
}

Structure structureNamed(const(string)[] names, const(Listed)[] structures, const(char)[] name) {
    size_t index = 0;
    while (index < names.length && names[index] != name) {
        index += 1;
    }
    if (index < names.length) {
        return structures[index].structure;
    } else {
        return null;
    }
}

size_t keptOf(T)(ref ModOrder order, string[] names, T[] items, uint[] owners) {
    size_t kept = 0;
    foreach (index; 0 .. names.length) {
        if (!order.isRefused(owners[index])) {
            names[kept] = names[index];
            items[kept] = items[index];
            owners[kept] = owners[index];
            kept += 1;
        }
    }
    return kept;
}

void add(const(Registry)* registry, const(char)* name, const(char)* title, Structure world) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.count == MAX_STRUCTURES) {
        fprintf(stderr, "too many worlds, '%s' is left out (at most %zu)\n", name, MAX_STRUCTURES);
    } else {
        worlds.names[worlds.count] = cast(string) name[0 .. strlen(name)];
        worlds.structures[worlds.count] = Listed(world, cast(string) title[0 .. strlen(title)]);
        worlds.structureOwners[worlds.count] = worlds.current();
        worlds.count += 1;
    }
}

void addDebug(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure) {
    addParametric(registry, name, title, structure, null);
}

void addParametric(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure, const(Parameter)[] parameters) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (parameters.length > MOST_PARAMETERS) {
        fprintf(stderr, "the debug structure '%s' has too many parameters, so it is left out (at most %zu)\n", name, cast(size_t) MOST_PARAMETERS);
    } else if (worlds.debugCount == MAX_STRUCTURES) {
        fprintf(stderr, "too many debug structures, '%s' is left out (at most %zu)\n", name, MAX_STRUCTURES);
    } else {
        worlds.debugNames[worlds.debugCount] = cast(string) name[0 .. strlen(name)];
        worlds.debugStructures[worlds.debugCount] = Listed(structure, cast(string) title[0 .. strlen(title)], parameters);
        worlds.debugOwners[worlds.debugCount] = worlds.current();
        worlds.debugCount += 1;
    }
}

void addRefused(const(Registry)* registry, const(char)* name, Structure structure) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.refusedCount == MAX_REFUSED) {
        fprintf(stderr, "too many refused structures, '%s' is left out (at most %zu)\n", name, MAX_REFUSED);
    } else {
        worlds.refusedNames[worlds.refusedCount] = cast(string) name[0 .. strlen(name)];
        worlds.refused[worlds.refusedCount] = Listed(structure);
        worlds.refusedOwners[worlds.refusedCount] = worlds.current();
        worlds.refusedCount += 1;
    }
}

void addKind(const(Registry)* registry, const(char)* name, const(RisingKind)* kind) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.kindCount == MAX_KINDS) {
        fprintf(stderr, "too many rising kinds, '%s' is left out (at most %zu)\n", name, MAX_KINDS);
    } else {
        worlds.kindNames[worlds.kindCount] = cast(string) name[0 .. strlen(name)];
        worlds.risingKinds[worlds.kindCount] = *kind;
        worlds.kindOwners[worlds.kindCount] = worlds.current();
        worlds.kindCount += 1;
    }
}

void addLandmark(const(Registry)* registry, const(char)* name, Structure landmark) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.landmarkCount == MAX_LANDMARKS) {
        fprintf(stderr, "too many landmarks, '%s' is left out (at most %zu)\n", name, MAX_LANDMARKS);
    } else {
        worlds.landmarkNames[worlds.landmarkCount] = cast(string) name[0 .. strlen(name)];
        worlds.landmarks[worlds.landmarkCount] = landmark;
        worlds.landmarkOwners[worlds.landmarkCount] = worlds.current();
        worlds.landmarkCount += 1;
    }
}

void addForm(const(Registry)* registry, const(char)* name, const(Form)* form) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.formCount == MAX_FORMS) {
        fprintf(stderr, "too many tree forms, '%s' is left out (at most %zu)\n", name, MAX_FORMS);
    } else {
        worlds.forms[worlds.formCount] = NamedForm(name[0 .. strlen(name)], *form);
        worlds.formCount += 1;
    }
}

void addVoid(const(Registry)* registry, const(char)* name, VoidEdge edge) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.voidCount == MAX_VOIDS) {
        fprintf(stderr, "too many void worlds, '%s' is left out (at most %zu)\n", name, MAX_VOIDS);
    } else {
        worlds.voidNames[worlds.voidCount] = cast(string) name[0 .. strlen(name)];
        worlds.voids[worlds.voidCount] = NamedVoid(tagNamed(name[0 .. strlen(name)]), edge, null);
        worlds.voidOwners[worlds.voidCount] = worlds.current();
        worlds.voidCount += 1;
    }
}

void addVoidLamps(const(Registry)* registry, const(char)* name, VoidEdge lamps) {
    Worlds* worlds = cast(Worlds*) registry.host;
    uint tag = tagNamed(name[0 .. strlen(name)]);
    size_t index = 0;
    while (index < worlds.voidCount && !(worlds.voids[index].tag == tag && worlds.voidOwners[index] == worlds.current())) {
        index += 1;
    }
    if (index == worlds.voidCount) {
        fprintf(stderr, "the lamps of '%s' are left out: the same plugin adds the void world first\n", name);
    } else {
        worlds.voids[index].lamps = lamps;
    }
}

void addRooms(const(Registry)* registry, const(char)* ground, RoomRule rule) {
    Worlds* worlds = cast(Worlds*) registry.host;
    const(char)[] name = ground[0 .. strlen(ground)];
    if (worlds.roomCount == MAX_ROOM_RULES) {
        fprintf(stderr, "too many room rules, the one for '%s' is left out (at most %zu)\n", ground, MAX_ROOM_RULES);
    } else if (worlds.roomsOf(tagNamed(name)) !is null) {
        fprintf(stderr, "the rooms of '%s' have a rule already, so a second is left out\n", ground);
    } else {
        worlds.roomNames[worlds.roomCount] = cast(string) name;
        worlds.rooms[worlds.roomCount] = NamedRooms(tagNamed(name), rule);
        worlds.roomOwners[worlds.roomCount] = worlds.current();
        worlds.roomCount += 1;
    }
}

void declare(const(Registry)* registry, const(Manifest)* manifest) {
    Worlds* worlds = cast(Worlds*) registry.host;
    worlds.manifests[worlds.current()] = *manifest;
}

const(char)[] keptName(const(char)[] file) {
    char* copy = cast(char*) malloc(file.length + 1);
    memcpy(copy, file.ptr, file.length);
    copy[file.length] = 0;
    return copy[0 .. file.length];
}

__gshared Worlds gathered;
__gshared Readiness gatheredState;

void gatherWorlds(const(Linked)[] linked) {
    gathered.gather(linked);
    gatheredState = Readiness.ready;
}

ref const(Worlds) registry() {
    assert(gatheredState == Readiness.ready);
    return gathered;
}
