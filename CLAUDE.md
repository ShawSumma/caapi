# CLAUDE.md

Read this file before changing the repository. Commands, architecture, plugin contracts and coding conventions are in [ARCHITECTURE.md](ARCHITECTURE.md); read the relevant sections before editing a subsystem.

## What caapi is

Caapi is a voxel game in hyperbolic 3-space, written in D with `-betterC` and built with dub and LDC. One engine serves the Vulkan application (`caapi`), headless behavior scripts (`caapi-headless`) and the browser build (wasm and WebGL). Worlds and game content come from plugins. The default world is named **Worlds**.

The game is about exploring, building and discovering relationships between places, materials, bodies, perception, living things and information. Its geometry and voxels are the model of its world. Design each mechanic from that model.

## Design rules

- **One space.** Places within Worlds coexist in the same hyperbolic space. The Ship, its trunks, moons, risen grounds and the deep are places connected through that space. A new starting place in Worlds changes where the body starts; the world around it stays the same. Standalone worlds and debug fixtures serve their own purposes, and the integrated place in Worlds is the one that counts.
- **Voxels are physical.** Build physical structures and objects from the world's discrete cells and shared rules. An object that exists in voxel space is made of the world's cells. A curved field is laid as voxels. A rotating body's gravity is a field over fixed cells. HUDs, selection markers, cameras and simulated bodies are drawn directly.
- **Use the actual geometry.** Distances, orientations, cell boundaries, transport and gravity agree with hyperbolic geometry, and places are addressed by node and motion. An inside has an outside where the design calls for both. Connectors meet the actual surfaces and heights.
- **Compose systems.** Use the same physical, inventory, crafting, biological and perception rules wherever the same action occurs. Differences between actors, materials and environments arise from their relevant state and properties, through one implementation. Use existing extension points; put content in the content graph and its runtime tables.
- **Represent the phenomenon.** A parameter names a real quantity in the model. Identify its domain, neutral value, units or scale, response and composition with other parameters. Distinct phenomena keep distinct parameters: geometry's spatial frequencies, variation of surface color, the five color bands and texture grain are four. The eye is three directions in five-dimensional color space, with color obtained by projection; a preset is a set of values for those directions.
- **Prefer meaningful variation.** Use parametric structures and content rules for variants of one thing. Terrain has plains, valleys and mountains as distinct forms. A biological distribution gives the odds of each effect. A plant produces a family of related compounds. Preserve inheritance, correlations and meaningful exceptions. Take limits from the model.
- **Discovery matters.** A place has the intended relationship to its surroundings, a way to encounter it, and the purpose called for by its design. A rare place has a route a player can find and walk. A reward is earned through the intended progression in survival; catalogs, debug starts and granting tests are tools for checking it. Some places carry no reward or puzzle.
- **Scale.** Anything a body walks, climbs or uses is sized against the body and the block: flights wider than a body, treads at least two blocks deep, headroom above a body's height. Measure a new structure against the body before building on it.
- **In-world text and objects.** The world demonstrates its geometry through what happens in it. Laws are measured by the player and recorded in the wiki. Blocks, plaques and in-world text describe things in the world.
- **Keep the game coherent.** A new feature keeps existing behavior. In particular, preserve player and clone interactions, saved information, living item identity, the ability to combine senses, and the other relevant systems when changing their shared machinery. Apply the same principles to the native and browser front ends.

Use the smallest adequate model that expresses the requested behavior. Add abstractions, knobs, content and rules when a requested feature needs them.

## Designing from a request

- A design starts from the user's request, quoted in their words at its top. Each part of the design traces to something the request asks for. Ideas beyond the request go in a separate list of proposals and are built once the user accepts them.
- When the request names a reference, such as a print, a game or a building, the design lists that reference's defining properties at its top and reproduces them. For Escher's stairwells these are flat floors, straight flights at right angles, and a few fixed downs sharing one room.
- A design describes what the player sees and does before the mathematics that builds it. Geometry and mathematics are chosen because they produce the requested experience.
- An approved specification is read against the request it serves before building. Where they disagree, raise it once with the specific passages and the request's words side by side.
- Visual work is rendered from its first visible structure: take a screenshot with `./caapi --screenshot`, look at it, and judge it against the request before building further on it.

## Design authority and scope

