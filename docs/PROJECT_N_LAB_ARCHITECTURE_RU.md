# PROJECT N LAB — архитектура и состояние интеграции

## PROJECT N LAB 1.0 — Unified Foundation

Единственная рабочая основа последующей разработки — `integration/aura-028-unified`, worktree `unified-native-pixelfx`. Фиксация технологической базы не означает production qualification: 60 FPS, художественная приёмка, расширенная хореография, единый Character asset и consumer gate остаются отдельными критериями. Исторические ветки не удалять.

### Консолидационный аудит и решения (29.11.2026)

- Проверены 32 локальные и 81 удалённая ссылка LAB, 2 локальные и 3 удалённые ссылки Project-N, 20 worktrees; удалённые refs сверены через fetch/ls-remote. Прежние Combat/Unified/QA варианты присутствуют в ancestry или эквивалентных патчах. Исторические лаборатории не требуют повторного merge.
- Локальный каталог `artifacts/lab-freeze-audit-20261129` в корне workspace содержит полный реестр `branch-disposition.csv`, отчёт, проверенные Git bundles обоих репозиториев и Original, три патча незакоммиченных изменений и три архива браузерного Sandbox. Не удалять исходные worktrees и generated evidence.
- N-KB: перенесены шесть изменений из `1a8773e`, включая Combat Design, Combat Playtest, Fighting References. Канонический INDEX — в текущей integration branch; старый main — историческая ветка, не источник runtime.
- Старый dirty patch `character-vfx-contract` (`61271ee`, 19 hunks, пять файлов) разобран полностью: актуальный deferred Batch с transform/order barriers, position-only history sampling, cropped compositing и два независимых Character runtime уже покрывают безопасные части. Старый open-recording batch, window cache (same-tick correction/history eviction/clamping), shallow socket snapshots, возвращаемые mutable Images и повторно используемые изменяемые wing meshes отвергнуты из-за рисков корректности. Исходный патч сохранён; scratch-only buffers, константы топологии и безопасный cache contract — будущий performance backlog, не обязательная интеграция. Не переносить их без parity/ownership/replay tests.
- Standalone Aura `dce26b5`: сохранена [историческая приёмка](AURA_VFX_028_ACCEPTANCE_RU.md); её отдельный resolver, launcher и CI не переносятся. QA переносить на Unified; прежний harness фактически проверял replay только Energy Bolt, остальные флаги default true не являются доказательством.
- Сохранить `feature/lab-1.0-motion-handoff` (`8bb8f0f`), `experiment/astra-box2d-handoff` (`a0afd94`), `experiment/astra-box2d-active-attacker` (`2dfa1d3`) как R&D: не авторитетная физика Combat, незакрытые gates. Motion Stylization `0bf8d92` — четыре модуля в Unified; альтернативы Burst/Detached и старые стенды сохранены в ветках. Ранние 092–099c — исторические исследования; 099d доступен в отдельном P studio.
- Архив Astra `d279ad1` содержит 8 из 27 исходников; исходный ZIP с остальными 19 не найден в доступном workspace. Сохранить ref, искать оригинал отдельно. Не реконструировать исходники. Interactive VFX как отдельный движок не обнаружен; существующие field/organic/stream primitives не означают готовую разрушаемость.
- Project-N остаётся отдельным consumer; ветки game M6.3/preview и браузерные Sandbox сохранены, но не merged в LAB. Не переносить неподтверждённые gameplay decisions.

## Текущий кандидат — Unified + Native PixelFX + Aura/Ability 0.28

Рабочая ветка нового этапа: `integration/aura-028-unified`, основание — ранее принятый Native + Unified commit `255787e`. Предыдущая ветка `integration/unified-native-pixelfx` сохраняется неизменной. В этот этап добавлены семь authored Ability profiles, единый resolver через `Combat009.World` / `UnifiedWorld`, casts и root-motion budgets, Character socket/pose bridge, event-driven Aura VFX, Impact Landing для ability hits, расширение VFX Workshop/Catalog и Native C++ light compositor.

Важная граница: боевые контакты, движение, hit/block/miss, launch и snapshot принадлежат authoritative World; Presenter/Character/VFX только читают события и состояние. Fist knockdown остаётся под контролем Unified Combat, ability-hit body reaction — под контролем Impact Landing. Ни второй resolver, ни второй игровой runtime не создаются.

Добавлены отдельные проверки `godot/tests/unified_aura_028.gd` и `.github/workflows/unified-aura-028.yml`. Локальные build, семь способностей, block/miss/trade, rollback/replay, launcher и регрессия Character/Original проверены. Интеграционный тест остаётся красным только по performance gate: исходный p95 до 92.667 мс, после локальной оптимизации до 49.045 мс при бюджете 16.667 мс. Remote CI и художественная приёмка остаются обязательными; зелёные CI предыдущей Native ветки не являются доказательством этого кандидата. Обычный Combat сохраняет Native/Original fist presentation, вход Z использует Composer, обе точки входа используют один World. Полная карта и доказательства — [Aura 0.28 Unified integration](AURA_028_UNIFIED_INTEGRATION_RU.md).

## Интеграционный кандидат Native PixelFX

