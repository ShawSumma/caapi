module common.loaded;

import common.material : Materials;
import common.perception : Lenses;
import common.worldgen.palette : Palette;

struct Loaded {
    Materials materials;
    Lenses lenses;
    Palette palette;

    void release() {
        materials.release();
        lenses.release();
        palette.release();
    }
}
