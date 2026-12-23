module contract.registry;

import contract.api : World;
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
    void function(const(Registry)* registry, string name, string title, World world) add;
    void function(const(Registry)* registry, string name, const(RisingKind)* kind) addKind;
    void function(const(Registry)* registry, string name, World landmark) addLandmark;
    void function(const(Registry)* registry, const(Manifest)* manifest) declare;
    void function(const(Registry)* registry, string name, string title, World world) addDebug;
    void function(const(Registry)* registry, string name, const(Form)* form) addForm;
    void function(const(Registry)* registry, string name, VoidEdge edge, size_t memoBytes) addVoid;
    void function(const(Registry)* registry, string name, string title, World world, const(Parameter)[] parameters) addParametric;
    void function(const(Registry)* registry, string name, World world) addRefused;
    void function(const(Registry)* registry, string name, VoidEdge lamps) addVoidLamps;
    void function(const(Registry)* registry, string ground, RoomRule rule, size_t memoBytes) addRooms;
}

alias Entry = void function(const(Registry)* registry);