Предыдущая ветка `integration/unified-native-pixelfx` объединяет Unified checkpoint `5b83fb5` и Native `40a767c`; она является основанием текущего этапа. Единственный основной launcher сохраняет шесть модулей; D / Native PixelFX открывает существующую сцену предпросмотра с семью эффектами из Native Registry. Native Composer и Workshop Composer используют общий Painter/Batch, Original остаётся отдельным совместимым исполнительным путём. Новые Native-эффекты не владеют состоянием Combat. Общий C++ модуль регистрирует PixelFXRaster, PixelFXBodyRaster, PixelFXAuraRaster и PixelFXOriginal (с QuickJS).

Native Batch сохраняет отслеживание границ Unified и учитывает новые цветовые команды, включая deferred groups и fallback; добавлен тест покрытия всех цветовых opcodes. Не утверждать прохождение тестов или отсутствие регрессий до проверки точного SHA соответствующей ветки. Предыдущие доказательства ниже относятся к прежнему Unified checkpoint. Aura 0.28 добавляется отдельным следующим коммитом; Project-N не входит в интеграцию.

Backlog: отдельно проверить точность границ legacy ускоренного lightning при cropped Character VFX; не изменять его ранее проверенный путь в рамках слияния. Производительность сложных Native-эффектов и художественная приёмка остаются отдельными критериями.

- **Актуальность:** 29 ноября 2026 года
- **Текущая интеграционная ветка:** `integration/aura-028-unified`
- **Основа текущего этапа:** `255787e` (Native + Unified)
- **Godot:** `4.4.1.stable.official.49a5bc7b6`
- **Original PixelFX submodule:** `5294518ce7c72e48b6100a744596e0acf57f2826`

Документ фиксирует фактическую архитектуру, подтверждённые интеграции и оставшиеся разрывы. Контрольная точка `255787e` — принятая база Native + Unified. Новый Aura 0.28 кандидат ещё проходит отдельную приёмку. Это не означает, что вся платформа или Project-N release готовы: Character authoring, универсальная хореография, полная квалификация производительности и consumer contract остаются в backlog.

## 1. Решение о границах продукта

- `pixelfxGadot` — единственная производственная платформа PROJECT N LAB и единственный основной Godot runtime LAB: `godot/project.godot`.
- `Project-N` — игра и будущий потребитель проверенных версий LAB. Он не является вторым LAB и не должен получать незрелые исходники напрямую из рабочей ветки.
- `portable_example/project.godot` — упаковочный пример, а не второй LAB runtime.
- Не создавать третий репозиторий, альтернативный движок, независимый combat resolver или новые лаборатории.
- Шесть разделов главного меню — функциональные границы одного продукта: **Character**, **Motion & Choreography**, **Combat**, **VFX & Aura**, **Environment**, **QA & Preview**. Вспомогательные редакторы и эксперименты остаются инструментами внутри того же Godot-проекта, а не отдельными движками.

Главный вход — `godot/lab/main.gd`. Он маршрутизирует пользователя к существующим сценам; боевой runtime создаётся только при открытии соответствующего инструмента. Производственный вертикальный срез и QA используют одну сцену `godot/lab/unified_010/scene.tscn`.

## 2. Карта шести модулей

| Модуль | Текущая точка входа | Реальное состояние |
|---|---|---|
| Character | `godot/lab/character_lab/scene.tscn` | Существующий редактор геометрии/внешности/профиля; используется как источник body-построения для Character VFX, но сохранённые Character Lab профили ещё не являются единым профилем Unified Combat. |
| Motion & Choreography | `godot/lab/authoring/editor.tscn` | Существующие инструменты авторинга и clip player; ограниченный набор authored/spatial clips подключён к боевому миру, универсальный произвольный clip pipeline ещё не завершён. |
| Combat | `godot/lab/unified_010/scene.tscn` | Авторитетная боевая симуляция, управление, атаки, защита, контакты, реакции, snapshot/restore и replay. Не переписывать ради консолидации. |
| VFX & Aura | `godot/lab/vfx_workshop.tscn` | Инструменты авторинга; Native PixelFX, Original PixelFX, семь Aura/Ability profiles, ability event presentation и Impact Landing подключаются к одному Unified runtime. Новый Aura 0.28 branch ещё требует CI и художественной приёмки. |
| Environment | `godot/lab/environment/lighting_demo.tscn` | Инструмент окружения; Cosmic Ruins и боевое освещение уже подключены к Unified StageFX. |
| QA & Preview | `godot/lab/qa_preview/scene.tscn` | Реальная QA-сцена: SubViewport 960×540 с экземпляром `unified_010/scene.tscn`, pause/reset/step, replay/restore, render-isolation probes и PNG capture в `user://lab_captures`. |

Native PixelFX (D) и Aura + Ability 0.28 (Z) — интеграционные entry points внутри одного launcher и Unified runtime. Дополнительные инструменты (Pose Workshop, PixelFX Original, Aura 0.03, Character VFX, Training/Walk Studio, Box2D, Hybrid/Cloth, Physics Lab, Live Lightning, Atlas Lab) остаются вспомогательными. Их наличие не означает, что каждый эксперимент уже включён в основной runtime.

## 3. Источник истины для боевой симуляции

