module plugins.buildings.deco;

import common.worldgen.site : Box, Span;
import plugins.buildings.building : Form, Palette, Part, Spec, Tier, Tiers, Traits, enter, footprint, masonry, middlePair, partOf, pickCrown, pyramid, roof, setbacks, shell, shop, stairwell, storefront, tiers, widened, xSpan, ySpan;
import plugins.turtle.turtle : Turtle, boxOf;

enum int SETBACKS = 2;
enum int SPIRE = 10;

void spire(ref const Part part, Palette palette, Tier tier) {
    Box roofBox = footprint(part, tier.shrink, tier.high, tier.high);
    Span x = middlePair(xSpan(roofBox));
    Span y = middlePair(ySpan(roofBox));
    part.tower.paint(palette.trim, boxOf(widened(x, 2), widened(y, 2), Span(tier.high + 1, tier.high + 2)));
    part.tower.paint(palette.trim, boxOf(widened(x, 1), widened(y, 1), Span(tier.high + 3, tier.high + 5)));
    part.tower.paint(palette.trim, boxOf(x, y, Span(tier.high + 6, tier.high + SPIRE)));
}

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, setbacks(part, SETBACKS));
    foreach (tier; stack.slice()) {
        masonry(part, spec.palette, shell(part, spec.palette, tier));
        roof(part, spec.palette, traits.roof, tier);
    }
    storefront(part);
    shop(part, stack.top());
    stairwell(part, stack.top(), spec.palette.wall);
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.deco);
    if (choice < 2) {
        spire(part, spec.palette, stack.top());
    } else {
        pyramid(part, spec.palette, stack.top());
    }
}
