module plugins.palace.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : Content, FIRST_VERSION, Manifest, ON_BASE, stateOf;
import contract.grounds : Risen;
import contract.material : Material;
import contract.registry : Entered, Registry;
import contract.sights : Sight, SightKind, Sighting;
import contract.site : Site, SitePart, Spot, Turn;
import plugins.palace.palace : DOOR_X, FaceHashes, GROUND, Halls, Materials, halls, palaceOf;
import plugins.turtle.turtle : Turtle, grass, middle;

enum string LOOK = "base:sky";
enum float DOOR_AHEAD = 4;

struct Lawn {
    FaceHashes hashes;
    Material lawn;
}

void resolve(const(Content)* content, void* state) {
    stateOf!Materials(state) = palaceOf(content);
}

const(Materials)* palaceIn(const(void)* data) {
    return cast(const(Materials)*) dataOf!Entered(data).state;
}

void lawn(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle face = Turtle(api, site);
    ulong hash = face.probeHash(SitePart.face);
    Lawn around = dataOf!Lawn(data);
    if (!around.hashes.contains(hash)) {
        grass(face, around.lawn);
    }
}

void landmark(const(Api)* api, Site site, const(void)* data) {
    Halls built = halls(Turtle(api, site), *palaceIn(data));
    float door = middle(DOOR_X);
    Sight sight = {title: "the palace by start", kind: SightKind.place, at: Sighting(built.entranceRun.near.site, Spot(door, -DOOR_AHEAD, GROUND + 2), Spot(door, 1, GROUND + 2))};
    api.sight(api, &sight);
}

void world(const(Api)* api, Site site, const(void)* data) {
    const(Materials)* materials = palaceIn(data);
    Halls built = halls(Turtle(api, site), *materials);
    built.entranceRun.near.turn(Turn.rollLeft).entrance(0, -middle(DOOR_X), GROUND);
    Lawn around = Lawn(built.footprint.hashes, materials.lawn);
    api.tile(api, &lawn, &around, Lawn.sizeof);
    api.worldLook(api, LOOK);
}

immutable Manifest MANIFEST = Manifest("palace", FIRST_VERSION, ON_BASE[], null, &resolve, null, null, import("plugins/palace/palace.decl"), import("plugins/palace/palace.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "palace", "Palace", &world);
    registry.addLandmark(registry, "palace", &landmark);
}
