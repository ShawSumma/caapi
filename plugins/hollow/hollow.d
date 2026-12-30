module plugins.hollow.hollow;

import core.stdc.math : cos, sin, sqrt;
import base.list : List;
import common.material : Material;
import common.worldgen.api : Declare;
import common.worldgen.grounds : GroundKind, HorosphereForm, Shell, ShellMaze, ShellRegion;
import common.worldgen.site : Site, Spot;
import common.worldgen.tags : KindTag, kindTag;
import common.worldgen.world : Entered;
import plugins.turtle.turtle : PI, Turtle, upright;

enum KindTag HOLLOW = kindTag!Hollow;
enum size_t MOST_HEDGES = 16;
enum uint REGION_COUNT = 12;
immutable Spot SPAWN = Spot(6, 6, 0);

struct Hedge {
    Material leaves;
    Material feature;
}

struct Materials {
    Material floor;
    Material stone;
    Material light;
    Material water;
    Material flower;
    Material chest;
    List!(Hedge, MOST_HEDGES) hedges;
}

struct Tuning {
    double radius = 10;
    double thickness = 0.5;
    double[REGION_COUNT] shares = [0.92, 0.95, 0.94, 0.9, 0.93, 0.95, 0.92, 0.9, 0.94, 0.93, 0.95, 0.91];
    double warp = 0.3;
    double warpFrequency = 2;
    double warpGain = 0.6;
    double hedgeHeight = 6;
    double mazePitch = 6;
    double slope = 4;
    double slopeLength = 160;
}

struct Hollow {
    Materials materials;
    Tuning tuning;
}

double goldenAngle() {
    return PI * (3 - sqrt(5.0));
}

ShellRegion regionAt(uint index, ref const Materials materials, ref const Tuning tuning) {
    double height = 1 - 2 * (index + 0.5) / REGION_COUNT;
    double across = sqrt(1 - height * height);
    double turn = index * goldenAngle();
    Hedge hedge = materials.hedges.items[index % materials.hedges.count];
    return ShellRegion([across * cos(turn), height, across * sin(turn)], hedge.leaves, hedge.feature, tuning.shares[index]);
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Hollow)* hollow = cast(const(Hollow)*) entered.state;
    const(Materials)* materials = &hollow.materials;
    const(Tuning)* tuning = &hollow.tuning;
    GroundKind kind = {tag: HOLLOW, form: HorosphereForm.bare};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, HOLLOW);
    ShellRegion[REGION_COUNT] regions;
    foreach (index; 0 .. REGION_COUNT) {
        regions[index] = regionAt(index, *materials, *tuning);
    }
    ShellMaze maze = {
        hedgeHeight: tuning.hedgeHeight,
        pitchCells: tuning.mazePitch,
        slope: tuning.slope,
        slopeLength: tuning.slopeLength,
        stone: materials.stone,
        light: materials.light,
        water: materials.water,
        flower: materials.flower,
        chest: materials.chest,
    };
    Shell shell = {
        radius: tuning.radius,
        thickness: tuning.thickness,
        regions: regions[],
        warp: tuning.warp,
        warpFrequency: tuning.warpFrequency,
        warpGain: tuning.warpGain,
        floor: materials.floor,
        maze: maze,
    };
    declare.shell(declare, &shell);
    Turtle at = upright(Turtle(&declare.api, site));
    at.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}
