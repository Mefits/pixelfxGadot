# Status — 2026-11-29, native development branch `local/pixelfx-native-engine`
Current parent baseline: `dffa9d4`; original PixelFX submodule and public upstream `main` both resolve to `5294518ce7c72e48b6100a744596e0acf57f2826` (v0.3.1). The original source is current and remains untouched.

## Current native development result — 2026-11-29
- Verified source checkpoint: `3f3403ed1754a2e2c22d5d8d40ad311715b642c2`, remote branch `feature/native-pixelfx-engine`. Native core CI run 46201041000 passed; Linux and Windows C++ jobs of run 46201041006 passed. Package job was still running at the time of recording.
- Sword Slash (48 frames), Blunt Hit (56), Arcane Beam (72): independent original-JS fixtures, default and mirrored/rotated seed 37. Both CI backends and platforms show exact Sword buffers, Blunt 18/13 and Beam 13/0 differing packed RGB pixels per case, maximum channel delta 1/255; no alpha/light differences or rejected native calls. This is bounded visual parity, not strict byte parity for Blunt/Beam. Strict mode remains available.
- Linux CI default draw p95 GDScript/C++ (ms): Sword 12.260/0.933; Blunt 13.436/5.786; Beam 56.769/12.775; Critical 32.106/5.677; two overlapping Critical Hits 60.442/11.517. Windows C++ respectively 1.173, 6.808, 15.742, 6.974, 14.301 ms. Draw only, excludes simulation and GPU presentation. Linux C++ update p95 for Sword/Blunt/Beam: 0.306/0.289/0.010 ms.
- Actual Godot OpenGL comparative captures (original left, native right) and normal/half-speed GIFs: https://github.com/Mefits/pixelfxGadot/actions/runs/46201041006/artifacts/15285860847 . Linux artifact is from verified checkpoint above. Local Windows captures at f3a0939 are separately saved under visual-results/Native PixelFX/f3a0939-20261128T231712Z.
- Added an exact native algorithmic port of `impacts/crit-hit`, including shared RNG interleaving, 120 Hz state stepping through Native Runtime, starburst keyframes, segmented shock ring, flare, sparks, shards and additive lights.
- Added reusable `impact_shapes.gd` geometry derived from the upstream impact helpers.
- Extended ordered C++ Painter batch with `glow_line` and `glow_ring`; GDScript fallback replays both operations in order. Added deferred shared batching (`render_batch_many`) so multiple effect instances reuse one color/light buffer detach and one extension call.
- Golden fixture is generated from the locked upstream JavaScript (`tools/make_crit_hit_fixture.mjs`). Local Windows Godot 4.4.1 result: 28 frames, zero mismatched packed color/light pixels in GDScript and C++ modes. C++ mode: 25 accelerated batches, zero rejected; observed p95 draw CPU 3.835–5.027 ms vs 26.971–30.819 ms GDScript on one 216×136 effect.
- Added a two-fighter fixture: two independently seeded, mirrored Critical Hit instances with overlapping shock rings compose into one 360×136 Painter. All 28 combined color/light frames match upstream exactly; shared C++ batch p95 draw CPU 8.048–9.703 ms, 25 native calls for 50 effect groups, zero rejects; GDScript p95 46.348 ms in the latest run. Older per-effect batching used 50 native calls and measured 14.186 ms p95 in one run.
- Added `lab/crit_hit.tscn` to the existing toolkit lab (`T` shortcut), with live Native Runtime/Surface preview and backend/mirror/replay controls. Local headless scene smoke passed.
- Added single/multi effect fixture tests and scene smoke to verify, C++, package and fast-core workflows. Both OS native C++ jobs and fast-core run passed at 3f3403e; package completion not yet recorded.
- Timings measure draw CPU only in golden tests (not update or Surface.present); the preview measures update + draw + Surface.present CPU submission. GPU completion is not measured. These are local Windows host results, not target-hardware or full-game FPS claims.

## Current limitations
- Seven native authored effect implementations are tracked: Ball Lightning, Chain Lightning, Electrified, Critical Hit, Sword Slash, Blunt Hit, Arcane Beam. This is not a 244-effect native rewrite; 244/244 effect and 73/73 act smoke checks belong to the original QuickJS compatibility route.
- Sword/Blunt local Godot 4.4.1 reference: 104/104 exact frames including seed-37 mirror/rotation/light. Arcane Beam: 63/72 exact, remaining 13 packed RGB differences at most 1/255, no alpha/light differences. CI cross-platform rounding variance and compiled draw performance are recorded above. Beam is pure analytic, not cached atlas; optional adjustable length is adaptation.
- Frost Nova and Small Explosion remain next implementation targets: layered ice crystal growth/melt and multi-stage fire/debris/smoke/brand lifecycle respectively. No new native parity claim for either.
- The original actor rig/poses and full `act.js` choreography are not natively ported. Native Actor currently supports stock masks and image-derived masks.
- Native Runtime is an effect lifecycle wrapper, not yet a handle/pool/snapshot/restore manager. Motion/Combat should own deterministic simulation and feed events/transforms into VFX.
- Native simulation uses host caps (512 particles, 512 bits, 64 lights) and a floor callback, not arbitrary wall/shape collision.
- Callback `shade` and soft-disc paths remain GDScript; C++ batch covers selected raster operations only.
- Surface uses separate color/light textures; transparent composition, GPU upload, cold first cast, full two-fighter combat scene and target-hardware stress are not yet proven. Two simultaneous effect instances have exact CPU-buffer parity only.

