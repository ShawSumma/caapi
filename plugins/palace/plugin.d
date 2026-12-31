module plugins.palace.plugin;

import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : Risen;
import common.worldgen.site : Site, SitePart, Turn;
import common.worldgen.world : Entered, World;
import plugins.earth.blocks : BaseBlocks;
import plugins.earth.terrain : skyLook;
import plugins.palace.palace : DOOR_X, FaceHashes, GROUND, Halls, Materials, halls;
import plugins.turtle.turtle : Turtle, grass, middle;

struct Lawn {
    FaceHashes hashes;
    Material lawn;
}

Materials palaceMaterials(ref const BaseBlocks base) {
    Materials made = {stone: base.limestone, floor: base.marble, tread: base.limeBrick, window: base.glass, ceiling: base.plaster, rod: base.slate, lamp: base.lightPanel, carpet: base.dyedCarpet, water: base.water, lawn: base.grass};
    return made;
}

World palaceScene(const(Materials)* materials) {
    return World("palace", "Palace", &world, materials);
}

void lawn(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle face = Turtle(api, site);
    ulong hash = face.probeHash(SitePart.face);
    Lawn around = dataOf!Lawn(data);
    if (!around.hashes.contains(hash)) {
        grass(face, around.lawn);
    }
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Materials)* materials = cast(const(Materials)*) entered.state;
    Halls built = halls(Turtle(&declare.api, site), *materials);
    built.entranceRun.near.turn(Turn.rollLeft).entrance(0, -middle(DOOR_X), GROUND);
    Lawn around = Lawn(built.footprint.hashes, materials.lawn);
    declare.tile(declare, &lawn, &around, Lawn.sizeof);
    declare.worldLook(declare, skyLook());
}
