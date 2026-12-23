module plugins.buildings.modern;

import contract.site : Box, Rhythm, Span;
import plugins.buildings.building : FLOORS, Form, Palette, Part, Spec, Tier, Tiers, Traits, WINDOW_ROWS, along, banded, enter, faceOf, footprint, helipad, masts, middlePair, movedOut, partOf, pickCrown, roof, setbacks, shell, storefront, tiers, widened, withAlong, xSpan, ySpan;
import plugins.turtle.turtle : SIDES, STORY, Turtle, boxOf, higherOf;

enum int SETBACKS = 1;
enum Rhythm RAILS = Rhythm(STORY, 1, 1);

void balconied(ref const Part part, Palette palette, Box box, Tier tier) {
    banded(part, box, WINDOW_ROWS);
    int low = higherOf(tier.low, STORY);
    if (low < tier.high) {
        foreach (side; SIDES) {
            Box slab = movedOut(faceOf(box, side), side, 1);
            Span run = along(slab, side);
            slab = withAlong(slab, side, Span(run.low + 1, run.high - 1));
            slab.low[2] = low;
            slab.high[2] = tier.high - 1;
            part.tower.paint(palette.floor, slab, FLOORS);
            part.tower.paint(palette.trim, slab, RAILS);
        }
    }
}

void garden(ref const Part part, Tier tier) {
    Box lawn = footprint(part, tier.shrink + 1, tier.high, tier.high);
    Span x = middlePair(xSpan(lawn));
    Span y = middlePair(ySpan(lawn));
    int z = tier.high;
    part.tower.paint(part.materials.lawn, lawn);
    part.tower.paint(part.materials.leaves, boxOf(widened(x, 1), widened(y, 1), Span(z + 3, z + 4)));
    part.tower.paint(part.materials.leaves, boxOf(x, y, Span(z + 5, z + 5)));
    part.tower.paint(part.materials.trunk, boxOf(x, y, Span(z + 1, z + 3)));
}

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, setbacks(part, SETBACKS));
    foreach (tier; stack.slice()) {
        balconied(part, spec.palette, shell(part, spec.palette, tier), tier);
        roof(part, spec.palette, traits.roof, tier);
    }
    storefront(part);
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.modern);
    if (choice == 0) {
        helipad(part, spec.palette, stack.top());
    } else if (choice == 1) {
        masts(part, spec.palette, stack.top());
    } else {
        garden(part, stack.top());
    }
}