Historical cross-platform CI evidence is listed below. The checkpoint above is verified independently of any newer worktree changes.

---

## Historical baseline — 2026-11-24
Latest implementation test: https://github.com/Mefits/pixelfxGadot/actions/runs/45382920708
Portable package: https://github.com/Mefits/pixelfxGadot/actions/runs/45382920708/artifacts/14913418629

## Verified historical baseline
- Original pinned commit 5294518ce7c72e48b6100a744596e0acf57f2826; MIT notices retained. Portable snapshot contains 300 original files (effect sources, core, tools, docs/skill), seven exported clips. Offline regeneration from snapshot verified.
- Six Node unit tests; seven original exports / 614 frames. Max CPU composition difference 0 on three opaque backgrounds.
- Godot 4.4.1 clip smoke: all seven clips. Actual GL capture of Chain Lightning at three times on two backgrounds: max RGB difference 1/255.
- Native RNG/hash, palette subset, Painter transformed pixel/line/blend/glow, three seeded bolt geometry + stroke/crackle fixtures: zero differences in tested buffers.
- All 12 particle kinds, including fire-to-smoke, burning chunks, floor callbacks, and Lights: state and color/light fixtures at seven simulation times, zero failures.
- Bits: three kinds (shard, chunk, drip), six times, zero failures in state and pixels.
- Live interactive lab: automated scene smoke passed. Full visual quality judgment and representative hardware test still needed.
## Performance (Linux GitHub-hosted runner, headless CPU)
Benchmark: 160x112, one seeded bolt + steady sparks, 120 measured frames, excluding GPU upload. Original GDScript port p95 23.957 ms (55a24ca); first optimized p95 17.874 ms (73d9a8d); current p95 18.251 ms, p50 15.089, p99 18.586, max 23.022. Current stage p95: shape/clear 0.591 ms, ink/glow 16.120 ms, particles 1.561 ms, conversion 0.011 ms. Values are not target laptop FPS. The GDScript reference remains slow; the optional compiled bolt kernel is measured below. Use original offline clips when dynamic endpoints are unnecessary.
## Historical remaining at 2026-11-24 (superseded by current limitations above)
- Full native actor rig/act port, multi-instance GPU stress test, first-cast warmup, in-game collision adaptation and human visual review.
- Combined front/back in offline atlas; stock actor pixels in actor-dependent clips; per-clip multi-effect blend order may differ from original shared frame. These are known limitations, not parity claims.

## Compiled raster — verified 2026-11-24
C++ stroke/crackle preserves the original priority ink, dither, additive light and double-precision coordinate transforms. GDScript geometry/particles are unchanged. It remains optional; no binary is necessary for offline clips or reference mode.
Build and tests (both Linux x86-64 and Windows x86-64): https://github.com/Mefits/pixelfxGadot/actions/runs/45385289890 (implementation 87585dd).
- Original JS fixtures: 3 seeded bolts, exact color and light buffers; 6 successful C++ calls, no rejection on each OS.
- Extra layered comparison versus tested GDScript reference: 32/32 cases, 64 accelerated calls, no rejection on each OS.
- Same-job benchmark, 160x112, 120 measured frames, one bolt plus steady sparks, no GPU upload:
  - Linux: GDScript p95 13.940 ms, C++ 1.800 ms; ink/glow 12.265 → 0.229 ms.
  - Windows: GDScript p95 14.832 ms, C++ 2.021 ms; ink/glow 13.147 → 0.314 ms.
- Windows cached-geometry raster-only p95 (320x180): 1/4/8/16 bolts = 0.200/0.675/1.334/3.115 ms. Linux = 0.153/0.435/0.963/1.939 ms.
- New standalone kernel fixtures (714cc8e) add 32 direct upstream JS cases, including transform, clipping and shared buffers; standalone compile/test passed on both OS. Full subsequent workflow: https://github.com/Mefits/pixelfxGadot/actions/runs/45385382698.
These are host-runner CPU measurements, not the user's laptop FPS. Particle rendering is the next largest cost; GPU upload, first cast, style switch and visual review remain to be measured in a representative game.

