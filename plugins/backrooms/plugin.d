module plugins.backrooms.plugin;

import contract.api : Declare, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.grounds : GroundKind, HorosphereForm, typedTile;
import contract.registry : Entered, Registry;
import contract.site : Site, SitePart, Spot;
import plugins.grounds.grounds : BACKROOMS_KIND, BACKROOMS_LOOK, BACKROOMS_TAG;
import layout = plugins.backrooms.layout;
import plugins.backrooms.rooms : Backrooms;
import plugins.turtle.turtle : Turtle, upright;

void resolve(const(Content)* content, void* state) {
    layout.resolveRooms(content, stateOf!Backrooms(state));
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(Backrooms)* tables = cast(const(Backrooms)*) dataOf!Entered(data).state;
    Turtle at = Turtle(&declare.api, site);
    layout.Root root = layout.Root(at.probeHash(SitePart.vertex));
    root.tables = tables;
    GroundKind kind = {tag: BACKROOMS_TAG, form: HorosphereForm.solid, tile: &typedTile!(layout.tile, layout.Root), data: &root, size: layout.Root.sizeof};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, BACKROOMS_TAG);
    declare.portRule(declare, BACKROOMS_TAG, layout.mostWellShare(*tables), &layout.portAt, &tables, tables.sizeof);
    declare.tileReach(declare, BACKROOMS_TAG, layout.reachAbove(*tables), layout.reachBelow(*tables));
    declare.worldLook(declare, BACKROOMS_LOOK);
    declare.build(declare, "underground", site);
    Spot door = layout.onFloor(layout.DOOR, *tables);
    upright(at).entrance(door.x, door.y, door.z);
}

immutable Dependency[5] NEEDS = [dependencyOn(BASE), dependencyOn("connector"), dependencyOn("blocks"), dependencyOn("grounds"), dependencyOn("caves")];
immutable Manifest MANIFEST = Manifest("backrooms", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/backrooms/settings.conf"), import("plugins/backrooms/backrooms.decl"), import("plugins/backrooms/backrooms.content"), Backrooms.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "backrooms", "Backrooms", &world);
    registry.addRooms(registry, BACKROOMS_KIND, &layout.roomOf, 0);
}