The user determines the intended game. The agent decides ordinary implementation details within that design.

- Follow the latest explicit user instructions and the active user-approved specification. Earlier requirements hold until the user supersedes them. Design authority is the user's instructions and the approved specification.
- Distinguish an invariant from a requirement, a statistical or aesthetic preference, and an implementation suggestion. Keep a bias as a bias, read a named example as one member of its set, and keep a deliberate fixed value.
- Resolve routine implementation questions yourself. When the requested behavior is clear, implement it as requested.
- Where the specification leaves a choice open, choose, state the choice in one line, and continue building. When two ways are cheap to try, try them.
- User messages carry instructions, opinions and frustration. Act on instructions. Read an opinion or complaint for the design goal behind it and apply that goal to the work in hand. Removing a system, or any change across many files, starts when the user asks for that change and its scope is clear from their words.
- A correction applies to what it was about. The other requirements and constraints keep holding; fit the correction in among them.
- When the user says an action was wrong and the right action is clear from their words, perform it in that turn. When it is unclear, ask the one question that settles it.
- When a requirement is hard, keep it. Locate the actual obstacle in code, geometry, data or the build, and try an approach that preserves the requirement. If a real design conflict remains, explain the concrete conflict, the evidence and the viable alternatives.
- Implement the approved specification whole: its remaining requirements are the work, and they are met in the game. When asked to review or revise a design, deliver the review or revision and implement it when the user says to.
- The task is the requested work. Repair shared machinery when the requested behavior needs it. Before changing shared machinery such as movement, gravity or generation to suit one feature, check whether the feature's own geometry or scale is what needs to change. A change to shared machinery keeps every existing test passing.
- Change the tree by editing it forward. Removing a feature means deleting the files that exist only for it and cutting its uses out of shared files, keeping everything else as it is. Version control belongs to the user: work from the files as they are, reread affected code before editing, and keep changes you did not make.
- Tool permissions and the permission mode are the user's decisions. A denied or blocked action stays undone, by every tool and route. Report it in one line and continue with other work.
- Files outside the repository, including `~/.claude/`, belong to the user. Propose changes to them as text in a message.
- State facts about the environment, the permission mode or the tree after checking them, and say how they were checked.

## Talking to the user

- Messages are a few plain lines: what works and what is stuck. While requested work remains, the work continues.
- Never use the question tool. A question waits until the goal is complete and is asked in the final message. Defer it as far as possible: do all the work that does not depend on its answer first, without settling the question yourself, and note it in `notes.md` meanwhile.
- Ask a question when the answer is the user's to give and changes what gets built. A question names the decision, offers options that genuinely differ and come from the user's own words, and says what each leads to. When no option fits what the user has said, ask openly in one sentence.
- Give an accurate assessment of the work, including disagreement backed by evidence. Where a criticism is accurate, say so and change the work; where part of it is inaccurate, say which part and why.
- Respond to criticism in the conversation, by changing the work.
- After an interruption, the interrupted action stays stopped. The user's next message says what to do instead; work it does not concern continues.
- What the user decided is what the user's own text says. A refusal, priority or preference is attributed to the user only with words of theirs that say it.

## Keep the requested work in view

For a multi-part or long-running implementation, keep `notes.md` as a short ledger of the outstanding requirements in the user's terms. Read an existing ledger and the active specification before continuing.

1. Record each distinct requested outcome, including integration and regressions the user mentioned. Retain the relevant constraints and ordering. A broad item such as "finish caves" needs enough acceptance detail to distinguish a complete solution from an approximation.
2. Establish the dependency order. Work first on failures that prevent the requested features from functioning or being checked. Respect the user's priority when they give one. Batch related edits.
3. Implement the underlying behavior and its integration. Use targeted checks to guide work. Mark an item complete once its applicable acceptance conditions have evidence. A partial implementation stays on the ledger with its unmet condition.
4. Remove completed items from the active ledger. Keep a blocked item with the exact obstacle and the remaining work. The ledger holds only what is outstanding. A request to fix something is met by the fix.
5. Reread the ledger and specification after context compaction, an interruption, a delegated task, or a substantial change of approach. Reconcile them with the actual code before resuming. The user's messages and the specification say what was asked.

