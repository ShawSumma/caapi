module plugins.tower.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.registry : Entered, Registry;
import contract.site : Site;
import box = plugins.box.box;
import plugins.turtle.turtle : SKY_LOOK, Turtle;

enum int HEIGHT_EDGES = 3;

void resolve(const(Content)* content, void* state) {
    stateOf!(box.Palettes)(state) = box.palettesOf(content);
}

void landmark(const(Api)* api, Site site, const(void)* data) {
    const(box.Palettes)* palettes = cast(const(box.Palettes)*) dataOf!Entered(data).state;
    Turtle tower = Turtle(api, site).pitchUp();
    box.Palette palette = box.palette(tower, *palettes);
    int top = box.top(tower, HEIGHT_EDGES);
    box.tower(tower, top, palette);
    box.buttresses(tower, top, palette);
    box.door(tower);
    box.stairRoute(tower, 0, top);
}

void world(const(Api)* api, Site site, const(void)* data) {
    landmark(api, site, data);
    api.worldLook(api, SKY_LOOK);
    Turtle(api, site).pitchUp().entrance(-box.HALF_WIDTH, 0, 1);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn("box")];
immutable Manifest MANIFEST = Manifest("tower", FIRST_VERSION, NEEDS[], null, &resolve, null, null, null, null, box.Palettes.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "tower", "Tower", &world);
    registry.addLandmark(registry, "tower", &landmark);
}
