# CLAUDE.md

Guidance for coding agents working on caapi. Read this file before changing the repository. The detailed commands, architecture, plugin contracts and coding conventions are in [ARCHITECTURE.md](ARCHITECTURE.md); read the relevant sections before editing a subsystem. This file governs how work is chosen, implemented, verified and concluded.

## What caapi is

Caapi is a voxel game in hyperbolic 3-space, written in D with `-betterC` and built with dub and LDC. One engine serves the Vulkan application (`caapi`), headless behavior scripts (`caapi-headless`) and the browser build (wasm and WebGL). Worlds and game content come from plugins. The default world is named **Worlds**.

The game is about exploring, building and discovering relationships between places, materials, bodies, perception, living things and information. Its geometry and voxels are the model of its world, not a visual theme applied to a conventional game. Design from the model rather than adapting familiar game mechanics to look like it.

## Design rules

- **One space.** Places within Worlds coexist in the same hyperbolic space. The Ship, its trunks, moons, risen grounds and the deep are places connected through that space. A new starting place in Worlds changes where the body starts, not what world exists around it. Standalone worlds and isolated debug fixtures may exist for their own purposes; neither substitutes for the integrated place in Worlds.
- **Voxels are physical.** Build physical structures and objects from the world's discrete cells and shared rules. Do not substitute an independently drawn smooth body, decorative mesh, billboard or collection of graphical cubes for an object that is meant to exist in voxel space. This is not a ban on HUDs, selection markers, cameras or the simulation of bodies. Do not confuse a voxelized curved field with a non-voxel surface. A rotating-body gravity model does not require a moving mesh.
- **Use the actual geometry.** There are no global Cartesian coordinates. Distances, orientations, cell boundaries, transport and gravity must agree with hyperbolic geometry. An inside must have an outside where the design calls for both. Connectors must meet the actual surfaces, not assumed planes or ideal heights.
- **Compose systems.** Use the same physical, inventory, crafting, biological and perception rules wherever the same action occurs. Differences between actors, materials and environments should arise from their relevant state and properties, not duplicated implementations. Use existing extension points; put content in the content graph and its runtime tables.
- **Represent the phenomenon.** A parameter names a real quantity in the model. Identify its domain, neutral value, units or scale, response and composition with other parameters. Distinct phenomena remain distinct. For instance, geometry's spatial frequencies, variation of surface color, the five color bands and texture grain are not one generic distortion. The eye is three directions in five-dimensional color space, with color obtained by projection; a preset is not an alternative representation of an eye.
- **Prefer meaningful variation.** Use parametric structures and content rules, not a list of separately hardcoded versions of the same thing. A terrain with plains, valleys and mountains is not just uniformly amplified relief. A biological distribution is not a cap on the number of effects. A plant may produce related compounds; neither one compound per plant nor a gratuitous pile of independent compounds captures that intent. Preserve inheritance, correlations and meaningful exceptions. Do not invent fixed limits where the model supplies none.
- **Discovery matters.** A place should have the intended relationship to its surroundings, a way to encounter it, and the purpose called for by its design. Rarity is not inaccessibility. A reward must be earned by the intended progression in survival, not merely obtainable from a catalog, a debug start or a test that grants it. Not every place needs a reward or a puzzle.
- **Keep the game coherent.** A new feature must not casually remove existing behavior. In particular, preserve player and clone interactions, saved information, living item identity, the ability to combine senses, and the other relevant systems when changing their shared machinery. Apply the same principles to the native and browser front ends.

These are constraints on the design, not demands for a universal framework. Use the smallest adequate model that expresses the requested behavior. Do not add abstractions, knobs, content or arbitrary rules in anticipation of unrequested features.

## Design authority and scope

The user determines the intended game. The agent decides ordinary implementation details within that design.

