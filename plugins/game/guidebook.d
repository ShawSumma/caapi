module plugins.game.guidebook;

import base.maybe : Maybe;
import plugins.base.blocks : BaseBlocks;
import plugins.crafting.items : itemOf;
import plugins.game.bindings : Action;
import plugins.game.blocks : GameBlocks;
import plugins.game.goods : GameGroups, GameWares, IRON_PER_PICKAXE, ORE_PER_FINE_SIEVING, ORE_PER_SIEVING, PLANKS_PER_CHEST, PLANKS_PER_CHISEL, PLANKS_PER_PICKAXE, PLANKS_PER_SIEVE, PLANKS_PER_WORKBENCH, ROCK_PER_SIEVING, STONES_PER_FURNACE, WIRES_PER_BAR, counted, told;
import plugins.game.guide : Cloning, GuidePage, GuideSection, GuideTables, Quest, QuestId, QuestTopic, keyFor;
import plugins.game.ui : Screen;

struct GameTopics {
    QuestTopic firstSteps;
    QuestTopic findingTheWay;
    QuestTopic mining;
    QuestTopic crafting;
    QuestTopic signals;
    QuestTopic pipes;
    QuestTopic clones;
}

struct GameQuests {
    QuestId wood;
    QuestId planks;
    QuestId workbench;
    QuestId placeWorkbench;
    QuestId pickaxe;
    QuestId clone;
    QuestId stone;
    QuestId furnace;
    QuestId copper;
    QuestId anvil;
    QuestId lens;
    QuestId spool;
    QuestId map;
    QuestId beacon;
    QuestId chisel;
    QuestId chest;
    QuestId sieve;
    QuestId fineSieve;
    QuestId ironPickaxe;
    QuestId steel;
    QuestId wire;
    QuestId lever;
    QuestId lamp;
    QuestId logic;
    QuestId tally;
    QuestId pipeInlet;
    QuestId pipeOutlet;
    QuestId clones;
    QuestId spoolEditor;
}

struct GuideSections {
    GuideSection start;
    GuideSection making;
    GuideSection world;
    GuideSection clones;
    GuideSection automation;
    GuideSection life;
}

GameTopics addTopics(ref GuideTables guide) {
    GameTopics topics;
    topics.firstSteps = guide.addTopic("First steps");
    topics.findingTheWay = guide.addTopic("Finding the way");
    topics.mining = guide.addTopic("Mining and placing");
    topics.crafting = guide.addTopic("Crafting");
    topics.signals = guide.addTopic("Signals");
    topics.pipes = guide.addTopic("Pipes");
    topics.clones = guide.addTopic("Clones");
    return topics;
}

