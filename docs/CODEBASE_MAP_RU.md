# PROJECT N LAB — карта кода для агента

PFX Next (эксперимент) — Composer `energy_surface.gd`, `folded_ribbon.gd` и `local_refraction.gdshader`, каталог `preset.gd::surface_demo`, привязка `character_vfx/profile.gd::surface_profile`. [Авторинг, проверки и материалы](VFX_WORKSHOP.md).

Проверено по `6a41df4` (tag `lab-1.0-unified-foundation`, 29.11.2026). Рабочая ветка: `integration/aura-028-unified`. Один runtime, не несколько движков. Карта — маршрутизатор, не полный каталог файлов; перед изменениями сверять HEAD и реальные callers.

## 0. Быстрый вход

- Прочитать корневой [AGENTS.md](../AGENTS.md), эту карту и только нужные разделы [архитектуры](PROJECT_N_LAB_ARCHITECTURE_RU.md) / [N-KB](knowledge/INDEX.md). Правила OG-04/05/12 из AGENTS обязательны по назначению.
- Все пути ниже: `L=godot/lab/`, `P=godot/addons/pixelfx/`, `C=native_cpp/`, `T=godot/tests/`. `res://` соответствует `godot/`. Короткие имена файлов после полного пути в таблице относятся к тому же каталогу до следующего полного пути.
- Начать с `git status --short --branch`, `git rev-parse HEAD`; искать по конкретному символу и каталогу через `git grep -n`, раскрывать только затронутые вызовы. Не читать всю историю, все тесты или все исторические ветки для локальной задачи.
- Главная сцена: `godot/project.godot` → `L/main.tscn` / `L/main.gd` (launcher). Боевой вход: `L/unified_010/scene.tscn`; Aura + Ability: `L/unified_010/ability_entry.tscn` (тот же runtime). Project-N — отдельный consumer.

## 1. Маршруты по задаче

Сначала открыть указанные входные файлы; расширять область по фактическим зависимостям. В колонке QA — имена скриптов в `T/` без расширения, а не обещание текущего PASS.