- Follow the latest explicit user instructions and the active user-approved specification. Preserve earlier requirements that have not been superseded. A proposal by an agent, a description of the existing code, and a passing test are not new design authority.
- Distinguish an invariant from a requirement, a statistical or aesthetic preference, and an implementation suggestion. A bias is not a hard bound; a named example is not necessarily the complete set; a deliberate fixed value is not arbitrary merely because it is fixed.
- Resolve routine implementation questions yourself. If the requested behavior is clear, implement it; do not ask the user to approve a weaker version of something they have already requested.
- Difficulty is not permission to change a requirement. Locate the actual obstacle in code, geometry, data or the build. Try an approach that preserves the requirement. If a real design conflict remains, explain the concrete conflict, evidence and viable alternatives; do not silently choose the easier design.
- Do not replace the user-approved specification with a smaller specification to make it implementable. When asked to implement a document, its remaining requirements are the work. Editing or deleting the document does not satisfy them. When asked only to review or revise a design, do not begin implementing it without authorization.
- Do not treat unrelated cleanup, style drift, speculative improvements or new features as part of the task. Repair shared machinery when necessary to implement the requested behavior. Preserve unrelated user changes.
- The user does not provide Git access. Do not use Git or bypass that restriction through alternate tooling, worktrees, history or agents. Do not assume a clean tree. Files can change between reads; reread affected code and reconcile with the current contents. Never overwrite concurrent or unfamiliar changes simply because they are unfamiliar. Respect tool permissions and other environment restrictions.

## Keep the requested work in view

For a multi-part or long-running implementation, keep `notes.md` as a short ledger of the outstanding requirements in the user's terms. Read an existing ledger and the active specification before continuing. It is not a journal or a second design document.

1. Record each distinct requested outcome, including integration and regressions the user mentioned. Retain the relevant constraints and ordering. A broad item such as "finish caves" needs enough acceptance detail to distinguish a complete solution from an approximation.
2. Establish the dependency order. Work first on failures that prevent the requested features from functioning or being checked. Respect the user's priority when they give one. Batch related edits rather than switching between unrelated tasks.
3. Implement the underlying behavior and its integration. Use targeted checks to guide work. Mark an item complete only once its applicable acceptance conditions have evidence. A partial implementation stays on the ledger with the unmet condition, not a vague percentage.
4. Remove completed items from the active ledger. Keep a blocked item with the exact obstacle and the remaining work. Do not retain a history of previous implementations or completed attempts. Do not replace a request to fix something with a note about it.
5. Reread the ledger and specification after context compaction, an interruption, a delegated task, or a substantial change of approach. Reconcile them with the actual code before resuming. A task plan is not the source of truth for what the user asked for.

Continue through the requested work while meaningful progress is possible. Do not end at a convenient implementation milestone, after a build, after a test run, or because a large feature has some supporting code. If a genuine blocker prevents one item, continue independent work in the requested order where possible. If time, context, permissions or execution limits force a stop, leave the ledger accurate and report the partial result as partial. Do not claim a blocker merely because an approach is difficult.

## Implement the whole behavior

For each requested behavior, identify the existing source of truth, the affected contracts, and what observation would distinguish the intended implementation from a plausible but incorrect one. Use that to guide the change. This need not be a separate written plan for a small fix.

- Reuse the existing representation or change it coherently. Follow the data through generation, simulation, interaction, rendering and persistence as applicable. Remove obsolete parallel paths that the change actually replaces; do not leave an old path as an accidental alternative mechanic.
- A content-defined entity is resolved at the content boundary into a typed identifier, role, table or relation. Do not search or compare names repeatedly in runtime code where typed state should be used. Textual keys in declarations, registration, configuration, saves and user-facing lookups are legitimate where they are the defined interface.
- Do not invent unexplained constants or limits. Use model-derived quantities, named settings, content or a justified capacity. A deliberate capacity or mathematical bound can be correct; an arbitrary gameplay restriction is not a substitute for a data structure that can grow.
- A common mechanic needs a common implementation path where possible. A clone breaking or placing a block must perform the same relevant harvesting, metadata, extension and inventory work as the player, using the clone's own state. Check analogous paths when changing a shared action.
- Preserve information deliberately. A save, copy, transfer, breed, harvest or inventory operation must retain the information its semantics require. Do not erase information just because an existing representation has no field for it. Intentional loss, such as lossy copying, is part of the mechanic and must be observable and tested.
- Do not implement a special path only for a fixture, test seed, known coordinate or scripted route. Fixtures exercise the same implementation as the real game. A workaround that is useful only to diagnose a failure is not a shipped solution.
- Handle user and mod errors through the established error path. Failed starts should leave the game in a usable state. Invariants should fail visibly, not be silently skipped. Do not use an error message or a refusal of valid input as a substitute for implementing valid behavior.

