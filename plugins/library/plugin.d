module plugins.library.plugin;

import contract.api : Api, entryOf;
import contract.content : BASE, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import contract.grounds : HorosphereForm, RisingKind;
import contract.registry : Registry;
import contract.site : Site;
import plugins.library.bookvoid : bookVoid;
import plugins.library.library : BOTTOM, LIBRARY_TAG, LOOK, Library, RISING_HEIGHTS, ROOF, SHAFT_SHARE, STACKS_TAG, copyRoomScene, foot, hallOf, resolveLibrary, risenLibrary, roomOf, shaft, stackedLibraries, tile, world;
import plugins.turtle.turtle : Lie, Pass, Turtle;

enum string BOOKS = "library:books";

void voidOf(Pass pass)(const(Api)* api, Site edge, double near, double far, double abyss, ulong ground, const(void)* state, void* memo) {
    bookVoid(Turtle(api, edge), Lie(near, far), abyss, (cast(const(Library)*) state).books, pass);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("connector")];
immutable Manifest MANIFEST = Manifest("library", FIRST_VERSION, NEEDS[], null, &resolveLibrary, null, import("plugins/library/settings.conf"), import("plugins/library/library.decl"), import("plugins/library/library.content"), Library.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.add(registry, "library", "Library", &world);
    registry.addDebug(registry, "risenlibrary", "Library in the sky", &risenLibrary);
    registry.addDebug(registry, "stackedlibraries", "Library above a library", &stackedLibraries);
    registry.addDebug(registry, "copyroom", "Copy room", &copyRoomScene);
    RisingKind rising = {share: 1, form: HorosphereForm.solid, tag: LIBRARY_TAG, tile: &tile, look: LOOK, cellsAbove: ROOF + 1, cellsBelow: -BOTTOM, foot: &foot, heights: RISING_HEIGHTS};
    registry.addKind(registry, "library", &rising);
    RisingKind stacks = {share: SHAFT_SHARE, form: HorosphereForm.sunken, tag: STACKS_TAG, tile: &shaft, look: LOOK, under: LIBRARY_TAG};
    registry.addKind(registry, "librarystacks", &stacks);
    registry.addRooms(registry, "library:stacks", &roomOf, 0);
    registry.addRooms(registry, "library:library", &hallOf, 0);
    registry.addVoid(registry, BOOKS, &voidOf!(Pass.paint), 0);
    registry.addVoidLamps(registry, BOOKS, &voidOf!(Pass.lamps));
}
