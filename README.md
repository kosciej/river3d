# River Raid 3D

A 3D clone of the Atari 2600 classic **River Raid** (1982, Activision), built
with **Godot 4.x**. Unofficial fan remake — all code, terrain, models, effects
and audio in this repo are original/procedural; no assets from the original
game are used.

## Run it

Open the project folder in Godot 4.x and press **F5**, or from the command
line:

```sh
godot --path .                       # play
godot --headless --path . --quit-after 60 -- --smoke   # automated test flight
```

(`tools/Godot.app` may contain a portable binary if you downloaded one.)

## Web version (WASM)

The project ships with a **Web** export preset (`export_presets.cfg`,
threads disabled for maximum hosting compatibility — works on any static
host, no special headers needed).

Build & run locally:

```sh
# one-time: install export templates (or use Editor > Manage Export Templates)
godot --headless --path . --import
godot --headless --path . --export-release "Web"      # outputs build/web/

node tools/serve_web.mjs 8080           # serve the build
# open http://localhost:8080
```

Deploying `build/web/` to itch.io / GitHub Pages / any static host works as
is. The repo's GitHub Actions workflow (`.github/workflows/deploy.yml`)
exports and publishes this build automatically on every push to `main`:

**Live: https://kosciej.github.io/river3d/**

Notes:

- Browsers require a user gesture before audio starts — click/press a key on
  the title screen and sound kicks in (Godot handles this automatically).
- Highscores persist via the browser's IndexedDB-backed `user://` folder.
- Keyboard + mouse only by design (desktop web); touch devices can start via
  tap but steering needs keys.
- For better load times consider enabling Brotli/gzip on your host for the
  `.wasm`/`.pck` files.

## Controls

| Input | Action |
|---|---|
| `A / D` or `← / →` | steer left / right |
| `W / S` or `↑ / ↓` | throttle up / down |
| `Space` or left mouse | fire rocket |
| `P` / `Esc` | pause |
| `M` | mute |
| `Enter` / click | start / restart |
| `R` | restart (after game over) |

## The game

You fly a jet down an endless procedural river. The screen scrolls forever;
your goal is distance **and** score:

- **Shoot** helicopters, gunboats and barges for points. Chain kills within 3 s
  to build a score multiplier up to **x5**.
- **Bridges** block the whole channel — destroy them before you reach them or
  crash (+500).
- **Fuel depots** on the banks pay **+800** and refuel you completely.
- **Fuel drums** float mid-river: grab them for +35 fuel.
- Fuel burns constantly (faster at high throttle). Run dry and you glide into
  the water.
- Touching **anything solid** — banks, bridges, boats — costs a plane. You have
  three.
- Every **2 km** is a new sector: faster river, denser hostiles. It never ends.

## How it works (architecture)

The whole river is a set of **pure deterministic functions** of world Z
(`scripts/river_shape.gd`): centre line, half-width and terrain height. Terrain
meshes, collision, spawn placement and AI all sample the same functions, so
there are no seams or desyncs and chunk recycling is trivial.

```
project.godot            engine config, autoloads (Game, Synth)
autoload/game.gd         run state, score/best/lives/zone/combo, saves
autoload/synth.gd        100% procedural audio (WAV bake + engine generator)
scenes/main/main.tscn    single bootstrap scene
scripts/
  main.gd                boot, state machine, input routing, autopilot/smoke
  tuning.gd              every gameplay knob in one place
  river_shape.gd         centre_x(z), half_width(z), terrain_height(x,z), noise
  terrain_chunk.gd       flat-shaded valley mesh + baked trees/rocks per chunk
  river_world.gd         chunk streaming + animated water plane
  water.gdshader         stylized water (foam hugs the banks via same formulas)
  entity_base.gd         sensor/hp/death plumbing shared by all entities
  entities/*.gd          boat, heli, barge, bridge, depot, fuel pickup
  entity_factory.gd      kind string -> entity
  spawn_director.gd      weighted spawning, fairness rules, sweeping
  player.gd              flight model, fuel, weapons, chase cam with shake
  fx.gd                  debris explosions + light flashes (hand-integrated)
  hud.gd                 score/fuel/lives/banners/score popups
  overlay.gd             title / pause / game-over screens
```

Design notes:

- **No rigid bodies.** Movement is analytic; collisions are function calls and
  Area3D sensors on dedicated layers (`Tune.L_*`).
- **Zero imported assets.** Everything is primitives + code-built meshes; even
  sounds are synthesized at boot. The project imports cleanly anywhere.
- **Attract mode**: the title screen sits over a live autopilot demo flight.
- **Smoke test**: `--smoke` starts a real run driven by the autopilot; it runs
  ~100 simulated seconds, prints stats every 5 s and exits 0. Used for CI-ish
  validation without a display.

## Tuning

Everything feels-related lives in `scripts/tuning.gd` (speeds, fuel burn,
spawn gaps, scoring, palette). The river's shape is the sine stack at the top
of `scripts/river_shape.gd` — change the amplitudes/frequencies to redesign it
(remember to mirror the GLSL copy in `water.gdshader` if you do).

## Ideas for later

- guns/Helicopter that shoots back, SAM sites on the banks
- depth fog colour per sector (desert/night/arctic palettes)
- gamepad support + touch controls
- replay ghost of your best run