## What counts as complete

Completion is a statement about the original request, not about the amount of code written. For a gameplay feature, apply each relevant condition below. For a local engineering change, apply only the conditions that bear on it.

| Condition | Required evidence |
| --- | --- |
| Model | The intended representation and rules exist, without an unapproved substitute. |
| Behavior | A player or other actor can perform the requested action and observe the expected result. |
| Integration | The mechanic works with the other systems it affects, including ordinary generation and shared interactions. |
| Access | The feature appears, can be found, reached and used in its intended world and mode. |
| Presentation | Its rendered form and controls are usable and appropriate, where the request concerns appearance or interaction. |
| Persistence | State survives copying, eviction, saving and loading as required by the mechanic. |
| Regression | Applicable existing invariants, behavior and performance remain acceptable. |

An isolated Ship test is not a journey through the Ship in Worlds. A generated staircase is not a traversable staircase. A menu listing a place is not evidence that it exists in the intended space. A test that grants an upgrade is not evidence that survival progression earns it. A parameter displayed in the senses screen is not evidence that changing it changes perception. A green build or a green suite alone is never a completion claim.

For a new integrated route, establish where it begins, how the player encounters it, whether the endpoints connect under the actual generated relief and gravity, and whether it can be traversed as intended. Check more than one representative layout when generation varies. For a new distribution, measure the distribution and relevant correlations, not only a hand-picked specimen. For UI, make controls discoverable, consistent and fitted to their available area; support the expected ways to open, close and operate them. Test interactions, not only layout.

## Verification

The tests are scripted behavior, not unit tests. Keep them under `app/scripts/`; use existing script helpers. Prefer observations of the game to checks that merely repeat the implementation's own predicate. A numerical model with an independent prediction should be tested against that prediction.

Use the smallest check that answers the present engineering question. A check should have a reason: reproducing a bug, establishing a requested property, protecting an affected invariant, or validating the integrated result. Do not run expensive suites after each small edit when the same check on the coherent change will establish the same thing.

| Stage | Checks |
| --- | --- |
| Reproduce | Smallest useful reproduction; for visual reports, use the reported location, mode and conditions when available. |
| Implement | Targeted builds and behavior tests; expand scope immediately if further work depends on an affected shared invariant. |
| Integrate | Test the feature in its intended context, boundary cases, interactions and affected front ends. Run visual checks for visual work. |
| Accept | Once related changes stabilize, run the applicable regression gates below. Fix failures, then repeat the affected checks and the relevant final gate. |

Do not rerun tests obsessively. Do not rerun a successful expensive check without a reason that makes its result stale. Do not use unrelated green tests to compensate for a missing acceptance test. Keep enough of the test output to identify the executable, scope and result. A timeout, failed build, denied command or aborted run is not a pass. If an unrelated baseline failure is confirmed, do not conceal it or weaken its test; distinguish it from a regression and keep the affected requirement open if it prevents verification.

### Regression gates

