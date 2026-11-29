# Initial validation set
See original/pixelfx/docs/CATALOG.md for the full catalog.
| ID | Purpose |
|---|---|
| lightning/chain-lightning | branching / node timing |
| lightning/electrified | actor-dependent arcs |
| lightning/lightning-strike | strike / decay |
| lightning/charge-up | gathering / flash |
| nature/acid-splash | particles / ground |
| melee/sword-slash | timing / arc |
| explosions/big-explosion | large effect / atlas paging |
All seven are verified offline exports. Chain Lightning and Electrified now also have native effect implementations. Original choreography is handled separately.

## Native authored effects
| Original ID | Implementation | Status |
|---|---|---|
| lightning/ball-lightning | godot/addons/pixelfx/effects/ball_lightning.gd | 120/120 default frames exact against original JS on Linux, both backends |
| lightning/chain-lightning | godot/addons/pixelfx/effects/chain_lightning.gd | 54/54 frames exact against original JS |
| lightning/electrified | godot/addons/pixelfx/effects/electrified.gd | 120/120 frames exact across two actor masks |
| impacts/crit-hit | godot/addons/pixelfx/effects/crit_hit.gd | 28/28 frames exact against original JS; GDScript and C++ batch on local Windows |
| melee/sword-slash | godot/addons/pixelfx/effects/sword_slash.gd | 48/48 frames exact on Windows/Linux CI, both backends |
| impacts/blunt-hit | godot/addons/pixelfx/effects/blunt_hit.gd | 56 frames, bounded RGB rounding variance (max 1/255); exact alpha/light |
| arcane/arcane-beam | godot/addons/pixelfx/effects/arcane_beam.gd | 72 frames, bounded RGB rounding variance (max 1/255); exact alpha/light |

Ball Lightning: size 136×104 art pixels, pivot (68,92), duration 4 s, 30 FPS, loops, seed/palette/spark palette. Open O in the main lab. Geometry follows the authored loop; it is not a collision-aware projectile yet.

Critical Hit: size 216×136, pivot (84,106), duration 0.9 s, 30 FPS, one-shot. Native port preserves the upstream RNG stream, starburst keys, broken shock-ring, flare, sparks, physical shards, lights and both packed buffers. C++ batch adds exact `glow_line` and `glow_ring` kernels. Local Windows Godot 4.4.1: one instance exact for 28 frames (C++ draw p95 3.8–5.0 ms); two mirrored instances in a shared Painter exact for 28 combined frames (shared batch p95 8.0–9.7 ms, 25 native calls for 50 groups, zero rejects). GDScript p95 was 27.0–30.8 ms / 46.3 ms respectively. Timings exclude update and Surface/GPU upload.

## Original toolkit compositions
| ID | Source | Status |
|---|---|---|
| custom/rift-collapse | godot/addons/pixelfx/effects/custom/rift_collapse.gd | first original workshop effect; backend/replay tests pending |

## Complete original catalog
The original-runtime build generates godot/generated/original_catalog.json from allIds() at the locked upstream revision. See docs/ORIGINAL_RUNTIME.md; verify the CI result before reporting complete runtime compatibility.
