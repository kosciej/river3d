# Photorealism plan (graphics-photorealism-2)

## What "photorealistic" actually means here

A render is photorealistic when the brain finds no cheap cue that it's fake.
For this game the cues are, in order of how loudly they break the illusion:

1. **Surfaces that don't react to light like matter.** A flat colour with
   constant roughness looks wrong no matter how good the sky is. Real matter
   has micro-relief (normal detail), roughness variation, and slope/height
   response. This is the biggest current gap: terrain is per-face vertex
   colour, vehicles are untextured boxes.
2. **Geometry that reads as a primitive.** Box fuselages, cone trees. At
   chase-cam distance a silhouette + panel-line normal detail can pass; a
   perfect box cannot.
3. **No global illumination.** Hard shadows + flat ambient make banks look
   cut out. GI (SDFGI/SSIL) gives contact darkening and sky bounce.
4. **Water that is a billboard.** Current water is opaque and ignores depth
   behind it. Transparency/refraction, shore depth tint, wakes, and foam
   would sell "river" more than any shader tweak.
5. **Atmosphere between camera and subject.** Aerial perspective, volumetric
   haze, and clouds. Currently: exponential fog only, cloudless sky.
6. **Camera realism.** DOF, vignette, filmic response — last, because they
   polish rather than fix.

## Constraints (non-negotiable)

- **Web export to GitHub Pages** (Forward+, dummy/headless CI). SDFGI and
  volumetric fog are the heaviest features in the engine; both must be
  measured, not assumed. Keep a quality ladder: if a feature tanks the
  web build, it degrades gracefully (e.g. SDFGI off on web).
- **No asset pipeline.** Everything is generated in code at runtime. No
  external albedo/normal maps; detail must come from procedural shaders
  and geometry subdivision, or from textures generated once at boot.
- **Gameplay stays analytic.** Terrain collision, spawning, and AI all
  sample `RiverShape` pure functions. Visual detail must be layered on
  top of those functions, never replace them. Chunk build cost is already
  budgeted at 1 chunk/frame.
- **Determinism.** `test_river1982.gd` must stay green; visual changes
  must not alter the generated river.
- **Headless cannot see.** CI/headless runs use a dummy renderer. Visual
  verification is a human running the game locally; I verify by parse +
  smoke + `--verbose` leak checks, and I must say so when claiming a look
  is better.

## Current state (after `0760caf`)

- PhysicalSkyMaterial, ACES, SSAO, glow, depth fog, sun shadows — present.
- Water: opaque, perturbed normals, Fresnel, sun glint, bank foam — present.
- Terrain: flat-shaded vertex colours + slope rock blend. No UVs, no
  normal detail, no GI.
- Vehicles: PBR metallic/roughness boxes/cylinders/spheres. No panel
  lines, no transparency canopies, no exhaust trails.
- Trees: single cones. Bridges: boxes.
- No clouds, no SDFGI/SSIL, no DOF, no motion blur (Godot has none built
  in — skip), no TAA (MSAA 4x only).

## Stages (each its own branch/commit, smoke-verified)

### Stage 1 — Surface detail without assets (highest value / cost)
- Terrain shader (replace vertex-colour `StandardMaterial3D`): triplanar
  procedural albedo by height + slope (grass/rock/sand strata), generated
  normal detail from value-noise derivatives, roughness variation.
  Keep `vertex_color` only as a macro biome mask.
- Vehicle materials: panel-line normal detail via a shared procedural
  shader wrapper; canopy transparency (real `alpha` + specular).
- Trees: trunk cylinder + 3 clustered foliage spheres with noise-displaced
  normals instead of single cones. Bridges: girder detail via shader
  stripes, not more boxes.

### Stage 2 — Water that is water
- Transparent water (`render_mode blend_mix`, depth pre-pass) sampling
  `DEPTH_TEXTURE` for shore depth tint; refraction approximation via
  screen-space offset; animated caustic-like sparkle in shallows.
- Wakes: foam trail behind boats and a bow spray at the player when
  skimming low (GPU particles, pooled).
- Verify against `RiverWorld`'s half-width texture — foam must still hug
  the analytic banks.

### Stage 3 — Global illumination & atmosphere
- Trial: enable SDFGI (read sky light, 2 cascades) and SSIL; measure in
  the web export. If too heavy, ship SSIL + stronger SSAO instead.
- Volumetric fog, low density, sky-affected, for valley haze.
- Clouds: confirm `PhysicalSkyMaterial` cloud properties on this build
  (property dump was inconclusive — verify empirically); if unavailable,
  billboard cloud layer with procedural alpha.

### Stage 4 — Aircraft & camera realism
- Fuselage from `LatheMesh` + swept wing prisms; canopy glass with
  transparency; exhaust contrails (GPUParticles3D, pooled).
- DOF (mild, focus at plane), vignette via camera attributes, filmic
  curve already present (ACES).
- Distant mountain ring mesh at the fog horizon so the world does not
  end at the stream window.

### Stage 5 — Quality ladder
- Detect web (`OS.has_feature("web")`) and lower: SDFGI off, volumetric
  fog off, particle counts halved. One `Quality` helper, not scattered
  conditionals.

## Out of scope
- Motion blur (no engine support), ray tracing, external texture packs.
- Changing the 1982 river generation, flight model, or gameplay balance.

## Acceptance per stage
- `tools/test_river1982.gd` → ALL PASS
- `--headless --path . --quit-after 30` → no script/shader errors
- `-- --smoke` (100 s) → exit 0, zone 3 reached
- Local visual check by the owner before merging to `main`
