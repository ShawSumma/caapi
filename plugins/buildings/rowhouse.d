module plugins.buildings.rowhouse;

import common.worldgen.site : Box;
import plugins.buildings.building : Form, Palette, Part, Spec, Tier, Tiers, Traits, chimney, enter, footprint, isEmpty, partOf, pickCrown, punchWindows, roof, shell, tiers;
import plugins.turtle.turtle : Turtle;

enum int PIER_SPACING = 2;

void hipRoof(ref const Part part, Palette palette, Tier tier) {
    int rise = 1;
    Box box = footprint(part, tier.shrink + rise, tier.high + rise, tier.high + rise);
    while (!isEmpty(box)) {
        part.tower.paint(palette.roof, box);
        rise += 1;
        box = footprint(part, tier.shrink + rise, tier.high + rise, tier.high + rise);
    }
}

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, 0);
    foreach (tier; stack.slice()) {
        punchWindows(part, spec.palette, shell(part, spec.palette, tier), PIER_SPACING);
        roof(part, spec.palette, traits.roof, tier);
    }
    hipRoof(part, spec.palette, stack.top());
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.rowhouse);
    if (choice < 2) {
        chimney(part, spec.palette, stack.top());
    }
}