## Ordered C++ Painter batch and complete native Ball Lightning — 2026-11-24
- C++ batch accepts ordered dot/blend/line/glow/circle/disc commands, preserving particle/debris state and drawing order. All 12 particle kinds and Lights passed original state/pixel fixtures on Linux and Windows (run 45389736267); Bits batch passed Linux in run 45389967911.
- Windows same-job test, one bolt + steady sparks: p95 14.734 ms GDScript, 2.007 ms C++ bolt only, 1.275 ms C++ bolt + particle batch. Physics remains GDScript. No GPU upload measured.
- First full native authored effect: Ball Lightning, 120 original frames at 30 FPS, default seed/palette. Both GDScript and C++ buffers match the original exactly on Linux (run 45389967911); p95 5.019 → 0.629 ms. This tests native effect buffers, not a screenshot of every frame or a laptop FPS claim.
- Regular fallback regression: https://github.com/Mefits/pixelfxGadot/actions/runs/45389967895 passed.
- Cross-platform build and complete archive: https://github.com/Mefits/pixelfxGadot/actions/runs/45389967911. Previous verified unified archive (bolt-only C++): https://github.com/Mefits/pixelfxGadot/actions/runs/45389604977/artifacts/14918625502.
- Remaining: full effect lifecycle/API, native authored effects beyond Ball Lightning, actual arbitrary wall collisions, actor masks/rig, full Painter, target-hardware first-cast/multi-instance/GPU timing and visual inspection. The orb trajectory is the original fixed authored loop; dynamic game-specific trajectories require explicit adaptation and validation.

## Core completion and original runtime integration (2026-11-24)
- Full Painter including callback shapes, masks, sprites, fonts and palettes: three original reference cases exact, Windows/Linux compiled package verified in run 45393190916.
- Native math/shapes/noise/emitter/actor/lifecycle and sim helper fixtures: all pass. Native Chain Lightning 54 frames exact; Electrified 120 frames exact for two actor masks. Linux C++ tests pass in run 45394278270; Windows job canceled due to newer commits, not a verified pass for these additions. GDScript fast run 45394278240 succeeds. Chain C++ p95 1.931 ms, Electrified C++ p95 3.669 ms on Linux hosted runner, excluding GPU upload.
- Embedded original QuickJS runtime, module bundle, effect/act API, catalog lab and reference/smoke tests committed. This uses the original rig and choreography rather than a Godot bone-for-bone rewrite. Cross-platform integration run 45394956913 pending at time of writing. See docs/ORIGINAL_RUNTIME.md.
- Last verified complete archive at time of writing: https://github.com/Mefits/pixelfxGadot/actions/runs/45393190916/artifacts/14919084321. Do not confuse it with the newer unverified original-runtime build.

## Complete original-runtime baseline — verified 2026-11-24
Build source: f8a812f2c7e4d3d073a998dcaf883dd23b09d93a. Godot 4.4.1, Windows/Linux x86-64. All three workflows pass: [compiled/packaged](https://github.com/Mefits/pixelfxGadot/actions/runs/45397546384), [verification](https://github.com/Mefits/pixelfxGadot/actions/runs/45397546534), [fast core](https://github.com/Mefits/pixelfxGadot/actions/runs/45397546282).
- Both OS and packaged Linux retest: 244/244 original effect smoke checks, 73/73 act smoke checks, zero catalog failures. Weather requires explicit cold warmup; this does not establish real-time readiness. Windows fog cold warmup + warm draw totaled 9260.165 ms.
- Original runtime cross-engine reference: 84 frames, no state differences; 38 (Windows) / 42 (Linux) channel differences, maximum delta 48. Bounded compatibility gate passes; strict byte equality across Node/QuickJS does not.
- Native Painter acceleration: 84/84 same-engine frames exactly match with acceleration on/off, 22512 host calls, no fallback in tested cases, on both OS and packaged Linux. Windows p95 CPU in ms: chain 74.788 → 10.986, electrified 17.226 → 4.746, ball 15.240 → 1.606, acid 27.177 → 5.703, big explosion 479.465 → 146.570. These are CI host figures, not laptop FPS.
- Native authored chain 54 frames and electrified 120 frames exact on both OS. Windows C++ p95 2.992 ms and 4.419 ms respectively. Full Painter/math/sim tests passed.
- [Verified unified archive](https://github.com/Mefits/pixelfxGadot/actions/runs/45397546384/artifacts/14921842877) includes both binaries and original bundle. The native core and original catalog are available; not all 244 effects are individually native ports or optimized for game workloads. Remaining work: target-hardware profiling, selected native ports, broader artistic review, arbitrary collision adapters and game-specific integration. No new artistic effect is required to use the toolkit.
