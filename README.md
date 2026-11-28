# Snow & Sakura (雪と桜)

A quiet, atmospheric first-person walk through a small Japanese railway town at
blue hour. It is late winter and it is snowing, but the Somei Yoshino cherries
are already in bloom (*haru-yuki*, spring snow). Trains pass through the level
crossing, the ramen izakaya by the tracks is open and warm, and petals and wet
snowflakes fall together into the puddles.

Everything is **generated procedurally at startup**: every mesh, material,
texture, particle system and sound. The repository contains no image, model or
audio assets.

![Train at the crossing](docs/screenshots/07_train.jpg)

| | |
|---|---|
| ![Street](docs/screenshots/01_street.jpg) | ![Alley](docs/screenshots/03_alley.jpg) |
| ![Izakaya interior](docs/screenshots/04_interior.jpg) | ![Crossing](docs/screenshots/02_crossing.jpg) |
| ![Overview](docs/screenshots/05_overview.jpg) | ![Doorstep](docs/screenshots/06_doorstep.jpg) |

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

* **Level crossing (fumikiri).** A double-track narrow-gauge (1,067 mm) line crosses the main road at a 15° diagonal. Four warning posts have yellow/black striped poles, crossbucks, alternating red flashers that light the snow and fog, and directional arrow indicators that show which way the train is coming from. Gate arms lower slowly and rise with eased motion. The two-tone electronic bell is synthesized in real time.
* **Railway.** Gravel ballast, about 1,700 instanced wooden sleepers with tie plates and spikes, extruded rails with a polished anisotropic running band and rusty webs, line-side fences, overhead catenary (masts, lattice beams, sagging messenger wire, zig-zag contact wire, droppers) and three-aspect block signals.
* **Commuter train.** A 4-car stainless EMU in an original sky-blue and sakura-pink livery. It has lit passenger windows with seat-backs and silhouettes, an LED destination sign, a volumetric headlight beam, tail lamps, and a pantograph pressed against the wire. It runs on a timetable and alternates direction and track, keeping to the left as Japanese lines do.
* **Town.** 84 generated buildings:
  * **Machiya** with kōshi lattice façades, mushiko-mado or wooden upper storeys, hisashi pent roofs, kawara tile roofs and snow layers on top.
  * **Concrete storefronts** with lit shop interiors, illuminated sign bands, vertical kanban, balconies, AC units and rooftop water tanks.

  The streets also have utility poles with crossarms, insulators, transformers and step bolts; sagging power and telecom lines with service drops; streetlights; vending machines; plants; and bicycles.
* **桜屋, the enterable izakaya.**
  * A *kōshi-do* sliding lattice door (animatable collision) that opens on proximity or with `E`.
  * Noren curtains and red chōchin.
  * Frosted, fogged windows: ice crystals creep in from the frames, a condensation haze blurs the view through the glass, and droplets refract it.
  * Inside: a wooden counter and stools, steaming bowls of ramen, sake bottles, hanging menu tags, shadow-casting tungsten pendant lamps, and an interior reflection probe.
* **Haru-yuki botany & weather.**
  * 14 recursively grown Somei Yoshino trees arch over the tracks, pruned out of the train and catenary clearance envelope. They carry about 11k instanced blossom-cluster cards and drop about 3k fallen petals.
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
  verify.gd                   --verify QC harness (screenshots + render stats + walk test)
  proc/
    mesh_builder.gd           SurfaceTool wrapper: box, cylinder, lathe, tube, extrude, grid, panel
                              (auto-winding from normals, NaN-safe normals, metre UVs, UV2)
    materials.gd              FastNoiseLite → NoiseTexture2D library + cached material presets
    layout.gd                 rail-frame maths, crossing deck height, footprint SAT overlap
  builders/
    atmosphere.gd             WorldEnvironment (SDFGI, SSR, SSAO, SSIL, volumetric fog, glow,
                              ACES), twilight sun, height-fog FogVolume, reflection probes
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
  blossom.gdshader            procedural five-petal flower clusters (alpha-tested, backlit)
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
  * MultiMesh: sleepers, fastenings, about 6,600 lattice slats, step bolts, hanami lanterns, blossom cards and fallen petals.
  * GPU particles: snow, petals and steam.
