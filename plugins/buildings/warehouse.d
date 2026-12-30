module plugins.buildings.warehouse;

import common.worldgen.site : Rhythm;
import plugins.buildings.building : Form, Part, Spec, Tiers, Traits, bandWindows, chimney, enter, fireEscape, masonry, partOf, pickCrown, roof, shell, tiers, waterTower;
import plugins.turtle.turtle : Turtle, mixed;

enum ulong WINDOWS_SALT = 0x57494E44;

enum Windows : ubyte {
    high,
    tall,
}

enum uint WINDOWS_COUNT = Windows.max + 1;

void build(Turtle site, ref const Spec spec, ref const Traits traits) {
    Part part = partOf(site, spec);
    Tiers stack = tiers(spec, 0);
    Windows windows = cast(Windows)(mixed(spec.seed, WINDOWS_SALT) % WINDOWS_COUNT);
    foreach (tier; stack.slice()) {
        final switch (windows) {
            case Windows.high:
                bandWindows(part, shell(part, spec.palette, tier), Rhythm(spec.story, spec.story - 2, 1));
                break;
            case Windows.tall:
                masonry(part, spec.palette, shell(part, spec.palette, tier));
                fireEscape(part, tier);
                break;
        }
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
