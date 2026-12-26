module plugins.ship.auroras;

import contract.material : Material;
import contract.site : Section;
import plugins.ship.materials : Materials;
import plugins.turtle.patch : Aimed, Crossing, Lifter, Patch, aimedAt, eachContour, patchOf;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, cornersOf;

enum ulong CURTAIN_SALT = 0x4155_524F;
enum ulong REACH_SALT = 0x4155_5245;
enum ulong SAG_SALT = 0x4155_5341;
enum ulong BAND_SALT = 0x4155_4241;
enum double CURTAIN_HALF = 0.7;
enum double CURTAIN_OVERLAP = 0.6;
enum double CURTAIN_SAG = 5;
enum double FRINGE = 2;
enum double LEAST_BODY = 7;
enum double BODY_SPREAD = 15;
enum double CROWN_FROM = 0.4;
enum double CROWN_TALL = 9;
enum double HYDROGEN_FROM = 0.55;

enum Gas : ubyte {
    oxygen,
    hydrogen,
    nitrogen,
    thinOxygen,
    nitrogenIon,
}

struct Sky {
    double low;
    double level;
    double rarest;
}

immutable Sky[1] OCHRE_SKIES = [Sky(62, 0.55, 0.62)];
immutable Sky[3] MONU_SKIES = [Sky(44, 0, -0.35), Sky(62, 0.3, -0.2), Sky(70, -0.45, 0)];

Material gasOf(Gas gas, ref const Materials materials) {
    return materials.auroras.items[gas];
}

void auroras(Turtle face, const(Sky)[] skies, ref const Materials materials) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    int cells = face.edgeCells() / 2;
    foreach (index; 0 .. FACE_CORNERS) {
        Lifter lifter = Lifter.over(corners[index]);
        foreach (layer, ref sky; skies) {
            Patch line = patchOf(corners, index, CURTAIN_SALT + layer);
            Patch reach = patchOf(corners, index, REACH_SALT + layer);
            Patch sag = patchOf(corners, index, SAG_SALT + layer);
            Patch band = patchOf(corners, index, BAND_SALT + layer);
            void hang(Crossing from, Crossing to) {
                double middleX = (from.x + to.x) / 2;
                double middleY = (from.y + to.y) / 2;
                double strength = reach.atCell(middleX, middleY, cells);
                if (strength > sky.rarest) {
                    double low = sky.low + CURTAIN_SAG * sag.atCell(middleX, middleY, cells);
                    double tall = LEAST_BODY + BODY_SPREAD * (strength - sky.rarest);
                    Aimed panel = aimedAt(lifter.leveled(from.x, from.y, low), lifter.leveled(to.x, to.y, low), lifter.cell);
                    double kind = band.atCell(middleX, middleY, cells);
                    curtain(panel, tall, kind, strength - sky.rarest, materials);
                }
            }
            eachContour!hang(line, sky.level, cells);
        }
    }
}

void curtain(Aimed panel, double tall, double kind, double strength, ref const Materials materials) {
    Gas fringe = Gas.nitrogen;
    Gas crown = Gas.thinOxygen;
    if (kind > HYDROGEN_FROM) {
        fringe = Gas.hydrogen;
    } else if (kind < -HYDROGEN_FROM) {
        crown = Gas.nitrogenIon;
    }
    double length = panel.cells + CURTAIN_OVERLAP;
    if (panel.cells > 0) {
        panel.pen.limbBoxed(gasOf(fringe, materials), length, Section(-CURTAIN_HALF, CURTAIN_HALF, 0, FRINGE));
        panel.pen.limbBoxed(gasOf(Gas.oxygen, materials), length, Section(-CURTAIN_HALF, CURTAIN_HALF, FRINGE, FRINGE + tall));
        if (strength > CROWN_FROM) {
            panel.pen.limbBoxed(gasOf(crown, materials), length, Section(-CURTAIN_HALF, CURTAIN_HALF, FRINGE + tall, FRINGE + tall + CROWN_TALL));
        }
    }
}
