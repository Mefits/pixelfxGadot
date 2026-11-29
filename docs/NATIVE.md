# Native PixelFX engine

This is the native Godot implementation of the locked upstream PixelFX source (`original/pixelfx`, MIT, commit `5294518ce7c72e48b6100a744596e0acf57f2826`). The submodule matches upstream `main`/v0.3.1; do not advance or edit it as part of native development.

## Native capabilities

- **Painter:** local/world transform, mirror/rotation, 4x4 Bayer ordered dither, true-alpha blend, pixel/line/rect/circle/ellipse/ring/beam/polygon/arc operations, callback shade/disc, parameterized crescent/radial/line profiles, sprites, masks, outline, text and additive light buffer.
- **Math and colour:** upstream-compatible 32-bit hash/RNG, seeded streams, ramps, easing, value/noise/fBm and looping noise.
- **Simulation:** all 12 upstream particle kinds, shared seeded RNG support, Bits (shard/chunk/drip), Lights, Blazes, ground callbacks and the upstream 120 Hz update contract. Particle diagnostics expose peak live count and capacity drops without consuming RNG.
- **Geometry:** lightning path generation/stroke/crackle, simulation shapes and reusable impact geometry (`impact_shapes.gd`).
- **Lifecycle:** `native/runtime.gd` provides option resolution, create/update/draw/back/front/stop/done; `effect_player.gd` adds time seeking for pure effects.
- **Rendering:** persistent two-buffer Surface; optional C++ raster and ordered Painter batch with GDScript fallback. Crystal opcode 12 (18 slots) and organic lobe opcode 13 (24 slots) are shared by GDScript, replay and C++.

The optional PixelFXRaster C++ API also exposes add_light_scaled(frame, light, width, height, scale). It composites the separate integer Light buffer into an RGBA8 frame with the same saturating channel math as the scalar fallback. Unified Aura 0.28 uses it only in presentation; the integrated test compares native and scalar output byte-for-byte on the same frame. It is not part of combat state or collision authority.

## Authored native effect coverage

| Original ID | Native implementation | Verified reference |
|---|---|---|
| `lightning/ball-lightning` | `effects/ball_lightning.gd` | 120 frames, exact color + light |
| `lightning/chain-lightning` | `effects/chain_lightning.gd` | 54 frames, exact color + light |
| `lightning/electrified` | `effects/electrified.gd` | 120 frames, exact across two actor masks |
| `impacts/crit-hit` | `effects/crit_hit.gd` | 28 frames, exact color + light; GDScript and C++ batch |
| `melee/sword-slash` | `effects/sword_slash.gd` | 48 frames; exact default/transformed |
| `impacts/blunt-hit` | `effects/blunt_hit.gd` | 56 frames; bounded one-channel RGB rounding only |
| `arcane/arcane-beam` | `effects/arcane_beam.gd` | 72 frames; bounded one-channel RGB rounding only |
| `ice/frost-nova` | `effects/frost_nova.gd` | 103 frames × 3 variants; bounded one-channel RGB rounding only |
| `explosions/small-explosion` | `effects/small_explosion.gd` | 163 frames × 3 variants; bounded one-channel RGB rounding only |
| `explosions/big-explosion` | `effects/big_explosion.gd` | Port + default/transformed fixtures added at `4766581`; shared lobe opcode 13 added in the pending follow-up; cross-platform C++ acceptance/performance pending |

This is a representative native port set, not a claim that all 244 upstream effects have been rewritten. The QuickJS compatibility backend can execute the original catalog; Native is the path being expanded and optimized for editable gameplay effects. Offline atlases remain suitable for fixed, non-interactive effects.

## Ordered C++ Painter batch

`native/batch.gd` records ordered commands and sends them to `PixelFXRaster` when available. ABI opcodes are: `0 dot/px (8)`, `1 blend (8)`, `2 line (8)`, `3 glow (8)`, `4 circle (8)`, `5 disc (8)`, `6 glow_line (8)`, `7 glow_ring (8)`, `8 crescent (20)`, `9 disc_profile (8)`, `10 ring (8)`, `11 line_profile (12)`, `12 crystal (18)`, and `13 organic lobe (24)`; the number in parentheses is the command stride. Crystal preserves local-cell coverage, ramp shading, white tip and glint. Lobe stores the fire ramp (9 colors) and smoke ramp (5 colors), plus fire/glow/alpha/depth parameters. It preserves ordered true-alpha color blending and additive Light. Style modes outside the compiled style-0 path use scalar replay. The C++ extension validates the complete config/command stream before acquiring writable buffers. GDScript performs a second validation only if a native call is rejected and fallback replay is needed. For multiple effects, inject one Batch via `_batch`, set `defer_finish=true`, draw each effect group, then call `flush()`; shared groups are chunked to at most 64 groups and 2,621,440 command slots per native call. `render_batch_many` changes transform per group while detaching color/light buffers once per chunk. Older extensions fall back to one `render_batch` call per group. Any direct Painter draw must be preceded by `flush()` while a deferred queue is pending; Painter calls are not intercepted by Batch.

