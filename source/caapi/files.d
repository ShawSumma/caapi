module caapi.files;

import core.stdc.stdio : FILE, SEEK_END, SEEK_SET, fclose, fopen, fread, fseek, ftell, fwrite, remove, snprintf;
import core.stdc.string : strlen;
import base.array : Array;
import base.maybe : Maybe;
import client.arguments : sliceOf;
import client.system : PATTERN_CAPACITY, dataPathOf, makeParentDirectories, replaceFile, visitFiles;
import plugins.circuits.circuits : OwnCircuit;
import plugins.screens.naming : Label;
import plugins.session.session : SaveStore, Saved;
import plugins.session.worldmenu : SaveName;

enum string SAVES_FOLDER = "saves";
enum string CIRCUITS_FOLDER = "circuits";
enum string PICTURES_FOLDER = "screenshots";
enum string SAVE_ENDING = ".save";
enum string CIRCUIT_ENDING = ".circuit";
enum string UNFINISHED_ENDING = ".unfinished";

alias Path = char[PATTERN_CAPACITY];

Saved savedIf(bool written) {
    if (written) {
        return Saved.present;
    } else {
        return Saved.absent;
    }
}

bool hasEnding(const(char)[] name, string ending) {
    return name.length > ending.length && name[$ - ending.length .. $] == ending;
}

void addPart(ref Path path, const(char)[] part) {
    size_t length = strlen(path.ptr);
    snprintf(path.ptr + length, path.length - length, "%.*s", cast(int) part.length, part.ptr);
}

Path folderPath(string folder) {
    Path path = 0;
    dataPathOf(folder.ptr, path[]);
    return path;
}

Path pathIn(string folder, const(char)[] name, string ending) {
    Path path = folderPath(folder);
    path.addPart("/");
    path.addPart(name);
    path.addPart(ending);
    return path;
}

Path picturePath() {
    uint number = 0;
    Path path;
    bool taken = true;
    while (taken) {
        number += 1;
        char[16] name;
        int length = snprintf(name.ptr, name.length, "%u", number);
        path = pathIn(PICTURES_FOLDER, name[0 .. length], ".png");
        taken = isFile(path.ptr);
    }
    return path;
}

bool isFile(const(char)* path) {
    FILE* file = fopen(path, "rb");
    if (file is null) {
        return false;
    } else {
        fclose(file);
        return true;
    }
}

Maybe!(Array!ubyte) readFile(const(char)* path) {
    FILE* file = fopen(path, "rb");
    if (file is null) {
        return Maybe!(Array!ubyte).init;
    } else {
        fseek(file, 0, SEEK_END);
        long length = ftell(file);
        fseek(file, 0, SEEK_SET);
        Array!ubyte bytes;
        if (length > 0) {
            bytes.resize(cast(size_t) length);
            bytes.length = fread(bytes.ptr, 1, bytes.length, file);
        }
        fclose(file);
        return Maybe!(Array!ubyte).of(bytes);
    }
}

bool writeWhole(const(char)* path, const(ubyte)[] bytes) {
    FILE* file = fopen(path, "wb");
    if (file is null) {
        return false;
    } else {
        size_t written = fwrite(bytes.ptr, 1, bytes.length, file);
        int closed = fclose(file);
        return written == bytes.length && closed == 0;
    }
}

Saved writeFile(ref const Path path, const(ubyte)[] bytes) {
    Path unfinished = path;
    unfinished.addPart(UNFINISHED_ENDING);
    makeParentDirectories(path.ptr);
    return savedIf(writeWhole(unfinished.ptr, bytes) && replaceFile(unfinished.ptr, path.ptr));
}

void savedNames(void* host, ref Array!SaveName names) {
    Path folder = folderPath(SAVES_FOLDER);
    void take(const(char)[] name) {
        if (name.hasEnding(SAVE_ENDING)) {
            names.append(SaveName.of(name[0 .. $ - SAVE_ENDING.length]));
        }
    }
    visitFiles(folder.ptr, &take);
}

Path savePathOf(const(char)* chosen, SaveName name) {
    if (chosen !is null && name == SaveName.of(sliceOf(chosen))) {
        Path path = 0;
        path.addPart(sliceOf(chosen));
        return path;
    } else {
        return pathIn(SAVES_FOLDER, name.slice(), SAVE_ENDING);
    }
}

size_t readSaveStart(void* host, SaveName name, ubyte[] into) {
    Path path = pathIn(SAVES_FOLDER, name.slice(), SAVE_ENDING);
    return readStart(path.ptr, into);
}

size_t readStart(const(char)* path, ubyte[] into) {
    FILE* file = fopen(path, "rb");
    if (file is null) {
        return 0;
    } else {
        size_t length = fread(into.ptr, 1, into.length, file);
        fclose(file);
        return length;
    }
}

Maybe!(Array!ubyte) readSave(void* host, SaveName name) {
    Path path = savePathOf(cast(const(char)*) host, name);
    return readFile(path.ptr);
}

Saved writeSave(void* host, SaveName name, const(ubyte)[] bytes) {
    Path path = savePathOf(cast(const(char)*) host, name);
    return writeFile(path, bytes);
}

void removeSave(void* host, SaveName name) {
    Path path = pathIn(SAVES_FOLDER, name.slice(), SAVE_ENDING);
    remove(path.ptr);
}

SaveStore fileStore(const(char)* chosen) {
    return SaveStore(cast(void*) chosen,&savedNames, &readSaveStart, &readSave, &writeSave, &removeSave);
}

void readCircuits(ref Array!OwnCircuit circuits) {
    foreach (ref known; circuits.slice()) {
        known.text.release();
    }
    circuits.clear();
    Path folder = folderPath(CIRCUITS_FOLDER);
    void take(const(char)[] name) {
        if (name.hasEnding(CIRCUIT_ENDING)) {
            Path path = pathIn(CIRCUITS_FOLDER, name, "");
            Maybe!(Array!ubyte) text = readFile(path.ptr);
            if (text.exists) {
                circuits.append(OwnCircuit(Label.of(name[0 .. $ - CIRCUIT_ENDING.length]), text.value));
            }
        }
    }
    visitFiles(folder.ptr, &take);
}
