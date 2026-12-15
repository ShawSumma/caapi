module plugins.game.figure;

import core.stdc.math : cosf, fabsf, floorf, sinf, tanf;
import base.numbers : PI, RADIANS_PER_DEGREE, clamped;
import base.splitmix : SplitMix;
import base.units : Angle, Length, Speed, Time;
import base.vector3 : Vec3;
import client.meshing : CORNERS_PER_FACE;
import plugins.api.flags : Flags;

enum uint OCCLUSION_LEVELS = 3;
enum uint OCCLUSION_BITS = 2;

enum CornerCell : ubyte {
    edgeB,
    edgeC,
    diagonal,
}

uint cornerOcclusion(Flags!CornerCell occupied) {
    if (occupied.has(CornerCell.edgeB) && occupied.has(CornerCell.edgeC)) {
        return 0;
    } else {
        uint level = OCCLUSION_LEVELS;
        foreach (cell; [CornerCell.edgeB, CornerCell.edgeC, CornerCell.diagonal]) {
            if (occupied.has(cell)) {
                level -= 1;
            }
        }
        return level;
    }
}

enum int FIGURE_TALL = 16;
enum Vec3!int FIGURE_LOW = Vec3!int(-4, 0, -8);
enum Vec3!int FIGURE_SIZE = Vec3!int(8, 20, 16);
enum uint FIGURE_CELLS = FIGURE_SIZE.x * FIGURE_SIZE.y * FIGURE_SIZE.z;
enum uint VOXEL_FACES = 6;
enum uint CORNERS_PER_WORD = uint.sizeof * 8 / OCCLUSION_BITS;

enum int LIMB_ROWS = 6;
enum int LIMB_WIDE = 2;
enum int HIP_ROW = 6;
enum int SHOULDER_ROW = 12;
enum int TORSO_HALF_WIDE = 2;
enum int HEAD_HALF_WIDE = 2;
enum int HEAD_ROWS = 4;
enum int EYE_ROW = SHOULDER_ROW + 1;
enum int HAND_ROWS = 2;
enum int SHOE_ROWS = 1;

enum float HANGING_MOST = PI / 4;
enum float STRIDE_SWING = cast(float)(35 * RADIANS_PER_DEGREE);
enum Length STRIDE_LENGTH = Length(0.11f);
enum float HEAD_PITCH_MOST = PI / 4;
enum float LEVEL_ARM = PI / 2;
enum float CHOP_SWING = cast(float)(30 * RADIANS_PER_DEGREE);
enum Time CHOP_PERIOD = Time(0.4f);
enum Time REACH_TIME = Time(0.3f);

enum float VOXEL_SHADE_SPREAD = 0.14f;
enum ulong VOXEL_SHADE_SALT = 0x564F_5845_4C;

struct Tint {
    ubyte red;
    ubyte green;
    ubyte blue;
}

enum Tint SHIRT = Tint(150, 112, 222);
enum Tint TROUSERS = Tint(86, 70, 146);
enum Tint SHOES = Tint(48, 36, 78);
enum Tint SKIN = Tint(216, 198, 244);
enum Tint HAIR = Tint(84, 52, 128);
enum Tint EYES = Tint(26, 16, 44);

enum LimbSpot : ubyte {
    leftLeg,
    rightLeg,
    leftArm,
    rightArm,
}

enum ArmWork : ubyte {
    resting,
    mining,
    reaching,
}

struct Gait {
    float cycles = 0;
    float share = 0;
    Time working;
    ArmWork arm;

    void walk(Speed speed, Speed full, Time dt) {
        share = clamped((speed / full).value, 0.0f, 1.0f);
        float walked = cycles + (speed * dt / STRIDE_LENGTH).value;
        cycles = walked - floorf(walked);
    }

    void work(ArmWork doing, Time dt) {
        final switch (doing) {
            case ArmWork.mining:
                if (arm == ArmWork.mining) {
                    working = working + dt;
                } else {
                    working = Time(0);
                }
                arm = ArmWork.mining;
                break;
            case ArmWork.reaching:
                working = Time(0);
                arm = ArmWork.reaching;
                break;
            case ArmWork.resting:
                if (arm == ArmWork.reaching && working < REACH_TIME) {
                    working = working + dt;
                } else {
                    arm = ArmWork.resting;
                }
                break;
        }
    }

