module common.worldgen.world;

import common.worldgen.api : Declare;
import common.worldgen.site : Site;

enum size_t MOST_PARAMETERS = 4;

struct Parameter {
    string title;
    const(string)[] choices;
}

struct Choices {
    ubyte[MOST_PARAMETERS] picked;
}

struct Entered {
    const(void)* state;
    Choices choices;
}

struct World {
    string saveName;
    string title;
    void function(const(Declare)* declare, Site site, const(Entered)* entered) enter;
    const(void)* state;
    const(Parameter)[] parameters;
}
