# PROJECT N LAB — Unified Engine

`pixelfxGadot` is the single production platform for Project N's character, motion, combat, VFX and environment R&D. It is one Godot project with one main runtime and six functional modules — not a collection of independent engines.

**Integration candidate:** `integration/unified-native-pixelfx` (Unified `5b83fb5` + Native `40a767c`)

**Current source snapshot and verified CI:** see [the architecture status](docs/PROJECT_N_LAB_ARCHITECTURE_RU.md)

**Godot:** 4.4.1

**Original PixelFX:** pinned submodule `5294518ce7c72e48b6100a744596e0acf57f2826`

> This is an active integration branch, not a qualified 60 FPS release. The latest measured presentation p95 is above the 16.67 ms budget. Project-N has not yet imported this branch.

## Product modules

1. **Character** — geometry, proportions, appearance, rig and pose authoring.
2. **Motion & Choreography** — locomotion, authored clips, procedural transitions, IK and spatial support.
3. **Combat** — one authoritative two-fighter simulation, attacks, guards, hit reactions, snapshots and replay.
4. **VFX & Aura** — Character VFX, Aura, Native PixelFX, Composer and the Original PixelFX runtime.
5. **Environment** — Cosmic Ruins, background, lighting and combat-responsive stage effects.
6. **QA & Preview** — the real Unified Combat scene inside a 960×540 SubViewport, replay/restore probes and PNG capture.

The launcher is `godot/lab/main.gd`. The production combat scene is `godot/lab/unified_010/scene.tscn`; QA embeds this same scene and does not implement an alternate combat renderer.

## Start

1. Clone this repository with submodules: `git clone --recurse-submodules https://github.com/Mefits/pixelfxGadot.git`.
2. Open `godot/project.godot` in Godot 4.4.1.
3. Run the project to open the LAB launcher.
4. Open **QA & Preview** to inspect the integrated two-fighter runtime, pause/step/reset, replay/restore and capture.

For repository checks use the existing `workspace.cmd` workflows. First import Godot resources when setting up a fresh checkout. The known integration test is:

```powershell
.\workspace.cmd test unified-010 unified_character_vfx --output
```

Aura/Unified and native C++ verification run through the existing GitHub Actions workflows:

- [Aura & Unified vertical slice](https://github.com/Mefits/pixelfxGadot/actions/workflows/aura-study-003.yml)
- [Optional C++ raster](https://github.com/Mefits/pixelfxGadot/actions/workflows/cpp.yml)

Use actual Godot captures for visual review. A passing script test is not, by itself, artistic acceptance or proof of 60 FPS.

## Architecture and source of truth

Read [PROJECT N LAB architecture](docs/PROJECT_N_LAB_ARCHITECTURE_RU.md) first. It maps the actual world inheritance chain, Character/Motion/VFX adapters, Environment and QA integration, CI state, performance measurements, legacy lab status and the Project-N consumer gate.

Key constraints:

- `godot/lab/unified_010/scene.gd` instantiates the existing `unified_motion/spatial_world.gd` chain. Do not create another combat resolver or rewrite the user's accepted Combat changes.
- Combat state, contacts, snapshot/restore and rollback are authoritative. Rendering, Aura, particles, smear frames and lighting must not mutate simulation.
- Character VFX consumes actual `w.casts` geometry and resolved events; it must not synthesize a second attack model from strike markers.
- Character Lab profile/rig unification and generic choreography clip coverage are still incomplete. Consult the architecture document before treating either as production-ready.
- Project-N is a separate game consumer. Its current 120 Hz loop is not interchangeable with LAB's 60 Hz simulation. Do not import this working branch directly into the game.

## PixelFX paths

The Native registry exposes seven authored effects through the existing LAB launcher (additional tools → D / Native PixelFX). The preview uses the shared Native Composer, Runtime and Painter with selectable effects, optional C++ backend, replay, mirror and background controls. The original runtime and the existing VFX Workshop remain independent callers of the shared raster technology. See [Native API](docs/NATIVE.md) for source coverage; standalone Native verification does not automatically qualify the combined LAB.

Original PixelFX remains upstream source code in `original/pixelfx` at the pinned submodule revision. Its host adapter is `tools/original_api.mjs` + `native_cpp/original.hpp` + `godot/addons/pixelfx/original_runtime.gd`. Native PixelFX and Composer live under `godot/addons/pixelfx/` and `native_cpp/`.

Original JS runtime and Native C++ acceleration are separate execution paths. Do not claim that the full Original catalog has been ported to or accelerated by C++. New ports must preserve source RNG, ordering, timing, masks and actor authority, with pixel-parity tests.

## Performance and readiness

The 60 FPS presentation budget is 16.67 ms. Commit `8df2541` passes remote Aura/Unified, C++ Windows/Linux and complete-package validation. The current local follow-up enables the exact-parity-tested C++ primitive accelerator in StageFX when supported; its local Original active p95 is 5.792 ms (draw 2.180 ms), while the full local frame profile remains noisy and above budget. Fresh remote CI for this acceleration follow-up is pending. The `8df2541` remote 120-frame combined p95 baseline is 18.735 ms (20.337 ms with active Original); this is not yet a 60 FPS-qualified release. See the architecture document for the full breakdown and artifact provenance.

Do not remove visual quality, effects or Character detail as a first-line optimization. Measure simulation, Character bridge, raster, Composer/history sampling, Original runtime, Environment and rollback separately. Keep p95/p99/max and exact commit provenance.

## Development rules

- One LAB repository, one Godot project, one production Combat runtime.
- Reuse existing implementations; do not create another lab, engine, skeleton or duplicate effect system.
- Keep Original PixelFX submodule history and pointer intact unless a separately reviewed change is required.
- Preserve branches, worktrees, ignored/untracked resources, captures and generated `.uid` sidecars. Never mass-clean the workspace.
- Push only to the existing integration branch when remote CI is required. No force push or merge to `main` without the owner's explicit decision.
- Keep the architecture document and `AGENTS.md` current; do not create another stack of competing plans.

Useful references: [Original Runtime](docs/ORIGINAL_RUNTIME.md) · [Native API](docs/NATIVE.md) · [Integration](docs/INTEGRATION.md) · [Status](docs/STATUS.md) · [Knowledge index](docs/knowledge/INDEX.md).
