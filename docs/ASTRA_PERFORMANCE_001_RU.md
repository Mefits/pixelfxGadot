# Astra Performance 001 — двухбойцовый smoke pipeline

**HANDOFF ПРИОСТАНОВЛЕН:** после A–D диагностики это историческое задание, не инструкция к запуску Astra. См. [результаты и новое направление](ASTRA_VFX_DIAGNOSIS_ABCD_RU.md); требуется отдельное решение владельца.

**Статус:** подготовка Sol завершена, без изменений production runtime. Одна задача для Astra, не общий рефакторинг LAB.

## 1. Среда и точка старта

- Repo `Mefits/pixelfxGadot`, ветка `experiment/astra-performance-001`, worktree `D:\PROGRAMS\MAIN AI\worktrees\astra-performance-001`. Каноническая ветка `integration/aura-028-unified` и тег `lab-1.0-unified-foundation` не меняются.
- Runtime base `9416477cdeec5fa460d4ed9dddc521daf7d9112d` (код runtime идентичен `6a41df4`). Тесты: `2f824ee` full benchmark, `2ed650b` visible smoke probe. Начиная работу, сверить HEAD и remote; последующие prep commits — только тесты/документация.
- Godot 4.4.1, Win11 Pro 10.0.26200, Core Ultra 9 285H (16 cores/16 logical), ~16 GB RAM, Intel Arc 140T, GL Compatibility 3.3 driver 32.0.101.9150, Balanced power plan. Godot user dir изолирован workspace runner. Не запускать конкурентные engine/build sessions; не менять power settings/renderer между сравнениями.
- Fresh native `workspace.cmd build astra-performance-001 --original` PASS: `artifacts/build-9416477-20261129T192303373166Z`. DLL SHA256 `cbf5075599a36b6c1e214b1366cb29e51ba4ed16603234497e22beaed813e0ec`; Godot-cpp `e4b7c25e721ce3435a029087e3917a30aa73f06b`, QuickJS-ng `d7215b0ad3fc2c562e8317fd9bca058fd4863804`. Original pinned `5294518ce7c72e48b6100a744596e0acf57f2826`; 244 modules, generated bundle SHA256 `415a1546869434b3dc7ab5e9d72a07426c43b5930497e1566209e91eab27bd56`; fixtures generated. Windows editor import completed scan but leaked 43 resources and returned access violation; existing known CI issue, not smoke task. Actual scripts/GL tested below. Do not rebuild without --original.
- Read [AGENTS](../AGENTS.md), [code map](CODEBASE_MAP_RU.md), [Character VFX](CHARACTER_VFX_ARCHITECTURE_RU.md), [Native](NATIVE.md) relevant sections; OG-04/05/12 as applicable. No branch-wide archaeological scan.

## 2. Baseline evidence (not acceptance of 60 FPS)

[Full metrics and golden hashes](performance/astra-001-baseline.json), [focused smoke metrics](performance/astra-001-smoke.json). All times ms, p95 except where stated. Actual runtime, 180 warm-up/reference ticks + 2x180 measured per case, no PNG/hash/replay inside timed loop. CPU `step_view` = world.step + view.render, excludes separately timed pre-render update; full CPU adds pre-render. GL real scene redraw includes upload/StageFX/HUD; step/frame interval includes rendering submission and scheduling, not GPU completion. Fixed one-tick graphical benchmark is not normal interactive catch-up loop.

| Case | Headless step+view | Full CPU | Smoke | Composer within smoke | Bridge | Raster wall | GL frame interval |
|---|---:|---:|---:|---:|---:|---:|---:|
| Idle |20.786|21.122|7.546|5.898|3.811|3.336|32.808|
| Ordinary cross x3 |24.332|24.776|9.581|7.691|4.359|4.079|32.930|
| Energy Bolt hit |30.147|30.670|9.121|7.051|4.623|3.801|41.506|
| Electric trade |37.358|38.313|9.954|7.295|4.499|4.039|74.034|
| Vortex miss |31.210|31.666|8.485|6.325|4.347|3.756|43.487|

