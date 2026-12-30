module plugins.ship.tables;

import base.maybe : MaybeIndex;
import plugins.ship.materials : Materials;

struct MoonDresses {
    MaybeIndex!ubyte ochre;
    MaybeIndex!ubyte toxic;
    MaybeIndex!ubyte monu;
}

struct Ship {
    Materials materials;
    MoonDresses dresses;
}
