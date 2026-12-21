module client.plugins;

import core.stdc.stdlib : calloc, malloc;
import core.stdc.string : memcpy, strlen;
import base.array : Array;
import base.stdio : fprintf, snprintf, stderr;
import common.content.content : USER_SETTINGS;
import common.content.load : Loaded, loadContent;
import common.content.mods : ModOrder, describe, orderMods;
import common.worldgen.palette : NamedForm;
import contract.api : ENTRY, Structure;
import contract.content : Manifest;
import contract.grounds : RisingKind, RoomRule, VoidEdge;
import contract.registry : Choices, Entered, Entry, Form, MOST_PARAMETERS, Parameter, Registry;
import contract.tags : tagNamed;

enum size_t MOST_PLUGINS = 64;
enum size_t MESSAGE_CAPACITY = 256;
enum size_t MOST_STRUCTURES = 64;
enum size_t MOST_REFUSED = 16;
enum size_t MOST_KINDS = 32;
enum size_t MOST_LANDMARKS = 32;
enum size_t MOST_FORMS = 32;
enum size_t MOST_VOIDS = 32;
enum size_t MOST_ROOM_RULES = 16;
enum size_t PATH_CAPACITY = 4096;
enum string PLUGIN_DIRECTORY = "lib";
enum size_t READ_CHUNK = 4096;

struct Listed {
    Structure structure;
    string title;
    const(Parameter)[] parameters;
}

struct NamedVoid {
    uint tag;
    VoidEdge edge;
    VoidEdge lamps;
    const(void)* state;
}

struct NamedRooms {
    uint ground;
    RoomRule rule;
    void* state;
}

struct Found {
    Structure structure;
    const(void)* state;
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

struct Registered(T, size_t capacity) {
    string[capacity] names;
    T[capacity] items;
    uint[capacity] owners;
    size_t count;

    bool isFull() const {
        return count == capacity;
    }

    bool has(const(char)[] name) const {
        size_t index = 0;
        while (index < count && names[index] != name) {
            index += 1;
        }
        return index < count;
    }

    void add(string name, T item, uint owner) {
        names[count] = name;
        items[count] = item;
        owners[count] = owner;
        count += 1;
    }

    const(string)[] allNames() const return {
        return names[0 .. count];
    }

    const(T)[] all() const return {
        return items[0 .. count];
    }

    void dropRefused(ref ModOrder order) {
        size_t kept = 0;
        foreach (index; 0 .. count) {
            if (!order.isRefused(owners[index])) {
                names[kept] = names[index];
                items[kept] = items[index];
                owners[kept] = owners[index];
                kept += 1;
            }
        }
        count = kept;
    }

