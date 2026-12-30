module plugins.buildings.civic;

import core.stdc.math : floor, sqrt;
import common.material : Material;
import common.worldgen.site : Box, Span;
import plugins.buildings.building : Form, Palette, Part, Spec, Tier, Tiers, Traits, along, enter, faceOf, footprint, masonry, movedOut, narrowestOf, partOf, pickCrown, pyramid, roof, setbacks, shell, strips, tiers, withAlong;
import plugins.turtle.turtle : SIDES, Turtle, floorDiv;

enum int SETBACKS = 1;
enum int COLUMN_SPACING = 3;

void arcade(ref const Part part, Palette palette) {
    Box box = footprint(part, 0, 1, part.story - 1);
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            Box face = faceOf(box, side);
            part.tower.paint(Material.none, face);
            foreach (column; strips(face, COLUMN_SPACING).slice()) {
                part.tower.paint(palette.trim, column);
            }
            Box behind = movedOut(face, side, -1);
            Span run = along(behind, side);
            part.tower.paint(part.materials.window, withAlong(behind, side, Span(run.low + 1, run.high - 1)));
        }
    }
}

void dome(ref const Part part, Palette palette, Tier tier) {
    int reach = floorDiv(narrowestOf(footprint(part, tier.shrink + 1, tier.high, tier.high)) - 1, 2);
    foreach (level; 0 .. reach + 1) {
        int spread = cast(int) floor(sqrt(cast(double)(reach * reach - level * level)) + 0.5);
        int z = tier.high + level + 1;
        part.tower.paint(palette.roof, footprint(part, tier.shrink + 1 + reach - spread, z, z));
    }
}

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, setbacks(part, SETBACKS));
    foreach (tier; stack.slice()) {
        masonry(part, spec.palette, shell(part, spec.palette, tier));
        roof(part, spec.palette, traits.roof, tier);
    }
    arcade(part, spec.palette);
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.civic);
    if (choice < 2) {
        dome(part, spec.palette, stack.top());
    } else {
        pyramid(part, spec.palette, stack.top());
    }
}