`godot/lab/unified_010/scene.gd` выбирает `SpatialWorld` из `godot/lab/unified_motion/spatial_world.gd`. Фактическая цепочка наследования:

```text
unified_motion/spatial_world.gd
  -> unified_motion/workshop_world.gd
    -> unified_010/world.gd
      -> unified_motion/knockdown_world.gd
        -> unified_motion/authored_world.gd
          -> unified_motion/world.gd
            -> combat_study_009/world.gd
              -> ... предыдущие слои Combat Study ...
                -> combat_study_001/world.gd
                  -> Hybrid091 player kernel
```

Это последовательное расширение одной модели мира, а не параллельные боевые движки. Базовый мир содержит двух бойцов и общий порядок simulation/contact resolution. `combat_study_002..009` — исторически наращивавшиеся слои политики, способностей, воздушного боя и контактов; их standalone scenes не являются альтернативным production entry point.

Основные файлы:

- `godot/lab/combat_study_001/world.gd` — базовый двухбойцовый мир и создание игроков.
- `godot/lab/hybrid091/kernel.gd` — авторитетный kernel движения/позы игрока.
- `godot/lab/unified_motion/world.gd` — общие motion/jump расширения.
- `godot/lab/unified_motion/authored_world.gd` — ограниченный authored-action bridge.
- `godot/lab/unified_motion/knockdown_world.gd` — knockdown extension.
- `godot/lab/unified_010/world.gd` — Unified cast geometry и боевые реакции.
- `godot/lab/unified_motion/workshop_world.gd` — walk/jump/workshop control.
- `godot/lab/unified_motion/spatial_world.gd` — optional spatial/choreography actions.
- `godot/lab/unified_010/scene.gd` — orchestration, fixed-tick stepping, input, snapshot/restore и render.
- `godot/lab/unified_010/view.gd` — единый боевой compositor.

Spatial extension существует в той же цепочке мира, но в Unified scene `spatial` выключен по умолчанию. Подключение к бою ограничено проверенными spatial actions; наличие Spatial Lab само по себе не означает, что вся её библиотека клипов уже доступна в Combat. Knockdown и authored режимы также управляются флагами/профилями, а не запускаются как независимые симуляции.

**Сохранить без переписывания:** существующий resolver, управление, атаки, блоки, уклонения, hitbox/hurtbox, реакции, воздушные состояния, knockdown, snapshot/restore, replay и rollback. Presentation не имеет права менять эти результаты.

## 4. Character: интеграция и незакрытый контракт

Основные исходники Character Lab:

- `godot/lab/character_lab/body.gd`
- `godot/lab/character_lab/appearance.gd`
- `godot/lab/character_lab/profile.gd`
- `godot/lab/character_lab/studio.gd`

Интеграционный presentation adapter:

- `godot/lab/character_vfx/bridge.gd`
- `godot/lab/character_vfx/view.gd`
- `godot/lab/character_vfx/runtime.gd`
- `godot/lab/character_vfx/sockets.gd`

В Unified Combat Character VFX получает два fighter frames из одного `Bridge`, общие пространственные сокеты и фактическую боевую геометрию. Для `avatar_fist` bridge читает реальный `w.casts`/`geometry` и события боя. Нельзя возвращаться к выводу cast только из strike markers: это создало бы вторую неавторитетную модель атаки.

**Важный незакрытый разрыв:** `Bridge.combat()` пока принимает только `P.unit_shape(profile.shape)`. Полноценные пользовательские Character Lab shape/profile данные не подключены к Unified Combat как единая редактируемая модель персонажа. Боевой rig, Character Lab geometry и presentation rig согласуются через сокеты/pose adapter, но единый persistent Character asset/rig contract ещё не завершён. Поэтому нельзя заявлять, что Character authoring уже полностью объединён с боевым персонажем.

## 5. Motion & Choreography

Используемые исходники:

- `godot/lab/unified_motion/world.gd`
- `godot/lab/unified_motion/workshop_world.gd`
- `godot/lab/unified_motion/authored_world.gd`
- `godot/lab/unified_motion/knockdown_world.gd`
- `godot/lab/unified_motion/spatial_world.gd`
- `godot/lab/unified_motion/choreography_clip.gd`
- `godot/lab/authoring/choreography/player.gd`
- `godot/lab/authoring/choreography/panel.gd`
- `godot/lab/spatial_lab/spatial_fk.gd`, `spatial_ik.gd`, `spatial_support.gd`

Hybrid Motion и selected Spatial/IK/support технологии уже доступны через существующую world chain. Однако текущий боевой authored bridge ограничен конкретным jab action; SpatialWorld принимает ограниченное подмножество spatial clips (включая `spatial_g20` и `spatial_hook`) с ограничениями по timebase/effectors. Это не универсальная поддержка произвольной choreography. `spatial_double_spin`/720° материалы остаются экспериментальными, пока отдельные gameplay и rollback проверки не подтвердят обратное.

Следующее архитектурное расширение должно увеличивать покрытие общего clip contract, а не создавать ещё один player или второй набор костей.

## 6. VFX, Aura и PixelFX

### Character VFX / Aura

