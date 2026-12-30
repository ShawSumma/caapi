module plugins.ship.auroras;

import core.stdc.math : ceil;
import common.material : Material;
import common.worldgen.site : Section;
import plugins.ship.materials : Materials;
import plugins.turtle.patch : Aimed, Crossing, Lifter, Patch, aimedAt, eachContour, patchOf;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, between, cornersOf, quarterHash;

enum ulong CURTAIN_SALT = 0x4155_524F;
enum ulong REACH_SALT = 0x4155_5245;
enum ulong SAG_SALT = 0x4155_5341;
enum ulong BAND_SALT = 0x4155_4241;
enum double CURTAIN_HALF = 0.7;
enum double CURTAIN_OVERLAP = 0.6;
enum double CURTAIN_SAG = 5;
enum ulong RAY_SALT = 0x4155_5259;
enum uint MOST_RAYS = 64;
enum double LEAST_RAY = 0.55;
enum double LEAST_BODY = 22;
enum double BODY_SPREAD = 30;
enum double ROW_TALL = 5;
enum double ROW_OVERLAP = 0.6;
enum double CLEAR_OF_LAND = 6;
enum double FAINT_FROM = 0.45;
enum double DUSK_FROM = 0.62;
enum double CROWN_FROM = 0.8;
enum double ION_FROM = 0.45;

enum Gas : ubyte {
    nitrogen,
    mixed,
    oxygen,
    faintOxygen,
    dusk,
    thinOxygen,
    nitrogenIon,
}

struct Sky {
    double low;
    double level;
    double rarest;
}

immutable Sky[1] OCHRE_SKIES = [Sky(62, 0.55, 0.62)];
immutable Sky[2] MONU_SKIES = [Sky(34, 0, -0.2), Sky(52, 0.4, 0.1)];

Material gasOf(Gas gas, ref const Materials materials) {
    return materials.auroras.items[gas];
}

void auroras(Turtle face, const(Sky)[] skies, ref const Materials materials) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    int cells = face.edgeCells() / 2;
    foreach (index; 0 .. FACE_CORNERS) {
        Lifter lifter = Lifter.over(corners[index]);
        ulong own = quarterHash(corners[index]);
        foreach (layer, ref sky; skies) {
            Patch line = patchOf(corners, index, CURTAIN_SALT + layer);
            Patch reach = patchOf(corners, index, REACH_SALT + layer);
            Patch sag = patchOf(corners, index, SAG_SALT + layer);
            Patch band = patchOf(corners, index, BAND_SALT + layer);
            uint rays = 0;
            void hang(Crossing from, Crossing to) {
                double middleX = (from.x + to.x) / 2;
                double middleY = (from.y + to.y) / 2;
                double strength = reach.atCell(middleX, middleY, cells);
                double ray = between(own, RAY_SALT + layer * MOST_RAYS + rays, LEAST_RAY, 1);
                rays += 1;
                if (strength > sky.rarest) {
                    double land = lifter.leveled(middleX, middleY, 0).relief();
                    double low = sky.low + CURTAIN_SAG * sag.atCell(middleX, middleY, cells);
                    double tall = ray * (LEAST_BODY + BODY_SPREAD * (strength - sky.rarest));
                    double kind = band.atCell(middleX, middleY, cells);
                    if (low > land + CLEAR_OF_LAND) {
                        foreach (row; 0 .. cast(int) ceil(tall / ROW_TALL)) {
                            double foot = low + row * ROW_TALL;
                            Aimed panel = aimedAt(lifter.leveled(from.x, from.y, foot), lifter.leveled(to.x, to.y, foot), lifter.cell);
                            curtainRow(panel, gasOf(gasAt(row * ROW_TALL / tall, row, kind), materials));
                        }
                    }
                }
            }
            eachContour!hang(line, sky.level, cells);
        }
    }
}

Gas gasAt(double share, int row, double kind) {
    if (row == 0) {
        return Gas.nitrogen;
    } else if (row == 1) {
        return Gas.mixed;
    } else if (share < FAINT_FROM) {
        return Gas.oxygen;
    } else if (share < DUSK_FROM) {
        return Gas.faintOxygen;
    } else if (kind < -ION_FROM) {
        return Gas.nitrogenIon;
    } else if (share < CROWN_FROM) {
        return Gas.dusk;
    } else {
        return Gas.thinOxygen;
    }
}

void curtainRow(Aimed panel, Material gas) {
    if (panel.cells > 0) {
        panel.pen.limbBoxed(gas, panel.cells + CURTAIN_OVERLAP, Section(-CURTAIN_HALF, CURTAIN_HALF, 0, ROW_TALL + ROW_OVERLAP));
    }
}