Metrics nested; NEVER sum p95s. Simulation p95 2.828–3.199; make_parts already cheap (<1 ms). GL stage environment p95 .190–.274, Original p95 3.940 ordinary, 0.020–.024 others (rare events; separate active buckets if needed). Real auto demo after 60 warm-up frames: 180 displayed frames, 441 ticks / 7.352739 s, ~59.98 ticks/s and 24.48 redraws/s, frame p95 56.944. Fixed GL Electric trade p95 step_view passes 82.935 / 42.506 ms: strong host variance; no guarantee of idle OS/thermal stability. Report all passes; repeat paired comparisons, no cherry-picking.

Headless & GL PASS, all 900 reference world and RGBA frames aggregate digests identical across modes (5 traces x 180; no claim GPU viewport byte parity across drivers). Contacts idle none, cross 3 hits, Bolt 1 hit, trade 2 hits, Vortex 1 miss. Local artifacts `test-2f824ee-20261129T192732103109Z` and `test-2f824ee-20261129T192848996784Z`; latter real viewport PNGs. Previous strict integrated gate `6a41df4`: 3530 replay + 628 Native/Scalar checks, 1440 exact PNGs, only frame-budget failure (34.196 ms local, 18.698 Linux). Budget remains 16.667 ms.

Focused smoke test: actual CharacterView.draw_pass, both fighters, behind/front, moving sockets, 792x420 density2, visible effect guard. 80 warm-up + 120 samples per series, 3 native timed series. Draw-pass p95 **25.052 / 8.536 / 11.187** ms (median 11.187, first outlier retained); Composer p95 20.425 / 6.712 / 8.864. Native reference p95 10.285 vs scalar ref 37.068 (reference digest runs not performance gate). Color/light and composited RGBA exact Native/Scalar SHA256 `dfeca2609411460195a1c26ef454ca3cd377defcd86b961468404570666c03f3`; 9858 particles, 11172 history samples, 1314 windows /120 frames; 480 successful native calls, 1214 groups, zero rejects. 4 calls/frame, logical color+light payload 2,661,120 bytes/frame (396*210*8*4), not a measurement of actual copied bytes. Artifact `test-2ed650b-20261129T193240281318Z`. Earlier offscreen fixture (6bdb826) was corrected; do not use its timing or hash.

## 3. Selected task — exact ordered shared smoke pass

**Goal:** reduce persistent two-fighter ambient smoke CPU time without sacrificing visual/state parity. Optimize the existing shared behind/front pass pipeline, not all of Aura or the engine.

Actual call chain:
```text
unified_010/view.gd::render
  → character_vfx/view.gd::draw_pass (349–368)
    → Runtime.draw (114–162), P1 then P2
      → Composer.render / _stream (189–229)
        → Batch.begin / _emit / finish / flush (136–165, 299–434)
          → PixelFXRaster::render_batch_many
    → CharacterView.composite (240–261)
```
Two independent Runtime instances have independent socket histories, enable flags and counters, and their own Renderer/Batch. Each Runtime.draw flushes at end. Measured four native calls per frame, two per ordered pass; 1214 groups/120 frames. Each native call transports full packed color+light buffers; actual detaches/time not measured. Renderer._stream evaluates per-live-particle hash/RNG, life, curves, speed, provider birth position, command bound and command append. Character composite creates full RGBA image from packed color, crops, nearest-resizes, blends; total smaller than Composer. Prior safe optimizations (position-only history sample, shallow read-only preset copies, skip zero glow and unused current origin, deferred groups) already present.

