# The model of the world

Status: a draft direction, waiting for the user's approval. Sections marked open hold questions that work has yet to answer.

It serves the goal named in the review the user supplied: "a coherent mathematical model of the world itself", with "a formal specification covering the world state, gravity, material properties, medium properties, statistical conditioning, scale transitions and permitted numerical approximations", and "tests of the mathematical invariants themselves before integration into the game". The user's decisions since: "air should only glow some places", "most air glows", air "usually generally really clear", "the only reason LOD exists is to see really far", and caves and what lies below dark, "not a hard rule".

Lengths are in blocks. A block is about 0.044 of the engine's length unit (the curvature radius, which the code works in), so the unit is about 23 blocks.

## What the player sees

- Seeing far is the point. Air is clear: nothing fades with distance, and land hundreds of blocks away shows its own colour. Distant regions exist to show the far land, risen grounds and moons truthfully.
- The sky is a glowing band of air high over each ground, almost an aurora. Its light is a mix of several glows of different spectra; mixed, they read white-blue, and in some parts one glow leads and the band is more vibrant there. Air under the band glows faintly or not at all, so what lights the land is mostly the band.
- Above the band is darkness. From somewhere like the Ship, outside is black, and distant glowing things (other bands, moons, lit structures, lamps) are small points against it, like stars.
- In caves and what lies below, the air is dark and the light comes mostly from what lives there: glowing plants, growths and fruit, and lamps. So that light changes as they grow, die and spread. This is each place's own property in content, not a rule by depth: a cave or a deep place may have glowing air of its own.
- The shape of a place and its surfaces decide how bright it is. A room open to glowing air through a window is as bright as its opening and walls make it.
- Light changes when the world changes. Walking, loading and unloading leave the light of every place as it was.

## World state

The world W is the seed and content, the player's edits, and time. Every quantity below is a function of W and a place. The camera, the loaded set, chunks and worker order are absent from every definition.

| Quantity | Symbol | Unit | Source |
| --- | --- | --- | --- |
| Material | | | generation, then edits |
| Gravity | | direction and strength | the gravity field, zones included |
| Surface reflectance | rho | share, 0 to 1 | the material |
| Surface emission | Le | radiance | glowing materials |
| Glow of a medium | j | radiance per block | the medium filling the cell |
| Absorption of a medium | sigma | share lost per block | the medium filling the cell; 0 for air |
| Pace of life | | rate | the air at the place |

Colour is five-dimensional: every optical quantity is a spectrum over the five bands of `common/color.d`, and each band is solved alone. The eye is three directions in that space, and what is seen is the projection, after the light is solved. Light reads material and medium. Gravity and the notion of a ground are absent from it.

Open: reflectance in five bands. Materials give a colour in three channels today, and `spectrumOf` fills the fourth and fifth bands with its grey; light in those bands would show only that grey in any eye that sees them.

### The air at a place

The air already has a definition in the game: `airAt` in `plugins/game/air.d` gives pressure, oxygen, vapor, radiation and the rest from the content's air layers of a ground dress by height, plain air elsewhere, and enclosed air inside a zone. Glow is one more field of that air, so one air holds what a body breathes and what it sees by.

- Air absorbs nothing. Water and other clear materials absorb by their `transmits`, as they do today.
- The primary glow is a band: a layer of air over a ground's plane, between two heights, as an air layer of its dress in content. Its glow can thin with height inside the band, through the pressure the air already has (`thins`). The air over the band's top is dark by default.
- The band's glow is a sum of a few glows, each a spectrum in five bands and a strength that varies over the band as a field of place (from the generator's noise or the climate under it). The spectra are broad and overlap; none is a bright primary. Their sum at even strengths reads white-blue through the plain eye, and where one leads, the band shows its colour. Parts of a glow may lie in the fourth and fifth bands, which the plain eye does not see and an altered eye or a lens does.
- The air of a cave layer or a layer below a ground is dark by default, set per air in content; content may give any one of them glow. Down there the light comes from glowing materials, the living ones above all.

Two parts of `airAt` must change before light reads it:

- It answers plain air where a node's gravity is not yet known (`isGravityKnown`), so today the air of a place depends on what is loaded. Light needs the air as a function of W and the place alone.
- It is found through the nearest ground and the height over it. That stays the way content describes air; light reads only the resulting field.

## Light

The unknown is the radiance L(x, w) at each point x of a medium in each unit direction w. It is the steady state: light settles at once when W changes.

### In a medium

Along a geodesic, with l its arclength:

    dL/dl = j - sigma L

In air sigma = 0, so the light gained along a look is the glow summed over it:

    L(end) = L(start) + integral of j dl

In an absorbing medium, with A = j / sigma over a uniform stretch, L(l) = A + (L(0) - A) exp(-sigma l). All loss is absorption. A scattering medium would add an integral over arriving directions, and is outside this draft.

### The sky is finite

Over a ground's plane, the height h along a look from height h0 at elevation e follows

    sinh h = sinh h0 cosh l + cosh h0 sin(e) sinh l

so every look that misses the land rises, in the end as fast as it travels. Far from the plane sinh h is about exp(h) / 2, so h grows by about as much as the look travels: a look from below crosses a high band nearly straight up, through about its depth, at almost every elevation. The sky is then about as bright at every elevation, except close to the horizon, where looks barely rise. The variation that is seen comes from the band itself, its patches and colours. Glow is zero over the band, so every look gathers a finite glow.

### Stars

Above a band, a look meets dark air and, now and then, something glowing far off. Far things shrink as 1 / sinh r, so a moon, another ground's band seen edge-on, or a lamp hundreds of blocks off covers less than a pixel. Its light is kept, not dropped: a sub-pixel glowing thing shows as a point with its whole energy, as the far lamps did. The star field is those points, and it is a function of W and the eye's place like all other light.

### At an opaque surface

Surfaces are diffuse. With n the normal into the medium and the integral over the hemisphere around it:

    Lo(x) = Le(x) + rho(x) / pi * integral of L(x, w) (n . w) dw

Lo leaves equally in every direction. The factor 1 / pi makes rho the share of arriving energy returned, so 0 <= rho <= 1 conserves energy. In a discrete set of directions the weights are normalised so that one radiance from everywhere is returned as rho times that radiance.

Open: the surfaces of clear materials such as water, which reflect by angle and bend light, and see-through blocks such as glass. The evaluated solve treats see-through blocks as air.

### In hyperbolic space

