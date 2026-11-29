# Astra VFX — диагностика A–D (2026-11-29)

**Решение:** прежнее задание Exact Ordered Two-Fighter Smoke Pipeline приостановлено до решения владельца. Не запускать Astra по старому handoff. Это диагностика, не авторизация новой реализации и не приёмка художественного эффекта C.

## Воспроизводимость

Runtime base `9416477cdeec5fa460d4ed9dddc521daf7d9112d` (Foundation runtime 6a41df4). Тесты выполнены на `01b2553f127968f20925436d90a0947f759c923d` с новыми незакоммиченными тестовыми файлами, сохранёнными без изменения после прогона. Godot 4.4.1, Win11, Core Ultra 9 285H, Intel Arc 140T, GL Compatibility; среда/DLL/Original как в [старом baseline](ASTRA_PERFORMANCE_001_RU.md). Последовательные прогоны; хост имеет существенную вариативность. Три воркера: C preset, D harness, causal audit.

Из корня worktree:
```powershell
cmd.exe /d /c ..\..\workspace.cmd test astra-performance-001 astra_abcd_scene --output --arg=A,B
cmd.exe /d /c ..\..\workspace.cmd test astra-performance-001 astra_abcd_d --arg=--samples=24
cmd.exe /d /c ..\..\workspace.cmd test astra-performance-001 astra_abcd_scene --output --arg=C,B,A,C
cmd.exe /d /c ..\..\workspace.cmd test astra-performance-001 astra_abcd_scene --graphical --output --arg=A,B,C
```

- A: production profile. B: оба smoke flags false, крылья, Aura, атаки и окружение неизменны; record/history setup остаётся, удаляется draw/composite. C: валидированный Profile, та же attachment array, две плечевые bindings вместо трёх, короткоживущие cyan/white motes, follow=true, без glow. Внутренний тип всё ещё smoke; не равная художественная сложность. C2 tendril отдельно в локальном artifacts, не запускался и не проходит Character contract.
- A/B/C: реальная Unified scene 792×420, 180 warmup/reference +180 measured/case; 18 headless case runs (3240 measured) и 6 graphical (1080 measured). Idle/ordinary/electric_trade, фиксированные команды. Hash/PNG вне timed loop. Все 24 runs PASS; один reference World hash и final World на сценарий, один RGBA hash на variant+case во всех режимах/повторах; три cross hits и два electric breakthrough hits одинаковы. A/C 180 visible frames, 720 native ambient calls; B 0; 0 rejects. Просмотрены реальные PNG ordinary tick36: A облака над головой, B без облаков, C мелкие голубые частицы, крылья и позы сохранены.
- D: реальные Composer, Painter, Batch и production blend/light helpers; 7 families × 1/2/4/8 instances × (24 measured+3 warmup), 756 exact native/scalar comparisons, 0 failures/rejects. Alternating backend order. Native deferred eval/record, scalar eval+raster; общая композиция включает light path даже zero glow, не идентична Character ambient. Один native flush для всех групп, не четыре как в A/C. 24 samples: p95 near max; не production certification.

Raw metrics: [AB](performance/astra-abcd-ab.json), [CBAC](performance/astra-abcd-cbac.json), [GL](performance/astra-abcd-gl.json), [D JSONL](performance/astra-abcd-d.jsonl). Local artifacts relative to MAIN AI: test-01b2553-20261129T195313932194Z, test-01b2553-20261129T195536053775Z, test-01b2553-20261129T195739423890Z, test-01b2553-20261129T195436297237Z (D). Full logs/captures there. Test SHA256: scene 65c26c867a5f44e71296fa201d0e7ba72357638fca6eb4c7ec84cc498971c61b; C 2511307f6e44771e1301348c3f27d45010dd78481160ddfb3758ae84f9e0ae2c; D fc99b1def9e0f01fe31337fe3fab6305f9e868b491b2d7b51660ed539afb0fa8.

## A/B/C results

Все времена мс. Headless — среднее двух per-run percentiles, не pooled percentile. step_view = world.step + view.render, не full frame interval.

| Case | A p50/p95 | B p50/p95 | C p50/p95 | A/B/C ambient p95 |
|---|---:|---:|---:|---:|
| idle | 17.55/25.11 | 12.67/17.61 | 13.99/20.23 | 9.22/.38/4.84 |
| ordinary | 18.39/26.20 | 10.09/14.28 | 13.12/19.53 | 9.67/.31/4.65 |
| electric_trade | 20.65/40.72 | 12.92/30.86 | 19.39/37.04 | 10.09/.33/5.73 |