    float swing() const {
        return STRIDE_SWING * share * sinf(2 * PI * cycles);
    }

    float rightArmAngle(Angle pitch) const {
        float aimed = LEVEL_ARM + clamped(pitch.value, -HEAD_PITCH_MOST, HEAD_PITCH_MOST);
        final switch (arm) {
            case ArmWork.resting:
                return -swing();
            case ArmWork.mining:
                return clamped(aimed + CHOP_SWING * sinf(2 * PI * (working / CHOP_PERIOD).value), HANGING_MOST + 0.01f, PI - HANGING_MOST);
            case ArmWork.reaching:
                return clamped(aimed, HANGING_MOST + 0.01f, PI - HANGING_MOST);
        }
    }
}

struct FigureVoxel {
    Vec3!int at;
    Tint tint;
    uint[2] occlusion;
}

int nearestWhole(float value) {
    return cast(int) floorf(value + 0.5f);
}

Tint shadedBy(Tint tint, ulong seed) {
    float share = 1 + VOXEL_SHADE_SPREAD * (SplitMix(seed ^ VOXEL_SHADE_SALT).roll() - 0.5f) * 2;
    return Tint(cast(ubyte) clamped(tint.red * share, 0.0f, 255.0f), cast(ubyte) clamped(tint.green * share, 0.0f, 255.0f), cast(ubyte) clamped(tint.blue * share, 0.0f, 255.0f));
}

enum Filling : ubyte {
    empty,
    solid,
}

struct FigureGrid {
    Tint[FIGURE_CELLS] tints;
    Filling[FIGURE_CELLS] filled;

    static size_t indexOf(Vec3!int at) {
        return (at.x - FIGURE_LOW.x) + FIGURE_SIZE.x * ((at.y - FIGURE_LOW.y) + FIGURE_SIZE.y * (at.z - FIGURE_LOW.z));
    }

    static bool isWithin(Vec3!int at) {
        return at.x >= FIGURE_LOW.x && at.x < FIGURE_LOW.x + FIGURE_SIZE.x && at.y >= FIGURE_LOW.y && at.y < FIGURE_LOW.y + FIGURE_SIZE.y && at.z >= FIGURE_LOW.z && at.z < FIGURE_LOW.z + FIGURE_SIZE.z;
    }

    bool isFilled(Vec3!int at) const {
        return isWithin(at) && filled[indexOf(at)] == Filling.solid;
    }

    void put(Vec3!int at, Tint tint, uint part, Vec3!int onPart) {
        assert(isWithin(at));
        ulong seed = (cast(ulong) part << 24) | (cast(ulong)(onPart.x & 0xFF) << 16) | (cast(ulong)(onPart.y & 0xFF) << 8) | (onPart.z & 0xFF);
        tints[indexOf(at)] = shadedBy(tint, seed);
        filled[indexOf(at)] = Filling.solid;
    }

    void limb(LimbSpot spot, int left, int joint, float angle, Tint along, Tint end, int endRows) {
        foreach (row; 0 .. LIMB_ROWS) {
            Tint tint = along;
            if (row >= LIMB_ROWS - endRows) {
                tint = end;
            }
            float middle = row + 0.5f;
            foreach (across; 0 .. LIMB_WIDE) {
                foreach (deep; 0 .. LIMB_WIDE) {
                    Vec3!int at;
                    if (!(fabsf(angle) > HANGING_MOST)) {
                        at = Vec3!int(left + across, joint - 1 - row, deep - 1 - nearestWhole(tanf(angle) * middle));
                    } else {
                        at = Vec3!int(left + across, joint - 1 - deep - nearestWhole(cosf(angle) / sinf(angle) * middle), -1 - row);
                    }
                    put(at, tint, spot, Vec3!int(across, row, deep));
                }
            }
        }
    }

    void torso() {
        enum uint PART = LimbSpot.max + 1;
        foreach (x; -TORSO_HALF_WIDE .. TORSO_HALF_WIDE) {
            foreach (y; HIP_ROW .. SHOULDER_ROW) {
                foreach (z; -1 .. 1) {
                    put(Vec3!int(x, y, z), SHIRT, PART, Vec3!int(x, y, z));
                }
            }
        }
    }

