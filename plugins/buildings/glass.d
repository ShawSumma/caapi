module plugins.buildings.glass;

import contract.material : Material;
import contract.site : Box, Rhythm, Span;
import plugins.buildings.building : ANTENNA, Bound, Form, Lots, Palette, Part, PartJoin, Parts, Spec, Split, Tier, Traits, crown, enter, footprint, helipad, makeParts, masts, middleCell, narrowing, pickCrown, roof, setbacks, shell, strips, tiers, walls, xSpan, ySpan;
import plugins.turtle.turtle : STORY, boxOf;

enum int SETBACKS = 1;
enum Rhythm SPANDRELS = Rhythm(STORY, STORY - 1, 1);
enum int MULLION_SPACING = 3;
enum int PENTHOUSE_SETBACK = 2;
enum int LEAST_WIDTH = 3;

void curtain(ref const Part part, Palette palette, Box box, Tier tier) {
    foreach (face; walls(part, box, tier).slice()) {
        part.tower.paint(palette.band, face, SPANDRELS);
        foreach (mullion; strips(face, MULLION_SPACING).slice()) {
            part.tower.paint(palette.trim, mullion);
        }
    }
}

Tier penthouse(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink, Split.above, tier.high, tier.high);
    int inset = narrowing(xSpan(roofBox), ySpan(roofBox), PENTHOUSE_SETBACK, LEAST_WIDTH);
    Tier cap = Tier(tier.high + 1, tier.high + STORY, tier.shrink + inset, Split.above);
    Part closed = part;
    closed.kinds = [Bound.lot, Bound.lot, Bound.lot, Bound.lot];
    closed.joins = PartJoin.init;
    shell(closed, Palette(palette.band, Material.none, palette.floor), cap);
    return cap;
}

void antenna(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink, Split.above, tier.high, tier.high);
    int x = middleCell(xSpan(roofBox));
    int y = middleCell(ySpan(roofBox));
    part.tower.paint(palette.trim, boxOf(Span(x, x), Span(y, y), Span(tier.high + 1, tier.high + ANTENNA)));
}

void build(ref const Lots lots, Spec spec, ref const Traits traits) {
    Parts parts;
    makeParts(parts, lots, spec);
    int chosen = setbacks(parts, SETBACKS);
    foreach (ref part; parts.slice()) {
        foreach (tier; tiers(part, spec, chosen).slice()) {
            curtain(part, spec.palette, shell(part, spec.palette, tier), tier);
            if (tier.isRoofed()) {
                roof(part, spec.palette, traits.roof, tier);
            }
        }
        part.stand = penthouse(part, spec.palette, part.top);
    }
    enter(parts, spec);
    uint choice = pickCrown(parts.items[0].site, Form.glass);
    if (choice == 0) {
        crown(parts, spec.palette, &antenna);
    } else if (choice == 1) {
        crown(parts, spec.palette, &masts);
    } else {
        crown(parts, spec.palette, &helipad);
    }
}