- `godot/lab/character_vfx/bridge.gd` — боевые sockets, casts и события.
- `godot/lab/character_vfx/view.gd` — body raster, attachments, hand/aura и compositor.
- `godot/lab/aura_study_003/hand.gd` и `fist_geometry.gd` — геометрия руки и impact presentation.
- `godot/lab/unified_010/view.gd` — интеграция в итоговый Unified render.

Aura impact использует настоящие resolved events и точки попадания. Цветные impact layers и Aura не меняют Combat snapshot. При визуальной приёмке проверять не только наличие данных в `last_ability`, но и пиксели финального общего изображения.

### Original PixelFX

Original остаётся upstream источником художественной логики; submodule pointer сейчас `5294518ce7c72e48b6100a744596e0acf57f2826`. Не редактировать upstream submodule ради адаптации LAB.

Host integration:

- `tools/original_api.mjs`
- `native_cpp/original.hpp`
- `godot/addons/pixelfx/original_runtime.gd`
- `godot/lab/unified_010/stage_fx.gd`

Unified StageFX использует Original Runtime для hit/parry presentation и отдельные back/front surfaces. Batch API `render_many`/`draw_many` объединяет несколько FX sessions в один перенос color/light буферов на слой. Один общий Frame/Painter сохраняет порядок handles; upstream `createFx.draw()` сбрасывает Painter state перед каждым effect, но не очищает накопленные color/light planes. `back`, `front` и combined `""` сохраняют исходную семантику слоёв.

StageFX собирает back/front handles отдельно. Если Original backend не предоставляет batch API, остаётся последовательный fallback. Если batch API есть, но вызов завершился ошибкой, StageFX fail-closed очищает обе depth surfaces и все sessions; он намеренно не повторяет частично выполненный batch последовательными вызовами. Это исключает показ частичного кадра или старого back layer. Невалидные handles фильтруются до draw; front list повторно проверяется после back pass.

Проверка `original_accel.gd` прошла локально и remote на Windows/Linux: 84 host frames, 186 точных unaccelerated batch-vs-sequential layer comparisons и 6 accelerated batch comparisons для `impacts/hit-spark` + `impacts/parry` без расхождений. Она включает смешанные `[valid FX, actor]` и `[valid FX, invalid handle]` rejection, неизменность color/light planes и последующий контрольный draw для обнаружения скрытого изменения состояния эффекта. Native host path выполнил 25,837 calls без fallback на обеих платформах.

StageFX timing/counters разделены: update, placement, draw и present измеряются независимо. `original_draw_calls`/`original_batch_calls` считают успешно выполненную работу в текущем presentation frame, даже если более поздний depth pass привёл к fail-closed очистке; `original_present_calls` считает только реально выполненные presents. Placement time не включается в draw time. После успешного открытия Original Runtime StageFX включает opt-in `OriginalRuntime.set_acceleration(true)`, если backend предоставляет метод и подтверждает включение. При отсутствии метода/поддержки остаётся исходный JS Painter; это не блокирует эффект. `original_acceleration_enabled` отражается в QA Preview как C++/JS, а Unified test проверяет включение при наличии метода. Accelerated batch parity для hit-spark/parry прошла exact pixel tests.

### Native PixelFX / Composer

Native API и Composer расположены в `godot/addons/pixelfx/native/**`, `godot/addons/pixelfx/composer/**` и `native_cpp/**`. Они уже используются для ряда raster/primitive задач, но это не означает, что весь Original catalog перенесён или ускорен C++. Новые native ports должны сохранять исходные RNG, порядок, тайминг, глубину и actor authority; не создавать параллельные реализации уже существующих примитивов.

## 7. Environment и StageFX

Environment sources:

- `godot/lab/environment/cosmic_ruins.gd`
- `godot/lab/environment/combat_lighting.gd`
- `godot/lab/environment/combat_receiver.gdshader`
- `godot/lab/environment/starfield.gdshader`
- `godot/lab/environment/shrub_wind.gdshader`
- `godot/lab/unified_010/stage_fx.gd`

Cosmic Ruins и боевые light receivers подключены к Unified сцене через StageFX. Original effects используют те же подтверждённые combat events. Дедупликация событий учитывает идентификатор/тик/участников/атаку/результат/точку; при rollback presentation должен восстановиться из восстановленного состояния мира. Environment и VFX остаются presentation-only.

## 8. QA & Preview — фактическая вертикальная проверка

`godot/lab/qa_preview/scene.gd` и `scene.tscn` встраивают `res://lab/unified_010/scene.tscn` в `SubViewport` 960×540. Это не альтернативный renderer и не синтетическая combat demo.

QA предоставляет:

- pause/reset/step и возврат в launcher по Esc/Back;
- PNG capture в `user://lab_captures`;
- deterministic step/restore/replay probe;
- render-does-not-mutate-snapshot probe;
- live status tick, CharacterVFX, StageFX, Native classes и timing.

`godot/tests/creature_launcher.gd` проверяет шесть основных кнопок, Q/A маршруты, открытие QA preview и replay/capture. `godot/tests/unified_character_vfx.gd` проверяет фактический `avatar_fist` cast, hit event, реакцию второго бойца, Aura pixel delta, StageFX/Original, render isolation, jump и performance. Для художественной приёмки необходимы реальные viewport PNG/GIF из Godot и их визуальный осмотр; headless PNG одного кадра не заменяет full-window capture.

