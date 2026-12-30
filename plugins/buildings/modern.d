module plugins.buildings.modern;

import common.worldgen.site : Box, Rhythm, Span;
import plugins.buildings.building : Form, Palette, Part, Spec, Tier, Tiers, Traits, along, bandWindows, enter, faceOf, footprint, helipad, masts, middlePair, movedOut, partOf, pickCrown, roof, setbacks, shell, shop, stairwell, storefront, tiers, widened, withAlong, withHeights, xSpan, ySpan;
import plugins.turtle.turtle : SIDES, Side, Turtle, at, boxOf, higherOf, mixed;

enum int SETBACKS = 1;
enum ulong BALCONY_SALT = 0x42414C43;

enum Balconies : ubyte {
    allRound,
    front,
    none,
}

enum uint BALCONY_COUNT = Balconies.max + 1;

bool hasBalconies(ref const Part part, Side side) {
    final switch (cast(Balconies)(mixed(part.seed, BALCONY_SALT) % BALCONY_COUNT)) {
        case Balconies.allRound:
            return part.isOpen(side);
        case Balconies.front:
            return side == part.front;
        case Balconies.none:
            return false;
    }
}

void layBalconies(ref const Part part, Palette palette, Box box, Tier tier) {
    bandWindows(part, box, part.windowRows());
    int low = higherOf(tier.low, part.story);
    if (low < tier.high) {
        foreach (side; SIDES) {
            if (hasBalconies(part, side)) {
                Box slab = movedOut(faceOf(box, side), side, 1);
                Span run = along(slab, side);
                slab = withHeights(withAlong(slab, side, Span(run.low + 1, run.high - 1)), low, tier.high - 1);
                part.tower.paint(palette.floor, slab, part.floors());
                part.tower.paint(palette.trim, slab, Rhythm(part.story, 1, 1));
            }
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
    part.tower.paint(part.materials.leaves, boxOf(x, y, at(z + 5)));
    part.tower.paint(part.materials.trunk, boxOf(x, y, Span(z + 1, z + 3)));
}

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, setbacks(part, SETBACKS));
    foreach (tier; stack.slice()) {
        layBalconies(part, spec.palette, shell(part, spec.palette, tier), tier);
        roof(part, spec.palette, traits.roof, tier);
    }
    storefront(part);
    shop(part, stack.top());
    stairwell(part, stack.top(), spec.palette.wall);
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