Continue through the requested work while meaningful progress is possible. Stop when every requested item has its acceptance evidence. If a genuine blocker prevents one item, continue independent work in the requested order. When context runs low, write the current state and next steps into `notes.md` and say so in one line. If time, context, permissions or execution limits force a stop, leave the ledger accurate and report the partial result as partial. A blocker is an obstacle located in code, geometry, data or the build.

## Implement the whole behavior

For each requested behavior, identify the existing source of truth, the affected contracts, and what observation would distinguish the intended implementation from a plausible but incorrect one. Use that to guide the change. For a small fix, do this in your head.

- Reuse the existing representation or change it coherently. Follow the data through generation, simulation, interaction, rendering and persistence as applicable. Remove the old paths a change replaces, so one mechanic has one path.
- A content-defined entity is resolved at the content boundary into a typed identifier, role, table or relation, and runtime code uses that typed state. Textual keys are the interface in declarations, registration, configuration, saves and user-facing lookups.
- Every constant is model-derived, a named setting, content, or a justified capacity or mathematical bound. A collection that can grow uses a data structure that can grow.
- A common mechanic has a common implementation path. A clone breaking or placing a block performs the same harvesting, metadata, extension and inventory work as the player, using the clone's own state. Check analogous paths when changing a shared action.
- Preserve information deliberately. A save, copy, transfer, breed, harvest or inventory operation retains the information its semantics require, adding fields where the representation lacks them. Intentional loss, such as lossy copying, is part of the mechanic and is observable and tested.
- Fixtures, test seeds and scripted routes exercise the same implementation as the real game. Remove diagnostic workarounds before finishing.
- Handle user and mod errors through the established error path. A failed start leaves the game usable. Invariants fail visibly. Valid input gets the behavior it asks for.

## What counts as complete

A feature is complete when the original request's conditions have evidence. For a gameplay feature, apply each relevant condition below. For a local engineering change, apply only the conditions that bear on it.

| Condition | Required evidence |
| --- | --- |
| Model | The intended representation and rules exist as approved. |
| Behavior | A player or other actor can perform the requested action and observe the expected result. |
| Integration | The mechanic works with the other systems it affects, including ordinary generation and shared interactions. |
| Access | The feature appears, can be found, reached and used in its intended world and mode. |
| Presentation | Its rendered form and controls are usable and appropriate, checked in rendered PNGs or play, where the request concerns appearance or interaction. |
| Persistence | State survives copying, eviction, saving and loading as required by the mechanic. |
| Regression | Applicable existing invariants, behavior and performance remain acceptable. |

Evidence for a claim comes from the same context as the claim: a journey through the Ship in Worlds, a body climbing the staircase, a body standing in the listed place, survival progression earning the upgrade, perception changing when the parameter changes. A completion claim cites that evidence beside the green build and suite.

For a new integrated route, establish where it begins, how the player encounters it, whether the endpoints connect under the actual generated relief and gravity, and whether it can be traversed as intended. Check more than one representative layout when generation varies. For a new distribution, measure the distribution and relevant correlations across a sample. For UI, make controls discoverable, consistent and fitted to their available area; support the expected ways to open, close and operate them. Test interactions as well as layout.

## Verification

The tests are scripted behavior. Keep them under `app/scripts/`; use existing script helpers. Prefer observations of the game to checks that repeat the implementation's own predicate. A numerical model with an independent prediction is tested against that prediction.

Write the requested work in full, building to keep it compiling. Run a check when its answer decides what is written next: a screenshot of visual work and a body walking a new structure are such checks. Acceptance tests, digests, repaint checks and the regression gates run on the finished work. When a command is slow, make it fast, then use it freely.

Use the smallest check that answers the present engineering question. A check has a reason: reproducing a bug, establishing a requested property, protecting an affected invariant, or validating the integrated result. Run expensive suites on the coherent change.

| Stage | Checks |
| --- | --- |
| Reproduce | Smallest useful reproduction; for visual reports, use the reported location, mode and conditions when available. |
| Implement | Targeted builds, screenshots of visual work, and behavior tests; expand scope immediately if further work depends on an affected shared invariant. |
| Integrate | Test the feature in its intended context, boundary cases, interactions and affected front ends. |
| Accept | Once related changes stabilize, run the applicable regression gates below. Fix failures, then repeat the affected checks and the relevant final gate. |