GameQuests addQuests(ref GuideTables guide, ref const GameTopics topics, ref const BaseBlocks base, ref const GameBlocks blocks, ref const GameWares wares, ref const GameGroups groups) {
    GameQuests made;
    Quest wood = {topic: topics.firstSteps, title: "Find wood", text: told!("Look at a tree trunk and hold " ~ keyFor!(Action.mine) ~ " until it breaks. You need no tool. Walk with " ~ keyFor!(Action.forward) ~ " " ~ keyFor!(Action.left) ~ " " ~ keyFor!(Action.back) ~ " " ~ keyFor!(Action.right) ~ " and jump with " ~ keyFor!(Action.jump) ~ "."), broke: groups.woods};
    made.wood = guide.addQuest(wood);
    Quest planks = {topic: topics.firstSteps, title: "Make planks", text: told!("Press " ~ keyFor!(Action.inventory) ~ " to open your inventory, then click the wood planks recipe. Recipes you cannot make yet show what is missing."), made: itemOf(base.woodPlanks)};
    made.planks = guide.addQuest(planks, made.wood);
    Quest workbench = {topic: topics.firstSteps, title: "Make a workbench", text: told!("Make it in your inventory (" ~ keyFor!(Action.inventory) ~ ") from " ~ counted!PLANKS_PER_WORKBENCH ~ " planks. If you have logs, the missing planks are made first."), made: itemOf(blocks.workbench)};
    made.workbench = guide.addQuest(workbench, made.planks);
    Quest placeWorkbench = {topic: topics.firstSteps, title: "Place the workbench", text: told!("Pick its slot with a number key, look at the ground and press " ~ keyFor!(Action.use) ~ ". Then press " ~ keyFor!(Action.use) ~ " on the workbench to open it."), placed: blocks.workbench};
    made.placeWorkbench = guide.addQuest(placeWorkbench, made.workbench);
    Quest pickaxe = {topic: topics.firstSteps, title: "Make a pickaxe", text: told!("Make it at the workbench from " ~ counted!PLANKS_PER_PICKAXE ~ " planks. It goes into the tool slot of your inventory, where it works whatever you hold."), made: wares.woodenPickaxe};
    made.pickaxe = guide.addQuest(pickaxe, made.placeWorkbench);
    Quest clone = {topic: topics.firstSteps, title: "Let a clone work", text: told!("Press " ~ keyFor!(Action.record) ~ ", mine a few blocks and press " ~ keyFor!(Action.record) ~ " again. A clone now repeats it and keeps what it mines. Press " ~ keyFor!(Action.use) ~ " on the clone to take that."), cloning: Cloning.needed};
    made.clone = guide.addQuest(clone, made.pickaxe);
    Quest stone = {topic: topics.firstSteps, title: "Mine stone", text: "Dig down through the soil, or look for bare rock on a slope. The top right shows the name of what you look at and the pickaxe it needs.", broke: groups.stones};
    made.stone = guide.addQuest(stone, made.pickaxe);
    Quest furnace = {topic: topics.firstSteps, title: "Make a furnace", text: told!("Make it at the workbench from " ~ counted!STONES_PER_FURNACE ~ " stone. It turns ore into metal, sand into glass and wood into charcoal."), made: itemOf(blocks.furnace)};
    made.furnace = guide.addQuest(furnace, made.stone);
    Quest copper = {topic: topics.firstSteps, title: "Find copper", text: told!("Copper ore is found in marble and slate. You need a stone pickaxe to mine it. A sieve also makes 1 ore from " ~ counted!ROCK_PER_SIEVING ~ " marble or slate."), broke: groups.coppers};
    made.copper = guide.addQuest(copper, made.stone);
    Quest anvil = {topic: topics.firstSteps, title: "Make an anvil", text: "Make it at the workbench from 3 copper bars and 3 stone. In a furnace, 3 ore make 1 bar. With 1 charcoal added they make 3 bars.", made: itemOf(blocks.anvil)};
    made.anvil = guide.addQuest(anvil, made.copper, made.furnace);
    Quest lens = {topic: topics.firstSteps, title: "Make a lens", text: "Melt sand into glass in the furnace, then make 3 lenses from 1 glass at the workbench. Lenses are parts of beacons, spools and instruments.", made: wares.lens};
    made.lens = guide.addQuest(lens, made.furnace);
    Quest spool = {topic: topics.firstSteps, title: "Make a blank spool", text: "Make spools at the workbench from 1 plank and 1 lens. If you carry a blank spool, your next recording goes onto it. You can then place that clone anywhere.", made: itemOf(blocks.spool)};
    made.spool = guide.addQuest(spool, made.lens, made.clone);
    addToolQuests(guide, made, topics, base, blocks, wares);
    addMachineQuests(guide, made, topics, blocks);
    return made;
}