- Changes to gameplay: rebuild headless, run the relevant test groups during development, and the full behavior suite at the integrated acceptance stage for substantial or shared behavior changes. New or changed gameplay laws get appropriate claims and links.
- Engine changes: at the integrated acceptance stage run the behavior suite, `views`, `films`, `content-check`, `check-repaint` on worlds, city, backrooms, library, vaults, caves, lattice, terraces, garden and trellis, and `check-forget` on lattice. Include any other affected registered world or structure. This is a final gate, not a per-edit ritual.
- Generation, painting, streaming and eviction: check that routes, generation order, worker scheduling and eviction cannot change generated content. Use the order-independence checks for affected cases, repaint and forget checks, and `world-digest` when appropriate. An unchanged digest is required for changes not intended to affect generation; it samples near spawn and a column below, not the whole world. When generation is meant to change, test the intended difference and the invariants that must remain. Do not demand old voxel counts from an intentionally different world.
- Rendering, visual structures and screens: inspect actual PNGs, films or interactive behavior as needed. Headless `views` only runs scripts; it does not establish appearance. Include `ui/fits` for screen changes and register new screens in it. Test native and browser rendering when the change affects both. If a renderer or display is unavailable, report that limitation; do not assert visual verification.
- Renames, shared interfaces, new plugins and content schema changes: build the application, headless and `:web` where relevant. Headless does not compile all native graphics code or `web/`. Verify ABI, registration, runtime tables and save compatibility where applicable.

If a requested change does not need a broad gate, say which targeted checks establish it. Do not turn a documentation-only change into an engine regression run. If a required gate cannot run, keep that qualification explicit.

### Performance is part of correctness

Generation must be fast enough for play. Do not hide a repeatable regression by removing requested content, lowering the intended quality or changing a benchmark to do less work. Preserve fog and visibility semantics; optimize work the player cannot see first. Exponential growth makes reach and unnecessary tile work especially costly.

For generation, tiles, streaming or meshing changes, take comparable baselines before editing. At the integrated acceptance stage compare `./caapi --bench-load --profile`, `bench-gen`, `bench-drive` and the `live/` test wall times, normally three runs each before and after, with the unchanged and changed builds run in the same hour. Use the same world, settings, build type and workload. The measurement details and `--brief` and `--from` options are in ARCHITECTURE.md. Keep baseline binaries and matching plugin sets if needed; do not obtain them by reverting user work.

A single noisy timing difference is not a demonstrated regression. Compare settle time, late frames, memory, load coverage and mesh correctness alongside generation work; investigate a consistent slowdown. If content changes intrinsically change the visible workload, measure both the total player-visible cost and the cost of comparable work. A repeatable regression remains a failure unless the user explicitly accepts the measured trade-off. Do not endlessly repeat unchanged benchmarks without a new hypothesis or sufficient evidence to resolve a noisy result.

## The wiki describes measured behavior

`caapi-headless wiki` generates the wiki from behavior tests. It is not a manually authored guide, an implementation plan or a progress log. Do not edit generated prose to describe unimplemented behavior or to make the game appear more complete. Change the behavior and its claims; regenerate the wiki when requested or when needed for the work. A stale generated file need not be regenerated after every edit.

- A law may say no more than its condition checks. Use `world.claim` for a law and `world.link` for a measured interaction between systems. Give meaningful measured values. A finite sample demonstrates that sample; it does not by itself establish an unlimited or universal property.
- A passage is a trip the body actually made. Record the place, direction and world or scene accurately. A solid passage in Worlds and a dotted passage in a test scene have different meanings. Teleporting to a test start or creating an isolated scene is not a passage from the normal start.
- Use local tests for local properties and integrated journeys for discovery, navigation and progression. Separate existence, discoverability, traversal and earned rewards. For a bug that escaped a green test, strengthen the observation that failed to distinguish the bug; do not simply add more unrelated checks.
- Do not weaken thresholds, replace a test with one of a different behavior, skip failing cases, or change a law to make a regression disappear. If the user has intentionally changed the design, update the affected claims to match the new requirement and retain tests of the still-required invariants.

## Parallel work

Use subagents when there are genuinely independent pieces of work. The primary agent owns the full request, architecture and final result. Delegation does not transfer responsibility for completion.

Give each agent the relevant design rules, a defined scope, expected interfaces, file ownership and observable acceptance conditions. Resolve shared API, content, generation and save contracts before parallel edits. Serialize changes to shared contracts and work that depends on them. Read-only investigation can proceed independently. Do not launch agents just to increase activity.

