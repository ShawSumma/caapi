module contract.sights;

import contract.api : Api;
import contract.material : Material;
import contract.site : Site, Spot;
import contract.tags : KindTag;

enum uint MOST_SIGHT_LEGS = 2;

struct Leg {
    Site from;
    int edges;
}

struct Sighting {
    Site site;
    Spot stand;
    Spot toward;
    Leg[MOST_SIGHT_LEGS] legs;
    uint legCount;
}

alias SightRule = bool function(const(Api)* api, Site vertex, Sighting* seen, const(void)* data);

enum SightKind : ubyte {
    place,
    ground,
    sought,
}

struct Sight {
    const(char)[] title;
    SightKind kind;
    Sighting at;
    KindTag ground;
    KindTag over;
    Material below;
    SightRule rule;
    const(void)* data;
    size_t size;
}
