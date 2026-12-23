module plugins.buildings.warehouse;

import contract.site : Rhythm;
import plugins.buildings.building : Form, Part, Spec, Tiers, Traits, banded, chimney, enter, partOf, pickCrown, roof, shell, tiers, waterTower;
import plugins.turtle.turtle : STORY, Turtle;

enum Rhythm HIGH_ROWS = Rhythm(STORY, 2, 1);

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, 0);
    foreach (tier; stack.slice()) {
        banded(part, shell(part, spec.palette, tier), HIGH_ROWS);
        roof(part, spec.palette, traits.roof, tier);
    }
    enter(part, spec, stack.top());
    uint choice = pickCrown(site, Form.warehouse);
    if (choice == 0) {
        chimney(part, spec.palette, stack.top());
    } else if (choice == 1) {
        waterTower(part, spec.palette, stack.top());
    }
}