    void sortByName() {
        foreach (index; 1 .. count) {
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

    void moveToFront(const(char)[] name) {
        size_t at = 0;
        while (at < count && names[at] != name) {
            at += 1;
        }
        if (at < count) {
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
}

struct Worlds {
    Registered!(Listed, MOST_STRUCTURES) structures;
    Registered!(Listed, MOST_STRUCTURES) scenes;
    Registered!(RisingKind, MOST_KINDS) kinds;
    Registered!(Structure, MOST_LANDMARKS) landmarks;
    Registered!(Listed, MOST_REFUSED) refused;
    Registered!(NamedVoid, MOST_VOIDS) voids;
    Registered!(NamedRooms, MOST_ROOM_RULES) rooms;
    NamedForm[MOST_FORMS] forms;
    size_t formCount;
    Manifest[MOST_PLUGINS] manifests;
    const(char)[][MOST_PLUGINS] files;
    void*[MOST_PLUGINS] states;
    size_t pluginCount;
    ModOrder order;
    Loaded loaded;

    uint worldCount() const {
        return cast(uint) structures.count;
    }

    const(char)[] worldNameAt(uint index) const {
        return structures.names[index];
    }

    const(char)[] worldTitleAt(uint index) const {
        return structures.items[index].title;
    }

    uint sceneCount() const {
        return cast(uint) scenes.count;
    }

    const(char)[] sceneNameAt(uint index) const {
        return scenes.names[index];
    }

    const(char)[] sceneTitleAt(uint index) const {
        return scenes.items[index].title;
    }

    const(Parameter)[] sceneParametersAt(uint index) const {
        return scenes.items[index].parameters;
    }

    const(void)* stateOf(uint owner) const {
        return states[owner];
    }

    void enter(const(char)[] file) {
        assert(pluginCount < MOST_PLUGINS);
        manifests[pluginCount] = Manifest.init;
        files[pluginCount] = file;
        pluginCount += 1;
    }

    uint current() const {
        return cast(uint) pluginCount - 1;
    }

    bool hasForm(const(char)[] name) const {
        size_t index = 0;
        while (index < formCount && forms[index].name != name) {
            index += 1;
        }
        return index < formCount;
    }

    void dropRefused() {
        structures.dropRefused(order);
        scenes.dropRefused(order);
        kinds.dropRefused(order);
        landmarks.dropRefused(order);
        voids.dropRefused(order);
        rooms.dropRefused(order);
        refused.dropRefused(order);
    }

    Registry registryOf() {
        return Registry(&this, &add, &addKind, &addLandmark, &declare, &addDebug, &addForm, &addVoid, &addParametric, &addRefused, &addVoidLamps, &addRooms);
    }

    void settle(const(char)[] overrides) {
        order = orderMods(manifests[0 .. pluginCount]);
        foreach (index; 0 .. pluginCount) {
            if (manifests[index].stateBytes > 0) {
                states[index] = calloc(1, manifests[index].stateBytes);
            }
        }
        loadContent(loaded, manifests[0 .. pluginCount], order, overrides, forms[0 .. formCount], states[0 .. pluginCount]);
        foreach (refusal; order.refused.slice()) {
            char[MESSAGE_CAPACITY] buffer;
            const(char)[] message = describe(manifests[0 .. pluginCount], refusal, buffer[]);
            const(char)[] file = files[refusal.mod];
            fprintf(stderr, "%.*s: %.*s\n", cast(int) file.length, file.ptr, cast(int) message.length, message.ptr);
        }
        dropRefused();
    }

    void sort() {
        structures.sortByName();
        structures.moveToFront(loaded.palette.world);
        scenes.sortByName();
        kinds.sortByName();
        landmarks.sortByName();
    }

    void enterLinked(const(Linked)[] linked) {
        Registry registry = registryOf();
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
                Registry registry = registryOf();
                enter(keptName(file));
                plugin(&registry);
            }
        }
    }

    const(string)[] allNames() const return {
        return structures.allNames();
    }

    const(string)[] allDebugNames() const return {
        return scenes.allNames();
    }

    Found findWorld(const(char)[] name) const {
        return foundIn(structures, name);
    }

    Found findDebug(const(char)[] name) const {
        Found scene = foundIn(scenes, name);
        if (scene.structure !is null) {
            return scene;
        } else {
            return foundIn(refused, name);
        }
    }

    Found foundIn(size_t capacity)(ref const Registered!(Listed, capacity) listed, const(char)[] name) const {
        size_t index = 0;
        while (index < listed.count && listed.names[index] != name) {
            index += 1;
        }
        if (index < listed.count) {
            return Found(listed.items[index].structure, states[listed.owners[index]]);
        } else {
            return Found.init;
        }
    }

    Found landmarkAt(uint index) const {
        return Found(landmarks.items[index], states[landmarks.owners[index]]);
    }

    const(void)* kindStateOf(uint index) const {
        return states[kinds.owners[index]];
    }

    const(Parameter)[] parametersOf(const(char)[] name) const return {
        size_t index = 0;
        while (index < scenes.count && scenes.names[index] != name) {
            index += 1;
        }
        if (index < scenes.count) {
            return scenes.items[index].parameters;
        } else {
            return null;
        }
    }

    NamedVoid findVoid(uint tag) const {
        size_t index = 0;
        while (index < voids.count && voids.items[index].tag != tag) {
            index += 1;
        }
        if (index < voids.count) {
            NamedVoid found = voids.items[index];
            found.state = states[voids.owners[index]];
            return found;
        } else {
            return NamedVoid.init;
        }
    }

    NamedRooms roomsOf(uint ground) const {
        size_t index = 0;
        while (index < rooms.count && rooms.items[index].ground != ground) {
            index += 1;
        }
        if (index < rooms.count) {
            return NamedRooms(rooms.items[index].ground, rooms.items[index].rule, cast(void*) states[rooms.owners[index]]);
        } else {
            return NamedRooms.init;
        }
    }

    Found find(const(char)[] name) const {
        Found world = findWorld(name);
        if (world.structure !is null) {
            return world;
        } else {
            return findDebug(name);
        }
    }
}

void add(const(Registry)* registry, const(char)* name, const(char)* title, Structure world) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.structures.isFull()) {
        fprintf(stderr, "too many worlds, '%s' is left out (at most %zu)\n", name, MOST_STRUCTURES);
    } else if (worlds.structures.has(name[0 .. strlen(name)])) {
        fprintf(stderr, "a world named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.structures.add(cast(string) name[0 .. strlen(name)], Listed(world, cast(string) title[0 .. strlen(title)]), worlds.current());
    }
}

void addDebug(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure) {
    addParametric(registry, name, title, structure, null);
}

void addParametric(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure, const(Parameter)[] parameters) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (parameters.length > MOST_PARAMETERS) {
        fprintf(stderr, "the debug structure '%s' has too many parameters, so it is left out (at most %zu)\n", name, cast(size_t) MOST_PARAMETERS);
    } else if (worlds.scenes.isFull()) {
        fprintf(stderr, "too many debug structures, '%s' is left out (at most %zu)\n", name, MOST_STRUCTURES);
    } else if (worlds.scenes.has(name[0 .. strlen(name)])) {
        fprintf(stderr, "a debug structure named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.scenes.add(cast(string) name[0 .. strlen(name)], Listed(structure, cast(string) title[0 .. strlen(title)], parameters), worlds.current());
    }
}

void addRefused(const(Registry)* registry, const(char)* name, Structure structure) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.refused.isFull()) {
        fprintf(stderr, "too many refused structures, '%s' is left out (at most %zu)\n", name, MOST_REFUSED);
    } else if (worlds.refused.has(name[0 .. strlen(name)])) {
        fprintf(stderr, "a refused structure named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.refused.add(cast(string) name[0 .. strlen(name)], Listed(structure), worlds.current());
    }
}

void addKind(const(Registry)* registry, const(char)* name, const(RisingKind)* kind) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.kinds.isFull()) {
        fprintf(stderr, "too many rising kinds, '%s' is left out (at most %zu)\n", name, MOST_KINDS);
    } else if (worlds.kinds.has(name[0 .. strlen(name)])) {
        fprintf(stderr, "a rising kind named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.kinds.add(cast(string) name[0 .. strlen(name)], *kind, worlds.current());
    }
}