| Задача | Начальные исходники и контракты | QA |
|---|---|---|
| Интеграция / камера / полный кадр | `L/unified_010/scene.gd`, `view.gd`, `stage_fx.gd` в том же каталоге | `unified_010`, `unified_character_vfx`, `unified_aura_028`, `unified_performance` |
| Боевые правила, hit/block/trade, команды | `L/unified_motion/spatial_world.gd` → цепочка ниже; `L/combat_study_009/world.gd`, `bot.gd`; `L/combat_study_006/control.gd` | `combat_study_009`, `unified_combat_feel`, `unified_process_replay`, `unified_changed_process_replay` |
| Способности, hitbox, фазы | `L/ability_study_001/profiles.gd` (DATA, compile_clip, phase_ticks, signature); resolver `L/combat_study_009/world.gd` | `unified_aura_028`, `combat_study_009` |
| Locomotion / FK / IK / authored clips | `L/unified_motion/workshop_world.gd`, `spatial_world.gd`, `spatial_workshop_bridge.gd`; `L/walk_control.gd`, `jump_control.gd`, `hybrid091/`, `spatial_lab/` | `unified_motion`, `workshop_snapshot`, `unified_spatial_world`, `hybrid_091` |
| Хореография / редактор | `L/authoring/editor.gd`, `asset.gd`, `choreography/`; `L/unified_motion/choreography_clip.gd`, `workshop_attack_clip.gd` | `unified_authoring`, `unified_choreography_clip`, `workshop_full_authoring` |
| Реакции / падения | `L/unified_motion/knockdown_world.gd`, `knockdown_pose.gd`; `L/impact_landing_095.gd`, presenter ниже | `unified_knockdown`, `unified_aura_028` |
| Персонаж / модель / raster | `L/character_lab/studio.gd`, `profile.gd`, `body.gd`, `appearance.gd`; `L/spatial_lab/spatial_body.gd`; `C/body_extension.hpp`, `body_raster.hpp` | `character_lab_001`, `character_qualification`, `spatial_raster_002` |
| Character VFX / сокеты / ambient v1/v2 / крылья | `L/character_vfx/view.gd`, `bridge.gd`, `runtime.gd`, `sockets.gd`, `wings.gd`, `profile.gd`; `profiles/modern_demo_fx.json` | `character_vfx_modern`, `character_vfx_profile_switch`, `character_vfx_compat`, `unified_character_vfx`, `creature_vfx` |
| Aura / Ability presentation | `L/aura_study_003/presentation.gd`, `hand.gd`, `fist_geometry.gd`; `L/unified_010/view.gd`; `C/aura_extension.hpp`, `aura_kernel.hpp` | `aura_study_003`, `unified_aura_028` |
| VFX Workshop / Composer | `L/vfx_workshop.gd`, `vfx_stage.gd`; `P/composer/preset.gd`, `renderer.gd`, `fields.gd`, `organic.gd`; `godot/addons/creature/vfx_bindings.gd` | `creature_vfx`, `creature_vfx_visual` (GL) |
| Native PixelFX / C++ | `P/native/runtime.gd`, `registry.gd`, `batch.gd`, `painter.gd`, `surface.gd`, `image_composite.gd`; `P/effects/`; `C/extension.cpp`, `kernel.hpp` | `native_batch_validation`, `native_effects`, `native_composition`, `native_lifecycle`, `native_benchmark` |
| Original PixelFX | `P/original_runtime.gd`, `C/original.hpp`, `original_painter.hpp`; pinned `original/pixelfx` | `original`, `original_accel`, `native_effects` |
| Environment / свет | `L/environment/cosmic_ruins.gd`, `combat_lighting.gd`, shaders; `L/unified_010/stage_fx.gd` | `environment_preview`, `environment_lighting_preview`, `unified_character_vfx` |
| Launcher / QA UI | `L/main.gd` (SECTIONS), `library_view.gd`, `catalog_preview.gd`; `L/qa_preview/scene.gd` (встраивает реальную Combat scene) | `creature_launcher` (GL), `unified_ui` |

Уточняющие документы по необходимости: [Character VFX](CHARACTER_VFX_ARCHITECTURE_RU.md), [Aura integration](AURA_028_UNIFIED_INTEGRATION_RU.md), [Native](NATIVE.md), [Original](ORIGINAL_RUNTIME.md), [Motion authoring](MOTION_AUTHORING_RU.md), [Environment](ENVIRONMENT_LAB.md).

## 2. Реальные зависимости (не обходить все ветки)

**State, наследование от дочернего к базовому** (все пути относительно L):
```text
unified_010/scene.gd → unified_motion/spatial_world.gd
  extends workshop_world.gd
  extends unified_010/world.gd
  extends unified_motion/knockdown_world.gd
  extends authored_world.gd
  extends unified_motion/world.gd
  extends combat_study_009/world.gd → 008 → … → 001
```
`step(left,right)`, `save()`, `restore(bytes)` — состояние/команды. Не вводить второй resolver. Профили способностей общие. Сохранять 60 Hz и существующие контракты snapshot/rollback; 120 Hz игры Project-N — отдельная задача.

**Presentation** (стрелки — вызовы/потребление, не наследование):
```text
World poses, contacts, ability entities
  → unified_010/view.gd::render(world)
    → character_vfx/view.gd::begin_world / fighter_raster / draw_pass
      → bridge + CharacterBody + SpatialFK/SpatialBody → PixelFXBodyRaster
      → runtime::record / sample_position → Composer
    → aura_study_003/presentation.gd::update / render_vfx
      → preset + renderer::render → Batch/Painter → native C++
  → unified_010/stage_fx.gd → Environment + Original runtime
```
`view.save_presentation()/restore_presentation()` и presenter `save()/restore()` — отдельный от World снимок. Presentation не меняет gameplay state. Character VFX history не полностью сериализуется: same-instance replay не доказывает fresh-process presentation rollback. Сохранять order/transform/flush barriers, ownership Image/mesh и rollback-safe cache; native SpatialLoft включён только на пути Character VFX.