void addToolQuests(ref GuideTables guide, ref GameQuests made, ref const GameTopics topics, ref const BaseBlocks base, ref const GameBlocks blocks, ref const GameWares wares) {
    Quest map = {topic: topics.findingTheWay, title: "Open the map", text: told!("Press " ~ keyFor!(Action.map) ~ " to open the map. It shows the places you have been. You can mark places there and find the way back to them."), opened: Maybe!Screen.of(Screen.map)};
    made.map = guide.addQuest(map);
    Quest beacon = {topic: topics.findingTheWay, title: "Place a beacon", text: "Make it at the anvil from 1 lens and 1 copper bar. Once it is placed, the compass gets a beacon needle that always points to it.", placed: blocks.beacon};
    made.beacon = guide.addQuest(beacon, made.anvil, made.lens);
    Quest chisel = {topic: topics.mining, title: "Make a chisel", text: told!("Make it at the workbench from " ~ counted!PLANKS_PER_CHISEL ~ " planks. Hold it and press " ~ keyFor!(Action.mine) ~ " on bare rock to cut off small pieces."), made: wares.chisel};
    made.chisel = guide.addQuest(chisel, made.pickaxe);
    Quest chest = {topic: topics.mining, title: "Place a chest", text: told!("Make it at the workbench from " ~ counted!PLANKS_PER_CHEST ~ " planks. It has as many slots as your inventory."), placed: blocks.chest};
    made.chest = guide.addQuest(chest, made.placeWorkbench);
    Quest sieve = {topic: topics.crafting, title: "Make a sieve", text: told!("Make it at the workbench from " ~ counted!PLANKS_PER_SIEVE ~ " planks. It makes 1 ore from " ~ counted!ROCK_PER_SIEVING ~ " rock that carries copper, iron or sulfur."), made: itemOf(blocks.sieve)};
    made.sieve = guide.addQuest(sieve, made.stone);
    Quest fineSieve = {topic: topics.crafting, title: "Make a fine sieve", text: "Make it at the anvil from 1 sieve and 3 copper bars. It gives 3 times as much ore as a sieve.", made: itemOf(blocks.fineSieve)};
    made.fineSieve = guide.addQuest(fineSieve, made.sieve, made.anvil);
    Quest ironPickaxe = {topic: topics.crafting, title: "Make an iron pickaxe", text: told!("Make it at the anvil from " ~ counted!IRON_PER_PICKAXE ~ " iron bars and 3 planks. Iron ore is found in the hard rocks further down and needs a copper pickaxe."), made: wares.ironPickaxe};
    made.ironPickaxe = guide.addQuest(ironPickaxe, made.anvil);
    Quest steel = {topic: topics.crafting, title: "Make steel", text: "Make it at the anvil from 3 iron bars and 1 charcoal.", made: itemOf(base.steel)};
    made.steel = guide.addQuest(steel, made.ironPickaxe);
}

void addMachineQuests(ref GuideTables guide, ref GameQuests made, ref const GameTopics topics, ref const GameBlocks blocks) {
    Quest wire = {topic: topics.signals, title: "Place a wire", text: told!("Make " ~ counted!WIRES_PER_BAR ~ " wires at the workbench from 1 copper bar and 1 clay. Wires with the same line on them that touch share their signals."), placed: blocks.thinWire};
    made.wire = guide.addQuest(wire, made.furnace, made.copper);
    Quest lever = {topic: topics.signals, title: "Place a lever", text: "Make it at the workbench from 1 wire and 1 plank. While it is on, it sends signal a with the value 1.", placed: blocks.lever};
    made.lever = guide.addQuest(lever, made.wire);
    Quest lamp = {topic: topics.signals, title: "Light a lamp", text: "Make a signal lamp at the workbench from 1 wire and 1 glass. Connect it to a lever with wires, use it and write a > 0 as its condition.", placed: blocks.signalLamp};
    made.lamp = guide.addQuest(lamp, made.lever);
    Quest logic = {topic: topics.signals, title: "Place a logic block", text: "Make it at the anvil from 3 wires and 1 iron bar. Use it, then click Add a rule.", placed: blocks.logicBlock};
    made.logic = guide.addQuest(logic, made.lever, made.anvil);
    Quest tally = {topic: topics.signals, title: "Count a chest", text: "Make a tally at the workbench from 1 wire and 1 lens. Next to a chest, it sends the count of each item in the chest as a signal.", placed: blocks.tally};
    made.tally = guide.addQuest(tally, made.wire, made.lens);
    Quest pipeInlet = {topic: topics.pipes, title: "Place an inlet", text: "Make it at the workbench from 1 pipe and 3 planks. Next to a chest, it takes items out of the chest and into pipes.", placed: blocks.pipeInlet};
    made.pipeInlet = guide.addQuest(pipeInlet, made.chest, made.furnace, made.copper);
    Quest pipeOutlet = {topic: topics.pipes, title: "Place an outlet", text: "Make it at the workbench from 1 pipe and 3 planks. It puts what the pipes carry into a chest.", placed: blocks.pipeOutlet};
    made.pipeOutlet = guide.addQuest(pipeOutlet, made.pipeInlet);
    Quest clones = {topic: topics.clones, title: "Look over your clones", text: told!("Press " ~ keyFor!(Action.clones) ~ " to list your clones, how far away they are and how often they repeat."), opened: Maybe!Screen.of(Screen.clones)};
    made.clones = guide.addQuest(clones, made.clone);
    Quest spoolEditor = {topic: topics.clones, title: "Make a spool editor", text: "Make it at the workbench from 9 planks and 3 lenses. It changes how long a recorded spool runs, and copies spools.", made: itemOf(blocks.spoolEditor)};
    made.spoolEditor = guide.addQuest(spoolEditor, made.spool);
}

