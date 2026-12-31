module plugins.fixtures.fixtures;

import common.worldgen.api : Declare;
import common.worldgen.site : Site, SitePart, Span;
import common.worldgen.world : Entered;
import box = plugins.box.box;
import plugins.buildings.building : Plot, Spec, Traits;
import plugins.buildings.plugin : Buildings;
import plugins.buildings.types : build;
import plugins.turtle.turtle : FACE_CORNERS, Side, Turtle, cornersOf;

enum int SHOWCASE_FRONT = 4;
enum int BROWNSTONE_STORIES = 5;
enum int TENEMENT_STORIES = 6;
enum int DECO_STORIES = 19;
enum int GLASS_STORIES = 24;

void show(Turtle corner, Span side, ref const Traits traits, int stories, ref const Buildings buildings) {
    Spec spec = {stories: stories, story: traits.story, palette: traits.palettes.slice()[0], plot: Plot(side, side, Side.yHigh), seed: corner.probeHash(SitePart.vertex), materials: &buildings.materials};
    build(traits, corner, spec);
}

void showcase(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Buildings)* buildings = cast(const(Buildings)*) entered.state;
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(&declare.api, site));
    Span side = Span(corners[0].column().low + SHOWCASE_FRONT, corners[0].column().high - SHOWCASE_FRONT);
    show(corners[1], side, buildings.types.brownstone, BROWNSTONE_STORIES, *buildings);
    show(corners[2], side, buildings.types.tenement, TENEMENT_STORIES, *buildings);
    show(corners[3], side, buildings.types.deco, DECO_STORIES, *buildings);
    show(corners[4], side, buildings.types.glass, GLASS_STORIES, *buildings);
}

void hut(Turtle site, ref const box.Palettes palettes) {
    Turtle tower = site.pitchUp();
    box.hut(tower, palettes);
    box.stairRoute(tower, 0, box.HUT_TOP);
    tower.entrance(-box.HALF_WIDTH, 0, 1);
}

void hamlet(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(box.Palettes)* palettes = cast(const(box.Palettes)*) entered.state;
    foreach (corner; cornersOf(Turtle(&declare.api, site))) {
        hut(corner, *palettes);
    }
}
