# Status — 2026-11-29, Unified + Native PixelFX + Aura 0.28

Integration target: Unified LAB `5b83fb5` with Native `40a767c`. The standalone history below predates the final signed-zero repair; it does not report the status of the combined integration candidate. See [PROJECT N LAB architecture](PROJECT_N_LAB_ARCHITECTURE_RU.md) for Unified status and combined verification.

## Current integration candidate — Aura/Ability 0.28

- New branch: `integration/aura-028-unified`, based on the accepted Native + Unified candidate `255787e`. The prior branch `integration/unified-native-pixelfx` is preserved.
- Scope: seven authored Aura/Ability profiles are routed through the existing Unified scene and combat resolver. Character cast sockets, ability contact events, Impact Landing, VFX role bank, Workshop catalog, Native light compositor and rollback snapshots are integrated. No second combat world or separate gameplay renderer is introduced.
- New manual entry: launcher key `Z`; manual mode `M`; abilities `1–7` / `Shift+1–7`; cast `Space/Enter`; guard `G/Down`; ability VFX `V`; Impact Landing `B`.
- Added deterministic test: `godot/tests/unified_aura_028.gd`; media pipeline: `tools/unified_aura_028_media.py`; CI: `.github/workflows/unified-aura-028.yml`.
- **Local functional verification:** Godot/C++ build, launcher, Character VFX/Original regression and ability mechanics/replay passed. The integrated run failed only its strict 16.667 ms p95 performance gate (worst scenario p95 92.667 ms); 60 FPS and remote CI are not qualified. See [Aura 0.28 integration](AURA_028_UNIFIED_INTEGRATION_RU.md) for exact local evidence. Do not reuse the prior Native branch's green CI.
- Do not merge to `main` or Project-N before the new branch's CI and user acceptance.

## Historical Native-only worktree — `35c93fa`

- Repository: `Mefits/pixelfxGadot`; local branch `local/pixelfx-native-engine`; remote `origin/feature/native-pixelfx-engine`. Local HEAD and remote both resolve to `35c93fa117b2f86b55c38c1aad0f9d87b0330b6e`.
- Seven modified tracked files, zero staged files and zero untracked files. Ignored fixtures, generated captures, native binaries and build caches were inspected and retained. Original PixelFX submodule remains pinned to `5294518ce7c72e48b6100a744596e0acf57f2826` and unchanged.
- No local Godot, C++ build or test run is claimed for the current uncommitted repair set.

## Historical Native-only CI evidence