GuideSections addSections(ref GuideTables guide) {
    GuideSections sections;
    sections.start = guide.addSection("Start here");
    sections.making = guide.addSection("Making things");
    sections.world = guide.addSection("The world");
    sections.clones = guide.addSection("Clones");
    sections.automation = guide.addSection("Automation");
    sections.life = guide.addSection("Life and body");
    return sections;
}

void addPages(ref GuideTables guide, ref const GuideSections sections) {
    addStartPages(guide, sections);
    addMakingPages(guide, sections);
    addWorldPages(guide, sections);
    addClonePages(guide, sections);
    addAutomationPages(guide, sections);
    guide.addPage(GuidePage(sections.life, "Seeing", "There are 5 basic colors, and your eye sees 3 mixes of them. Some compounds change which mixes you see. They can also change the shapes of things, blur or sharpen them, or show blocks that were not there. You can stand on hidden stones only while you see them.|A lens block does this only for what you see through it. Cut one from glass at an anvil while you stand inside an aurora."));
}

void addStartPages(ref GuideTables guide, ref const GuideSections sections) {
    guide.addPage(GuidePage(sections.start, "The basics", told!("Everything here is made of blocks that you can take and place. You start with nothing.|Walk with " ~ keyFor!(Action.forward) ~ " " ~ keyFor!(Action.left) ~ " " ~ keyFor!(Action.back) ~ " " ~ keyFor!(Action.right) ~ ", jump with " ~ keyFor!(Action.jump) ~ " and look with the mouse. Hold " ~ keyFor!(Action.mine) ~ " to break a block. Press " ~ keyFor!(Action.use) ~ " to place a block or to use the one you look at.|Press " ~ keyFor!(Action.inventory) ~ " for your inventory and recipes, " ~ keyFor!(Action.map) ~ " for the map, " ~ keyFor!(Action.journal) ~ " for the journal, " ~ keyFor!(Action.clones) ~ " for your clones and " ~ keyFor!(Action.guide) ~ " for this guide. Press [Esc] for the menu, where you can change the controls.|Click an item in the list on the left to see how to make it and what it is used for. Quests you can do now are in the list too. Click one to follow it. You can do them in any order, or none.")));
    guide.addPage(GuidePage(sections.start, "Moving around", told!("Walk into a block to step up onto it. Press " ~ keyFor!(Action.jump) ~ " to jump and hold " ~ keyFor!(Action.sink) ~ " to crouch.|Put a glider in the frame slot of your inventory to glide. Hold " ~ keyFor!(Action.zoom) ~ " to zoom in on a place, then let go to glide there. Each glide uses 1 lens.|A glider or a kick-frame also lets you push off walls. Next to a wall in the air, let go of the movement keys and press " ~ keyFor!(Action.jump) ~ ".|Make a kick-frame at an anvil from 9 planks and 3 iron bars, then a glider from it and 3 carpet, as many as you like. Some kick-frames lie in chests on roofs on Ochre, a moon of the Ship, and you earn a glider by walking on 2 moons.")));
    guide.addPage(GuidePage(sections.start, "Mining and placing", told!("Hold " ~ keyFor!(Action.mine) ~ " on a block until the ring closes. Put your pickaxe in the tool slot of the inventory. It then works whatever you hold.|A wooden pickaxe breaks stone. A stone one also breaks copper ore and sulfur, a copper one iron ore, and an iron one steel. Steel, wolfram and corundum make faster ones still, and each takes about 3 times as much as the one before. The top right shows what a block needs.|Press " ~ keyFor!(Action.use) ~ " to place the block in your hand. Hold " ~ keyFor!(Action.sink) ~ " as well to place it against a block that would open.|A chest has as many slots as your inventory. If you break it, you get what is in it. Press " ~ keyFor!(Action.drop) ~ " to drop 1 item, and walk over it to pick it up.|Hold a chisel and mine bare rock to cut off small pieces. The rest of the block stays. Shears do the same to cloth, carpet and paper.")));
    guide.addPage(GuidePage(sections.start, "The journal", told!("You notice things when you break certain blocks, work at a station, read a pamphlet or walk on new ground. The journal (" ~ keyFor!(Action.journal) ~ ") keeps them. Some are hints for recipes, but no recipe is locked.|Noticing enough things earns upgrades. The journal shows your progress.")));
    guide.addPage(GuidePage(sections.start, "Saving", told!("The game saves by itself, and when you leave. You can have as many worlds as you like. The menu lists them.|In Creative you can take any item (press " ~ keyFor!(Action.catalog) ~ "), fly (press " ~ keyFor!(Action.fly) ~ ") and open single structures. Creative and Survival worlds are kept apart.")));
}