- w is the tangent of a geodesic, and is carried by parallel transport along it. Changing frame applies the frame's motion to the point and the direction together, and leaves L unchanged.
- Without a medium, radiance is constant along a geodesic. Spreading comes from solid angle: a sphere of radius r has area 4 pi sinh^2 r (r in the engine's unit), so a small source of power P gives a surface facing it the irradiance P / (4 pi sinh^2 r) in clear air.
- A ball of radius R has volume pi (sinh 2R - 2R), which grows as exp(2R). This sets the cost of any solve that reaches outward.
- Far things shrink exponentially: a feature of size a subtends about a / sinh r. At 720 rows and a vertical field of 90 degrees, one block spans a pixel out to about 78 blocks, a feature 23 blocks across out to about 150, and a ground's plane runs on to its horizon. Past those distances the picture is the expected appearance of what lies there.

In the Klein chart geodesics are straight lines, so within one frame a direction of the chart is constant along a ray of light. The angle and solid angle it stands for vary with the point, and are part of the quadrature. This is a candidate for carrying directions without turning them, still to be evaluated.

## Bounds on light

Air absorbs nothing, so nothing unknown fades with distance: a region hundreds of blocks off, or across the world, can change the light of a place by as much as the light it sends. A near solve alone therefore never settles light in the open. What makes the far world affordable is that it shrinks, and that a region far away can be summarised.

A finite bound needs assumptions. Let G be the most glow any look can gather passing through glowing air, which the band's finite depth and the dark air over it make finite, and let every glowing surface satisfy Le <= (1 - rho) M with M >= G. Then light never exceeds M: a look adds at most G of glow, and a surface returns at most (1 - rho) M + rho M. Light is never negative, since no term subtracts more than is there. So 0 <= L <= M. Content whose glow would make G infinite, or whose glowing surfaces reflect everything, is refused.

## Error

| Kind of statement | Meaning |
| --- | --- |
| Bound | the answer lies in the interval, for every world that agrees with what was read |
| Expectation | the mean over the worlds that agree with what was read |
| Variance | how far those worlds differ |
| Estimate | the size of a numerical error judged from a sequence of refinements |

A result carries these apart, and each names its kind. Low variance is no bound, and agreement between two resolutions is an estimate.

| Source of error | How it is stated |
| --- | --- |
| Unresolved parts of the world | bound, and expectation with variance |
| Directions | estimate, against exact solutions where they exist |
| Cells and beam smear | estimate, against exact solutions where they exist |
| Unfinished iteration | bound from the last change and the rate it falls at |

The interval from a near solve covers the first row alone, and brackets the solution of the discrete equations.

## Regions

### What a region does to light

A region of fixed material is linear in the light entering its boundary:

    Lout = K Lin + b

K holds transmission and return by place and direction on the boundary. b is the light the region's own glow sends out, inner reflections included. K and b are never negative, and nothing leaves brighter than M when nothing enters brighter than M. A cell is the smallest region. In clear air, a region of open air passes light straight through, so K for open air is exact and cheap; what K must carry is how solid matter blocks and returns light.

Two regions join through their shared boundary. If u leaves the first there and v leaves the second, with R1 and R2 the parts of K returning light to that boundary, and p and q the light reaching it from everything else,

    u = R1 v + p
    v = R2 u + q
    u = (1 - R1 R2)^-1 (p + R1 q)

The inverse exists when light loses a share on each pass between the two. The joined region is again a K and a b. Joining in any order gives the same region, which is what makes partition independence a property of the representation.

This replaces a separate table of distant light: a far region answers the light the near one sends it, and the far picture is the light far regions send toward the eye.

Open: the size of K. It is a function of two places and two directions, and whether it compresses enough to store and join in this geometry is unknown.

### What an unresolved region means

W is one definite world. An unresolved region is one whose cells were left unread, known only through information H: its position, its ancestry in the generator, and the player's edits in it. Its K and b are then random, distributed over the worlds that agree with H.

Averages are taken over K and b. Averages of material, reflectance or thickness give a different answer:

- Transmission through optical depth t is exp(-t), and E[exp(-t)] >= exp(-E[t]). Averaging the material first makes the region too opaque.
- The mean and variance of t still leave E[exp(-t)] undetermined. Scattered pieces and one slab can hold the same share of solid material and pass very different light.

The expectation given H is exact in this form:

    E[Lout | H] = E[K | H] Lin + E[b | H]

when Lin is independent of the region given H. Two cases break that, and each leaves a covariance to be measured:

- Neighbouring regions share ancestry and structures, so E[K1 K2 | H] differs from E[K1 | H] E[K2 | H] unless H holds all they share.
- Light the region returns comes back to it from its neighbours, so Lin depends on K.

A coarse region therefore holds E[K | H] and E[b | H] by direction, their variance, and the covariances that joining needs. Which of these can be dropped within a stated error is open.

## Refinement

The approximation is a rule: from W, a place and an error allowed, it decides which regions to resolve, and so the answer.

- Whether a region has been drawn, visited or cached has no part in the information used for light. Refinement is driven by the stated error and by W.
- The region resolved for the light of a place is chosen from that place. The camera decides which places to draw and at what scale.
- Caches hold answers of the rule, and can be dropped at any time.
- A solve is drawn once it meets its allowed error. After an edit the former light stands until the new solve is done.

So approaching a forest reveals its trees, and the light on the spot left behind stays as it was.

Reading more of W lowers the mean square error of an expectation, averaged over worlds. In one particular world a finer answer may happen to lie farther off. Finer directions and cells converge in the limit, and need not improve at every step.

## Invariants

Checked means `check-light-model` tests it on generated cells and it held at every place tried.

| Invariant | Test | State |
| --- | --- | --- |
| Equilibrium | absorbing glowing medium at one radiance between perfect reflectors: every face receives that radiance (a test of the solver's weights) | checked |
| Partition independence | chunks visited in the opposite order give the same light | checked for visiting order; other partitions open |
| Load-order independence | a second world visited in the opposite order gives each chunk the same summed light | checked |
| Nested bounds | a wider solve stays within the bounds of a narrower one | checked |
| Positivity | no negative radiance from glow and entering light that are not negative | open |
| Energy balance | emitted plus entering equals absorbed plus leaving | open |
| Darkness | a closed space with no glow is black | open |
| Clear air | a look through air without glow arrives unchanged at any distance | open |
| Finite sky | the glow along looks of every elevation, from several heights, matches the closed form for the band | open |
| Stars | a glowing thing far over a band keeps its energy when it covers under a pixel | open |
| Geometric spreading | a small source follows 1 / sinh^2 r | open |
| Frame independence | the same scene in other frames gives the same light | open |
| Rotational convergence | the change from turning a scene falls to zero as directions are added | open |
| Reciprocity | exchanging a small source and a receiver gives the same transfer | open |
| Statistical consistency | regional means and variances agree with generated realisations within sampling error | open |
| Scale consistency | joined cells and their region agree; more information lowers the mean square error over a sample of worlds | open |
| Far sight | the far picture reaches at least as far as today's far land (12 engine units, about 270 blocks) | open |
| Observer independence | moving the camera leaves the light of a place unchanged | open, needs light in the game |

The open tests run first in small scenes whose answers are known independently.

## Method under evaluation

Discrete ordinates: radiance is kept in a fixed set of directions, and each open cell takes it from the cells it touches, upwind. It is a candidate for the near part. Its known hazards are streaks along the chosen directions, beams that smear sideways, leaks past thin barriers when cells are coarse, and slow settling where reflectance is high. In clear air it has a further cost: light crosses every cell unchanged, so it must be carried the whole way through open air instead of fading.

What was measured: 24 directions on generated cells within about 57 blocks, with uniformly glowing, absorbing air as the only light. That medium is not the clear air of this model, so the numbers say only this about it:

- In the closed places tried (the backrooms), the cells around a place settled its light whatever the air.
- In the open places tried (near the start, an edge under it, the open void), light from past 57 blocks still decided a large share of each face's light, and the share grew as the air was made clearer: from a few parts in a hundred when the air hid what lay 11 blocks off, to about three fifths when it hid what lay 90 blocks off. In clear air nearly all of it lies outside.
- Replacing 24 directions by 8 moved a face by up to 0.22 of the air's light. How accurate 24 is, how many are needed, and whether another angular form does better are unknown.

Defect: the solver carries directions from chunk to chunk along the cubes' axes in place of parallel transport. Its angles are therefore wrong by an amount not yet measured, and geometric spreading and frame independence are expected to expose it. The solver also needs a clear-air mode, glow without absorption, before its numbers describe this model.

## Order of work

1. This specification, agreed.
2. Small scenes with known answers: repair the carrying of directions, add clear air and the finite sky, then measure convergence in directions and in cells separately, energy balance, spreading, and transport past obstacles. Compare other angular forms.
3. The regional form: what K and b must keep, how large they are, and how two regions join.
4. Statistical regions: compare them with generated realisations, by direction, for transmission, return and glow, out past the far land's reach.
5. The multiscale solve under the refinement rule, with partition, load-order and scale independence shown.
6. Cost: memory, growth with reach, GPU time and the slowest settling case. A method that fails here is replaced, and the model stands.
7. Drawing: surfaces and air through the same equation, with the eye's adaptation as a separate step after it.

## Decisions for the user

Decided: air is clear; the sky is a band of glowing air, almost an aurora, its glows mixing to white-blue with more vibrant parts, may thin inside, and is dark over its top; outside places like the Ship is black with star-like points; caves and what lies below have dark air by default, place by place in content, and are lit mostly by plants; colour is five-dimensional; distant regions exist to see far.

- The glows of the band: how many, their spectra in five bands, and how their strengths vary over it. To be proposed with rendered pictures, judged against the user's words, before any is built in.
- Which grounds get a band, and its heights. Today's looks carry no air; the deleted design put Worlds' band from about its plane to 10 engine units over it.