void addLandmark(const(Registry)* registry, const(char)* name, Structure landmark) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.landmarks.isFull()) {
        fprintf(stderr, "too many landmarks, '%s' is left out (at most %zu)\n", name, MOST_LANDMARKS);
    } else if (worlds.landmarks.has(name[0 .. strlen(name)])) {
        fprintf(stderr, "a landmark named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.landmarks.add(cast(string) name[0 .. strlen(name)], landmark, worlds.current());
    }
}

void addForm(const(Registry)* registry, const(char)* name, const(Form)* form) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.formCount == MOST_FORMS) {
        fprintf(stderr, "too many tree forms, '%s' is left out (at most %zu)\n", name, MOST_FORMS);
    } else if (worlds.hasForm(name[0 .. strlen(name)])) {
        fprintf(stderr, "a tree form named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.forms[worlds.formCount] = NamedForm(name[0 .. strlen(name)], *form);
        worlds.formCount += 1;
    }
}

void addVoid(const(Registry)* registry, const(char)* name, VoidEdge edge) {
    Worlds* worlds = cast(Worlds*) registry.host;
    if (worlds.voids.isFull()) {
        fprintf(stderr, "too many void worlds, '%s' is left out (at most %zu)\n", name, MOST_VOIDS);
    } else if (worlds.voids.has(name[0 .. strlen(name)])) {
        fprintf(stderr, "a void world named '%s' is added already, so a second is left out\n", name);
    } else {
        worlds.voids.add(cast(string) name[0 .. strlen(name)], NamedVoid(tagNamed(name[0 .. strlen(name)]), edge, null, null), worlds.current());
    }
}

void addVoidLamps(const(Registry)* registry, const(char)* name, VoidEdge lamps) {
    Worlds* worlds = cast(Worlds*) registry.host;
    uint tag = tagNamed(name[0 .. strlen(name)]);
    size_t index = 0;
    while (index < worlds.voids.count && !(worlds.voids.items[index].tag == tag && worlds.voids.owners[index] == worlds.current())) {
        index += 1;
    }
    if (index == worlds.voids.count) {
        fprintf(stderr, "the lamps of '%s' are left out: the same plugin adds the void world first\n", name);
    } else {
        worlds.voids.items[index].lamps = lamps;
    }
}

void addRooms(const(Registry)* registry, const(char)* ground, RoomRule rule) {
    Worlds* worlds = cast(Worlds*) registry.host;
    const(char)[] name = ground[0 .. strlen(ground)];
    if (worlds.rooms.isFull()) {
        fprintf(stderr, "too many room rules, the one for '%s' is left out (at most %zu)\n", ground, MOST_ROOM_RULES);
    } else if (worlds.roomsOf(tagNamed(name)).rule !is null) {
        fprintf(stderr, "the rooms of '%s' have a rule already, so a second is left out\n", ground);
    } else {
        worlds.rooms.add(cast(string) name, NamedRooms(tagNamed(name), rule, null), worlds.current());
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

Worlds* gatherWorlds(const(Linked)[] linked) {
    Worlds* worlds = cast(Worlds*) calloc(1, Worlds.sizeof);
    worlds.gather(linked);
    return worlds;
}
