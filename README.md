# Caapi

Caapi is a voxel game set in hyperbolic space, and the engine under it. This is version 0.0.3: the game, its save files and the plugin interface all still change.

[wiki.md](wiki.md) describes everything in the game.

## Credit

Caapi is largely inspired by and builds on the technical work done by [hypermine](https://github.com/Ralith/hypermine), please check them out!

Generative AI was used in the development of caapi. There was an interesting discussion of it in the [HyperRogue Lounge discord](https://discord.gg/qnrR4hRy7m), which I highly suggest joining if you want to find people interested in hyperbolic space.


## The world

Space is hyperbolic 3-space, tiled by right-angled dodecahedra. Every cell is cut into twenty cubes of voxels, one at each of its corners. Nothing has global coordinates. A place is a cell and a position inside it, and the farther out you go, the more room there is, exponentially.

The ground is a hyperbolic plane. Some worlds raise further planes above it and join them with buildings, and gravity follows whichever ground is near. The code calls these planes horospheres, but they are geodesic planes: walk five equal legs with a right turn after each and you are back where you started, which on flat ground takes four.

The game starts in Worlds, which is many worlds in one: a natural land with a climate, soil and rock, trees and plants, caves and a deep under it, and cities, backrooms, libraries, vaults and sky grounds risen above it. Other worlds hold one kind of place each, such as a city, the backrooms, a library, caves or vaults.

## Building

You need:

- LDC and dub. The build flags are LDC's, so always pass `--compiler=ldc2`. It is developed with LDC 1.36.0.
- A C compiler, which LDC uses to read the C headers pulled in from `source/bindings/`.
- `glslc`, to compile the shaders.
- On Linux: the Vulkan loader and headers, X11 and libXi.
- On macOS: the Vulkan loader under `/opt/homebrew`.

Build and play:

```sh
dub run -b release --compiler=ldc2
```

Everything the build makes goes into `build/`. The world plugins are built into `build/lib/` first, and the game loads them from there when it starts. The gameplay plugins (`crafting`, `game`, `pharmacology` and `tilt`) are linked into the program itself.

`dub run -b release --compiler=ldc2 -- --help` lists the options. Among them:

- `--worldgen world <name> | scene <name> [choices] | plane <degrees>` picks a world, a single structure or a flat ground at a tilt.
- `--creative` starts in Creative mode, which can also be picked under New world.
- `--save <file>` and `--config <file>` choose the save and settings files.
- `--screenshot <png> <view>` and `--film <directory> <film>` render a named view or film offscreen.

The browser build packs the whole game into one page, `build/caapi.html`:

```sh
dub build -b release --compiler=ldc2 :web
```

It needs LLVM's wasm linker and the wasm32-wasi C library under `/usr/lib/wasm32-wasi`.

## Playing

Default keys:

- W, A, S and D walk. Space jumps and left Shift crouches.
- The mouse or the arrow keys look around.
- Hold the left mouse button to mine. The right button places the block you hold, or uses the block you aim at.
- 1 to 9, 0, - and = pick one of the twelve hotbar slots, and the mouse wheel steps through them.
- E opens the inventory: the hotbar plus 36 more slots, 81 to a stack, what you have equipped, the trash, the crafting queue and the recipes made by hand.
- X opens your body: how you feel and each compound in you, how much of it, where, and how soon half is gone. Details unfolds the receptors at work with what they do to you, the signals of the last minute and your enzymes. In creative mode it also finds a compound by name. A button on each of the two opens the other, and E and X turn one into the other.
- H opens the guide: a page for every system, and one for each thing you carry or look at.
- J opens the journal, one view: on the left the quests, the current one first with what to do and each finished system folded to one line; on the right what you have noticed, what it earned you and the places you reached, newest first, then every message the game has shown you, kept in the save. What came since you last opened it is marked.
- M opens and closes the map: the places you have been as cards, their rooms as rows, your marks on the rows they were made in and the passages you walked as lines. Beside the place you stand in it says the climate, the air and what grows best there. Space marks or unmarks where you stand. The movement or look keys choose a place or a mark; Enter leads the compass to a chosen mark and shows the way there, or shows the way to a chosen place. N renames the chosen mark and Delete removes it. Everything can also be clicked, and the map is dragged or wheeled. G moves the route on: off, home, each mark and off again.
- With a glider equipped, hold Z to zoom. Letting go while carrying a lens glides you to what you zoomed in on.
- R records a clone, and R again sets it going. K lists your clones; aiming at one and using it opens it.
- The game opens on the list of your saved worlds; nothing is generated until you continue one or start a new one. In play, Esc opens the same menu, and Esc again closes it. In creative mode the new-world screen also offers scenes: each is one structure standing alone, and nothing in a scene is saved.
- Q drops one of what you hold, and with crouch held the whole stack; clicking outside a window drops the stack on the cursor. Walk onto a dropped stack to pick it up.
- Hold F to eat what you hold.
- In any screen the mouse wheel scrolls a list that is longer than its panel.

What there is to do:

- **Mining** takes time. Harder blocks need a better pickaxe, equipped or in your hand, and a better pickaxe also mines faster.
- **Equipment** has six slots: a tool, a frame and four instruments. Gliders and kick-frames push you off walls, and pencils, tag readers, air cells and assay kits work while equipped.
- **Signals** are blocks that hold many named numbers at once. Levers and tallies give them, logic blocks make new ones from lines you write, and lamps, doors, inlets and outlets react to them.
- **Pipes** move items from chest to chest.
- **Crafting** is a queue with no size. Queue a recipe and the recipes that make its missing ingredients are queued ahead of it; what the whole job needs leaves your inventory at once, and cancelling any step gives the whole job back, with a note if some of it no longer fits. A click on a recipe queues one, a right click three, and a click with crouch held as many as you can pay for. Work that needs a station only moves while you are near one you have used. The queue is part of the save. No recipe is locked: breaking the right block or working at a station makes you notice something, and the journal keeps what you noticed.
- **Living blocks** carry genes, and their genes make a compound. A press extracts it and a lab changes it with reagents. A dose can be swallowed, inhaled or injected. What a living block makes is unidentified until you hold that compound or have an assay kit equipped. Unidentified blocks of one species share a stack, each keeping its own genes, and the ones you identify move to a stack of their own. A stack that holds several kinds is a bundle: its slot shows a mark for each kind, and pointing at it lists them by their genes, so you can tell them apart without knowing what any of them makes.
- **Your body** has receptors, and what a compound does depends on which of them it binds. It can change how fast you walk, how hard gravity pulls, how high you jump and how the world looks, and it can reveal blocks that were not there before.
- **Plants** grow from what you plant, ripen in a few minutes, sooner or later by the air, and yield more where the climate suits them. A plant found growing wild gives just one. At a bench you can cross two plants, or splice a plant's enzyme into yourself. A collector fills with the local air, which you can then breathe. Hanging vines grow down from rock and timber overhead, under the crust and the void's platforms: a picked fruit grows back in a growing time, a strand cut part-way grows back to its length, and a vine planted under a ceiling grows down the same way.
- **Beacons** and marks keep places so that you can find them again.
- **Clones** repeat what you did: they walk your path, mine and place, over and over. A recording is as long as you like, stood out to a whole number of seconds so that clones on different loops meet again (a spool editor lengthens or shortens a spool's loop and copies it), and there can be any number of clones. Each has its own inventory, which starts empty: it keeps what it mines and places only what it holds. On its screen you can rename it, delete it, or trade with it while you stand near. A recording can be kept on a spool and set down again.

Creative mode adds these keys: V to switch between walking and flying, N to fly through walls, [ and ] for the previous and next world, O to take a test dose, P for the next view effect, C for cheats, I for the catalog of every item and the middle mouse button to pick the block you face.

The game saves to `saves/<world>-<number>.save` in your user data folder: `$XDG_DATA_HOME/caapi` or `~/.local/share/caapi` on Linux, `~/Library/Application Support/caapi` on macOS and `%LOCALAPPDATA%\caapi` on Windows. F12 keeps a separate save and puts a picture in `screenshots/` there. A world can have several saves. Starting a world with `--worldgen` continues the newest one of the same mode that this version can play. A save written by another version of the game is left as it is and nothing is saved over it; the menu says so.

In the browser the page opens on the list of saved worlds. Once you are playing, Esc brings the menu back and Esc again closes it; click the game to take the mouse again. The saves are kept in the page's local storage.

Settings are read from `caapi.cfg` in the working directory, one `key = value` per line:

- `mouse_sensitivity`: radians turned per mouse count.
- `turn_speed`: radians per second for the arrow keys.
- `invert_y`: `yes` inverts vertical mouse look.
- `comfort`: from 0 to 1; lower values tone down the strongest view effects.
- `reach`: how far you can reach to mine and place, in units of the space's curvature radius.
- `menu_opacity`, `backdrop_shade` and `render_scale`: the sliders of the settings screen.
- `texture_pixels`: texture pixels along a block: `off`, `2`, `4`, `8` or `16`.
- `texture_pixel_shape`: `same` for the same count both ways, `square` for pixels as square as they fit.
- `block_shape`: the shape of blocks in new worlds: `volume` for even volume, `edges` for even edges.
- `compass`, `round_map`, `quest_panel` and `compound_effects`: `on` or `off`, what the view shows while you play.
- `bind_<action> = <key>` for each key, such as `bind_inventory = i`.

## Where the code lives

- `source/` is the engine and nothing else: the honeycomb, world generation, streaming, meshing, rendering, the character controller, and the content graph that mods fill. It knows materials, groups, the terrain palette, looks and perception; it does not know items, recipes or bodies. Its own schemas are written in the D modules that read them. Three things it takes from plugins instead of naming them:
  - A hidden family of materials is its own sense. Perception holds one level for each family a mod defines, beside the fixed channels the engine reads (speed, gravity, the view effects), and a preset or a body may set either.
  - A tree's shape is a function a plugin registers by name (`registry.addForm`). The engine frames the tree and asks the shape, cell by cell, whether it is wood, heart or leaves.
  - What happens in a session is passed to the mods' hooks as two names, an event and its subject. The engine names no event.
- `contract/` is the whole interface between the engine and a plugin, and `plugins/turtle/` wraps it in a turtle that walks the honeycomb.
- `plugins/base/` is the base content: materials, the terrain, and the tree shapes its trees name (`forms.d`).
- The world plugins (`worlds`, `city`, `backrooms`, `library`, `vaults`, `caves`, `lattice`, `skies` and the rest) each build a shared library into `build/lib/`.
- The gameplay is four plugins linked into the program. `game` stands on `crafting`, and the other two on both:
  - `plugins/crafting/`: items, the inventory, stations, recipes, upgrades, insights and the roles an item can fill.
  - `plugins/game/`: the player, mining, the crafting queue, beacons, the HUD and screens, input, settings and saves. It names the events it fires (`play.d`) and offers extension points (hooks on the player, queued work, written notes, screens of their own, one of them linked beside the inventory, save sections, key bindings) and names no plugin above it.
  - `plugins/pharmacology/`: molecules, receptors, the body, genes and breeding, syntheses and doses, with its own screens (the body beside the inventory, and its machines), save section and keys (the body, eating and the test dose), all registered through the game's extension points.
  - `plugins/tilt/`: blocks and an item that turn a body's own down.
- `app/` is the programs: the windowed game, the headless tool, the list of linked plugins, and the behavior tests, views and films, which exercise everything together.
- `web/` is the browser program.

What a mod adds to the game is data beside its code: a `.decl` schema, a `.content` file and a `settings.conf`. A mod may add to what another mod defined, so the game plugin gives the base materials their mining times and pharmacology marks which of them are living. An `extend` may also declare an edge again with further targets, which is how crafting lets a group hold wares as well as materials.

To add a world plugin, give it a subpackage and a `preGenerateCommands` line in `dub.sdl` like the others, and a line in `WORLD_PLUGINS` in `web/main.d`. A plugin linked into the program goes into `app/linked.d` instead.

## Tests

```sh
dub run -q -b release --compiler=ldc2 -c headless -- tests
```

This runs the behavior tests, which are scripted play sessions; name prefixes after `tests` pick some of them, as in `tests flat/ gene/`. Put `--help` in place of `tests` to list the other checks, dumps and benchmarks.

## License

MIT, see `LICENSE`.
