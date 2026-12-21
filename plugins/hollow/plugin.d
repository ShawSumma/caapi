module plugins.hollow.plugin;

import core.stdc.math : cos, sin, sqrt;
import contract.api : Api, dataOf, entryOf;
import contract.binding : List, bound, settingsOf;
import contract.content : BASE, Content, Dependency, FIRST_VERSION, GAME, Manifest, dependencyOn, stateOf;
import contract.grounds : HorosphereForm, KindId, Shell, ShellRegion;
import contract.material : Material;
import contract.registry : Entered, Registry;
import contract.site : Site, Spot;
import contract.tags : tagNamed;
import plugins.turtle.turtle : PI, Turtle, upright;

enum uint HOLLOW_TAG = tagNamed("hollow:hollow");
enum size_t MOST_HEDGES = 16;
enum uint REGION_COUNT = 12;
immutable Spot SPAWN = Spot(6, 6, 0);
enum string LOOK = "hollow:sunlit";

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

void world(const(Api)* api, Site site, const(void)* data) {
    const(Hollow)* hollow = cast(const(Hollow)*) dataOf!Entered(data).state;
    const(Materials)* materials = &hollow.materials;
    const(Tuning)* tuning = &hollow.tuning;
    KindId kind = api.horosphere(api, 0, HorosphereForm.bare, HOLLOW_TAG, null, null, 0);
    api.rooted(api, kind);
    api.worldLook(api, LOOK);
    ShellRegion[REGION_COUNT] regions;
    foreach (index; 0 .. REGION_COUNT) {
        regions[index] = regionAt(index, *materials, *tuning);
    }
    Shell shell = Shell(tuning.radius, tuning.thickness, regions.ptr, REGION_COUNT, tuning.warp, tuning.warpFrequency, tuning.warpGain, materials.floor, tuning.hedgeHeight, tuning.mazePitch, tuning.slope, tuning.slopeLength, materials.stone, materials.light, materials.water, materials.flower, materials.chest);
    api.shell(api, &shell);
    Turtle at = upright(Turtle(api, site));
    at.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

immutable Dependency[2] NEEDS = [dependencyOn(BASE), dependencyOn(GAME)];
immutable Manifest MANIFEST = Manifest("hollow", FIRST_VERSION, NEEDS[], null, &resolve, null, import("plugins/hollow/settings.conf"), import("plugins/hollow/hollow.decl"), import("plugins/hollow/hollow.content"), Hollow.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "hollow", "Hollow", &world);
}
