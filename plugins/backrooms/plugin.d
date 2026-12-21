module plugins.backrooms.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : HorosphereForm, KindId, typedTile;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag;
import plugins.horospheres.horospheres : BACKROOMS_KIND, BACKROOMS_LOOK, BACKROOMS_TAG;
import layout = plugins.rooms.layout;
import plugins.rooms.rooms : Backrooms;
import plugins.turtle.turtle : Turtle, upright;

void resolve(const(Content)* content, void* state) {
    layout.resolveRooms(content, stateOf!Backrooms(state));
}

void world(const(Api)* api, Site site, const(void)* data) {
    const(Backrooms)* tables = cast(const(Backrooms)*) dataOf!Entered(data).state;
    Turtle at = Turtle(api, site);
    layout.Root root = layout.Root(at.probeHash(SitePart.vertex));
    root.tables = tables;
    KindId kind = api.horosphere(api, 0, HorosphereForm.solid, BACKROOMS_TAG, &typedTile!(layout.tile, layout.Root), &root, layout.Root.sizeof);
    api.rooted(api, kind);
    api.portRule(api, KindTag.of(BACKROOMS_TAG), layout.mostWellShare(*tables), &layout.portAt, &tables, tables.sizeof);
    api.tileReach(api, KindTag.of(BACKROOMS_TAG), layout.reachAbove(*tables), layout.reachBelow(*tables));
    api.worldLook(api, BACKROOMS_LOOK);
    at.build("underground");
    Spot door = layout.onFloor(layout.DOOR, *tables);
    upright(at).entrance(door.x, door.y, door.z);
}

immutable Dependency[6] NEEDS = [dependencyOn(BASE), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("rooms"), dependencyOn("horospheres"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("backrooms", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, Backrooms.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "backrooms", "Backrooms", &world);
    registry.addRooms(registry, BACKROOMS_KIND, &layout.roomOf);
}
