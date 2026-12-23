module plugins.tower.tower;

import contract.api : Api, Declare, dataOf;
import contract.content : Content, stateOf;
import contract.registry : Entered;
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

void world(const(Declare)* declare, Site site, const(void)* data) {
    landmark(&declare.api, site, data);
    declare.worldLook(declare, SKY_LOOK);
    Turtle(&declare.api, site).pitchUp().entrance(-box.HALF_WIDTH, 0, 1);
}