    void head(Angle pitch) {
        enum uint PART = LimbSpot.max + 2;
        float slope = tanf(clamped(pitch.value, -HEAD_PITCH_MOST, HEAD_PITCH_MOST));
        foreach (x; -HEAD_HALF_WIDE .. HEAD_HALF_WIDE) {
            foreach (row; 0 .. HEAD_ROWS) {
                foreach (z; -HEAD_HALF_WIDE .. HEAD_HALF_WIDE) {
                    int y = SHOULDER_ROW + row;
                    Tint tint = SKIN;
                    if (row == HEAD_ROWS - 1 || z == HEAD_HALF_WIDE - 1 || (row == HEAD_ROWS - 2 && z == 0)) {
                        tint = HAIR;
                    } else if (y == EYE_ROW && z == -HEAD_HALF_WIDE && (x == -HEAD_HALF_WIDE || x == HEAD_HALF_WIDE - 1)) {
                        tint = EYES;
                    }
                    put(Vec3!int(x, y + nearestWhole(-slope * (z + 0.5f)), z), tint, PART, Vec3!int(x, row, z));
                }
            }
        }
    }

    void pose(ref const Gait gait, Angle pitch) {
        torso();
        limb(LimbSpot.leftLeg, -LIMB_WIDE, HIP_ROW, -gait.swing(), TROUSERS, SHOES, SHOE_ROWS);
        limb(LimbSpot.rightLeg, 0, HIP_ROW, gait.swing(), TROUSERS, SHOES, SHOE_ROWS);
        limb(LimbSpot.leftArm, -TORSO_HALF_WIDE - LIMB_WIDE, SHOULDER_ROW, gait.swing(), SHIRT, SKIN, HAND_ROWS);
        limb(LimbSpot.rightArm, TORSO_HALF_WIDE, SHOULDER_ROW, gait.rightArmAngle(pitch), SHIRT, SKIN, HAND_ROWS);
        head(pitch);
    }

    bool isBuried(Vec3!int at) const {
        uint face = 0;
        while (face < VOXEL_FACES && isFilled(besideFace(at, face))) {
            face += 1;
        }
        return face == VOXEL_FACES;
    }

    uint[2] occlusionOf(Vec3!int at) const {
        uint[2] made = [0, 0];
        foreach (face; 0 .. VOXEL_FACES) {
            size_t axis = axisOfFace(face);
            size_t second = (axis + 1) % 3;
            size_t third = (axis + 2) % 3;
            Vec3!int base = besideFace(at, face);
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                Vec3!int edgeB = base;
                edgeB[second] += cast(int)(corner & 1) * 2 - 1;
                Vec3!int edgeC = base;
                edgeC[third] += cast(int)(corner >> 1) * 2 - 1;
                Vec3!int diagonal = edgeB;
                diagonal[third] = edgeC[third];
                Flags!CornerCell occupied;
                occupied.put(CornerCell.edgeB, isFilled(edgeB));
                occupied.put(CornerCell.edgeC, isFilled(edgeC));
                occupied.put(CornerCell.diagonal, isFilled(diagonal));
                uint number = face * CORNERS_PER_FACE + corner;
                made[number / CORNERS_PER_WORD] |= cornerOcclusion(occupied) << (OCCLUSION_BITS * (number % CORNERS_PER_WORD));
            }
        }
        return made;
    }
}

size_t axisOfFace(uint face) {
    return 2 - face / 2;
}

Vec3!int besideFace(Vec3!int at, uint face) {
    Vec3!int beside = at;
    beside[axisOfFace(face)] += cast(int)(face & 1) * 2 - 1;
    return beside;
}

void visitFigure(V)(ref const Gait gait, Angle pitch, ref V visitor) {
    FigureGrid grid;
    grid.pose(gait, pitch);
    foreach (z; FIGURE_LOW.z .. FIGURE_LOW.z + FIGURE_SIZE.z) {
        foreach (y; FIGURE_LOW.y .. FIGURE_LOW.y + FIGURE_SIZE.y) {
            foreach (x; FIGURE_LOW.x .. FIGURE_LOW.x + FIGURE_SIZE.x) {
                Vec3!int at = Vec3!int(x, y, z);
                if (grid.isFilled(at) && !grid.isBuried(at)) {
                    visitor.visitVoxel(FigureVoxel(at, grid.tints[FigureGrid.indexOf(at)], grid.occlusionOf(at)));
                }
            }
        }
    }
}
