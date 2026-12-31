module plugins.tower.tower;

import common.worldgen.api : Declare;
import common.worldgen.site : Site;
import common.worldgen.world : Entered;
import box = plugins.box.box;
import plugins.earth.terrain : skyLook;
import plugins.turtle.turtle : Turtle;

enum int HEIGHT_EDGES = 3;

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(box.Palettes)* palettes = cast(const(box.Palettes)*) entered.state;
    Turtle tower = Turtle(&declare.api, site).pitchUp();
    box.Palette palette = box.palette(tower, *palettes);
    int top = box.top(tower, HEIGHT_EDGES);
    box.tower(tower, top, palette);
    box.buttresses(tower, top, palette);
    box.door(tower);
    box.stairRoute(tower, 0, top);
    declare.worldLook(declare, skyLook());
    tower.entrance(-box.HALF_WIDTH, 0, 1);
}
