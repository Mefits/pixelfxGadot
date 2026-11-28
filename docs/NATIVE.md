# Native PixelFX engine

This is the native Godot implementation of the locked upstream PixelFX source (`original/pixelfx`, MIT, commit `5294518ce7c72e48b6100a744596e0acf57f2826`). The submodule matches upstream `main`/v0.3.1; do not advance or edit it as part of native development.

## Native capabilities

- **Painter:** local/world transform, mirror/rotation, 4x4 Bayer ordered dither, true-alpha blend, pixel/line/rect/circle/ellipse/ring/beam/polygon/arc operations, callback shade/disc, sprites, masks, outline, text and additive light buffer.
- **Math and colour:** upstream-compatible 32-bit hash/RNG, seeded streams, ramps, easing, value/noise/fBm and looping noise.
- **Simulation:** all 12 upstream particle kinds, shared seeded RNG support, Bits (shard/chunk/drip), Lights, Blazes, ground callbacks and the upstream 120 Hz update contract.
- **Geometry:** lightning path generation/stroke/crackle, simulation shapes and reusable impact geometry (`impact_shapes.gd`).
- **Lifecycle:** `native/runtime.gd` provides option resolution, create/update/draw/back/front/stop/done; `effect_player.gd` adds time seeking for pure effects.
- **Rendering:** persistent two-buffer Surface; optional C++ raster and ordered Painter batch with GDScript fallback.

## Authored native effect coverage

| Original ID | Native implementation | Verified reference |
|---|---|---|
| `lightning/ball-lightning` | `effects/ball_lightning.gd` | 120 frames, exact color + light |
| `lightning/chain-lightning` | `effects/chain_lightning.gd` | 54 frames, exact color + light |
| `lightning/electrified` | `effects/electrified.gd` | 120 frames, exact across two actor masks |
| `impacts/crit-hit` | `effects/crit_hit.gd` | 28 frames, exact color + light; GDScript and C++ batch |
| `melee/sword-slash` | `effects/sword_slash.gd` | 48/48 exact in local GDScript (default + transformed) |
| `impacts/blunt-hit` | `effects/blunt_hit.gd` | 56/56 exact in local GDScript (default + transformed) |
| `arcane/arcane-beam` | `effects/arcane_beam.gd` | 72 frames; 13 RGB rounding differences (max 1/255); alpha and light exact |

This is a representative native port set, not a claim that all 244 upstream effects have been rewritten. The QuickJS compatibility backend can execute the original catalog; Native is the path being expanded and optimized for editable gameplay effects. Offline atlases remain suitable for fixed, non-interactive effects.

## Ordered C++ Painter batch

`native/batch.gd` records ordered commands and sends them to `PixelFXRaster` when available. Current operations: `dot/px`, `blend`, `line`, radial `glow`, `circle`, soft `disc`, `glow_line`, and `glow_ring`. The GDScript Painter is the fallback and the reference implementation. A rejected batch replays the same commands through that Painter. For multiple effects, inject one Batch via `_batch`, set `defer_finish=true`, draw each effect group, then call `flush()` once; `render_batch_many` changes transform per group while detaching the color/light buffers only once. Older extensions fall back to one `render_batch` call per group. Do not change Painter transform/fade, inspect buffers, or draw directly into Painter while recording.

The `crit-hit` reference tests exercise both new glow operations and shared-RNG simulation. On this Windows Godot 4.4.1 host, one effect matched all 28 original frames exactly; observed p95 draw CPU was 27.0–30.8 ms in GDScript and 3.8–5.0 ms with C++ batch (25 accelerated calls, zero rejected). Two independently seeded, mirrored effects whose shock rings overlap in one shared 360x136 Painter also matched all 28 combined frames exactly; shared `render_batch_many` p95 draw CPU was 8.0–9.7 ms (25 native calls for 50 effect groups, zero rejected), versus 46.3 ms GDScript in the latest run. Before shared batching, the same test made 50 native calls and reached 14.2 ms p95 in one run. These timings exclude update and Surface.present/GPU upload; they are one local host, not target-hardware or full-combat FPS claims.

The effect is available in the existing interactive toolkit lab: press `T` in `lab/main.tscn`. The preview uses Native Runtime, Surface and the optional C++ batch; `A` toggles backend, `M` mirrors, `Space` replays, `P` pauses and `Esc` returns.

## Known limitations

New reusable commands: tilted tapered crescent, radial alpha profile, hard ring, two-colour line profile. Organic shape helpers also include faceted rocks and polar lumpy blobs; these still use direct Painter writes. The original effects' act/pose metadata is preview choreography, never gameplay authority. Runtime.set_placement and set_actor allow host-supplied socket coordinates and masks. Beam length/width can be changed through set_dimensions, which is a game-specific adaptation outside the reference fixture.

The three new effects are independently compared through tools/make_native_effects_fixture.mjs and tests/native_effects.gd. Fixtures preserve default and seed-37 mirrored/rotated color/light buffers. Beam and Blunt permit at most 32 packed RGB differences per case, all channels <=1/255, with exact alpha/light; --strict disables that allowance. Linux run 46200817248 found 18/13 such differences for Blunt and 13/0 for Beam; Sword remained exact. CPU measurements separate draw and update. New compiled kernels and cross-platform capture require CI verification.

- Native `Actor` currently supports stock masks and image-derived masks; the original 3D IK/yaw/depth rig and full `act.js` choreography are not a Godot Skeleton2D port.
- Native runtime is a small effect lifecycle wrapper, not yet a full handle/pool/snapshot/restore manager. Motion/Combat should own game simulation and feed deterministic transforms/events into VFX.
- Native simulation caps (currently 512 particles, 512 bits, 64 lights) are host policy; upstream lists are not equivalently capped. Tests stay below those caps.
- Ground callbacks model a floor as `y=f(x)`; arbitrary wall/shape collision is not implemented.
- `shade` and callback-driven soft discs remain GDScript paths; not every Painter operation is accelerated by C++.
- Surface has separate color/light textures. Transparent-background color+light composition and in-game GPU upload costs need further parity/stress tests.
- Two simultaneous effect instances have exact CPU-buffer parity, but no target-laptop, cold-first-cast, full two-fighter combat scene or multi-instance GPU-upload performance claim exists yet.

## Validation

Generate golden fixtures from the immutable upstream source, never from Native output:

```sh
node tools/make_crit_hit_fixture.mjs
node tools/make_crit_hit_multi_fixture.mjs
godot --headless --path godot --script res://tests/crit_hit.gd
godot --headless --path godot --script res://tests/crit_hit.gd -- --cpp
godot --headless --path godot --script res://tests/crit_hit_multi.gd -- --cpp
godot --headless --path godot --scene res://lab/crit_hit.tscn --quit-after 5
```

The full project workflows also verify original runtime, Painter, math, simulation, particles, Bits, native effects, C++ batch and package provenance. See `docs/STATUS.md` and `.github/workflows/` for the exact current evidence. All performance numbers must state host, frame size, CPU/GPU scope, and instance count.