## 9. Производительность: честный статус

60 FPS означает не более **16.67 мс** на presentation frame; simulation и presentation нужно измерять отдельно. Не объявлять цель достигнутой по одному FPS counter или по частоте capture.

Последний подтверждённый remote baseline до batch-оптимизации (`eca662e`) дал:

| Метрика | p95 |
|---|---:|
| Combined presentation, весь интервал | 28.956 мс |
| Combined presentation при активном Original | 33.310 мс |
| Unified Character body path | 24.425 мс |
| CharacterView body raster/presentation | 5.052 мс |
| Character smoke | 9.349 мс |
| Character bridge | 6.494 мс |
| Original PixelFX, active interval | 12.833 мс |

Это не проходит 60 FPS. Дополнительно выполнен локальный графический 120-frame профиль кода, вошедшего в `8df2541`, на Intel Arc 140T / OpenGL Compatibility; артефакт: `artifacts/test-f41230a-20261129T084733778885Z`:

| Метрика | p95 |
|---|---:|
| Combined presentation | 29.796 мс |
| Combined presentation при активном Original | 33.593 мс |
| Idle presentation | 22.596 мс |
| Movement presentation | 22.870 мс |
| Attack presentation | 30.574 мс |
| Character body | 26.143 мс |
| Character bridge | 7.699 мс |
| Character make_parts | 5.691 мс |
| Character smoke | 8.282 мс |
| Character native raster | 1.017 мс |
| CharacterView body | 5.956 мс |
| Original active interval | 13.599 мс |
| Original update | 0.132 мс |
| Original placement | 0.085 мс |
| Original draw | 12.975 мс |
| Original present | 1.507 мс |

Это локальный профиль, не remote CI benchmark; сравнивать его с `eca662e` следует осторожно из-за различий машины/драйвера и состояния сцены. p95 подметрик вычисляется независимо, поэтому значения не складываются в p95 общего интервала. Результат существенно выше 16.67 мс: 60 FPS не квалифицированы. Batch уменьшает число host вызовов/переносов, но PixelFX raster и Character presentation остаются дорогими. Остальные hot paths: Character smoke/Composer history sampling, `Bridge.make_parts`, raster/composite и Original Painter. Не снижать визуальную плотность и не удалять эффекты как первую меру оптимизации.

Remote Aura/Unified run `46245291608` на том же workflow environment дал следующий 120-frame профиль:

| Метрика | p95 |
|---|---:|
| Combined presentation | 18.735 мс |
| Combined presentation при активном Original | 20.337 мс |
| Idle presentation | 16.997 мс |
| Movement presentation | 16.874 мс |
| Attack presentation | 19.722 мс |
| Character body | 16.157 мс |
| Character bridge | 4.225 мс |
| Character make_parts | 3.141 мс |
| Character smoke | 5.718 мс |
| Character native raster | 0.914 мс |
| Original active interval | 7.538 мс |
| Original update | 0.062 мс |
| Original placement | 0.055 мс |
| Original draw | 7.261 мс |
| Original present | 0.066 мс |

На этом runner combined p95 снизился с 28.956 до 18.735 мс (−35.3%), active-Original interval — с 33.310 до 20.337 мс (−38.9%), Original active — с 12.833 до 7.538 мс (−41.3%). Idle/movement близки к бюджету, но всё ещё выше 16.67 мс; attack и active-Original остаются выше. Это значимое улучшение, но не 60 FPS qualification. Локальный Intel Arc профиль (29.796/33.593 мс) остаётся отдельным измерением другой графической среды.

После включения opt-in acceleration выполнен локальный графический прогон `artifacts/test-20e730b-20261129T091530272468Z`. Он подтвердил `stage_original_acceleration_enabled=true`, `viewport_capture_available=true`, `hit_pixel_delta=8373`; Original active p95 составил 5.792 мс, draw — 2.180 мс, update — 0.170 мс, placement — 0.122 мс, present — 5.026 мс. Общий combined p95 этого локального прогона — 35.906 мс, Character body — 33.475 мс; локальные GPU/CPU окна заметно шумят и не являются 60 FPS доказательством. Это исторический результат до SpatialBody checkpoint; ожидание remote CI для StageFX acceleration закрыто runs `46251331674` и `46251331735`, описанными ниже.

### Контрольная точка `968745b` — SpatialBody payload и пользовательская приёмка

Изменение `968745b0dc99741e2225166e6fc1e897d7a5d10e` переводит треугольные payloads SpatialBody на value-type `Vector3`; Native C++ reader принимает как `Vector3`, так и legacy `Array`. Crop/bounds callers также читают оба формата. Source review не обнаружил блокирующих несовместимостей, ошибок depth ordering или изменения семантики Z-buffer. Смешанный `Vector3` + legacy `Array` набор в одном render пока не выделен в отдельный regression fixture — это coverage gap, не известный runtime defect.

Remote Aura/Unified run `46251331674` на Linux runner (Godot 4.4.1, Mesa llvmpipe) выполнил 120-frame профиль и завершился PASS:

| Метрика | p95 |
|---|---:|
| Combined presentation | 17.132 мс |
| Combined при активном Original | 18.426 мс |
| Idle presentation | 16.423 мс |
| Movement presentation | 16.531 мс |
| Attack presentation | 19.511 мс |
| Character body | 16.391 мс |
| Character Bridge | 5.183 мс |
| `make_parts` | 3.693 мс |
| Character smoke | 4.889 мс |
| Native body raster | 1.387 мс |
| Original active | 2.368 мс |

Это результат конкретного CI runner, а не целевой пользовательской машины. Combined p95 и active-Original p95 выше 16.67 мс; 60 FPS qualification **не пройдена**. Idle/movement значения на этом runner близки к бюджету, но не доказывают устойчивые 60 FPS на пользовательском оборудовании.

Локальные graphical tests на Intel Arc 140T / OpenGL Compatibility прошли дважды: `artifacts/test-968745b-20261129T102124687783Z` и `artifacts/test-968745b-20261129T102334756788Z`. Во втором прогоне 120-frame combined presentation p95 — 49.489 мс; idle — 31.774 мс, movement — 28.350 мс, attack — 49.361 мс, simultaneous trade — 49.996 мс. Эти локальные значения нельзя смешивать с CI runner metrics: разные CPU/GPU/driver paths. Trade distribution содержит 8 samples, hit distribution — 1 sample; их p95/p99 не являются устойчивыми оценками и сохранены только как диагностические наблюдения.

Для текущего acceptance build все пять PNG (`hit`, `idle`, `trade`, `stagefx viewport`, `stagefx trade viewport`) совпали с baseline `test-20e730b-20261129T091530272468Z` по полному SHA-256. Это подтверждает byte-exact parity для зафиксированных сценариев, но не заменяет полный визуальный review всех возможных поз и клипов.

## 10. CI и визуальные доказательства

Существующие обязательные workflows:

- `.github/workflows/aura-study-003.yml` — Original/Native build, Aura/Unified tests и QA captures.
- `.github/workflows/cpp.yml` — optional C++ raster, Linux/Windows build и package checks.

На `f6b4843` оба workflow прошли; был осмотрен реальный `launcher/qa-window.png`. На `eca662e` Aura/Unified и C++ workflows также прошли, но performance показал превышение бюджета. Историческая ошибка на `f41230a`:

- Aura/Unified: run `46227746026` — **failed** при загрузке StageFX из-за повторного объявления `draw_started`; ошибка исправлена до `8df2541`.
- Optional C++ raster: run `46227745983` — Linux, Windows и package jobs **passed**. Версия `original_accel.gd` на SHA `f41230a` прошла 84 host frames и 180 batch layer comparisons на обеих платформах.

Локальные проверки текущего кода прошли: native build; `original_accel.gd` — 84 host frames, 186 unaccelerated batch layer comparisons, 6 accelerated batch layer comparisons, 0 failures; `unified_character_vfx.gd` — graphical PASS с `viewport_capture_available=true`, hit image delta 8,373 pixels, front-only pass и two-fighter trade batch assertions; `creature_launcher.gd` — graphical PASS, 0 failures. Артефакты: `artifacts/test-f41230a-20261129T085709051321Z`, `artifacts/test-f41230a-20261129T084733778885Z` и `artifacts/test-f41230a-20261129T084920705726Z`. Осмотрены `unified-stagefx-viewport.png`, `unified-stagefx-trade-viewport.png`, `launcher.png`, `qa-preview.png` и `qa-window.png`.

Remote CI для commit `8df254133d0e8c60ebe62eba6daff114a89a87dd` полностью зелёный: Aura/Unified run `46245291608`; C++ Windows/Linux + package run `46245291596`. Aura artifact `15303956279` содержит 120-frame metrics, Unified viewport/trade captures, launcher и QA Preview/window captures. Complete Toolkit package artifact `15303906415` содержит 1,677 entries, `original_bundle.txt`, `original_catalog.json`, Linux `.so`, Windows `.dll`, unified sources/tests и архитектурный документ в версии snapshot `8df2541`; package validation прошла. В C++ logs обеих платформ на том историческом SHA оставался non-fatal `27 resources still in use at exit` после `Godot --editor --import`; он не блокировал jobs. Указанный тогда незакоммиченный StageFX acceleration follow-up позднее вошёл в интеграционную историю и теперь подтверждён актуальными runs `46251331674` и `46251331735` на `968745b`.

Для `968745b0dc99741e2225166e6fc1e897d7a5d10e` Actions завершены полностью:

- Aura/Unified: run `46251331674` — PASS; artifact `15305863854` (`aura-study-003`, 12,221,890 bytes). В логе подтверждены 120 samples, `renderer_ready=true`, пустые `failures`, Original acceleration enabled, обе стороны trade (`trade_seen=[true,true]`), две Aura impact layers и один Original batch с двумя effects.
- Optional C++ raster: run `46251331735` — Windows PASS, Linux PASS, package PASS. Artifacts: Windows `15305688330`, Linux `15306710153`, complete toolkit package `15306511889`, custom previews `15305688326` / `15306466793`.
- Локальная сборка с обязательным `--original`: PASS, `artifacts/build-968745b-20261129T102020376342Z`.
- Локальный graphical `unified_character_vfx`: PASS в обоих прогонах, указанных выше; реальные full viewport и trade viewport captures присутствуют.

