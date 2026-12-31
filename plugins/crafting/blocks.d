module plugins.crafting.blocks;

import base.flags : Flags;
import common.material : ByteColor, Mark, Material, Materials, Substance, Trait;
import plugins.earth.blocks : PLAIN, lit, solid;

enum uint SIGN_COLOR = 0xd6c48c;
enum uint SIGN_INK = 0x2c1c10;
enum uint DOOR_COLOR = 0x8c7054;
enum uint WIRE_INK = 0xffffff;
enum uint SHOWN_DIGITS = 11;
enum string DIGIT_LETTERS = "0123456789-";
static assert(DIGIT_LETTERS.length == SHOWN_DIGITS);
enum uint DIGIT_INK = 0xf4fff6;
immutable uint[SHOWN_DIGITS] DIGIT_COLORS = [0x14281a, 0x1a3c26, 0x1e462c, 0x20502f, 0x225a36, 0x26643c, 0x286e42, 0x2c7848, 0x30824e, 0x348c54, 0xa83028];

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

Material addSign(ref Materials made, string lettering = "") {
    Substance given = {title: "sign", color: ByteColor.hex(SIGN_COLOR), grain: 0.06f, ink: ByteColor.hex(SIGN_INK), lettering: lettering, traits: Flags!Trait.of(Trait.glows, Trait.writable)};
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
    blocks.sign = made.addSign();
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
        Substance shown = {title: "digit display", color: ByteColor.hex(color), ink: ByteColor.hex(DIGIT_INK), lettering: DIGIT_LETTERS[digit .. digit + 1], traits: Flags!Trait.of(Trait.glows)};
        blocks.digits[digit] = made.add(shown);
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
