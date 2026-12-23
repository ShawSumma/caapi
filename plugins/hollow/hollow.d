module plugins.hollow.hollow;

import core.stdc.math : cos, sin, sqrt;
import contract.api : Declare, dataOf;
import contract.binding : List, bound, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : GroundKind, HorosphereForm, Shell, ShellMaze, ShellRegion;
import contract.material : Material;
import contract.registry : Entered;
import contract.site : Site, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.turtle.turtle : PI, Turtle, upright;

enum KindTag HOLLOW_TAG = kindNamed("hollow:hollow");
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
    double radius;
    double thickness;
    double[REGION_COUNT] shares;
    double warp;
    double warpFrequency;
    double warpGain;
    double hedgeHeight;
    double mazePitch;
    double slope;
    double slopeLength;
}

struct Hollow {
    Materials materials;
    Tuning tuning;
}

void resolve(const(Content)* content, void* state) {
    Hollow* hollow = &stateOf!Hollow(state);
    hollow.materials = content.bound!Materials("hollow:materials");
    hollow.tuning = content.settingsOf!Tuning("hollow");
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

void world(const(Declare)* declare, Site site, const(void)* data) {
    const(Hollow)* hollow = cast(const(Hollow)*) dataOf!Entered(data).state;
    const(Materials)* materials = &hollow.materials;
    const(Tuning)* tuning = &hollow.tuning;
    GroundKind kind = {tag: HOLLOW_TAG, form: HorosphereForm.bare};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, HOLLOW_TAG);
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
