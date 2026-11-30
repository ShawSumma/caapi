module plugins.palace.plugin;

import plugins.api.api : Api, Registry, Risen, Sight, SightKind, Sighting, Site, SitePart, Spot, Turn, dataOf, entryOf;
import plugins.api.content : Content, FIRST_VERSION, Manifest, ON_BASE;
import plugins.palace.palace : DOOR_X, FaceHashes, GROUND, Halls, halls, materials, resolvePalace;
import plugins.turtle.turtle : Turtle, grass, middle;

enum string LOOK = "base:sky";
enum float DOOR_AHEAD = 4;

void lawn(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle face = Turtle(api, site);
    ulong hash = face.probeHash(SitePart.face);
    if (!dataOf!FaceHashes(data).contains(hash)) {
        grass(face, materials.lawn);
    }
}

void landmark(const(Api)* api, Site site, const(void)* data) {
    Halls built = halls(Turtle(api, site));
    float door = middle(DOOR_X);
    Sight sight = {title: "the palace by start", kind: SightKind.place, at: Sighting(built.entranceRun.near.site, Spot(door, -DOOR_AHEAD, GROUND + 2), Spot(door, 1, GROUND + 2))};
    api.sight(api, &sight);
}

void world(const(Api)* api, Site site, const(void)* data) {
    Halls built = halls(Turtle(api, site));
    built.entranceRun.near.turn(Turn.rollLeft).entrance(0, -middle(DOOR_X), GROUND);
    api.tile(api, &lawn, &built.footprint.hashes, FaceHashes.sizeof);
    api.worldLook(api, LOOK);
}

immutable Manifest MANIFEST = Manifest("palace", FIRST_VERSION, ON_BASE[], null, &resolvePalace, null, null, import("plugins/palace/palace.decl"), import("plugins/palace/palace.content"));

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "palace", "Palace", &world);
    registry.addLandmark(registry, "palace", &landmark);
}