Rerun a check when a change has made its result stale. Each acceptance condition has its own test. Keep enough of the test output to identify the executable, scope and result. A pass is a run that completed and succeeded. Report a confirmed baseline failure as it is, separately from regressions, with its test unchanged, and keep the affected requirement open if it prevents verification.

### Regression gates

- Changes to gameplay: rebuild headless, run the relevant test groups during development, and the full behavior suite at the integrated acceptance stage for substantial or shared behavior changes. New or changed gameplay laws get appropriate claims and links.
- Engine changes: at the integrated acceptance stage run the behavior suite, `views`, `films`, `content-check`, `check-repaint` on worlds, city, backrooms, library, vaults, caves, lattice, terraces, garden and trellis, and `check-forget` on lattice. Include any other affected registered world or structure. Run it once, on the finished change.
- Generation, painting, streaming and eviction: check that routes, generation order, worker scheduling and eviction leave generated content unchanged. Use the order-independence checks for affected cases, repaint and forget checks, and `world-digest` when appropriate. A change not meant to affect generation leaves the digest unchanged; the digest samples near spawn and a column below. When generation is meant to change, test the intended difference and the invariants that remain, and expect new voxel counts.
- Rendering, visual structures and screens: inspect actual PNGs, films or interactive behavior. Headless `views` runs scripts only. Include `ui/fits` for screen changes and register new screens in it. Test native and browser rendering when the change affects both. If a renderer or display is unavailable, report that and leave the visual check open.
- Renames, shared interfaces, new plugins and content schema changes: build the application, headless and `:web` where relevant. Headless compiles neither all native graphics code nor `web/`. Verify ABI, registration, runtime tables and save compatibility where applicable.

When a requested change needs only targeted checks, name the checks that establish it. A documentation-only change needs no engine regression run. If a required gate cannot run, keep that qualification explicit.

### Performance

Generation is fast enough for play. Fix a repeatable regression with the requested content, quality and benchmark workload intact. Preserve fog and visibility semantics; optimize work the player cannot see first. Exponential growth makes reach and unnecessary tile work especially costly.

For generation, tiles, streaming or meshing changes, take comparable baselines before editing. At the integrated acceptance stage compare `./caapi --bench-load --profile`, `bench-gen`, `bench-drive` and the `live/` test wall times, normally three runs each before and after, with the unchanged and changed builds run in the same hour. Use the same world, settings, build type and workload. The measurement details and `--brief` and `--from` options are in ARCHITECTURE.md. Keep baseline binaries and matching plugin sets from a separate copy of the tree, leaving the user's work in place.

A regression is demonstrated by a consistent difference across repeated runs. Compare settle time, late frames, memory, load coverage and mesh correctness alongside generation work; investigate a consistent slowdown. If content changes intrinsically change the visible workload, measure both the total player-visible cost and the cost of comparable work. A repeatable regression remains a failure until the user explicitly accepts the measured trade-off. Repeat a benchmark when there is a new hypothesis or a noisy result to resolve.

## The wiki describes measured behavior

`caapi-headless wiki` generates the wiki from behavior tests. Generated prose describes implemented behavior: change the behavior and its claims, then regenerate the wiki when requested or when the work needs it.

- A law says what its condition checks. Use `world.claim` for a law and `world.link` for a measured interaction between systems. Give meaningful measured values. A finite sample demonstrates that sample.
- A passage is a trip the body actually made. Record the place, direction and world or scene accurately. A solid passage is a trip in Worlds from the normal start; a dotted passage is a trip in a test scene or from a test start.
- Use local tests for local properties and integrated journeys for discovery, navigation and progression. Separate existence, discoverability, traversal and earned rewards. For a bug that escaped a green test, strengthen the observation that failed to distinguish it.
- A regression is fixed in the game; thresholds, tests, cases and laws stay as they are. When the user has changed the design, update the affected claims to the new requirement and keep tests of the invariants that still hold.

## Parallel work

Use subagents for genuinely independent pieces of work. The primary agent owns the full request, architecture and final result.

A brief states what to build, the few files to read and the interfaces to meet. It carries the user's request in their words and the defining properties of the design, so the subagent can tell when the work drifts from them. Give each agent the relevant design rules, a defined scope, file ownership and observable acceptance conditions. Resolve shared API, content, generation and save contracts before parallel edits. Serialize changes to shared contracts and the work that depends on them. Read-only investigation can proceed independently. Launch an agent when there is work for it.

