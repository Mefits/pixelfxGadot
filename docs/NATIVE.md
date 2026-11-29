# Native PixelFX engine

This is the native Godot implementation of the locked upstream PixelFX source (`original/pixelfx`, MIT, commit `5294518ce7c72e48b6100a744596e0acf57f2826`). The submodule matches upstream `main`/v0.3.1; do not advance or edit it as part of native development.

## Native capabilities

- **Painter:** local/world transform, mirror/rotation, 4x4 Bayer ordered dither, true-alpha blend, pixel/line/rect/circle/ellipse/ring/beam/polygon/arc operations, callback shade/disc, parameterized crescent/radial/line profiles, sprites, masks, outline, text and additive light buffer.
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
| `melee/sword-slash` | `effects/sword_slash.gd` | 48/48 exact (default + seed-37 transformed) |
| `impacts/blunt-hit` | `effects/blunt_hit.gd` | 56/56 exact (default + seed-37 transformed) |
| `arcane/arcane-beam` | `effects/arcane_beam.gd` | 72 frames; 13 default RGB rounding differences (max 1/255); alpha and light exact |

This is a representative native port set, not a claim that all 244 upstream effects have been rewritten. The QuickJS compatibility backend can execute the original catalog; Native is the path being expanded and optimized for editable gameplay effects. Offline atlases remain suitable for fixed, non-interactive effects.

## Ordered C++ Painter batch

`native/batch.gd` records ordered commands and sends them to `PixelFXRaster` when available. ABI opcodes 0–11 are: `dot/px`, `blend`, `line`, radial `glow`, `circle`, soft `disc`, `glow_line`, `glow_ring`, 20-slot `crescent`, 8-slot `disc_profile`, 8-slot `ring`, and 12-slot `line_profile`. The C++ extension validates the complete config/command stream before acquiring writable buffers. GDScript performs a second validation only if a native call is rejected and fallback replay is needed. For multiple effects, inject one Batch via `_batch`, set `defer_finish=true`, draw each effect group, then call `flush()`; shared groups are chunked to at most 64 groups and 2,621,440 command slots per native call. `render_batch_many` changes transform per group while detaching color/light buffers once per chunk. Older extensions fall back to one `render_batch` call per group. Any direct Painter draw must be preceded by `flush()` while a deferred queue is pending; Painter calls are not intercepted by Batch.

The `crit-hit` reference tests exercise both new glow operations and shared-RNG simulation. On this Windows Godot 4.4.1 host, one effect matched all 28 original frames exactly; latest observed C++ draw p95 was 5.976 ms default / 4.049 ms transformed. Two independently seeded, mirrored effects whose shock rings overlap in one shared 360x136 Painter also matched all 28 combined frames exactly; latest shared `render_batch_many` p95 draw CPU was 8.842 ms (25 native calls for 50 effect groups, zero rejected; observed range 8.024–9.161 ms). The new 65-group regression verifies safe 64+1 chunking. Removing redundant GDScript command scans from the successful native path reduced the two-fighter p95 from an anomalous 40.7 ms run to 8.0–9.2 ms across subsequent runs. These timings exclude update and Surface.present/GPU upload; they are one local host, not target-hardware or full-combat FPS claims.

The effect is available in the existing interactive toolkit lab: press `T` in `lab/main.tscn`. The preview uses Native Runtime, Surface and the optional C++ batch; `A` toggles backend, `M` mirrors, `Space` replays, `P` pauses and `Esc` returns.

## Known limitations

New reusable commands: tilted tapered crescent, radial alpha profile, hard ring, two-colour line profile. Crescent uses a bounded direct raster path, not a per-pixel GDScript callback. Organic shape helpers also include faceted rocks and polar lumpy blobs; these still use direct Painter writes and require an explicit Batch flush barrier. The original effects' act/pose metadata is preview choreography, never gameplay authority. Runtime.set_placement and set_actor allow host-supplied socket coordinates and masks. Beam length/width can be changed through set_dimensions, which is a game-specific adaptation outside the reference fixture.

Sword Slash, Blunt Hit, Arcane Beam and Critical Hit are independently compared through tools/make_native_effects_fixture.mjs and tests/native_effects.gd. Fixtures preserve default and seed-37 mirrored/rotated color/light buffers. Original-JS comparison permits at most 32 packed RGB differences per Blunt/Beam case, each with channel delta <=1/255 and exact alpha/light; `--strict` disables that cross-runtime allowance. Latest local run: Blunt 0/0 differences, Beam 13/0 (default/transformed), Sword and Critical Hit exact. Same-engine GDScript↔C++ comparison is always strict and reports zero differences in all eight cases. `native_batch_validation.gd` covers all opcodes, 12 malformed streams, atomic shared-batch rejection and 65-group chunking. CPU measurements separate draw and update. Linux/Windows CI and actual GL captures for the current checkpoint are still pending.

- Native `Actor` currently supports stock masks and image-derived masks; the original 3D IK/yaw/depth rig and full `act.js` choreography are not a Godot Skeleton2D port.
- Native runtime is a small effect lifecycle wrapper, not yet a full handle/pool/snapshot/restore manager. Motion/Combat should own game simulation and feed deterministic transforms/events into VFX.
- Native simulation caps (currently 512 particles, 512 bits, 64 lights) are host policy; upstream lists are not equivalently capped. Tests stay below those caps.
- Ground callbacks model a floor as `y=f(x)`; arbitrary wall/shape collision is not implemented.
- `shade` and callback-driven soft discs remain GDScript paths; parameterized profiles and the selected native primitives are accelerated by C++.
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
godot --headless --path godot --script res://tests/native_batch_validation.gd
godot --headless --path godot --script res://tests/native_batch_validation.gd -- --cpp
godot --headless --path godot --script res://tests/native_effects.gd -- --cpp --compare-backends
godot --headless --path godot --scene res://lab/crit_hit.tscn --quit-after 5
```

The full project workflows also verify original runtime, Painter, math, simulation, particles, Bits, native effects, C++ batch and package provenance. See `docs/STATUS.md` and `.github/workflows/` for the exact current evidence. All performance numbers must state host, frame size, CPU/GPU scope, and instance count.