The `crit-hit` reference tests exercise both new glow operations and shared-RNG simulation. On this Windows Godot 4.4.1 host, one effect matched all 28 original frames exactly; latest observed C++ draw p95 was 5.976 ms default / 4.049 ms transformed. Two independently seeded, mirrored effects whose shock rings overlap in one shared 360x136 Painter also matched all 28 combined frames exactly; latest shared `render_batch_many` p95 draw CPU was 8.842 ms (25 native calls for 50 effect groups, zero rejected; observed range 8.024–9.161 ms). The new 65-group regression verifies safe 64+1 chunking. Removing redundant GDScript command scans from the successful native path reduced the two-fighter p95 from an anomalous 40.7 ms run to 8.0–9.2 ms across subsequent runs. These timings exclude update and Surface.present/GPU upload; they are one local host, not target-hardware or full-combat FPS claims.

The effect is available in the existing interactive toolkit lab: press `T` in `lab/main.tscn`. The preview uses Native Runtime, Surface and the optional C++ batch; `A` toggles backend, `M` mirrors, `Space` replays, `P` pauses and `Esc` returns.

## Known limitations

New reusable commands: tilted tapered crescent, radial alpha profile, hard ring, two-colour line profile. Crescent uses a bounded direct raster path, not a per-pixel GDScript callback. Organic shape helpers also include faceted rocks and polar lumpy blobs; these still use direct Painter writes and require an explicit Batch flush barrier. The original effects' act/pose metadata is preview choreography, never gameplay authority. Runtime.set_placement and set_actor allow host-supplied socket coordinates and masks. Beam length/width can be changed through set_dimensions, which is a game-specific adaptation outside the reference fixture.

`tools/make_native_effects_fixture.mjs` and `tests/native_effects.gd` generate Original fixtures and compare six accepted authored ports: Sword Slash, Blunt Hit, Arcane Beam, Critical Hit, Frost Nova and Small Explosion. The verified `5af3221` CI checkpoint ran 14 cases (default/transformed, plus resized Frost/Small) on Linux and Windows. Same-engine GDScript↔C++ comparison is strict: zero color/light differences and zero rejected calls. Original-JS comparison has explicit measured RGB-only budgets: Blunt <=32 packed pixels/case and <=8/frame; Beam <=32/case and <=8/frame; Frost <=400/case and <=48/frame; Small Explosion <=12/case and <=6/frame. Every observed difference on both OS had max RGB channel delta 1; alpha and Light were exact. `--strict` removes every Original/Godot RGB allowance. These bounds are regression budgets, not claims of exact pixel parity. Big Explosion's two 217-frame fixtures measured 23/9 RGB-only one-channel differences, alpha/Light exact, peak particles 914/951 and zero capacity drops on the initial Linux/Windows GDScript run. Its GDScript draw p95 was 222–282 ms, so it is not acceptable for real-time use yet. A shared C++ organic-lobe kernel (opcode 13) has been added to remove the callback-per-pixel bottleneck; strict backend parity, actual captures and post-kernel performance remain pending CI.

- Native `Actor` currently supports stock masks and image-derived masks; the original 3D IK/yaw/depth rig and full `act.js` choreography are not a Godot Skeleton2D port.
- Native runtime is a small effect lifecycle wrapper, not yet a full handle/pool/snapshot/restore manager. Motion/Combat should own game simulation and feed deterministic transforms/events into VFX.
- Native simulation caps (default 512 particles, Big Explosion 4096, 512 bits, 64 lights) are host policy; upstream particle lists are not equivalently capped. The 217-frame Big Explosion fixtures observed peaks of 914/951 and zero capacity drops on Linux/Windows; this proves the tested deterministic lifecycle fits, not an upper bound for arbitrary host-driven replay schedules.
- Ground callbacks model a floor as `y=f(x)`; arbitrary wall/shape collision is not implemented.
- `shade` and callback-driven soft discs remain GDScript paths; parameterized profiles and the selected native primitives are accelerated by C++.
- Surface has separate color/light textures. Transparent-background color+light composition and in-game GPU upload costs need further parity/stress tests.
- Two simultaneous effect instances have exact CPU-buffer parity, but no target-laptop, cold-first-cast, full two-fighter combat scene or multi-instance GPU-upload performance claim exists yet.

## Validation

Generate golden fixtures from the immutable upstream source, never from Native output:

```sh
node tools/make_crit_hit_fixture.mjs
node tools/make_crit_hit_multi_fixture.mjs
node tools/make_native_effects_fixture.mjs
godot --headless --path godot --script res://tests/crit_hit.gd
godot --headless --path godot --script res://tests/crit_hit.gd -- --cpp
godot --headless --path godot --script res://tests/crit_hit_multi.gd -- --cpp
godot --headless --path godot --script res://tests/native_batch_validation.gd
godot --headless --path godot --script res://tests/native_batch_validation.gd -- --cpp
godot --headless --path godot --script res://tests/native_effects.gd -- --cpp --compare-backends
godot --headless --path godot --script res://tests/native_composition.gd -- --cpp
godot --headless --path godot --scene res://lab/crit_hit.tscn --quit-after 5
```

`native_batch_validation.gd` covers opcodes 0–13, 41 malformed-command cases, atomic shared-batch rejection, scalar fallback replay, transformed/mirrored lobe overlap and 65-group chunking. The lobe opcode is not accepted until Linux/Windows CI passes strict backend parity and produces actual captures.

The full project workflows also verify original runtime, Painter, math, simulation, particles, Bits, native effects, C++ batch and package provenance. See `docs/STATUS.md` and `.github/workflows/` for the exact current evidence. All performance numbers must state host, frame size, CPU/GPU scope, and instance count.
