module plugins.game.blocks;

import base.flags : Flags;
import common.material : ByteColor, Mark, Material, Materials, Substance, Trait;
import plugins.base.blocks : PLAIN, lit, solid;

enum uint SIGN_COLOR = 0xd6c48c;
enum uint SIGN_INK = 0x2c1c10;
enum uint DOOR_COLOR = 0x8c7054;
enum uint WIRE_INK = 0xffffff;
enum uint SHOWN_DIGITS = 11;
immutable uint[SHOWN_DIGITS] DIGIT_COLORS = [0x14281a, 0x1a3c26, 0x205032, 0x28643e, 0x30784a, 0x3a8e58, 0x46a466, 0x56ba76, 0x66d086, 0x78e696, 0xc83c32];

struct GameBlocks {
    Material beacon;
    Material workbench;
    Material furnace;
    Material anvil;
    Material sieve;
    Material fineSieve;
    Material spool;
    Material spoolEditor;
    Material collatingDesk;
    Material pamphlet;
    Material chest;
    Material sign;
    Material littleSign;
    Material door;
    Material doorOpen;
    Material thinWire;
    Material doubleWire;
    Material thickWire;
    Material dottedWire;
    Material coredWire;
    Material logicBlock;
    Material lever;
    Material leverOn;
    Material tally;
    Material signalLamp;
    Material signalLampLit;
    Material signalDisplay;
    Material[SHOWN_DIGITS] digits;
    Material signalDoor;
    Material signalDoorOpen;
    Material pipe;
    Material ironPipe;
    Material steelPipe;
    Material pipeCarrying;
    Material pipeInlet;
    Material pipeOutlet;
}

Material addWire(ref Materials made, string title, uint color, Mark mark) {
    Substance given = {title: title, color: ByteColor.hex(color), mark: mark, ink: ByteColor.hex(WIRE_INK)};
    return made.add(given);
}

Material addHangingSign(ref Materials made, string title, string lettering = "") {
    Substance given = {title: title, color: ByteColor.hex(SIGN_COLOR), ink: ByteColor.hex(SIGN_INK), lettering: lettering, traits: Flags!Trait.of(Trait.glows, Trait.seeThrough, Trait.passable, Trait.hung, Trait.writable)};
    return made.add(given);
}

GameBlocks layGameBlocks(ref Materials made) {
    enum Flags!Trait OPEN = Flags!Trait.of(Trait.seeThrough, Trait.passable);
    enum Flags!Trait PIPE = Flags!Trait.of(Trait.seeThrough);
    GameBlocks blocks;
    blocks.beacon = made.lit("beacon", 0x78e6ff);
    blocks.workbench = made.solid("workbench", 0xa07846, 0.08f);
    blocks.furnace = made.solid("furnace", 0x5f5a58, 0.15f);
    blocks.anvil = made.solid("anvil", 0x464850, 0.05f);
    blocks.sieve = made.solid("sieve", 0xaa8c64, 0.2f);
    blocks.fineSieve = made.solid("fine sieve", 0xbe7d50, 0.18f);
    blocks.spool = made.lit("spool", 0xbe96ff);
    blocks.spoolEditor = made.solid("spool editor", 0x846cb0, 0.06f);
    blocks.collatingDesk = made.lit("collating desk", 0xd6b048, 0.04f);
    blocks.pamphlet = made.solid("pamphlet", 0xe8e0c4, 0.04f);
    blocks.chest = made.solid("chest", 0x8c6236, 0.1f);
    Substance sign = {title: "sign", color: ByteColor.hex(SIGN_COLOR), grain: 0.06f, ink: ByteColor.hex(SIGN_INK), traits: Flags!Trait.of(Trait.glows, Trait.writable)};
    blocks.sign = made.add(sign);
    blocks.littleSign = made.addHangingSign("little sign");
    blocks.door = made.solid("door", DOOR_COLOR, 0.05f);
    blocks.doorOpen = made.solid("door", DOOR_COLOR, 0, PLAIN, OPEN);
    blocks.thinWire = made.addWire("thin wire", 0xb03a30, Mark.thin);
    blocks.doubleWire = made.addWire("double wire", 0xa08618, Mark.double_);
    blocks.thickWire = made.addWire("thick wire", 0x2e8440, Mark.thick);
    blocks.dottedWire = made.addWire("dotted wire", 0x3058b0, Mark.dotted);
    blocks.coredWire = made.addWire("cored wire", 0x8438a0, Mark.cored);
    blocks.logicBlock = made.lit("logic block", 0x32343c, 0.03f);
    blocks.lever = made.solid("lever", 0x785a46);
    blocks.leverOn = made.lit("lever on", 0xa08c46);
    blocks.tally = made.solid("tally", 0x6e5a8c);
    blocks.signalLamp = made.solid("signal lamp", 0x3c3a34, 0.04f);
    blocks.signalLampLit = made.lit("signal lamp lit", 0xffe696);
    blocks.signalDisplay = made.lit("digit display", 0x101418);
    foreach (digit, color; DIGIT_COLORS) {
        blocks.digits[digit] = made.lit("digit display", color);
    }
    blocks.signalDoor = made.solid("signal door", 0x5a6e78, 0.05f);
    blocks.signalDoorOpen = made.solid("signal door open", 0x8cb4c8, 0.02f, PLAIN, OPEN);
    blocks.pipe = made.solid("pipe", 0xa8b0a4, 0.03f, PLAIN, PIPE);
    blocks.ironPipe = made.solid("iron pipe", 0xc4c8d2, 0.03f, PLAIN, PIPE);
    blocks.steelPipe = made.solid("steel pipe", 0x6e8cb4, 0.03f, PLAIN, PIPE);
    blocks.pipeCarrying = made.solid("pipe", 0xd8b048, 0.03f);
    blocks.pipeInlet = made.solid("pipe inlet", 0x8c7a3c, 0.04f);
    blocks.pipeOutlet = made.solid("pipe outlet", 0x4a7a5a, 0.04f);
    return blocks;
}
