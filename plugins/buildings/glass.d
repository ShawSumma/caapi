module plugins.buildings.glass;

import common.material : Material;
import common.worldgen.site : Box, Rhythm, Span;
import plugins.buildings.building : ANTENNA, Form, Palette, Part, Spec, Tier, Tiers, Traits, enter, faceOf, footprint, helipad, masts, middlePair, narrowing, offices, partOf, pickCrown, roof, setbacks, shell, stairwell, strips, tiers, xSpan, ySpan;
import plugins.turtle.turtle : SIDES, Turtle, boxOf, mixed;

enum int SETBACKS = 1;
enum int LEAST_MULLION_SPACING = 2;
enum uint MULLION_CHOICES = 3;
enum ulong MULLION_SALT = 0x4D554C4C;
enum int PENTHOUSE_SETBACK = 2;
enum int LEAST_WIDTH = 3;

void curtain(ref const Part part, Palette palette, Box box) {
    int spacing = LEAST_MULLION_SPACING + cast(int)(mixed(part.seed, MULLION_SALT) % MULLION_CHOICES);
    foreach (side; SIDES) {
        if (part.isOpen(side)) {
            Box face = faceOf(box, side);
            part.tower.paint(palette.band, face, Rhythm(part.story, part.story - 1, 1));
            foreach (mullion; strips(face, spacing).slice()) {
                part.tower.paint(palette.trim, mullion);
            }
        }
    }
}

Tier penthouse(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink, tier.high, tier.high);
    int inset = narrowing(xSpan(roofBox), ySpan(roofBox), PENTHOUSE_SETBACK, LEAST_WIDTH);
    Tier cap = Tier(tier.high + 1, tier.high + part.story, tier.shrink + inset);
    shell(part, Palette(palette.band, Material.none, palette.floor), cap);
    return cap;
}

void antenna(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink, tier.high, tier.high);
    part.tower.paint(palette.trim, boxOf(middlePair(xSpan(roofBox)), middlePair(ySpan(roofBox)), Span(tier.high + 1, tier.high + ANTENNA)));
}

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, setbacks(part, SETBACKS));
    foreach (tier; stack.slice()) {
        curtain(part, spec.palette, shell(part, spec.palette, tier));
        roof(part, spec.palette, traits.roof, tier);
    }
    Tier stand = penthouse(part, spec.palette, stack.top());
    offices(part, stack.top());
    stairwell(part, stack.top(), spec.palette.trim);
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.glass);
    if (choice == 0) {
        antenna(part, spec.palette, stand);
    } else if (choice == 1) {
        masts(part, spec.palette, stand);
    } else {
        helipad(part, spec.palette, stand);
    }
}
