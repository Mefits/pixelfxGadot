# Character VFX 0.01 — handoff

Статус: изолированный рабочий прототип, техническая проверка пройдена, не интегрирован в основные ветки. Цель 60 FPS пока не выполнена.

## Воспроизведение

- Worktree: `worktrees/character-vfx-contract`, ветка `local/character-vfx-contract`.
- Проверенный runtime: `240a1d85ad087a91b091b7f69e13676679b0f820`.
- Character Lab: чистый исходный checkpoint `6cf8c203d5bee5fbaa68a26c16377f71f961ef96`; текущие незакоммиченные изменения разработчика не переносились.
- Aura 0.03: `71eab0ee870cb19cc0d132ff436107609db22f8b`; исходная цепочка зависимостей сохранена в `cd849a4`. Новый боевой resolver не создан.
- Запуск из корня workspace: `workspace.cmd launch character-vfx-contract --scene lab/character_vfx/scene.tscn`. T — поворот/дуэль, 1–3 — тайминги, Q/W/E — дым, F — крылья, A — отображение кулака, R — reset, Space — пауза. Перед запуском проверить свободное окно Godot.
- Тест: `workspace.cmd test character-vfx-contract character_vfx_compat`.
- Артефакты: `artifacts/test-240a1d8-20261128T201208972463Z`. 466 PNG, metrics/result JSON, 8 проверенных GIF.
- Галерея: `visual-results/Character VFX Lab/0.01--240a1d8--test-240a1d8-20261128T201208972463Z`; manifest + 13 visual files. GIF: media/{turn,sharp_hit,balanced_hit,heavy_hit}/{1x,half}.gif.

## Граница интеграции

Character Lab владеет скелетом, решенной позой, пропорциями и телом. Передавать в Character VFX стабильный read-only snapshot решенной позы, базисы и геометрию, не менять обязательные кости и не расширять основной профиль. VFX sidecar, socket adapter, emitter history и wing mesh принадлежат отдельному модулю `godot/lab/character_vfx/`. Производные back/shoulder sockets не являются костями. Существующий Aura World сохраняет всю авторитетную геометрию попадания, freeze, урон и реакцию; presentation adapter только читает snapshot/events.

После готовности следующего чистого Character checkpoint согласовать формат снимка, материалы и передачу mesh с его разработчиком. Переносить изолированный adapter/runtime и тесты осознанно; не сливать эту ветку с рабочей Character веткой целиком и не импортировать автоматически зафиксированную цепочку Aura. Нет подтверждения согласования с другим агентом: данный handoff — документированная точка координации.

## Проверки и незакрытые риски

PASS: 4 legacy profiles, независимое отключение, depth ownership (2643 overlap pixels / 0 errors), 11 crop parity checks, все три исходных hit timings, block/miss, exact same-input rollback (51 selected frames), read-only gameplay parity. Windows native DLL Aura baseline проверена по SHA256; новой сборки native/CI не было.

CPU capture p95: turn 40.949 ms; sharp 40.687, balanced 35.956, heavy 38.467 ms. Это выше бюджета 16.67 ms; не считать готовой production интеграцией. Для balanced отдельно bridge 12.068, body+wings 12.871, smoke/composite 13.812, fist 3.030 ms (перцентили не суммировать). Следующий шаг: профилирование на чистом окне, оптимизация presentation pipeline, двух оснащенных персонажей, GPU/GUI timing. Дым композится front/behind, не является объемным depth-tested fog; крылья имеют общий с телом Z-buffer. Боевой адаптер пока проверен на unit anatomy. Художественная приемка, настоящий сетевой rollback и перенос на новый Character Lab checkpoint остаются открыты.
