module plugins.ship.tables;

import base.maybe : MaybeIndex;
import plugins.ship.materials : Materials;

struct MoonDresses {
    MaybeIndex!uint ochre;
    MaybeIndex!uint toxic;
    MaybeIndex!uint monu;
}

struct Ship {
    Materials materials;
    MoonDresses dresses;
}
