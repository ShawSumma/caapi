module plugins.buildings.tenement;

import plugins.buildings.building : Form, Part, Spec, Tiers, Traits, chimney, enter, masonry, partOf, pickCrown, roof, shell, storefront, tiers, waterTower;
import plugins.turtle.turtle : Turtle;

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, 0);
    foreach (tier; stack.slice()) {
        masonry(part, spec.palette, shell(part, spec.palette, tier));
        roof(part, spec.palette, traits.roof, tier);
    }
    storefront(part);
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.tenement);
    if (choice < 2) {
        waterTower(part, spec.palette, stack.top());
    } else {
        chimney(part, spec.palette, stack.top());
    }
}