Native root builds rebuild the world plugin libraries under `lib/`; both native executables load those libraries at startup. Do not overlap builds or tests that share mutable outputs, including generated assets and saves. Use genuinely isolated outputs if the environment allows them without Git; otherwise serialize. A build or test of a moving tree is not reliable evidence.

Inspect delegated edits and reconcile them against the current tree. An agent report is not evidence that a feature works. After cancellation or failure, inspect the affected files before relying on them, repair incomplete changes without erasing other work, and reassign or resume outstanding requirements. Run final integrated checks on one coherent tree, not on separate snapshots and not while other agents are changing it.

## Architectural contracts and style

Read the relevant detail in ARCHITECTURE.md before changing engine, generation, plugin ABI, content, gameplay, rendering or tests. The following rules apply throughout the repository:

- Generated content is a function of durable node identity, worldgen and content, not arrival order, frame time or thread scheduling. Keep player edits separate. Do not cache incomplete discoveries or publish a worker's provisional state as final. Only the main thread changes the owning graph. Honor outstanding worker-pass joins, tile ownership, reach and lifetime rules.
- `NodeId` and `ChunkId` are durable; slots are not. Carry frames through faces, use the proper geometric grid conversions and cross-chunk mappings, and retain precision by working near the relevant edge. Do not impose a Euclidean grid or global coordinate system.
- Engine code imports only the plugin API, not plugin implementations. Gameplay plugin dependencies follow their established order. Resolve shared library state in each dependent mod. Changes to the layout of `Api`, `Registry` or `Risen` require an ABI version change; append new API and registry members. Register native and wasm plugins consistently. Do not silently corrupt saves; follow the save format and versioning rules.
- Keep `-betterC`, explicit ownership and `release()`. No GC, classes, exceptions or Phobos. Use the existing containers, typed quantities, identifier types, enums, flags and Maybe types. Honor their lifetimes; an array mutation may invalidate a reference into it.
- Follow the repository's D style: no source comments, explicit local types (except foreach), selective imports, 4 spaces, K&R braces, braced conditionals, no ternaries, `continue`, `auto`, `++` or `--`. See the full style section in ARCHITECTURE.md for control flow, type, naming, numeric and error conventions. Do not reformat unrelated code. Resolve conflicts between the reference and current source by checking the actual contract; do not silently declare either correct.
- The same mathematical quantity should have one authoritative computation. Use compile-time tables and static assertions where applicable. Preserve step-size-independent behavior and numeric guards, including NaN handling.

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

- `CLAUDE.md` is enduring design and working guidance, not a record of what happened. `ARCHITECTURE.md` describes technical contracts, conventions and current implementation. Read the source if the description is stale. Do not treat an existing implementation as approved design merely because it is documented.
- `notes.md` contains outstanding requests, not a changelog. A user-approved design specification describes desired behavior, not implementation history. The generated wiki describes demonstrated behavior. `README.md` explains the current game and how to run it. Keep these roles distinct. Do not keep histories or "used to do X" narratives in source or documentation.
- Do not change this guidance or the design specification to authorize a decision the user has not made. Changes to `CLAUDE.md` need the user's approval: propose them. `ARCHITECTURE.md` may be changed whenever the work needs it, without asking. Update implementation references affected by completed changes, without preserving obsolete instructions as history.
- Section titles have no parentheses and no asides.
- A rejected run is not a thing. What the user decided is what the user's own text says; anything else is made up. Do not attribute a refusal, a priority or a preference to the user without words of theirs that say it.
- Report the requested outcomes, whether they are complete, and evidence that bears on them. Name the actual failure or blocker where one remains, its consequence, and what remains to implement or verify. State relevant unrun checks with the reason. Avoid vague deferred hedging, performative caution and lists of unrelated activities. Be direct about what is known and what is not.
- Before concluding, compare the current result with the original request and the outstanding ledger. If a requested condition is not met, do not call the feature done. Do not make the user rediscover a missing feature that you already know about.

The work is the requested game. Code, tests and documentation are means of producing it and establishing what it does, not substitutes for it.
