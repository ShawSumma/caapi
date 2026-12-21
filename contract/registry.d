module contract.registry;

import contract.api : Structure;
import contract.content : Manifest;
import contract.grounds : RisingKind, RoomRule, VoidEdge;

enum Part : ubyte {
    none,
    wood,
    heart,
    leaves,
}

alias Shape = Part function(int trunk, int level, int across, int along);

struct Form {
    Shape shape;
    int above;
}

enum size_t MOST_PARAMETERS = 4;

struct Parameter {
    string name;
    const(string)[] choices;
}

struct Choices {
    ubyte[MOST_PARAMETERS] picked;
}

struct Entered {
    const(void)* state;
    Choices choices;
}

struct Registry {
    void* host;
    void function(const(Registry)* registry, const(char)* name, const(char)* title, Structure world) add;
    void function(const(Registry)* registry, const(char)* name, const(RisingKind)* kind) addKind;
    void function(const(Registry)* registry, const(char)* name, Structure landmark) addLandmark;
    void function(const(Registry)* registry, const(Manifest)* manifest) declare;
    void function(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure) addDebug;
    void function(const(Registry)* registry, const(char)* name, const(Form)* form) addForm;
    void function(const(Registry)* registry, const(char)* name, VoidEdge edge) addVoid;
    void function(const(Registry)* registry, const(char)* name, const(char)* title, Structure structure, const(Parameter)[] parameters) addParametric;
    void function(const(Registry)* registry, const(char)* name, Structure structure) addRefused;
    void function(const(Registry)* registry, const(char)* name, VoidEdge lamps) addVoidLamps;
    void function(const(Registry)* registry, const(char)* ground, RoomRule rule) addRooms;
}

alias Entry = void function(const(Registry)* registry);