## 3. Быстрая проверка и границы оптимизации

В общей Windows-среде из корня MAIN AI:
```powershell
.\workspace.cmd doctor
.\workspace.cmd test unified-native-pixelfx unified_aura_028 --output
.\workspace.cmd test unified-native-pixelfx unified_character_vfx --graphical --output
.\workspace.cmd test unified-native-pixelfx creature_vfx_visual --graphical --output
.\workspace.cmd test unified-native-pixelfx spatial_raster_002 --output
```
В отдельном checkout: Godot 4.4.1, submodule original; подготовку fixtures и native build брать из CI (build.py --original), а не из старых прототипов. Скрипты T запускаются через `godot --headless --path godot --script res://tests/<name>.gd` (для capture/output и C++ аргументы конкретного теста см. в CI; GL-тесты без headless).

CI: [core-fast](../.github/workflows/core-fast.yml), [cpp](../.github/workflows/cpp.yml), [Aura/vertical slice](../.github/workflows/aura-study-003.yml), [Unified Aura](../.github/workflows/unified-aura-028.yml). Не запускать все 89 исторических workflows; выбрать релевантные и проверять exact SHA. Не объявлять PASS по одному лишь запуску.

При оптимизации full-frame начать с `L/unified_010/view.gd` → `L/character_vfx/view.gd` → `L/character_vfx/runtime.gd` / `P/composer/renderer.gd` → `P/native/image_composite.gd`, а затем раскрывать выявленный hotpath. Baseline foundation: worst p95 34.196 ms (локально), 18.698 ms (Linux CI), цель ≤16.667 ms; 3530 replay comparisons и 628 native/scalar checks, 1440 контрольных PNG совпали. Это исторические метрики тега, не текущий benchmark. Windows C++ CI import был красным; уточнять по SHA. Нельзя упрощать эффекты, понижать разрешение или менять боевую семантику ради результата. Сравнивать p95/p99/max simulation и render отдельно, проверять parity.

## 4. Что не читать/переписывать без основания

- `main`, старые `experiment/*`, архивы Astra, standalone demo scenes, `portable_example/` — не исходная ветка новой работы. Но старые **имена файлов** не делают библиотеку мёртвой (см. chain выше).
- `L/ability_study_001/world.gd` и отдельные Aura scenes — стенды, не авторитетный Unified resolver. `motionphysics_099d` — изолированный Box2D studio, не боевая физика по умолчанию.
- `original/pixelfx` — pinned upstream, не читать целиком при работе с отдельным эффектом. Для Original соблюдать специальный SKILL из AGENTS. Не менять pointer.
- `.godot/`, `node_modules/`, godot-cpp build trees, PNG/GIF, generated fixtures и artifacts — не индексировать массово. Не удалять. Чтение конкретного артефакта допустимо для доказательства.
- Не переносить старые dirty optimizations: mutable Image/mesh reuse и window cache требуют отдельного ownership/replay proof. Не начинать новые исследовательские циклы для ограниченной задачи.

## 5. Шаблон задания Astra (узкая область)

```text
Base: integration/aura-028-unified @ <exact SHA>; AGENTS + эта карта.
Goal: <одна измеримая проблема / желаемый результат>.
Read first: <3–8 точек входа из таблицы>, <релевантный контракт>.
Evidence: <baseline, команда, artifact, hotspot>.
Allowed changes: <модуль>; расширять scope только при доказанной зависимости.
Keep: gameplay semantics, snapshot/replay, visual parity, other modules.
Acceptance: <targeted tests + integration gate + comparison>.
Deliver: patch/commit, files changed, measurements, failures, artifact IDs.
Stop: не сканировать все ветки и не начинать несвязанные оптимизации.
```

При изменении runtime маршрута обновлять соответствующую строку и цепочку в этой карте в том же коммите. Не дублировать историю разработки в навигаторе.