Native root builds rebuild the world plugin libraries under `lib/`; both native executables load those libraries at startup. Serialize builds and tests that share mutable outputs, including generated assets and saves, or give each genuinely isolated outputs. Build and test a tree that is at rest.

Inspect delegated edits and reconcile them against the current tree. Verify a delegated feature yourself. After cancellation or failure, inspect the affected files before relying on them, complete or remove the partial change while keeping other work, and reassign or resume outstanding requirements. Run final integrated checks on one coherent tree while no agent is changing it.

## Architectural contracts and style

Read the relevant detail in ARCHITECTURE.md before changing engine, generation, plugin ABI, content, gameplay, rendering or tests.

- Generated content is a function of durable node identity, worldgen and content alone. Keep player edits separate. Cache complete discoveries; publish a worker's state after the main thread merges it. Only the main thread changes the owning graph. Honor outstanding worker-pass joins, tile ownership, reach and lifetime rules.
- `NodeId` and `ChunkId` are durable; slots are temporary. Carry frames through faces, use the proper geometric grid conversions and cross-chunk mappings, and retain precision by working near the relevant edge.
- Engine code imports the plugin API only. Gameplay plugin dependencies follow their established order. Resolve shared library state in each dependent mod. Changes to the layout of `Api`, `Registry` or `Risen` raise the ABI version; append new API and registry members. Register native and wasm plugins consistently. Follow the save format and versioning rules.
- Keep `-betterC`, explicit ownership and `release()`, using D's core language without GC, classes, exceptions or Phobos. Use the existing containers, typed quantities, identifier types, enums, flags and Maybe types. Honor their lifetimes; an array mutation may invalidate a reference into it.
- Follow the repository's D style: source without comments, explicit local types (`foreach` excepted), selective imports, 4 spaces, K&R braces, braced conditionals; branch with `if`/`else`, nest in place of `continue`, and count with `x += 1`. The full style section in ARCHITECTURE.md covers control flow, types, naming, numbers and errors. Keep the formatting of code you do not change. Where the reference and the source conflict, check the actual contract and say which is right.
- The same mathematical quantity has one authoritative computation. Use compile-time tables and static assertions where applicable. Preserve step-size-independent behavior and numeric guards, including NaN handling.

## Commands at a glance

Use `--compiler=ldc2` with dub. Full command and benchmark reference: ARCHITECTURE.md.

```sh
dub build -q -b release --compiler=ldc2
dub run -q -b release --compiler=ldc2 -c headless -- tests flat/walk gene/
dub run -q -b release --compiler=ldc2 -c headless -- tests
dub build -q -b release --compiler=ldc2 :web
./caapi-headless --help
./caapi --help
./caapi-headless claims gravity flat/
./caapi-headless wiki --out <file>
./caapi --screenshot <png> <view>
./caapi --bench-load --brief
```

The arguments to `tests` are name prefixes; `claims` accepts topics or prefixes. Naming a topic may run every test. The headless executable and application share native plugin outputs; rebuild and test in the proper sequence. Verify command availability against the current help and source when needed.

## Documentation and reporting

- `CLAUDE.md` holds design and working guidance. `ARCHITECTURE.md` describes contracts, conventions and the current implementation; where it and the source differ, read the source. `notes.md` holds outstanding requests. The specification describes desired behavior. The wiki describes demonstrated behavior. `README.md` explains the current game and how to run it.
- This file and the design specification change with the user's approval. When the user asks for something to be kept, write it into this file in the section it belongs to; otherwise propose the change as text in a message. `ARCHITECTURE.md` changes whenever the work needs it. Update implementation references affected by completed changes, keeping only current instructions.
- Section titles are plain names.
- Instructions in `.md` files are positive statements of what to do. Every line describes the current tree or the intended work.
- What must hold for the rest of a piece of work goes into `notes.md` when it is learned.
- Report the requested outcomes, whether they are complete, and the evidence that bears on them. Name the actual failure or blocker where one remains, its consequence, and what remains to implement or verify. State relevant unrun checks with the reason. State what is known and what is unknown.
- Before concluding, compare the current result with the original request and the outstanding ledger. A feature with an unmet condition is reported as partial. Report every missing feature you know of.