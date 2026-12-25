module plugins.buildings.tenement;

import plugins.buildings.building : Form, Part, Spec, Tiers, Traits, chimney, dressFront, enter, fireEscape, masonry, partOf, pickCrown, roof, shell, shop, storefront, tiers, waterTower;
import plugins.turtle.turtle : Turtle;

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, 0);
    foreach (tier; stack.slice()) {
        masonry(part, spec.palette, shell(part, spec.palette, tier));
        roof(part, spec.palette, traits.roof, tier);
    }
    dressFront(part, spec.palette, stack.top());
    fireEscape(part, stack.top());
    storefront(part);
    shop(part, stack.top());
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.tenement);
    if (choice < 2) {
        waterTower(part, spec.palette, stack.top());
    } else {
        chimney(part, spec.palette, stack.top());
    }
}