- Last fully successful Native C++/package checkpoint: `7e9631861bb9e2b0c55c5806723d5121d6443007`, run [46228639461](https://github.com/Mefits/pixelfxGadot/actions/runs/46228639461). Linux and Windows jobs and the bundled package retest passed. Linux real-GL PNG/GIF artifact: [15297486833](https://github.com/Mefits/pixelfxGadot/actions/runs/46228639461/artifacts/15297486833); Windows metrics: [15296652617](https://github.com/Mefits/pixelfxGadot/actions/runs/46228639461/artifacts/15296652617); package: [15297446749](https://github.com/Mefits/pixelfxGadot/actions/runs/46228639461/artifacts/15297446749).
- At `7e96318`, Big Explosion default/transformed Original/Native comparison had 23/9 Color differences, max RGB delta 1, zero hard/alpha/Light differences. GDScript↔C++ was exact; C++ emitted 10,837/10,938 lobe commands with zero rejects. Particle peaks were 914/951 of capacity 4096, with zero capacity drops.
- Linux C++ draw p95 at that checkpoint was 95.986/134.771 ms (default/transformed); capture-mode draw p95 was 99.531/134.817 ms. These are hosted-runner draw timings, not full-frame or 60 FPS evidence.
- Current remote `35c93fa`: core fast check [46246359750](https://github.com/Mefits/pixelfxGadot/actions/runs/46246359750) and Optional C++ raster [46246359659](https://github.com/Mefits/pixelfxGadot/actions/runs/46246359659) both fail at scalar `native_effects.gd`. Big Explosion reports 981/1278 Color differences, maximum delta 229, hard differences 917/1239 and zero Light differences. Profiling, capture, C++ comparison and later lifecycle steps are skipped.
- Root cause: Original draws each rock's trail immediately before that rock. A profiling refactor changed this to all trails followed by all rocks. The current worktree restores per-rock `trail → rock` order and keeps trails on the direct Painter path.

## Historical Native-only local repair — not yet CI-verified at that checkpoint

- Big Explosion uses stable insertion sorting for equal-y Column lobes, with a dedicated lifecycle fixture; worker-6's read-only review confirmed the stable predicate, callback signature and exact 18-tick reconstruction loops.
- Lifecycle coverage now checks fixed-tick reconstruction, different-seed Big Explosion presentation and stable equal-y ordering. Its host event remains a mock, not a real Combat snapshot.
- Profile counters distinguish pass population from layer-eligible particles; the count is gathered in the existing partition pass only when profiling is enabled. Rock trail/rock invocation counters and lobe source counts are named by what they actually count.
- Profile mode keeps pool and lights in one ordered batch and one flush; no extra flush barrier is introduced. Shockwave ring and glow-dome timing are separated without changing order. Pool and lights share a combined raster/flush timing section.
- `core-fast.yml` skips the expensive Big Explosion suite; `cpp.yml` retains the full Big Explosion Original/GDScript/C++ suite and runs Batch validation earlier. Both workflow changes await CI.
- The current Native test intentionally requests zero Original/Native Big Explosion tolerance after restoring order and stable sorting. This is stricter than the last accepted `7e96318` baseline and remains unverified; same-engine GDScript/C++ parity is strict regardless.

## Native limitations recorded before Aura 0.28 integration

- Big Explosion is not accepted at `35c93fa`: the latest remote has a confirmed visual regression, and the local repair is still uncommitted/unverified.
- The `7e96318` baseline had 23/9 one-channel Original/Native differences. The current zero-tolerance gate must either pass or be supported by a demonstrated arithmetic fix; do not silently widen it.
- Big Explosion's previous C++ p95 is far above a 16.7 ms frame budget on hosted runners. A new profile must identify the next shared raster kernel; it cannot establish target-hardware 60 FPS by itself.
- Native authored coverage remains a representative seven-effect subset, not a native rewrite of the full original catalog. Composer still lacks proof against real Project N Character/Combat snapshots and rollback. GPU completion, multi-instance full-game cost, cold first cast and target-hardware stress remain unmeasured.

## Historical status snapshot — `174bd00`

At the time of this historical snapshot, `174bd00` was the pushed source (shared organic-lobe opcode 13, stride 24). Its core fast check [46228032171](https://github.com/Mefits/pixelfxGadot/actions/runs/46228032171) later passed; its Optional C++ run [46228032218](https://github.com/Mefits/pixelfxGadot/actions/runs/46228032218) later failed during Batch validation. The later `7e96318` checkpoint superseded it with a successful Linux/Windows C++ and package run. Original PixelFX remains pinned at `5294518ce7c72e48b6100a744596e0acf57f2826`; the submodule is unchanged.

## Verified checkpoint — `5af3221`

- GitHub Actions: Optional C++ raster [46225150874](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874) and Native core fast check [46225150877](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150877) both PASS. The optional workflow passed Linux and Windows C++ builds, GDScript tests, strict C++/GDScript comparison, batch validation, 4-effect composition and legacy regressions. The package job also passed its bundled-project retest.
- Portable package: [PixelFX-Godot-Toolkit-Complete](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874/artifacts/15296111577). Linux real-GL captures/GIFs: [native-effects-Linux](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874/artifacts/15295686694). Windows metrics: [native-effects-Windows](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874/artifacts/15295324072). Artifact provenance records full commit `5af3221d5960fad422c76b94561fee81e6ea8d79`.
- Six authored effects were in the accepted Native suite: Sword Slash (24 frames/case), Blunt Hit (28), Arcane Beam (36), Critical Hit (28), Frost Nova (103 × 3 variants), Small Explosion (163 × 3 variants). Total: 14 Original fixtures on each platform.
- Same-engine GDScript↔C++ comparison is strict: zero color/light differences in all 14 cases, zero rejected native calls. Batch validation covers malformed streams, atomic shared-batch rejection and 64+1 group chunking. Crystal opcode 12 (stride 18) passed both GDScript/C++ parity paths.
- Original/V8 versus Godot RGB-only differences on Linux: Blunt 18/13 (default/transformed), Beam 13/0, Frost 336/307/371 (default/transformed/resized), Small Explosion 2/4/9. Windows: Frost 335/314/364; all other case counts match Linux. Every differing pixel had max RGB channel delta 1; alpha and Light were exact. Per-frame caps and explicit total budgets are enforced; `--strict` disables every cross-runtime RGB allowance. This is bounded artistic/rounding variance, not exact pixel parity.
- Linux C++ CPU draw p95 (ms): Sword 0.947/1.038; Blunt 5.910/6.975; Arcane Beam 13.212/12.058; Critical Hit 5.989/5.999; Frost 14.157/14.133/11.115; Small Explosion 9.094/10.038/7.282 (default/transformed/resized where applicable). Windows p95: Sword 0.893/0.905; Blunt 4.746/5.699; Beam 11.397/11.117; Critical Hit 5.194/5.439; Frost 12.267/12.171/9.618; Small Explosion 7.598/8.488/6.143. These are draw-only CPU timings on hosted runners, not full-frame or target-PC FPS.
- Mixed Composer test at this checkpoint: 4 effects, 97 ticks, 746 groups, 331 C++ calls, zero rejects; draw p95 36.202 ms Linux / 29.992 ms Windows. Actor pass used simple mock circles, not real Character assets or Combat snapshots.
- Actual side-by-side GL captures and 30/15 FPS GIFs were generated for the six effects. Frost Nova and Small Explosion default/transformed visual contact sheets were inspected; no synthetic image substituted for the Godot capture.

## Big Explosion — historical acceptance state at `174bd00`

- Commit `4766581` added the full source port, two 217-frame fixtures (default + transformed), Native registry, Composer inclusion, GL capture/GIF loops and capacity diagnostics. Its first CI run [46226137503](https://github.com/Mefits/pixelfxGadot/actions/runs/46226137503) found a GDScript parse error: nested `Plume` and `Column` attempted to call outer `lobe()` as their own method. `11b3889` fixed the boundary by injecting a required Callable. The subsequent [core-fast](https://github.com/Mefits/pixelfxGadot/actions/runs/46226457719) and [optional C++](https://github.com/Mefits/pixelfxGadot/actions/runs/46226457727) runs reached full 217-frame simulation but failed the then-zero RGB-drift budget; their measured differences are small and documented below.
- Big Explosion Original/Godot results on Linux and Windows: 23/9 differing packed RGB pixels (default/transformed), max channel delta 1, alpha/Light exact; peak particles 914/951 and zero capacity drops. GDScript draw p95 was 222.507/263.072 ms Linux and approximately 235/282 ms Windows, so the unaccelerated lobe callback path is not real-time suitable.
- Commit `174bd00` moves the shared lobe algorithm into `sim_shapes.gd`, adds opcode 13 (24 slots: x/y/r/fire/glow/alpha/z/dark/style + 9 fire + 5 smoke colors), C++ `Frame::lobe`, full GDScript/C++ validation and replay, Batch recording and flush barriers around Column/Plume, malformed/transform/overlap/fallback tests, and an assertion that Big Explosion actually emits lobe commands in C++ mode. The C++ path supports style 0; other styles deliberately use scalar fallback. Strict backend parity, post-kernel performance, GL captures/GIFs and package retest are pending runs `46228032171` / `46228032218`.
- Big Explosion uses a 4096 particle capacity. `Particles` reports `peak_count` and `capacity_drops`; both 217-frame variants on both OS observed peak<1000 and drops=0. This proves the tested deterministic lifecycle fits with substantial margin, not a rigorous upper bound for arbitrary host-driven replay schedules.

## Limitations recorded at `174bd00` (historical)

- Native authored effect coverage is a representative subset, not a 244-effect rewrite. The original QuickJS compatibility route owns catalog smoke coverage; native parity claims are per effect/variant and per recorded SHA.
- Big Explosion has passed the GDScript parser and completed full 217-frame Original comparisons; measured differences (23/9 pixels, max delta 1) fit the newly added 32-total/8-per-frame RGB-only budget, which is now being checked in CI. Zero-capacity-drop was observed on both OS. It has not yet passed strict C++ lobe parity, post-kernel performance, full GL capture/GIF or packaged retest. Do not include it in the accepted coverage count until `174bd00` passes those gates.
- Native Runtime is an effect lifecycle wrapper, not a handle/pool/snapshot/restore manager. Motion/Combat should own deterministic simulation and feed events/transforms into VFX. The Composer test still uses mock actor circles, not real Project N Character/Combat snapshots.
- Native simulation uses host caps (default 512 particles; Big Explosion 4096; 512 bits; 64 lights) and a floor callback, not arbitrary wall/shape collision. Upstream particle lists are not equivalently capped.
- Callback `shade` and soft-disc paths remain GDScript; lobe now has a dedicated C++ kernel but is not yet CI-accepted. Big Explosion post-kernel profiling will determine whether rock/dome/pool shading needs another shared primitive.
- Surface uses separate color/light textures. GPU upload completion/readback, full multi-instance game-frame cost, cold first cast and target-hardware stress are not yet measured. No 60 FPS gameplay claim is made from draw p95.

The remaining sections below preserve historical cross-platform evidence and limitations from earlier checkpoints; the current state and latest verified checkpoint are recorded at the top.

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