void addMakingPages(ref GuideTables guide, ref const GuideSections sections) {
    guide.addPage(GuidePage(sections.making, "Crafting", told!("Recipes are next to your inventory (" ~ keyFor!(Action.inventory) ~ ") and at stations: the workbench, furnace, anvil, sieve, extract press and lab. Place a station and use it to see its recipes.|Click a recipe to make 1. Right-click to make 3. Click with " ~ keyFor!(Action.sink) ~ " held to make as many as you can. The materials leave your inventory at once, and you get them back if you cancel. If you can make a missing ingredient, it is made first.|Once a station is placed, you can queue its recipes from your inventory. They are made while you stand near the station.|A furnace needs air that can feed a fire. The map (" ~ keyFor!(Action.map) ~ ") shows how well a furnace works where you are.")));
    guide.addPage(GuidePage(sections.making, "Metal and glass", told!("Copper is found in marble and slate, iron in the hard rocks further down, and sulfur in the pale layered stone near the top. A sieve makes " ~ counted!ORE_PER_SIEVING ~ " ore from " ~ counted!ROCK_PER_SIEVING ~ " rock, a fine sieve " ~ counted!ORE_PER_FINE_SIEVING ~ ".|In a furnace, 3 ore make 1 bar. With 1 charcoal added they make 3. Wood and cloth turn into charcoal in a furnace.|Sand melts into glass. With water or ice added it gives 3 times as much. Loam, dirt and grass can be sifted into sand or clay at a workbench.|You can also take buildings apart. Lamps give glass, steel gives iron, and masonry can be used to build a furnace.|Under cities the deep caves hold crystals instead of ore. Some are metal, some melt to glass, and with a cutting wheel they become lenses, clockworks and tools.")));
    guide.addPage(GuidePage(sections.making, "Instruments", told!("Tag readers, air cells and assay kits work in an instrument slot of your inventory.|A tag reader shows who placed a block, and when. Use a block with an empty hand. An air cell shows exact air values on the map (" ~ keyFor!(Action.map) ~ "), next to the place you are in.|Hold a rangefinder and use it to measure the distance to what you look at. It assumes that space is flat, so it is wrong for anything far away.")));
}