**Approach (not preordained implementation):** first split coarse timings/counts for stream evaluation vs bounds/recording vs native flush vs composite; no per-particle timer in benchmark. Test an explicit shared ordered Batch per behind/front pass (two fighters share only draw queue; keep separate history/seed/bindings). Flush before any direct write, clear, Painter switch, composite and end pass; no cross-body reorder. If gain insufficient, within same pipeline optimize proven stream command construction/bounds and native work (identity transform fastpath only with exact arithmetic, optional RNG reset/hash reuse, native command evaluation only if exact). Keep current public API or compatible optional path; no duplicate engine. Record actual calls, groups, rejects, live particles, samples, copied/allocated bytes only if instrumented. Shared pass may reduce calls 4→2 for this fixture; do not assume all custom presets have two calls when direct-write/limit barriers intervene.

**Allowed files:** `godot/lab/character_vfx/runtime.gd`, `view.gd`, `godot/addons/pixelfx/composer/renderer.gd`, `preset.gd` only if measured, `godot/addons/pixelfx/native/batch.gd`, `painter.gd`, `rng.gd` as needed, `native_cpp/extension.cpp` / `kernel.hpp` only with demonstrated hotpath, targeted tests/profiling. Expand only with concrete dependency evidence. No combat/world/profiles/simulation frequency, Character sidecar aesthetic changes, scene/renderer/resolution/density reductions, particle/window/lifetime changes, unsafe mutable Image/mesh reuse, or cache keyed only by tick/angle. Preserve fallback and ABI, exact signed-zero/float/vector rounding, RNG draws/order, light/alpha/clipping and bounds, rollback corrected samples, history clamping/eviction/discontinuity, per-fighter isolation. Keep existing limits and validation before modifying buffers.

### Why not the other two directions now (three worker audits)

- Body raster: actual raster wall p95 3.3–4.1 ms vs smoke 7.5–10 ms. C++ body validation tessellates SpatialLoft before raster emits it again; geometry parse/prepare once is real R&D but remaining benefit unknown. Do not re-optimize already fast make_parts or promote unsafe cached Image reuse.
- Full Aura final compositing: known full frame extraction/create_from_data and overlay passes, previous composite p95 1.185–2.513; potential exact native fused RGBA+light path later. Per-fighter Aura ordering matters. Do not migrate to GPU now: environment already shader-based; no measured GPU bottleneck, CPU alpha/light integer parity across GL drivers/readbacks not established. Main frame 1,330,560 logical RGBA bytes (~79.8 MB/s at 60) not measured bandwidth; GL timing not GPU timer. Original remains independently qualified.
- Sol does not implement new production optimizations in preparation. Review/merge after Astra is a separate task.

## 4. Reproduce and accept

From the prepared worktree, one command (sequential headless+GL; existing runner isolates user dir/locks and saves exact revision):
```powershell
python tools/astra_performance_001.py --rounds 2 --compare docs/performance/astra-001-baseline.json
```
For fast iteration, from MAIN AI root:
```powershell
.\workspace.cmd test astra-performance-001 astra_smoke_pass --output
.\workspace.cmd test astra-performance-001 creature_vfx --arg=--smoke-stream-probe
```
`astra_smoke_pass` compares visible native/scalar color/light/composited RGBA and particle counts; compare SHA/9858 particles to committed golden, not just to each other. If batch architecture changes adapt measurement to include new shared Batch, never hide calls/rejects. Keep golden fixture and full-frame hashes unchanged. The runner's --compare checks per-mode spec, contacts and aggregate world/RGBA digest, not a performance threshold. Timing report saved to artifacts/astra-perf-*/report.json. Rebuild with --original if C++ changed. In a clean checkout prepare pinned submodule, npm install, node tools/build_original_runtime.mjs, fixtures as cpp.yml; use Godot 4.4.1. Local import exit leak is not fixed here.

**Performance qualification:** collect fresh reference on this exact prepared source before change, 3 native smoke series (80+120), then candidate same inputs/host/toolchain. Target ≥20% reduction of median-of-three draw-pass p95; ≥10% improvement of CPU step+view p95 idle or ordinary on repeated paired full runs, no repeatable >5% p95/p99 regression in other cases. Record max and all passes; if host variance overlaps improvement, repeat one paired round and report uncertainty. Do not claim 60 FPS unless strict full budget passes. If target not met, save measured intermediate with blockers, no indefinite research.