A→C p95 particles 86→38, windows 12→6, history_samples 98→18; native calls/frame unchanged 4→4. Ordinary Composer inclusive median A 5.41/5.07 vs C 2.14/2.31 (two runs), ambient composite .503/.473 vs .210/.234. Composer time includes native flush and is not pure generation. character_native_raster metric includes non-ambient work (nonzero in B), do not subtract it as ambient-specific cost.

Graphical single pass each (A/B/C; vsync off):

| Case/metric | A | B | C |
|---|---:|---:|---:|
| ordinary step_view p50/p95 | 18.56/24.68 | 14.76/20.75 | 19.73/26.48 |
| ordinary ambient p95 | 8.57 | .37 | 6.61 |
| ordinary CPU step+redraw p95 | 27.52 | 23.74 | 29.55 |
| ordinary stage_present p95 | 3.65 | 4.16 | 4.82 |
| ordinary frame interval p95 | 35.23 | 179.88 | 109.83 |
| trade step_view p50/p95 | 24.38/41.75 | 19.30/37.12 | 17.61/29.33 |
| trade ambient p95 | 10.49 | .37 | 4.22 |
| trade CPU step+redraw p95 | 43.67 | 38.98 | 30.61 |
| trade stage_present p95 | .335 | .339 | .233 |
| trade frame interval p95 | 50.25 | 65.72 | 35.35 |

GL includes scheduling/upload and real StageFX, not GPU completion timer. Strong outliers (C trade max step 561.981 ms); do not rank overall performance from single GL pass. Ambient C cheaper in both GL cases, but total ordinary p95 worse than A. Neither GL nor heavy B qualifies 60 FPS. Prior strict Aura gate remains failed; not rerun here.

## D — matched particle workloads and other families

Native medians at N=8, ms (total p95 in last column):

| Family | Particles | eval/record | flush | composite | total p95 |
|---|---:|---:|---:|---:|---:|
| smoke_zero | 128 | 4.591 | .216 | 4.869 | 11.182 |
| sparks_zero | 128 | 4.702 | .164 | 4.664 | 12.895 |
| smoke_glow | 128 | 5.016 | .295 | 4.845 | 14.673 |
| sparks_glow | 128 | 4.755 | .238 | 4.106 | 12.893 |
| trail | 0 | 1.294 | .217 | 3.877 | 8.265 |
| tendril | 0 | 3.011 | .392 | 6.057 | 11.977 |
| beam | 0 | 1.533 | .313 | 6.253 | 12.824 |

Zero smoke eval N=1/2/4/8: .551/1.101/2.278/4.591; sparks .674/1.150/2.879/4.702. Shared particle evaluator scales with count, changing disc→line alone not enough. Geometry workloads have different segment counts, not equal-quality comparisons. Do not add p95 or treat per-stage medians as exact sum.

## Cause and recommendation

1. Legacy authoring cost is proven: long particle life, overlapping windows, historical position samples. Native already active; C improvement without reducing four calls. Remove/rework old art when accepted, preserve original as exact regression fixture. B still expensive during abilities, not sole cause.
2. Character integration is outdated: `godot/lab/character_vfx/profile.gd` problem() restricts ambient to stream smoke, origin, no glow/collision; scaled() assumes emitter.radius. Composer supports 15 types. `runtime.gd` record/draw builds history and windows, samples births, draws each actor separately. `view.gd` behind/front composites color only and maps anchor provider to single socket. Sol candidate: general validated contract, type-specific scaling, anchor semantics, color/light composition, deterministic history and authoring budgets. Do not bypass validator or implicitly enable unsupported types.
3. General cost proven by D: GDScript eval/record and common composition dominate final batched native raster flush in this fixture. `composer/renderer.gd::_stream` evaluates births/RNG/curves/speed integrals/provider, `native/batch.gd` records commands, `native_cpp/extension.cpp::render_batch_many` rasterizes prepared commands. New native primitives do not automatically replace all Composer paths. Exact RNG/curve/allocation subcosts not isolated; four real flushes may still matter, logical payload is not measured bandwidth. No demonstrated GPU bottleneck.
4. Recommend one bounded Astra task: universal deterministic stream evaluation/command construction optimization, with instrumented subphase baseline, exact immutable compiled/prepared birth data or packed native generator only if measured, preserve RNG/curves/history/ordering/collision/glow/fallback/rollback semantics. Compare A/B/C and D, exact RGBA/light plus World/replay, existing malformed validation and strict Aura gate; require repeatable improvement across particle types, not smoke-only. Do not trade image correctness or degrade quality. Composition deserves separate real-path measurement/task, not an unrelated rewrite. This is a proposed direction, not an approved implementation prompt. No Astra launch.

No production runtime changes, canonical branch/tag unchanged. Diagnostic sources/raw metrics only. No new full CI or strict gate run for this documentation/test-only checkpoint. Windows import exit issue remains known.
