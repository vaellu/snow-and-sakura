# Snow & Sakura (雪と桜)

A quiet, atmospheric first-person walk through a small Japanese railway town at
blue hour. It is late winter and it is snowing, but the Somei Yoshino cherries
are already in bloom (*haru-yuki*, spring snow). Trains pass through the level
crossing, the ramen izakaya by the tracks is open and warm, and petals and wet
snowflakes fall together into the puddles.

Everything is **generated procedurally at startup**: every mesh, material,
texture, particle system and sound. The repository contains no image, model or
audio assets.

![Train at the crossing](docs/screenshots/06_train.jpg)

| | |
|---|---|
| ![Main crossing](docs/screenshots/01_crossing.jpg) | ![Sidewalk snow transition](docs/screenshots/02_sidewalk_snow.jpg) |
| ![Parallel side road](docs/screenshots/03_side_road.jpg) | ![Building junction](docs/screenshots/04_junction.jpg) |
| ![Izakaya interior](docs/screenshots/05_interior.jpg) | ![Rail tunnel portal in the boundary wall](docs/screenshots/08_wall_rail_portal.jpg) |
| ![Izakaya front](docs/screenshots/09_shop_front.jpg) | ![Sakura roots flowing into the trunk](docs/screenshots/17_tree_roots.jpg) |

*All screenshots are captured automatically by the `--verify` QC harness (see below).*

---

## Controls

| Input | Action |
|---|---|
| `W A S D` / arrows | Walk |
| Mouse | Look |
| `Shift` | Run |
| `E` | Open / close the izakaya's sliding lattice door (it also opens on approach) |
| `Tab` | Toggle **photo mode** (free-fly camera, HUD hidden) |
| Photo mode: `WASD` + `Space`/`E` up, `Ctrl`/`Q` down, `Shift` fast, mouse wheel zoom (FOV) | |
| `F1` | Show / hide the controls overlay |
| `F11` | Fullscreen |
| `F12` | Save a screenshot to `%APPDATA%/Godot/app_userdata/Snow & Sakura (雪と桜)/screenshots/` |
| `M` | Mute / unmute. **The game starts muted**; press `M` for sound, or launch with `--sound`. |
| `Esc` | Release the mouse (click to recapture) |

Things to try: wait at the crossing for a train (one comes every 30–50 s), walk
into **桜屋**, the ramen shop on the north-east corner by the tracks, or stand
in the alley under the lantern strings while the petals blow across the rails.

---

## Running