**Correctness gate:**
- Smoke fast test exact golden `dfeca260...`, 9858 particles and ordered light+RGBA; native/scalar and zero rejects. Existing `creature_vfx` golden `f8f779...`. Add edge tests for shared pass mixed direct Lightning/clear/transform/fallback, invalid config limits, separate fighters, corrected same-tick/rewind/discontinuity/history eviction and ownership.
- `native_batch_validation` both backends; `native_effects`, `native_composition`, `native_lifecycle` if Batch/native touched. `character_vfx_compat` and `unified_character_vfx --graphical --output`; `creature_vfx_visual --graphical --output` for Composer. Verify real frame visually.
- Full one-command benchmark --compare (both modes, reference hashes exact). Full `unified_aura_028 --output`: all ten scenarios and actual replay/parity, strict existing 16.667 gate, compare 1440 PNG with original `test-6a41df4-20261129T184612104178Z`. No changes to gate or golden. Preserve full state hashes. Fresh-process simulation/rollback tests if gameplay interface touched (should not be). Exact cross-platform CI after Sol integration; Windows import issue separately documented.
- Deliver commit(s) on experiment branch only, summary, measured before/after, files, fallback/ownership/replay proof, unresolved limitations, artifact paths. No merge, no tag move, no unrelated optimization, no new workers using Astra quota unless authorized.

### Verified preparation checks

- Native batch validation: GDScript and C++ PASS, 94 malformed cases each (`test-23a4c29-20261129T193345067468Z`, `test-23a4c29-20261129T193349491183Z`).
- `creature_vfx` PASS, zero failures, golden `f8f7792811e020c5e06e308367ba0d71c576b903c28a98da6fcaac0df3217628` (`test-23a4c29-20261129T193353289245Z`).
- `character_vfx_compat` PASS, 481 frames (`test-23a4c29-20261129T193358527608Z`).
- Graphical `unified_character_vfx` PASS, five PNG SHA256 exact against `test-a3db885-20261129T175956766754Z` (`test-23a4c29-20261129T193419734908Z`).
- Repeat headless `--compare` PASS, all five reference state/RGBA digests and contacts equal (`astra-perf-23a4c29-20261129T193448300229Z/report.json`). Full headless + GL baseline previously passed at `2f824ee`; the subsequent commits only add tests and documentation.
- All evidence artifacts are local under MAIN AI/artifacts; baseline and smoke metrics are committed JSON. Full ten-scenario strict Aura gate is historical evidence for unchanged runtime, not rerun in this preparation. No new 60 FPS or GPU performance claim.

## 5. Copyable prompt for Astra

> Работай в уже подготовленном worktree `D:\PROGRAMS\MAIN AI\worktrees\astra-performance-001`, ветка `experiment/astra-performance-001`. Сверь HEAD с remote. Прочитай AGENTS.md, docs/CODEBASE_MAP_RU.md и **docs/ASTRA_PERFORMANCE_001_RU.md**; это полное техническое задание. Реализуй одну задачу — exact ordered two-fighter smoke pass optimization из раздела 3. Сначала воспроизведи baseline, затем локализуй измеренный bottleneck и реализуй ограниченное решение, сохраняющее точный RGBA/light, RNG, частицы, историю, rollback, порядок и fallback. Используй быстрый тест для итераций, перед передачей запусти критерии раздела 4. Не сканируй весь репозиторий, не переписывай боевую систему/весь рендерер, не снижай качество и не ослабляй тесты. Не мержи в каноническую ветку. Закончи конкретным проверенным коммитом и измерениями либо честным промежуточным результатом с диагностикой; Sol выполнит окончательную приёмку и интеграцию.
