module plugins.buildings.warehouse;

import contract.site : Rhythm;
import plugins.buildings.building : Form, Lots, Parts, Spec, Traits, banded, chimney, crown, enter, makeParts, pickCrown, roof, shell, tiers, waterTower;
import plugins.turtle.turtle : STORY;

enum Rhythm HIGH_ROWS = Rhythm(STORY, 2, 1);

void build(ref const Lots lots, Spec spec, ref const Traits traits) {
    Parts parts;
    makeParts(parts, lots, spec);
    foreach (ref part; parts.slice()) {
        foreach (tier; tiers(part, spec, 0).slice()) {
            banded(part, shell(part, spec.palette, tier), tier, HIGH_ROWS);
            if (tier.isRoofed()) {
                roof(part, spec.palette, traits.roof, tier);
            }
        }
    }
    enter(parts, spec);
    uint choice = pickCrown(parts.items[0].site, Form.warehouse);
    if (choice == 0) {
        crown(parts, spec.palette, &chimney);
    } else if (choice == 1) {
        crown(parts, spec.palette, &waterTower);
    }
}
