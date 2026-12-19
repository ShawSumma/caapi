module plugins.buildings.rowhouse;

import plugins.api.api : Box;
import plugins.buildings.building : Form, Lots, Palette, Part, Parts, Spec, Split, Tier, Traits, chimney, crown, enter, footprint, isEmpty, makeParts, pickCrown, punched, roof, shell, tiers;

enum int PIER_SPACING = 2;

void hipRoof(ref const Part part, Palette palette, Tier tier) {
    int rise = 1;
    Box box = footprint(part, tier.shrink + rise, Split.above, tier.high + rise, tier.high + rise);
    while (!isEmpty(box)) {
        part.tower.paint(palette.roof, box);
        rise += 1;
        box = footprint(part, tier.shrink + rise, Split.above, tier.high + rise, tier.high + rise);
    }
}

void build(ref const Lots lots, Spec spec, ref const Traits traits) {
    Parts parts;
    makeParts(parts, lots, spec);
    foreach (ref part; parts.slice()) {
        foreach (tier; tiers(part, spec, 0).slice()) {
            punched(part, spec.palette, shell(part, spec.palette, tier), tier, PIER_SPACING);
            if (tier.isRoofed()) {
                roof(part, spec.palette, traits.roof, tier);
            }
        }
        hipRoof(part, spec.palette, part.top);
    }
    enter(parts, spec);
    uint choice = pickCrown(parts.items[0].site, Form.rowhouse);
    if (choice < 2) {
        crown(parts, spec.palette, &chimney);
    }
}