* Typical frame: about 2,000 draw calls and 2.5 M primitives. About 120 fps at 1600×900 on an RTX 3080.

### Snow shader
`surface.gdshader` computes snow from the world-space geometric normal
(`dot(N, UP)` with a per-material threshold). It perturbs that with
world-space noise so the edges of the snow cover look natural. Up-facing
surfaces get crisp, slightly blue-white snow with its own normals and
roughness; a slushy grey transition band follows the edge. Snow-free surfaces
get wetter (darker albedo, lower roughness) toward the ground splash zone and
on downward-facing undersides. Roofs, ridge caps, balconies and parapets also
get real **snow-layer geometry**, so the snow has thickness at the eaves.

### Audio (all synthesized with `AudioStreamGenerator`)
* **Footsteps** match the surface under the player, found by raycasting for collider metadata: snow crunch, gravel, wet asphalt or stone, and wooden floorboards.
* **The crossing bell** is built from struck inharmonic partials alternating between two pitches.
* **The train** combines a low rumble, band-passed rail roar, VVVF motor whine, per-axle rail-joint clacks timed to 25 m rail lengths, and a horn. Every frequency is multiplied by a **Doppler factor** `c / (c − v_r)`. `v_r` is the train's velocity projected toward the listener from the nearest point on the train, which is also where the 3D emitter sits.
* **Ambience** adds gusting wind, the muffled izakaya (voices, clinks, a simmering pot), vending-machine hum and the door's runner rumble.

---

## Quality control

`--verify` runs the build with full rendering and does the following:
1. waits for SDFGI and the probes to converge;
2. places a camera at **7 fixed shots** (street, crossing, alley, izakaya interior, overview, doorstep, and the train passing with the gates down);
3. saves PNGs plus draw-call, primitive and VRAM statistics to `./verify/` (next to the `.exe` when exported);
4. runs an automated **doorway walk-through test**, in which the player walks from the alley through the sliding door to the counter (PASS/FAIL);
5. exits cleanly.

Extra QC flags:
* `--shots=01,04` captures only those shots.
* `--suffix=_x` appends a suffix to the screenshot names.
* To isolate a rendering issue:
  * `--no-sdfgi`, `--no-vfog`, `--no-ssr`, `--no-ssao`, `--no-ssil`, `--no-glow`
  * `--no-taa`, `--no-dof`, `--no-fog`, `--no-fogvol`, `--no-probes`, `--no-lights`
* `--skip-<system>` (for example `--skip-town`) leaves a world builder out.

The development gates were:
1. **Gate 1:** `godot --headless --path . --import` / `--quit` with zero parse or compile errors.
2. **Gate 2:** QC screenshots checked for floating geometry, z-fighting and blocked doorways. The walk-through test passes.
3. **Gate 3:** MultiMesh batching is in place, and the verify log contains zero shader compile errors or warnings.
4. **Gate 4:** the lit dusk shots are checked for exposure, bloom and shadow depth.
5. **Gate 5:** the release export launches, renders every QC shot and passes the walk-through test.

One lesson from Gate 2 is that a single NaN texel ruins a reflection probe. Mip filtering spreads it across the whole cubemap, and TAA then grows it into black blobs on screen. The project guards against this in three ways:
* every `pow()` call with a possibly negative base was removed;
* the mesh builder never emits a zero-length normal;
* screen-texture materials are culled from the probes.

---

## Notes & limitations
* The Japanese signage uses Windows system fonts (Yu Gothic / Yu Mincho, with Meiryo and MS fonts as fallbacks). On a system without Japanese fonts, the signs fall back to whatever font the OS supplies.
* The world is a compact diorama of about 120 m × 120 m bounded by invisible walls. Beyond it are fog, fields and a procedural mountain ring.
* Everything (layout, buildings, trees) is seeded, so the town is the same on every launch.
