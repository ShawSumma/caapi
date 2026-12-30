module common.worldgen.sighting;

import common.material : Material;
import common.worldgen.api : Api;
import common.worldgen.site : Site, Spot;
import common.worldgen.tags : KindTag;

enum size_t MOST_SIGHT_LEGS = 3;

enum SightKind : ubyte {
    place,
    ground,
    sought,
}

struct Leg {
    Site from;
    uint edges;
}

struct Sighting {
    Site site;
    Spot stand;
    Spot toward;
    Leg[MOST_SIGHT_LEGS] legs;
    uint legCount;
}

alias SightRule = bool function(const(Api)* api, Site site, Sighting* seen, const(void)* data);

struct Sight {
    const(char)[] title;
    KindTag leads;
    SightKind kind;
    Sighting at;
    KindTag ground;
    KindTag over;
    Material below;
    SightRule rule;
    const(void)* data;
    size_t size;
}
