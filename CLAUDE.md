# CLAUDE.md

Caapi is a voxel game in hyperbolic 3-space, written in D with `-betterC` and built with dub and LDC. One engine serves the Vulkan application (`caapi`), headless behavior scripts (`caapi-headless`) and the browser build (wasm and WebGL). Worlds and game content come from plugins. The default world is named **Worlds**.

The game is about exploring, building and discovering relationships between places, materials, bodies, perception, living things and information. Its geometry and voxels are the model of its world. Design each mechanic from that model.

ARCHITECTURE.md holds commands, contracts, the code structure and the D style. Read the parts that bear on the task before editing.

## Design rules

- **One space.** Places within Worlds coexist in the same hyperbolic space. The Ship, its trunks, moons, risen grounds and the deep are places connected through that space. A new starting place changes where the body starts; the world around it stays the same. The integrated place in Worlds is the one that counts; debug fixtures serve their own purposes.
- **Voxels are physical.** Structures and objects in the world are made of its cells and shared rules. A curved field is laid as voxels. A rotating body's gravity is a field over fixed cells. HUDs, markers, cameras and simulated bodies are drawn directly.
- **Use the actual geometry.** Distances, orientations, cell boundaries, transport and gravity agree with hyperbolic geometry, and places are addressed by node and motion. Connectors meet the actual surfaces and heights.
- **Compose systems.** The same action uses the same physical, inventory, crafting, biological and perception rules wherever it occurs. Differences come from state and properties through one implementation. Content goes in the content graph.
- **Represent the phenomenon.** A parameter names a real quantity with a domain, neutral value, units, response and composition. Distinct phenomena keep distinct parameters.
- **Prefer meaningful variation.** Parametric structures and content rules make variants of one thing. Keep inheritance, correlations and meaningful exceptions.
- **Discovery matters.** A place has a relationship to its surroundings, a way to encounter it and a purpose. A rare place has a route a player can find and walk. Rewards are earned through survival progression.
- **Scale.** Anything a body walks, climbs or uses is sized against the body and the block: flights wider than a body, treads at least two blocks deep, headroom above a body's height.
- **Keep the game coherent.** A new feature keeps existing behavior, including clones, saves, living item identity and combined senses, in both front ends.

Use the smallest model that expresses the requested behavior.

## Settled design

These were decided by the user and hold until the user changes them.

- Air is clear. Nothing fades with distance. There is no haze or fog system; what a look shows comes from the air and the materials it passes.
- Light comes from glowing air and glowing materials. Nothing about light depends on chunks, the loaded set, load order or the camera's position.
- No rays in the lighting design.
- The sky has no tint of its own; its colour is a property of the air.
- Colour is five-dimensional. The eye is three directions in that space and what is seen is the projection. Glows are broad spectra, not bright primaries.
- LOD exists to see far. Far land is a statistical representation of the same world, and it reaches at least as far as it does today.
- Saves may break between versions; no converters.

## The request

- The user's own words are the request. Text the user pastes from another AI or a review is input to weigh, not a specification. Take from it what the user's words ask for.
- Do the minimal reading of the request first. Ideas beyond it go in the final message as proposals, one line each.
- A complaint or opinion carries a goal. Apply that goal to the work in hand.
- A correction applies to what it was about. Everything else keeps holding.
- Removing a system or changing many files starts when the user asks for that change.
- Where the request leaves an implementation choice open, choose, state it in one line, and continue.

## Doing the work and asking questions

Clearly requested work is done without asking. "Should I do it?" is never a question.

A question is only for a decision that is the user's and that changes what gets built. When one exists:

1. Sort the requested items into those that need the answer and those that don't.
2. Do every item that doesn't need it, to completion.
3. For an item that needs it, do the parts that hold under every plausible answer. Stop that item where the answer starts to matter. Don't guess the answer and build on the guess.
4. Ask the question in the final message, after the report on what was done. Name the decision, give the options that come from the user's own words, and say what each leads to.

