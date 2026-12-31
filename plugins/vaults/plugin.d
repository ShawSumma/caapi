module plugins.vaults.plugin;

import base.array : Array;
import common.worldgen.grounds : HorosphereForm, RisingKind;
import common.worldgen.world : World;
import plugins.carve.geometry : UPPER_COLUMN_REACH;
import plugins.caves.plugin : undergroundWorld;
import plugins.caves.tables : Caves;
import plugins.connector.settings : Bridge, ConnectorMaterials = Materials, Ground;
import plugins.earth.blocks : BaseBlocks;
import plugins.map.areas : AreaKind, addArea;
import plugins.session.plugin : PlaceGroups;
import plugins.vaults.tags : VAULTS;
import plugins.vaults.vaults : CRYPT_BELOW, Palette, RISING_HEIGHTS, RISING_SHARE, Vaults, VaultsWorld, foot, hall, portAt, portShare, risenVaults, vaultsLook, world;

Ground vaultsGround() {
    return Ground(VAULTS, 0, Bridge.hidden);
}

void vaultsFrom(ref Vaults into, ref const BaseBlocks base, ref const ConnectorMaterials connector) {
    into.connector = connector;
    into.materials.lamp = base.lightPanel;
    into.materials.water = base.water;
    into.materials.brazier = base.lava;
    into.materials.runner = base.dyedCarpet;
    into.materials.palettes.add(Palette(base.marble, base.ferricSandstone, base.sandstone, base.plaster, base.limeBrick, base.ferricSandstone));
    into.materials.palettes.add(Palette(base.dolomite, base.slate, base.plaster, base.marble, base.sandstone, base.sandstone));
    into.materials.palettes.add(Palette(base.sandstone, base.marble, base.ferricSandstone, base.sandstone, base.plaster, base.sandstone));
    into.materials.palettes.add(Palette(base.diorite, base.basalt, base.limeBrick, base.plaster, base.marble, base.marble));
}

void addVaultsAreas(ref Array!AreaKind kinds, ref const PlaceGroups places) {
    AreaKind vaults = {title: "Vaults", listed: places.higher.listed, ground: VAULTS, sight: VAULTS};
    addArea(kinds, vaults);
}

VaultsWorld vaultsOver(const(Vaults)* vaults, const(Caves)* caves) {
    return VaultsWorld(vaults, undergroundWorld(caves));
}

World vaultsWorld(const(VaultsWorld)* state) {
    return World("vaults", "Vaults", &world, state);
}

World risenVaultsScene(const(Vaults)* vaults) {
    return World("risenvaults", "Vaults in the sky", &risenVaults, vaults);
}

RisingKind vaultsKind(const(Vaults)* vaults) {
    RisingKind rising = {share: RISING_SHARE, form: HorosphereForm.solid, tag: VAULTS, tile: &hall, look: vaultsLook(), mostPorts: &portShare, ports: &portAt, cellsAbove: UPPER_COLUMN_REACH, cellsBelow: CRYPT_BELOW, foot: &foot, heights: RISING_HEIGHTS, state: vaults};
    return rising;
}
