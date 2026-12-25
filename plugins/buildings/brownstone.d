module plugins.buildings.brownstone;

import plugins.buildings.building : Form, Part, Spec, Tiers, Traits, chimney, dressFront, enter, masonry, partOf, pickCrown, roof, shell, tiers;
import plugins.turtle.turtle : Turtle;

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, 0);
    foreach (tier; stack.slice()) {
        masonry(part, spec.palette, shell(part, spec.palette, tier));
        roof(part, spec.palette, traits.roof, tier);
    }
    dressFront(part, spec.palette, stack.top());
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.brownstone);
    if (choice == 0) {
        chimney(part, spec.palette, stack.top());
    }
}
