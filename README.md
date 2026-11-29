# PixelFX Godot Toolkit — v0.2 development

Godot 4 toolkit using [original PixelFX](https://github.com/patch-gg/pixelfx), pinned in a Git submodule. No substitute rendering algorithms in the offline path.

## Запуск
1. Clone with submodules (or run setup after downloading a ZIP).
2. Install Node.js 18+, Git, Godot 4.
3. Run setup_windows.bat or npm run bootstrap. Seven original effects are exported.
4. Import godot/project.godot and run. Click to cast; Space spawns 32 simultaneous instances; B toggles background, M mirrors, C clears.
5. For any other effect: node tools/export.mjs lightning/ball-lightning --seed 3 --fps 30

Color and additive light are stored separately in paged atlases. The exported clip has a pivot, timebase, loop, original commit and hashes. The offline player does not run JS at play time. Actor-dependent effects may paint the stock actor; these are not dynamic custom-character effects. Native and original-runtime paths are described separately below. The lab loads selected effects on selection; production code should preload required clips during loading.

Use AGENTS.md and SKILL.md when passing the toolkit to AI. Read CATALOG.md and docs/ROADMAP.md. Code implementation is not proof of visual or performance parity; see docs/STATUS.md.

Original PixelFX: MIT, Patch and Hugo Duprez. See LICENSE-PixelFX.txt.

## Переносимый архив
На странице Actions открой успешный запуск и скачай артефакт **PixelFX-Godot-Toolkit**. В отличие от обычного GitHub ZIP, он содержит все оригинальные исходники эффектов, инструменты, семь подготовленных клипов и Godot-проект. Для готовых клипов достаточно Godot; для экспорта новых — Node.js 18+, без интернета. Контрольные суммы исходников проверяются перед экспортом. Галерейные медиа и история Git не входят в архив. 

## Native authored effects (experimental)
Native Runtime/Painter now includes Ball Lightning, Chain Lightning, Electrified, Sword Slash, Blunt Hit, Arcane Beam, Critical Hit, Frost Nova and Small Explosion. Big Explosion is being accepted against its full 217-frame Original fixture. Six effects have cross-platform Original fixtures; same-engine GDScript/C++ parity is strict. See [Native coverage and ABI](docs/NATIVE.md), [status and CI evidence](docs/STATUS.md), and [Composer integration](docs/INTEGRATION.md). This is not yet a full-combat, many-instance or target-hardware performance claim.

## Embed offline effects in a game
Use addons/pixelfx/clip_bank.gd to prepare required manifests before combat and addons/pixelfx/pool.gd for fixed-capacity reuse. Call pool.play(bank.get_clip(id), position, facing, pixel_scale). No disk loading is performed by play(). Prewarm on the actual target GPU if first-use stalls occur.

## Проверенная сборка (29 ноября 2026)
[Полный Windows/Linux архив — checkpoint 5af3221](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874/artifacts/15296111577) · [Результаты CI](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874) · [Статус и ограничения](docs/STATUS.md) · [Интеграция](docs/INTEGRATION.md).
Этот checkpoint проходит C++ сборку на Linux/Windows, строгую GDScript/C++ parity и 14 Original fixtures для шести авторских эффектов. Big Explosion и новый organic-lobe kernel находятся в следующем цикле приёмки; не считать лабораторию готовым высокопроизводительным VFX-движком до завершения этих проверок.

## Optional C++ accelerator (development)
Build instructions: [native_cpp/README.md](native_cpp/README.md). The live lightning lab automatically selects the extension if installed; press A to switch to GDScript and compare. The existing package still works without compiled binaries. Cross-platform build, strict parity and timing are tracked by the Optional C++ raster workflow; Linux and Windows verification passed; see the measured results in docs/STATUS.md.

### Downloads and installation (Godot 4.4.1, x86-64)
1. [Portable toolkit](https://github.com/Mefits/pixelfxGadot/actions/runs/45385382460/artifacts/14916235866).
2. [Windows accelerator](https://github.com/Mefits/pixelfxGadot/actions/runs/45385289890/artifacts/14916126309) or [Linux accelerator](https://github.com/Mefits/pixelfxGadot/actions/runs/45385289890/artifacts/14916185762).
3. Extract the toolkit; close Godot. Copy the accelerator archive contents (pixelfx.gdextension and bin/ with the corresponding DLL/SO) into godot/addons/pixelfx/. Open godot/project.godot, run, press L for the native lab, hold LMB, A toggles backend. HUD reports C++ or GDScript. To remove the extension, close Godot and remove the descriptor and bin/; GDScript remains usable. No compiler needed when using tested binary. GitHub login may be required for artifacts; artifacts expire according to repository settings.

## Единый архив (рекомендуемый)
[Unified toolkit package — последние сборки](https://github.com/Mefits/pixelfxGadot/actions/workflows/package.yml). Артефакт **PixelFX-Godot-Toolkit-Complete** содержит готовые Windows DLL и Linux SO, дескриптор расширения, исходники, семь клипов и лабораторию. Распакуй и открой godot/project.godot в Godot 4.4.1 (x86-64). Ручное копирование DLL не требуется. C++ включается автоматически в live lab. Для неподдерживаемых платформ удалите дескриптор pixelfx.gdextension, чтобы использовать GDScript. Отдельные архивы выше оставлены для разработчиков.

## Unified packages
Latest verified complete package: [PixelFX-Godot-Toolkit-Complete — checkpoint 5af3221](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874/artifacts/15296111577). It includes the Windows/Linux native binaries and passed a packaged-project retest. The next package, which includes the Big Explosion acceptance work, is pending its current CI rerun. See [latest workflow runs](https://github.com/Mefits/pixelfxGadot/actions/workflows/cpp.yml).

## Original workshop (development)
K in the main lab opens Rift Collapse, a new composition using the toolkit (not an upstream effect). 1/2/3 select three art directions; pause/scrub/replay, change seed and backend. See [custom effect authoring](docs/CUSTOM_EFFECTS.md). CI tests replay and backend parity; artistic review pending.

## Перенос оригинала: три режима
- Готовые двухслойные клипы — дешёвое воспроизведение.
- Нативные модули — Painter, Particles, Bits, Lights, deterministic RNG, shared Batch/Composer, crystal и organic-lobe primitives, маски и проверенные авторские порты Sword Slash, Blunt Hit, Arcane Beam, Critical Hit, Frost Nova, Small Explosion плюс базовые Lightning эффекты. Big Explosion проходит acceptance.
- Встроенный оригинальный JS — полный каталог и оригинальная хореография без Node.js в игре. Новый режим J; H — Chain Lightning, E — Electrified, O — Ball Lightning. Сборка оригинального режима проверяется отдельно.

[Описание и API оригинального рантайма](docs/ORIGINAL_RUNTIME.md) · [Последняя проверенная сборка с полным Painter](https://github.com/Mefits/pixelfxGadot/actions/runs/45393190916/artifacts/14919084321) · [CI оригинального рантайма](https://github.com/Mefits/pixelfxGadot/actions/runs/45394956913).

## Complete verified toolkit
[Windows/Linux complete archive — 5af3221](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874/artifacts/15296111577) · [passing build and package test](https://github.com/Mefits/pixelfxGadot/actions/runs/46225150874). Original catalog smoke and native representative ports are separate coverage claims; not all 244 original effects are native rewrites. Includes native C++ libraries and original JS bundle. Read PORTABLE.md and the latest docs/STATUS.md for actual acceptance criteria and performance limits. For use by another AI, provide the whole archive and SKILL.md.