### Pre-built (Windows x86_64)
Download `SnowAndSakura-win64.zip` from the
[Releases](https://github.com/vaellu/snow-and-sakura/releases) page, unzip it and run
`SnowAndSakura.exe`. It needs a Vulkan-capable GPU. The scene is tuned for a
modern discrete GPU: it runs at about 120 fps at 1600×900 on an RTX 3080.

### From source
Requires **Godot 4.7.x** (standard or .NET build. The project is pure GDScript).

```powershell
godot --path . # play
godot --headless --path . --import # import / QC Gate 1 (parse + compile check)
godot --path . --verify # automated visual QC, writes ./verify/*.png
godot --headless --path . --export-release "Windows Desktop" build/SnowAndSakura.exe
```

The .NET editor prints `.NET Sdk not found` while it starts up. This is harmless:
the project has no C# code.

---

## What's in the scene

* **The boundary wall.**
  * The map is cut off cleanly at a continuous *tsuiji-bei* wall around the 128 m × 128 m diorama. It has a dressed-stone base, an ochre earthen-plaster body with five white *sujibei* lines, and a snow-covered kawara coping.
  * The railway and the main road leave through concrete tunnel portals with dark interiors. The rail tunnels are skewed to follow the track, so the train appears out of the darkness.
  * Nothing exists outside the wall except the distant mountain silhouette.

* **Level crossing (fumikiri).** A double-track narrow-gauge (1,067 mm) line crosses the main road at a 15° diagonal. Four warning posts have yellow/black striped poles, crossbucks, alternating red flashers that light the snow and fog, and directional arrow indicators that show which way the train is coming from. Gate arms lower slowly and rise with eased motion. The two-tone electronic bell is synthesized in real time.
* **Railway.** Gravel ballast, about 1,700 instanced wooden sleepers with tie plates and spikes, extruded rails with a polished anisotropic running band and rusty webs, line-side fences, overhead catenary (masts, lattice beams, sagging messenger wire, zig-zag contact wire, droppers) and three-aspect block signals.
* **Commuter train.** A 4-car stainless EMU in an original sky-blue and sakura-pink livery. It has lit passenger windows with seat-backs and silhouettes, an LED destination sign, a volumetric headlight beam, tail lamps, and a pantograph pressed against the wire. It runs on a timetable and alternates direction and track, keeping to the left as Japanese lines do.
* **Town.** 90 generated buildings in continuous, flush street frontages:
  * **Machiya** with kōshi lattice façades, mushiko-mado or wooden upper storeys, hisashi pent roofs, kawara tile roofs and snow layers on top.
  * **Concrete storefronts** with lit shop interiors, illuminated sign bands, vertical kanban, balconies, AC units and rooftop water tanks.

  The streets also have utility poles with crossarms, insulators, transformers and step bolts; sagging power and telecom lines with service drops; streetlights; vending machines; plants; and bicycles.
* **桜屋, the enterable izakaya.**
  * A *kōshi-do* sliding lattice door (animatable collision) that opens on proximity or with `E`.
  * Noren curtains and red chōchin.
  * Frosted, fogged windows: ice crystals creep in from the frames, a condensation haze blurs the view through the glass, and droplets refract it.
  * Inside: a wooden counter and stools, steaming bowls of ramen, sake bottles, hanging menu tags, shadow-casting tungsten pendant lamps, and an interior reflection probe.
* **Haru-yuki botany & weather.**
  * 14 recursively grown Somei Yoshino trees arch over the tracks, pruned out of the train and catenary clearance envelope. They carry about 11k instanced blossom-cluster cards and fine twig sprays. About 4.4k fallen petals are dropped by physics raycast, so they rest exactly on snow banks, wet asphalt, kerbs and pavers.
  * Two GPU snow layers: a dense one that follows the camera and a sparse one over the whole diorama.
  * Wind- and turbulence-driven petals tumble from every crown and **settle** on roofs, snow and puddles through a heightfield particle collider.
  * Strings of hanami bonbori lanterns run along the trackside walk.
* **Wet asphalt.** Puddles collect in the wheel ruts and along the kerbs and act as near-mirrors with slow ripples and floating petals. Elsewhere the road is damp, rough and slushy. Plowed snow banks line the kerbs, the road markings are worn, and the crossing deck has flangeway gaps.

---

## Technical architecture

```
project.godot                 Forward+, TAA, Jolt physics, large shadow atlases
scenes/main.tscn              a single Node3D running scripts/world.gd
scripts/
  world.gd                    build orchestration, player/HUD spawn, verify hooks, debug flags
  verify.gd                   --verify QC harness (screenshots + render stats + navigation QC)
  qa/traversal_test.gd        kerb/crossing/alley/izakaya walk with stall detection, facade gap
                              rays and the clip audit (registry overlaps + physics overlap queries)
  qa/audio_meter.gd           --audio-report: silent loudness/brightness measurement of the mix
  audio/mixer.gd              bus layout: per-source high-cuts, reverb, master compressor/limiter
  proc/occupancy.gd           footprint registry that keeps objects from clipping into each other
  proc/
    mesh_builder.gd           SurfaceTool wrapper: box, cylinder, lathe, tube, extrude, grid, panel
                              (auto-winding from normals, NaN-safe normals, metre UVs, UV2)
    materials.gd              FastNoiseLite → NoiseTexture2D library + cached material presets
    layout.gd                 rail-frame maths, crossing deck height, footprint SAT overlap
  builders/
    atmosphere.gd             WorldEnvironment (SDFGI, SSR, SSAO, SSIL, volumetric fog, glow,
                              ACES), twilight sun, height-fog FogVolume, reflection probes
    boundary.gd               boundary wall (stone base, earthen plaster, kawara coping) +
                              road/rail tunnel portals; the map ends here
    terrain.gd                ground, mountains, road + crossing hump, sidewalks, alleys,
                              snow banks, crossing embankments, world bounds
    railway.gd                ballast, MultiMesh sleepers, rails, fences, catenary, signals
    town.gd                   building placement (SAT) + machiya / storefront generators
    izakaya.gd                the enterable hero building
    streets.gd                poles, wires, streetlights, hanami lanterns, vending machines
    sakura.gd                 recursive cherry trees, blossom cards, fallen petals
    weather.gd                snow/petal/steam GPUParticles3D + heightfield collider
    props.gd                  lanterns, vending machine, signage (Label3D + system JP fonts)
  actors/
    player.gd                 FPS controller, head-bob, step-up, footsteps, photo mode
    crossing.gd               crossing state machine, gates, flashers, bell synthesis
    train.gd                  EMU generation, timetable, Doppler audio synthesis
    sliding_door.gd           AnimatableBody3D door + proximity sensor + runner rumble
  audio/
    synth.gd                  DSP helpers, footstep synthesis (snow / gravel / asphalt / wood)
    ambience.gd               wind, izakaya murmur, vending-machine hum
  ui/hud.gd                   title card, prompts, help, photo-mode banner
shaders/
  surface.gdshader            master PBR: object-space triplanar detail + normals, procedural
                              patterns (boards, siding, kawara, tiles, ishidatami, ribbed metal,
                              gravel), world-space dual-layer snow, wetness / wet undersides
  asphalt.gdshader            wet road, puddles, slush, ruts, markings, crossing deck
  rail.gdshader               anisotropic polished steel / rust
  window.gdshader             shoji, shop interiors, curtains, dark glass (vertex-colour coded)
  frost_glass.gdshader        screen-texture blur, ice crystals, condensation droplets
  blossom_bake.gdshader       one-off GPU bake of the blossom-cluster atlas (canvas_item)
  blossom_baked.gdshader      blossom cards sampling the baked atlas (alpha-tested, backlit)
  blossom.gdshader            procedural fallback used until the atlas is baked / headless
  petal.gdshader              single petal, per-instance flutter/curl for falling particles
  lantern.gdshader            glowing washi with ribs and lacquered caps
  vending.gdshader            jidōhanbaiki display (products, buttons, panels)
  train_body.gdshader         stainless body, livery, doors, lit passenger windows
  stripes.gdshader            yellow/black safety stripes
  sky.gdshader                blue-hour gradient, afterglow, Belt of Venus, cirrus, moon, stars
  height_fog.gdshader         FogVolume density with exponential height falloff + drift
```

### Rendering pipeline
* **Forward+**, TAA, 8k directional shadow atlas with 4 PSSM splits and soft shadow filtering.
* **SDFGI** (4 cascades, occlusion, sky light). Emissive shop windows, the izakaya and the lanterns bounce warm light onto the snow.
* **SSR** plus box-projected **ReflectionProbes** for the street, the alleys and the izakaya interior. Screen-texture materials go on a separate visual layer and are culled from the probe captures.
* **Volumetric fog** with per-light volumetric energy, so streetlamps, flashers, vending machines and the train headlight throw visible light shafts. A FogVolume adds ground mist with height falloff, and exponential depth/height fog sits behind everything.
* **ACES Filmic** tonemapping, soft-light **glow/bloom**, **SSAO** and **SSIL**, a subtle far **depth of field**, and light colour grading.
* Batching:
  * MultiMesh: sleepers, fastenings, about 5,000 lattice slats, step bolts, hanami lanterns, blossom cards and fallen petals.
  * GPU particles: snow, petals and steam.
* Typical frame: about 1,250 draw calls and 1.1 M primitives, using about 1.3 GB of VRAM. The release `.exe` averages **about 158 fps uncapped** at 1600×900 on an RTX 3080, about 6.3 ms of GPU time per frame. See *Performance* below.

### Snow shader
`surface.gdshader` builds snow from two masks multiplied together:
* **Up-facing mask:** the world-space geometric normal (`dot(N, UP)` against a per-material threshold).
* **Organic coverage mask:** four octaves of world-space noise (macro fBm from Perlin plus micro simplex grain). On sidewalks and alleys, an edge-accumulation term piles extra snow along the kerbs and walls (`snow_edge_mode`: 1 measures `|x|` across the main road, 2 measures rail-frame `|s|` across the alleys).

The coverage is soft-feathered with `smoothstep` into three bands:
1. a dark, wet **rim** on the concrete at the edge of each patch (roughness about 0.17);
2. a thin, translucent **slush film**;
3. thick **granular snow** (roughness 0.85). It has its own noise normals, light subsurface scattering, and small view-dependent ice-crystal glints.

Snow-free surfaces get darker and glossier in an irregular damp band along the base of walls and on downward-facing undersides. Roofs, ridge caps, balconies and parapets also get real **snow-layer geometry**, so the snow has thickness at the eaves.

### Surface detail
Each surface also gets layered noise detail:
* All noise maps are 1024².
* **Concrete and asphalt:** aggregate grain with quartz chips and pores, plus hairline cracks from cellular F2−F1 edges. The asphalt also has sealed repair seams.
* **Road markings:** zebra crosswalks join the alleys across the road.
* **Tenji paving:** yellow tactile blocks run along the sidewalks, with guidance bars along the sidewalk and warning dots at the crossing and at the crosswalks.
* **Wood:** grain-direction normals.
* **Plaster:** stucco micro-relief.
* **Kawara roofs:** course-step relief and per-tile glaze variation.

### Street continuity & collision
* **Machinami.**
  * Lots are placed flush along every facade line and share party walls.
  * An occasional narrow service gap is closed by a recessed *kurobei* fence with crates, an AC unit or gas cylinders in front of it.
  * Wider leftover wedges get a kurobei wall flush with the facades.
  * Invisible backstop walls run just behind every facade line. They leave an opening only at the izakaya entrance.
* **Collision.**
  * The kerbs collide as a separate chamfered surface, with 45° ramps in place of the vertical faces on both edges.
  * The izakaya threshold is a convex ramp.
  * Snow banks collide on physics layer 2 only. Fallen petals and particles land on them, but the player can't snag on them.
  * The player also has a step-up solver for anything left: it probes ahead and searches lifts from 0.06 m up to 0.35 m.

### Ground transitions
* Where a paved alley meets the raised sidewalk near the crossing, the paving starts flush with the sidewalk top and eases down to alley level over about 2.2 m. There is no kerb face and no step.
* The crossing's snow embankment tucks under the alley paving and melts into the ground at its ends, instead of lying on top as a sheet with a hard edge.
* Snow banks taper over up to 1.4 m at both ends, so they slump out instead of stopping in a vertical wall.

### Clipping prevention
`scripts/proc/occupancy.gd` is a shared footprint registry. Each of these claims a vertical cylinder when it's placed:
* poles, catenary masts, crossing posts and gate machines;
* signs, vending machines and lantern posts;
* tree trunks and downpipes;
* meters, pots, bonsai shelves, straw wraps, bicycles and gap clutter;
* the izakaya's crates, menu board and entrance.

Objects placed later avoid what's already claimed:
* **Poles** slide along their line.
* **Trunks** slide along the trackside walk.
* **Props** search for a free spot that isn't in a doorway or a corner pocket.
* **Wall fittings** skip any position with an obstruction in front.
* **Gap clutter** is sized to the gap it fills.
* **Snow banks** are built last and flow around everything.
* **Sakura limbs** are pruned away from poles, lamp arms, masts and the alley power lines.

Air-conditioner units now hang on brackets under the sills instead of beside the windows.

### No z-fighting
Coplanar faces of different parts (a trim board flush on a wall, a snow cap on a parapet, neighbouring houses' corner posts, the boundary-wall runs at the corners) used to share one depth, and their textures flickered as the camera moved. Three things now prevent it:
* **Depth layering in the mesh builder.** Every box is inflated by a sub-2 mm amount, and the thinner the part, the more it is inflated. Detail always wins over the surface it sits on, and two boxes never end up at the same depth.
* **Targeted fixes** where parts were flush by construction: the machiya plinth, the beam and the door lintel; corner posts staggered between neighbours; boundary-wall runs that stop short and are offset at the corners.
* **Deterministic de-confliction.** Before a box takes its depth layer, it checks a world-space registry of the planes already placed, covering neighbouring buildings too. If it would coincide with an overlapping face, it steps to the next free level. Adding or removing geometry no longer shifts the layering into new collisions.
* **An automated audit.** In `--verify` (or `--zfight`, which also lists any pairs it finds), every box and quad face is registered in world space. Same-facing faces less than 0.01 mm apart whose rectangles overlap by more than 5 cm² are reported, and the QC fails unless the count is **0**.

### Texture detail
* **Close-up grain:** a fine micro layer fades in within about 8 m of the camera, so nothing shimmers at distance.
* **Wood:** knots and nail heads on the boards.
* **Concrete:** formwork panel seams and tie holes.
* **Plaster and concrete walls:** hairline cracks and rain staining.
* **Metal:** rust blooms and streaks.
* **Stone, kawara and pavers:** moss and lichen in the joints.
* **Sidewalks:** cast-iron utility lids.
* **Asphalt:** tyre-polished wheel paths, oil drips, manhole covers and kerbside slot grates.
* **Noise maps:** the detail and micro-normal maps are back at 1024².

### The izakaya and its corner
* Neighbouring houses are snapped flush against the izakaya's side walls, and lots everywhere share party walls.
* Narrow slivers that remain are closed with flush plaster infill walls instead of fences.
* The wedge between the road-aligned houses and the alley-aligned izakaya is now a wooden lean-to storehouse annex. It has charred *yakisugi* boards, a storehouse door and a barred window, and the vending machines stand in front of it on the sidewalk.
* **Interior:**
  * a stone *doma* entrance and matte floorboards;
  * hinoki wainscot, clay plaster, exposed posts and a head rail;
  * a full kitchen line: range, stock pot, noodle boiler, wok, sink, rice cooker, exhaust hood, tiled backsplash, and shelves of bowls and bottles;
  * a counter with a kick plate, condiment trays, cups and chopstick boxes, plus hanging menu tags;
  * a raised tatami room with low tables, cushions, a hanging scroll and ikebana;
  * a kamidana shrine shelf, a maneki-neko, stacked sake barrels, a calendar and paper lanterns.

### Wall finishes
New procedural wall finishes, assigned per building:
* *shikkui* lime plaster with trowel sweeps;
* *tsuchikabe* clay with straw fibres;
* *shinkabe* half-timbering;
* a *namako* tile-and-ridge base course;
* charred *yakisugi* boards;
* glazed mosaic tile;
* sprayed mortar.

Interiors use hinoki panelling and *juraku* clay plaster.

### Trees
* Limbs grow from inside their parent with a flared collar, and a knuckle closes every fork.
* Blossom cards sit on their own spurs and twigs, so nothing floats.
* Seven levels of branching, and bark with fine, irregular Somei Yoshino lenticels.
* **Trunk and roots are one surface.** Below knee height the trunk continues as a lofted root flare. It starts from the trunk's exact first ring (same centre, frame, radius, 24 segments and normals) and swells into 4–6 buttress lobes. The lobes narrow into root ridges that run along the ground and sink under a low snow mound. Bark UVs continue across the joint, so there is no seam.
* Steam over the ramen bowls rises as thin wisps rather than round puffs.

### Roofs
* **Eaves:** every machiya and izakaya eave, and every ground-floor pent roof, carries a row of real kawara eave units: a concave pan with a decorated front lip, a cover roll over the joint, and a round *tomoe* end disc. They are drawn as one MultiMesh per building with no shadows and a 75 m fade.
* **Gable edges:** both are finished with verge rolls.
* **Ridge:** three stacked *noshi* courses under a round *kanmuri* cap, with arched *onigawara* end tiles carrying a crest disc.
* **Snow:** roof snow is a wind-rippled height field. It is thickest mid-slope, thins to a film at its edges and stops short of the tiled eave, so there are no box edges.
* **Rooftops:** Yagi TV aerials on guyed masts sit on about a third of the houses and many stores, and store roofs carry condenser units on plinths. All of these are chosen by a deterministic hash, so the town's random layout is unchanged.
* **Walls and doorways:** downpipes have wall clamps and hopper heads, and machiya doorways have a granite threshold stone and a sill rail.

### Wall bases
Every vertical outdoor surface meets the ground the way a winter wall does (all in `surface.gdshader`, world-space so nothing stretches):
* **Snow drift:** a drift with a soft, wind-varied crest about 3–43 cm high, lit like a heap of snow, with a cool blue crease where it meets the wall.
* **Damp band and salt line:** a damp band, and a faint broken salt tide line on porous materials.
* **Ground contact:** occlusion and a warm grime tint near the ground.
* **Drip streaks:** individual streaks under ledges, each with its own start height, length and wobble.

Interiors are excluded through per-instance shader parameters (`indoor_rect`, `indoor_ceiling`), which the izakaya sets on its own meshes.

### Steam and smoke
`shaders/plume.gdshader` draws each plume as one camera-facing strip that the shader bends into a rising, wind-bent, slowly wandering curve. Scrolling noise inside a soft core fades in at the source and dissolves with height. The plumes are depth-faded against roofs and walls, so no quad edges or "puff balls" ever show.
* **Izakaya:** a galvanised exhaust stack with rain cap, storm collar and stays rises through the rear roof, with a warm-based plume. There is also an extractor hood on the gable wall and cooking steam over the stock pot and noodle boiler.
* **Town:** ten roof flues on nearby houses and stores, plus low vapour from two manholes and a kerb drain.

### Railway and level crossing
* **Rails:** a crowned head with a polished running band and a polished gauge face, oxidised head sides, and a rust-brown web and foot with drip streaks. Bolted joints every 25.2 m.
* **Fastenings:** baseplates, pads, Pandrol-style e-clips and coach screws on every rail seat, as chunked MultiMeshes with a far LOD.
* **Sleepers and ballast:** creosoted sleepers with cracks, end grain and oily patches; crushed-stone ballast in which snow settles between the stones first.
* **Crossing deck:** concrete and rubber panels flush with the rail heads, with flange grooves.
* **Warning posts:** lamp hoods, an arrow box, a bell, a junction box and a name plate.
* **Gate machines:** an access door, a hub, counterweights and a tapered striped boom with lamps.
* **Utility poles:** steel crossarms reaching over the street, two-shed porcelain insulators that the catenary wires really sit in, and finned transformers placed only where they clear every building.
* **Clearances:** a store balcony is skipped where a street pole stands. Ground-floor roofs are notched around any pole inside their projection (none exist in the current layout).

### Fallen petals
`petal_drifts.gd` settles about 245,000 petals in 23,000 clustered patches.
* **Where they collect:** where the wind stalls. That means along kerb faces, building fronts, fences and walls, in rings around posts and trunks, in alley edges, and as floating rafts on the puddles the asphalt shader draws near the gutters.
* **Placement:** drifts are found with horizontal physics "feelers", and every petal is dropped onto the real visual surface.
* **Rendering:** colour runs from fresh pink to browned. A far-distance LOD thins the petals and enlarges the survivors, so drifts don't turn to sparkle at range.

### Storefronts
Every concrete store's ground floor reads as a shop. Lit stores show their interior-mapped display; stores closed for the night keep a dimly lit display with the shutter rolled up into its box. The old full-height shutters and black-glass fronts looked like dead buildings and are gone.

### Hanami lanterns
* **Posts:** each timber post has a concrete footing, a tapered octagonal cedar shaft with two iron bands, a pitched cap, a braced cross-arm, a rope wrap and an eye bolt.
* **Rope:** hemp rope hangs between the posts in a true catenary.
* **Lanterns:** each chōchin hangs on its own cord from a wire hook. It has a swollen washi body between lacquered rims with a lip, plus a hanging loop.
* **Paper shader:** the paper glows strongest face-on and warmer at the silhouette, with deeper rib shadows, so it no longer blows out to flat white.

### People
The flat 2D silhouettes in the shop windows and train windows are gone. Without real character assets, procedurally generated people wouldn't look realistic, so the scene is unpeopled. The train windows show grab rails and hanging strap handles instead.

### Depth
* **Parallax offset mapping.** Kawara ribs, stone pavers, sidewalk slabs, the wall's stone blocks, board grooves, straw and ballast are shifted along the view ray by their procedural height, and their grooves self-shadow.
* **Interior mapping.** Shop windows trace the view ray into a virtual room 3.2 m deep. You see back shelving, side aisles, a tiled floor and fluorescent ceiling tubes, and they move with true parallax.
* **Deep window reveals.** Concrete buildings have projecting jambs and lintels, snow-topped sills, and inset aluminium sashes.

### Performance
Measured with `--verify`, which runs uncapped on an RTX 3080 at 1600×900.

| Change | Effect |
|---|---|
| Directional shadow distance cut from 190 m to 120 m (the wall bounds the view); 4096² atlases; filter quality 2 | Shadows cost about 3 ms less of the frame, and 650 fewer draw calls |
| No shadows from blossom cards, lattice slats or small props; clutter is culled beyond 55 m | Fewer shadow-pass draws |
| All 154 local lights fade out past 38–50 m; only 5 lights render shadows (the crossing lamps and one izakaya pendant) | Lighting cost down about 1 ms |
| SDFGI uses 3 cascades at half resolution; SSIL is off (SDFGI already provides bounce light); SSAO is medium at half size; SSR uses 56 steps at low roughness quality; volumetric fog grid is 96×64 | Same look, lower cost |
| Blossom flowers are baked once into a 1024² atlas on the GPU at startup, replacing per-pixel procedural flowers with a depth prepass | Foliage much cheaper |
| Surface shader samples a single projection on axis-aligned faces instead of three triplanar samples, and the snow mask uses 3 octaves instead of 4 | Fewer texture fetches per pixel |
| Noise maps shrunk from 1024² to 512², except the main detail map | VRAM down from 1.7 GB to 1.3 GB |
| Everything outside the wall removed: ground, far track, far signals and outer buildings; mountain mesh 140² → 72² | Less geometry and less build time |

Overall: about 100 fps before this pass, about 158 fps after (+55 %).

### Light sources
Fixtures never show up as glowing orbs:
* The vending machines light the pavement with a flush, forward-facing spot. It has no fog halo, no area size and no specular highlight.
* Shop, shoji, train-interior and hanami lights have little or no volumetric-fog contribution.
* No point light uses an area size.
* The street, lantern and hanami lights have low specular, so they don't glint as hot spots in the shop glass or puddles.
* The twilight sun has **no specular** contribution. Its 2° disc reflected in glossy glass and vending-machine fronts as a crisp glowing ellipse; at blue hour there is no visible sun to justify it.
* The moon and stars appear only in the visible sky, not in the sky-reflection map, so they can't reflect as glowing balls either.
* Lit shop glass is slightly hazed (roughness 0.12) and only faintly reflective.

### Lighting standards
`scripts/proc/lighting.gd` sets one palette for the whole map:
* **Natural light carries the scene; lamps only accent it.**
  * Sky ambient is up to 0.78, the twilight sun to 1.0 and SDFGI bounce to 1.35, with exposure at 1.12.
  * A shadowless, specular-free cool "sky fill" light lifts alleys and north faces.
  * Lamps and shop or shoji spill were turned down about 20 %.
  * The QC shots' mean luminance rose from 0.22 to 0.31, and the share of near-black pixels in the side streets dropped from up to 34 % to under 13 %.
* Streetlamps are 3200 K, and their energy is normalized by mount height, so the alleys and the main road receive the same illuminance.
* Interiors and shoji spill are 2700 K.
* The twilight sun's shadows reach 120 m (the whole walled map), with tuned PSSM splits, cascade blending and a soft fade.
* Fifteen overlapping, blended reflection probes cover the main road, the railway corridor and both alleys. The izakaya interior has its own probe.

### Audio (all synthesized with `AudioStreamGenerator`)
The master bus starts muted. `M` toggles it, a small indicator in the top-right
corner shows the state, and `--sound` starts with sound on.

The mix is deliberately soft (`scripts/audio/mixer.gd`):
* **Master:** a gentle 7 kHz high-cut, a 3:1 compressor and a limiter at −6 dBFS.
* **Per-source buses:** Ambience, Interior, Footsteps, Train and Bell each have a high-cut filter (1.4–3.5 kHz), and the outdoor buses have a subtle reverb.

The sources themselves were rebuilt:
* **Wind:** filtered brown noise instead of white noise.
* **Izakaya:** the murmur is a muffled 320 Hz low-passed rumble instead of hissy band-passed noise.
* **Vending machines:** a pure low hum with no noise.
* **Bell:** a rounder tone with fewer high partials.
* **Train:** rounded clacks, a darker roar and a softer horn.
* **Footsteps:** each step is mixed over the tail of the previous one instead of cutting it off, which used to click.
  * **Snow** is a soft compaction: sparse micro-crackles that swell and decay smoothly, over a low "whumpf", band-limited to about 2 kHz and normalized by loudness. The old step switched a noise gate every 2.5 ms, a 400 Hz zipper that sounded distorted. The new one is about 7 dB less bright.
  * **Gravel** keeps its grains, but the gate now glides between levels.

`--headless --audio-report` measures the master bus silently, using the dummy audio driver:

| Situation | Before (RMS / peak / brightness, dB) | After |
|---|---|---|
| Street, idle | −30.1 / −17.3 / −11.9 | −37.9 / −25.6 / −48.4 |
| Sidewalk, walking | −25.3 / −9.6 / −6.8 | −38.5 / −25.0 / −27.9 |
| Crossing, train passing | −20.5 / −5.5 / −11.1 | −28.2 / −11.8 / −20.0 |
| Izakaya, inside | −15.6 / **−1.1** / −7.4 | −37.5 / −27.2 / −39.7 |
| Beside vending machines | −19.7 / −5.9 / −8.1 | −37.4 / −27.6 / −40.5 |

*Brightness* is the RMS of the first difference relative to RMS. It's a proxy for hiss and high-frequency content: lower is softer.

* **Footsteps** match the surface under the player, found by raycasting for collider metadata: snow crunch, gravel, wet asphalt or stone, and wooden floorboards.
* **The crossing bell** is built from struck inharmonic partials alternating between two pitches.
* **The train** combines a low rumble, band-passed rail roar, VVVF motor whine, per-axle rail-joint clacks timed to 25 m rail lengths, and a horn. Every frequency is multiplied by a **Doppler factor** `c / (c − v_r)`. `v_r` is the train's velocity projected toward the listener from the nearest point on the train, which is also where the 3D emitter sits.
* **Ambience** adds gusting wind, the muffled izakaya (voices, clinks, a simmering pot), vending-machine hum and the door's runner rumble.

---

## Quality control

`--verify` runs the build with full rendering and does the following:
1. waits for SDFGI and the probes to converge;
2. places a camera at **21 fixed shots**:
   * the main crossing, a sidewalk snow-transition close-up, the parallel side road and a building-to-building junction;
   * the izakaya interior and the train passing with the gates down;
   * the road and rail tunnel portals in the boundary wall;
   * the shop front, both of its sides, an aerial view and the view from its door;
   * a sakura trunk, its roots and its crown;
   * a snowy window close-up;
   * the alley/sidewalk junction, a back-row store, a hanami lantern post and the store rooftops;
3. saves PNGs plus draw-call, primitive and VRAM statistics to `./verify/` (next to the `.exe` when exported);
4. runs the **navigation QC** (PASS/FAIL):
   * **Traversal.** The real player controller walks 3 routes, about 225 m in total. The routes go road → kerb → sidewalk, over the crossing deck and rails, along a zebra crossing into the alley, along both alleys, and over the izakaya threshold to the counter. A stall is any run of 10+ frames with under 35 % of the expected progress. Any stall or timed-out leg fails the test.
   * **Facade gaps.** About 1,600 rays are cast from the walkable street into every building row. Any ray that passes the facade line unobstructed is reported as an open gap.
   * **Clip audit.** Every registered footprint is checked against every other (214 footprints, 0 overlapping pairs). Every free-standing prop is also physics-queried against buildings, fences, poles, machines and walls (142 props, 0 intersecting).
   * **Z-fight audit.** 44,538 box and quad faces are checked for coplanar overlaps: 0 pairs.
5. exits cleanly.

Extra QC flags:
* `--shots=01,04` captures only those shots.
* `--suffix=_x` appends a suffix to the screenshot names.
* `--verify` disables vsync and reports per-shot frame time plus measured GPU and render-CPU time.
* To isolate a rendering issue:
  * `--no-sdfgi`, `--no-vfog`, `--no-ssr`, `--no-ssao`, `--no-ssil`, `--no-glow`, `--no-shadows`
  * `--no-taa`, `--no-dof`, `--no-fog`, `--no-fogvol`, `--no-probes`, `--no-lights`
* `--skip-<system>` (for example `--skip-town`) leaves a world builder out.

The development gates were:
1. **Gate 1:** `godot --headless --path . --import` / `--quit` with zero parse or compile errors.
2. **Gate 2:** QC screenshots checked for floating geometry, z-fighting and blocked doorways. The navigation QC passes: 0 stalls and 0 open facade gaps.
3. **Gate 3:** MultiMesh batching is in place, and the verify log contains zero shader compile errors or warnings.
4. **Gate 4:** the lit dusk shots are checked for exposure, bloom and shadow depth.
5. **Gate 5:** the release export launches, renders every QC shot and passes the navigation QC.

One lesson from Gate 2 is that a single NaN texel ruins a reflection probe. Mip filtering spreads it across the whole cubemap, and TAA then grows it into black blobs on screen. The project guards against this in three ways:
* every `pow()` call with a possibly negative base was removed;
* the mesh builder never emits a zero-length normal;
* screen-texture materials are culled from the probes.

---

## Notes & limitations
* The Japanese signage uses Windows system fonts (Yu Gothic / Yu Mincho, with Meiryo and MS fonts as fallbacks). On a system without Japanese fonts, the signs fall back to whatever font the OS supplies.
* The world is a compact diorama of 128 m × 128 m enclosed by the boundary wall. Beyond the wall there is only sky and a distant procedural mountain ring.
* Everything (layout, buildings, trees) is seeded, so the town is the same on every launch.
