# PROJECT N LAB — рабочие правила

**Текущая изолированная задача:** в ветке `experiment/astra-performance-001` сохранена [диагностика A–D](docs/ASTRA_VFX_DIAGNOSIS_ABCD_RU.md). [Прежнее задание Astra Performance 001](docs/ASTRA_PERFORMANCE_001_RU.md) приостановлено до отдельного решения владельца; не начинать реализацию автоматически. Изменения и коммиты публиковать только в этой экспериментальной ветке; каноническую ветку, `main` и тег Foundation не менять. Приёмка и интеграция — отдельный этап Sol.

Каноническая основа дальнейшей разработки PROJECT N LAB 1.0 — Unified Foundation: `integration/aura-028-unified`, worktree `unified-native-pixelfx`, исходный checkpoint `f1a2b80`. Native PixelFX и Aura/Ability 0.28 объединены. Предыдущая ветка `integration/unified-native-pixelfx` и её коммиты остаются неизменными. Foundation — технологическая база, не заявление о production release или 60 FPS. Публиковать только новую отдельную ветку для проверок и приёмки. `main`, `local/project-n-lab` и репозиторий Project-N не изменять. Результаты сверять с точным SHA кандидата.

## Текущее направление владельца (2026-11-29)

`pixelfxGadot` является единственной производственной платформой PROJECT N LAB. `Project-N` остаётся отдельной игрой и потребителем проверенных систем LAB. Не создавать третий репозиторий, отдельные движки или новые лаборатории.

Основная Godot-точка входа платформы — `godot/project.godot`. `portable_example/project.godot` — упаковочный пример, не второй runtime LAB. Для всех новых задач LAB исходить из актуального HEAD канонической ветки `integration/aura-028-unified`; исторический `255787e` — предыдущая Native + Unified база. Push разрешён только в эту отдельную integration branch, когда он нужен для обязательного remote CI; не отправлять её в `main`, не выполнять force push и не сливать в `main` без отдельного решения владельца. Предыдущую принятую ветку Native + Unified не переписывать.

После AGENTS первым открыть [компактную карту кода](docs/CODEBASE_MAP_RU.md): выбрать подсистему, точки входа и тесты, не сканировать весь репозиторий. Затем читать релевантные разделы [PROJECT N LAB architecture](docs/PROJECT_N_LAB_ARCHITECTURE_RU.md), [N-KB index](docs/knowledge/INDEX.md) и документы затрагиваемых подсистем. Для визуальной работы обязателен OG-04, для изменения gameplay state — OG-05, для handoff — OG-12. При работе с исходными эффектами читать `original/pixelfx/skills/pixelfx/SKILL.md`, `docs/NATIVE.md`, `docs/INTEGRATION.md` и `docs/ORIGINAL_RUNTIME.md`. Для Creature SDK читать `godot/addons/creature/SDK.md`, `template.schema.json` и `skills/creature-sdk/SKILL.md`.

## Общий протокол исполнения

В локальной среде Chat On Steroids применять `workspace-docs/EXECUTION_PROTOCOL_RU.md` и `workspace-docs/WORKERS_RU.md` из корневой папки MAIN AI, если доступны. Один writer на worktree; перед изменениями читать его AGENTS.md. На GitHub/в других средах руководствоваться настоящим файлом и N-KB.

## Единая архитектура

- Один LAB Core и один основной Godot runtime. Функциональные границы: Character; Motion & Choreography; Combat; VFX & Aura; Environment; QA & Preview.
- `godot/lab/unified_motion/spatial_world.gd` и его `workshop_world.gd` база являются авторитетным путём Unified Combat/Motion. Не создавать второй combat resolver или независимую симуляцию для визуальных модулей.
- Character, Motion, Combat и VFX должны работать с одним согласованным персонажем и общими пространственными точками. Использовать общий адаптер позы/сокетов; не вводить отдельные скелеты и координатные системы для каждой подсистемы.
- Combat state, snapshot/replay и rollback остаются детерминированными. Частицы, свечение, шлейфы, smear frames, крылья, декоративные деформации и освещение являются presentation-only и не меняют результат боя.
- Цель боевой симуляции LAB — 60 Hz. Нельзя заявлять 60 FPS, производственную готовность или PvP-детерминизм без измерений и воспроизводимых доказательств. В `Project-N` сейчас отдельный игровой цикл 120 Hz; не менять его частоту и не переносить LAB напрямую без проверенного адаптера и отдельной приёмки.
- Оригинальный PixelFX остаётся источником художественных приёмов и возможностей. Сохранять Git submodule pointer `original/pixelfx` на зафиксированной версии `5294518ce7c72e48b6100a744596e0acf57f2826`, пока изменение не обосновано и не проверено отдельно. Не заменять исходную библиотеку упрощёнными аналогами и не заявлять, что весь каталог ускорен C++.

## Проверка и визуальные доказательства

- Использовать `workspace.cmd doctor`, существующие `workspace.cmd test` и capture workflows. Проверять Godot 4.4.1 и фактический commit перед тестом.
- Для визуальной приёмки нужны реальные кадры/GIF из Godot. Открывать и осматривать фактический результат; не использовать AI-мокапы, синтетические GIF или ZIP без просмотра как доказательство.
- Для Aura/VFX и Environment использовать существующие GitHub Actions workflows, если проверяется доступный remote commit. Локальный тест не заменяет обязательную remote-проверку. Всегда указывать точный SHA, run и artifact; не приписывать результат другому commit.
- Для performance фиксировать p95/p99/max и разделять simulation, CPU render, raster/composer, PNG/GIF encode и rollback resimulation. Не выводить FPS из частоты захвата кадров.
- Художественная готовность оценивается отдельно от прохождения тестов. Сравнивать реальный силуэт, цвет, тайминг, глубину и читаемость с референсами.

## Git и совместная работа

- Перед изменением читать все применимые `AGENTS.md`, handoff и вызывающий код. Проверять HEAD, ветку и `git status --porcelain=v2` в конкретном worktree.
- Сохранять историю, remote/local branches, worktrees, stash, reflog, ignored и untracked данные. Ignored не означает ненужный: `.godot`, native build outputs, `node_modules`, generated captures, reference images и отчёты могут быть важными.
- Не выполнять `reset --hard`, `clean -fdx`, `worktree prune`, массовое удаление/перемещение, удаление веток, массовый rebase, force push, перезапись submodule или удаление LFS-данных. Не stash-ить и не редактировать чужие dirty worktrees.
- Использовать существующие worktrees и одну интеграционную ветку. Новые worktrees создавать только при доказанной необходимости; новые лаборатории и параллельные реализации не создавать.
- После интеграции обновлять этот файл и основной architecture document, а не плодить новые handoff-документы. В документации различать подтверждённое, незавершённое, экспериментальное и отклонённое.