void addWorldPages(ref GuideTables guide, ref const GuideSections sections) {
    guide.addPage(GuidePage(sections.world, "Curved space", "Space here is hyperbolic. Lines that start side by side spread apart, and there is much more room nearby than in flat space. That makes it easy to lose your way. Marks on the map help you find a place again.|Walking in a loop turns you. Walk 5 equal lengths and turn right by a quarter after each. You are back where you started and face the same way, but the long compass needle has turned by a quarter.|The round map at the top right shows all the ground around you. The lines on it are paths you have walked."));
    guide.addPage(GuidePage(sections.world, "Gravity", "Down is toward the nearest ground. Other grounds hang above this one, some with cities or rooms on them, and each has its own gravity. Between 2 grounds, down turns from one to the other.|In spinning places, such as the Ship, down points away from the axis, and your weight changes as you move. Look at a gravity gauge to read the gravity there. High gravity slows mining and lowers your jumps until your body gets used to it.|Where there is almost no gravity you float. Hold a movement key near a surface to pull yourself along it."));
    guide.addPage(GuidePage(sections.world, "Finding the way", told!("The map (" ~ keyFor!(Action.map) ~ ") has a card for each place you have been, and lines for the paths between them. Press [Space] there to mark where you stand. Click a place or a mark and press [Enter] to be shown the way to it. The compass then points there until you arrive or hide the way. Press [N] to rename a mark or [Delete] to remove it.|Otherwise the compass is off until you turn it on in the settings, under [Esc]. Press " ~ keyFor!(Action.nextMark) ~ " to switch the mark needle of the compass between the start, each of your marks and off. It shows the name, the distance and how far up or down the mark is. The start is always marked.|A beacon is a block with a needle of its own on the compass, which always points to it.|A votive takes you back to the start. Hold it and press " ~ keyFor!(Action.use) ~ ", wherever you are. At a temple altar it takes you to any of your marks. Temples keep votives in their chests, and a lab makes them from aurum and steel.")));
    guide.addPage(GuidePage(sections.world, "Altars and signs", "Temples on the bottom rock have an altar and a votive. Every moon of the Ship hides some too, for when you want to get out. On Ochre look high in the clouds, on Monu among the highest peaks, and on the toxic moon inside the wide craters that have gone cold.|Little signs hang from the block above them, and you can walk through them. Use one to write on it. The signs of the Ship show the way up to a hinge and down to the ground below, and you can write on those as well."));
    guide.addPage(GuidePage(sections.world, "Places to find", "Cities, backrooms, libraries, vaults and gardens stand on grounds above the land. Stairs, towers and trunks lead up to them. Ruins, bunkers, labs, geodes and temples lie under the land. Caves run through the rock and open to the void below it.|The Ship hangs above everything. To get there, find a trunk, a tall shaft that joins the Ship to the ground, and climb it. The Ship spins, and that is what gives you weight. Its modules hang on cables between hinges, and each has a trunk down to a ground of its own. Some of those grounds are moons.|There are 3 kinds of module. The light one has 5 decks around a tall garden, the middle one 4 with a high workshop at the bottom, and the heavy one 3 high ones around a pit. Little signs over the walks show where the ways go."));
    guide.addPage(GuidePage(sections.world, "The void", "The rock under the caves ends. Below it is open space with beams, islands and hanging plants.|If you fall, you land on the bottom rock in the end. You keep everything you carry. Marks on the map can help you find the way back up."));
    guide.addPage(GuidePage(sections.world, "Air", "Every ground has its own air, and on the moons it changes with height. The air sets how fast a furnace works, how fast plants ripen and how much their genes change. In some air a furnace does not work at all. Some air and some ground give off vapor that builds up in your body.|White edges on your view mean that there is helium in the air."));
    guide.addPage(GuidePage(sections.world, "Found spools and records", "Spools you find in bunkers are already recorded. Break one to take it. Some work only at the gravity they were recorded at, and the clone of a worn-out copy only jumps.|Some places have circuits of their own. A lever in one of the power rooms of the Ship lights the lamps wired to it, and you can add to its wires."));
}