Эти статусы относятся только к SHA `968745b`. Они не распространяются автоматически на последующие commits.

Для любого следующего отчёта указывать точный SHA, run ID и artifact; не переносить PASS с предыдущего коммита на текущий.

## 11. Project-N consumer gate

На момент аудита `Project-N` checkout: branch `main`, HEAD `8f75023`, локальная правка AGENTS.md сохранена отдельно; `local/n-integration` — `afaa9ef`. Его `AGENTS.md` определяет LAB как внешнюю R&D платформу и игру как consumer. `Project-N` сейчас использует собственный 120 Hz игровой цикл; LAB Combat рассчитан на 60 Hz. Частоты нельзя менять или считать взаимозаменяемыми автоматически.

Пока нет принятого LAB release contract и production import в Project-N. Перед интеграцией необходимы:

1. Зафиксированный LAB release SHA и неизменяемый пакет/версия, а не импорт dirty worktree.
2. Версионированный adapter contract для tick, commands, state/snapshot, contacts, координат, sockets, Character profiles и presentation events.
3. Повторяемый replay/rollback на поддерживаемых платформах и доказательство, что render/VFX не мутируют simulation.
4. Визуальные captures двух бойцов для idle/movement/attack/hit/knockdown и проверка художественного качества.
5. p95/p99/max измерения с целевым бюджетом и отдельно измеренным rollback resimulation.
6. Проверка provenance/licensing Original PixelFX и выбранных ресурсов.
7. Consumer adapter и тесты внутри `Project-N`; только проверенные LAB компоненты переходят в игру.

До выполнения gate `Project-N` остаётся неизменённым потребителем будущих стабильных выпусков LAB.

## 12. Статус прежних лабораторий

| Источник | Статус в единой платформе |
|---|---|
| `combat_study_001..009` | Кодовые слои источника истины, используемые Unified world chain; standalone scenes — исторические диагностические стенды, не второй production Combat. |
| `hybrid091` | Базовый авторитетный player kernel, используемый Unified Combat. |
| `unified_motion` | Активная общая world/clip/spatial цепочка; не все authoring clips подключены к бою. |
| `spatial_lab` | Частично интегрированная технология; selected clips, FK/IK/support; остальные clips и double-spin — экспериментальные. |
| `authoring/choreography` | Активный authoring tool; generic clip-to-combat coverage ограничен. |
| `character_lab` | Активный editor/source body; unified profile/rig contract ещё незавершён. |
| `character_vfx` | Активный интеграционный Character presentation adapter для Unified Combat. |
| `aura_study_001/002` | Предыдущие итерации/архивные эксперименты. |
| `aura_study_003` | Текущий источник Aura hand/impact presentation. |
| `environment` | Активные Environment sources; Cosmic Ruins подключён через StageFX. |
| `vfx_workshop` / Composer | Активный авторский инструмент и runtime primitives; единая полная effect registry ещё не завершена. |
| `physics_lab`, `motionphysics_099d`, Box2D, Hybrid/Cloth | Дополнительные эксперименты; не являются авторитетным Combat runtime. |
| `atlas_lab`, Pose Workshop, Walk Studio, Live Lightning | Вспомогательные authoring/diagnostic tools. Сохранять до отдельной классификации их результатов; не плодить вокруг них новые движки. |

Ничего из этих директорий не удаляется автоматически. Архивирование/удаление возможно только после проверки ссылок, workflow, артефактов и восстановления через Git.

## 13. Правила разработки и Git

- Все новые production изменения LAB остаются в `pixelfxGadot`, исходная ветка `integration/aura-028-unified`, worktree `unified-native-pixelfx`. `local/project-n-lab` и `unified-010` — исторический checkpoint.
- Не переписывать Combat resolver ради архитектурной чистоты. Не создавать второй Character skeleton, второй Motion player или второй VFX runtime.
- Любой presentation adapter читает authoritative world state/events; он не создаёт боевые casts и не меняет snapshot.
- Сначала проверять существующие primitives/runtime и reuse их; не портировать один и тот же эффект/алгоритм повторно.
- Remote pushes разрешены в текущую integration branch для запуска требуемых GitHub Actions; merge в `main`, force push и необратимые Git операции запрещены без отдельного решения владельца.
- Сохранять все worktrees, branches, stash/reflog, submodules, ignored/untracked assets и captures. На checkpoint `968745b` в `unified-010` присутствуют 473 untracked `.uid` sidecars, созданных Godot import; они не включаются в commits и не удаляются без отдельного аудита UID references.
- Original PixelFX submodule pointer не менять без отдельного обоснования и проверки.
- В отчётах различать: **интегрировано**, **частично интегрировано**, **эксперимент**, **не проверено**, **отклонено**. Тестовый PASS не означает художественную готовность.

## 14. Backlog после пользовательской приёмки

Следующие пункты **не блокируют приёмку текущего Unified vertical slice** и не должны запускать новые оптимизационные циклы в рамках закрытия `968745b`. Возвращаться к ним отдельными ограниченными задачами после пользовательского review.

### P1 — функциональная полнота перед Project-N consumer gate