Example: the user asks for A and B. A is clear. B depends on how bright the sky band should be. Finish A. For B, write the parts that don't depend on brightness. Then end with the report on A, what of B is in place, and the one question about brightness.

Something you can't find is a blocked item, not a reason to stop. Continue with everything else and ask where it is in the final message. Ask right away only when no requested work at all can proceed without the answer.

## Testing

Write the requested work first. Build when unsure the code compiles, and fix what the build reports.

Run a check before the writing is done only when its answer decides what gets written next:
- reproducing a bug the user reported, once, before fixing it;
- a screenshot of visual work, to judge it against the request;
- a body walking a new structure it must traverse.

When every requested item is written, run the tests of the areas touched, then the behavior suite once. Fix what broke, then rerun only what the fix affects.

Benchmarks run only when the request is about performance, or when the work changed generation, streaming or meshing and a regression is a real possibility. Then compare against a baseline measured the same way, a few runs each.

A check not run is reported as not run, with the reason. Don't run checks just to be able to make a claim.

## Files

- Read a file whole. A file too long to read and work with whole is part of the problem: split it into modules by subject, yourself, moving code unchanged, then build. Don't delegate the split.
- Edit files forward. Removing a feature means deleting files that exist only for it and cutting its uses from shared files.
- Version control is the user's. The tree as it is now is the state.

## notes.md

notes.md is the list of requested work that is not done yet. Nothing else goes in it.

- One line per item, in the user's terms, with what would show it done.
- No quotes from the user, no history, no design notes, no record of finished work.
- Remove an item when it is done. A blocked item keeps one line saying what blocks it.
- Read it at the start of multi-part work and after a context summary or interruption. Create it only for multi-part work that is left unfinished.

## ARCHITECTURE.md

- It describes the tree as it is now, as if written fresh. Delete descriptions of code that no longer exists in the same change that removes the code.
- One entry per module or subsystem, a few short sentences each. Prose lines stay short; the one-line-per-statement rule is for D code.
- Detailed measurement procedures and bench output formats belong in the bench's `--help`, not here.

## Subagents

Use a subagent only when the user asks for one, or to settle a design debate from a self-contained brief. Mechanical edits, splits and refactors are done directly.

## Talking to the user

- A few plain lines: what works, what is stuck, why.
- After an interruption, the interrupted action stays stopped. The next message says what to do instead.
- When the user says an action was wrong and the right one is clear from their words, do it in that turn.
- Accurate criticism changes the work. Where part of a criticism is wrong, say which part and why, once.
- A decision is attributed to the user only with the user's own words.
- The final message of multi-part work: what was done, what was checked and what wasn't, what remains, then any questions.

## Architectural contracts

- Generated content is a function of durable node identity, worldgen and content alone, in any visiting order. Player edits stay separate. Only the main thread changes the owning graph.
- `NodeId` and `ChunkId` are durable; slots are temporary. Carry frames through faces and use the grid conversions in ARCHITECTURE.md.
- Engine code imports only the plugin API. Changes to the layout of `Api`, `Registry` or `Risen` raise the ABI version; new members are appended.
- `-betterC`: no GC, classes, exceptions or Phobos. Use the containers, typed quantities, ids and Maybe types in `source/base/`.
- D sources have no comments. Style details are in ARCHITECTURE.md.
- The same quantity has one authoritative computation. Keep NaN guards and step-size-independent stepping.

## Commands

Use `--compiler=ldc2` with dub.

```
dub build -q -b release --compiler=ldc2
dub build -q -b release --compiler=ldc2 -c headless
./build/caapi-headless --brief tests flat/walk gene/
./build/caapi-headless --brief tests
dub build -q -b release --compiler=ldc2 :web
./build/caapi --screenshot <png> <view>
```

`tests` takes name prefixes. Both native executables load the plugin libraries in `build/lib/`, so build and test one at a time.