void addClonePages(ref GuideTables guide, ref const GuideSections sections) {
    guide.addPage(GuidePage(sections.clones, "Clones", told!("Press " ~ keyFor!(Action.record) ~ " to start a recording and " ~ keyFor!(Action.record) ~ " again to end it. A clone then repeats what you did from where you began: walking, jumping, mining, placing and using. It repeats forever, and each run lasts a whole number of seconds.|You record with your tools and equipment only. The rest of your inventory is set aside and comes back when you finish, together with what you gathered.|The clone takes the tools it needs, and you get them back when it is gone. It keeps what it mines, and places only blocks that you give it. Look at it and press " ~ keyFor!(Action.use) ~ " to trade. Press " ~ keyFor!(Action.clones) ~ " to list all clones.")));
    guide.addPage(GuidePage(sections.clones, "Spools", "If you carry a blank spool, your recording goes onto it. Place the recorded spool to start its clone there. Break the spool to stop the clone.|Use the spool to choose when its clone runs: always, once per signal, or while a signal is on.|A spool editor changes how long a run lasts. It also copies spools, but each copy is worse than the last. A collating desk copies them perfectly."));
}

void addAutomationPages(ref GuideTables guide, ref const GuideSections sections) {
    guide.addPage(GuidePage(sections.automation, "Wires and signals", "Wires with the same line on them that touch share their signals. Wires with different lines do not. A signal has a name, which is a letter or an item, and a whole number as its value. Signals with the same name are added up. Look at a wire to read it.|A lever sends signal a with the value 1 while it is on. A tally sends the count of each item in the chests next to it.|Lamps and doors switch on while their condition is true. Use one to write it, such as iron ore > 20. Without a condition, any signal above 0 turns it on.|A display shows 1 digit of a number. Place several side by side for a longer number."));
    guide.addPage(GuidePage(sections.automation, "Logic blocks", "A logic block has up to 6 rules. Each rule says what signal to send, as what number, and when. Send c as a + 1 when iron ore > 20 does that only while there is more than 20 iron ore. Without a when, a rule always sends.|Click a part of a rule to change it. You can type, or click the words below it. Besides those you can type % for a remainder. A comparison gives 1 if it is true and 0 if it is not. / rounds down, and dividing by 0 gives 0.|Rules run from top to bottom, 60 times a second, and each sees the results above it. If 2 rules send the same signal, the last one that is true counts. A rule can use its own last value, so send c as c + 1 counts up.|The list of wires shows what touches the block. Click Reads or Sends to stop it from using a kind of wire. If it reads only thin and sends only on dotted, sending b as a carries signal a from the thin wire to the dotted one."));
    guide.addPage(GuidePage(sections.automation, "Circuits as text", "In Creative a circuit can be written as text and built out of blocks. Open the cheats and click Build a circuit. Computer is a small computer with a program, a memory and a display.|Each line says 1 thing. in run names a lever. reg sum is a number that is kept. ram word 4 is a row of 4 such numbers, and rom code = 1000 3000 is a table that never changes. let what = code[at] / 1000 works a value out.|sum <- sum + held when run and what = 4 says what sum becomes in the next step, and when. show sum wide 3 puts it on 3 displays, lamp run on a lamp, and pace 60 makes each step last a second.|Put your own files, with names that end in .circuit, into the circuits folder next to your saves. They are read again each time you open the cheats, so you can change one and build it again."));
    guide.addPage(GuidePage(sections.automation, "Pipes", "An inlet takes items out of the chest next to it, pipes carry them, and an outlet puts them into the chest next to it. Items go to the nearest outlet with room for them. If there is none, they wait. Iron pipes are 2 times as fast as plain ones, and steel pipes 4 times.|Use a pipe, inlet or outlet to choose the only item it moves, and a condition for when it moves it. A chest has the same settings. Open it and click Signals. All of them can also send what they hold as signals.|Signals and pipes stop when you are too far away."));
    guide.addPage(GuidePage(sections.automation, "Clockworks", "A clockwork works a station for you. Make it at a lab from a logic block and steel. Then open a station, click Clockwork to install it and choose what it makes. It uses the same recipes, the same time and the same air as you do. Some recipes need a block next to the station, such as aurora for a cut lens.|It takes its ingredients from the storage of the station. An outlet next to the station fills the storage, and an inlet takes out what is made. You can also open the storage yourself.|With a wire, lever or tally next to the station, it works only while its condition is true. Press Stop to pause it. Its screen shows what it is waiting for.|A clockwork stops when you are too far away."));
}