1. Подключить persistent Character Lab profiles отдельно для P1/P2. Сейчас Unified View загружает `control.json`, P2 получает палитровый вариант, а `Bridge.combat()` отвергает non-unit shape. Безопасный первый этап — mesh-only profile с неизменными authoritative joint offsets и `foot=1.0`; полноценные длины костей требуют одного общего rig для Combat и rendering.
2. Ввести общий `PresentationFrame`/Character asset contract и корректный reset sidecar/socket history при смене профиля. Не создавать второй skeleton или отдельный Character runtime.
3. Расширить generic choreography clip registry. Сейчас в бою подключено ограниченное подмножество clips; `spatial_g20` и `spatial_hook` — selected actions, а не универсальная поддержка всех authored clips.
4. Продолжить gameplay qualification IK/support/360° с контактами и rollback. `spatial_double_spin`/720° оставить экспериментом до подтверждения authoritative contact semantics.
5. Свести Original/Native/Composer authoring к согласованному effect registry без дублирования runtime и без заявления, что весь Original catalog уже перенесён в Native.
6. Пройти Project-N consumer gate: versioned package, 60 Hz ↔ 120 Hz adapter contract, commands/state/contacts/sockets/events, replay/rollback, licensing и captures. Project-N в рамках текущего этапа не изменялся.

### P2 — дополнительные проверки и качество инструментов

1. Добавить regression fixture, где `Vector3` и legacy `Array` triangles присутствуют в одном render, с overlap/crop parity. Текущий source review блокирующих ошибок не нашёл.
2. Сравнить полный обычный Painter и C++-accelerated Original batch path на одном наборе captures; текущие доказательства включают exact baseline parity ускоренного Unified path и отдельные batch/sequential layer tests.
3. Увеличить hit/trade sample counts для устойчивых p95/p99; текущие 1 и 8 samples годятся только как диагностика.
4. Отдельно квалифицировать full presentation p95/p99/max на целевом пользовательском оборудовании. Бюджет 16.67 мс пока не подтверждён.
5. Добавить GIF/MP4 capture в QA Preview; текущая пользовательская кнопка сохраняет PNG полного viewport 960×540.
6. При следующем C++ editor-import CI наблюдать исторический warning `27 resources still in use at exit`; он не блокировал текущие успешные jobs.

## 15. Сценарий пользовательской приёмки

Открыть `godot/project.godot` в Godot `4.4.1` и запустить проект. Главный экран — `godot/lab/main.tscn`; шесть основных модулей открываются кнопками или горячими клавишами:

- `N` — Character Studio: геометрия, palette, reference fitting и библиотека профилей.
- `M` — Motion & Choreography: авторинг и просмотр клипов.
- `B` или `C` — Unified Combat.
- `V` или `Y` — VFX & Aura.
- `E` — Environment.
- `Q` — QA & Preview.

Для наиболее полного проверенного сценария открыть **Q — QA & Preview**. Он встраивает тот же `unified_010/scene.tscn`, а не отдельную боевую симуляцию. Нажать `Пуск / пауза`, затем проверить:

1. P1: `A/D` движение, `Shift` бег, `Space` прыжок, `S` блок, `F` лёгкая атака, `G` тяжёлая атака, `H` skill, `W` mobility, `Q` defense/parry, `E` fist cast.
2. P2: `←/→` движение, `Ctrl` бег, `Enter` прыжок, `↓` блок, `K` лёгкая атака, `L` тяжёлая атака, `O` skill, `↑` mobility, `U` defense/parry, `M` fist cast.
3. Выполнить встречные атаки P1/P2: проверить одновременные contacts, две Aura impact layers и Original effects.
4. Кнопка `Replay / restore`: проверить 24 fixed ticks, restore и точное повторное состояние/contact trace.
5. Кнопка `Render isolation`: проверить, что redraw не меняет simulation snapshot/events.
6. Кнопка `Сохранить PNG`: сохранить полный viewport 960×540 в `user://lab_captures`.

В прямом **Combat** дополнительно доступны: `F1` диагностика, `F5` Environment, `F6` Original PixelFX, `F8` pause, `F10` knockdown mode, `F11` selected Spatial actions, `F12` Character VFX, `R` reset, `Esc` меню. При включённом Spatial `3/4` запускают selected P1 actions, `5/6` — selected P2 actions. Это не означает, что все Spatial clips или 720° experiment приняты.

**Что считать успешной приёмкой:** проект запускается; два бойца управляются независимо; движение/атаки/прыжок/защита отображаются; Aura и Original effects появляются на реальных combat events; Environment можно включать; Replay/restore и Render isolation показывают PASS; PNG сохраняется. Отдельно оценить художественное качество на своей машине. Character Studio profiles пока не подменяют боевую анатомию Unified Combat.

**Итоговый статус:** `968745b` — стабильный кандидат для ручной приёмки текущего Unified vertical slice. Unified Combat остаётся authoritative; Character VFX/Aura, Original PixelFX batch acceleration и Environment подключены к реальному combat runtime; QA Preview работает поверх того же runtime. Все обязательные CI jobs на этом SHA прошли, пять контрольных captures совпадают с baseline. Цель 60 FPS не достигнута и не заявляется. Character profile integration, generic choreography, расширенная Spatial qualification и Project-N consumer contract перенесены в backlog.
