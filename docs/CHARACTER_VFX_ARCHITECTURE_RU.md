# Project N — Character VFX и Attachments: архитектура и контракт интеграции

**Версия документа:** 0.1 · **Дата:** 28.11.2026
**Статус:** направление разделения подтверждено владельцем; технический контракт — предложение для согласования, не runtime-реализация и не художественная приёмка.

**Актуализация 29.11.2026:** действующий модернизированный контракт Character VFX v2 и проверка совместимости — в разделе 13. Разделы 1–12 сохраняют историческое архитектурное решение и прототип; не принимать старые ограничения smoke-only за ограничения v2.

## 1. Решение владельца

Персонажи Project N должны поддерживать не только тело и одежду, но и индивидуальные визуальные особенности: дымку из головы/плеч, постоянную ауру, огонь, энергетические крылья, дополнительные энергетические формы и боевые проявления.

Работу разделяем на три независимых направления:

1. **Character VFX — постоянные эффекты персонажа.** Дым, туман, пламя, свечение, частицы, оболочки и другие эффекты, которые существуют независимо от конкретной атаки.
2. **Character Attachments — дополнительные пространственные элементы.** Энергетические крылья, хвосты, рога, дополнительные конечности, мембраны и другие формы, которые крепятся к персонажу и имеют собственную геометрию/анимацию.
3. **Ability VFX — эффекты способностей и боевых событий.** Заряд, атакующая энергетическая рука, трейлы, вспышки контакта, ударные волны и другие проявления, привязанные к фазам способности или подтверждённому событию боя.

Это три разных владельца жизненного цикла, но не три несвязанных рендера: им нужен общий read-only интерфейс пространственных точек крепления и согласованный порядок отображения.

## 2. Границы ответственности

| Система | Владеет | Не должна делать |
|---|---|---|
| **Character Lab** | Анатомия, пропорции, материалы, основной скелет, решённые позы и выдача точек крепления | Не реализовывать внутри базовой геометрии частицы, дым, боевые вспышки или отдельный VFX-движок |
| **Character VFX** | Sidecar-профиль постоянных эффектов, их сокеты, параметры, preview и presentation runtime | Не менять кости, пропорции, хитбоксы, урон или состояние боя |
| **Character Attachments** | Дополнительная геометрия и локальная анимация крыльев/хвостов/энергетических форм | Не расширять основной скелет без отдельного решения и не подменять skin персонажа |
| **PixelFX Composer** | Пресеты, частицы, дым, glow, trails, organic/field primitives и их отрисовка | Не знать о правилах конкретного персонажа или боя |
| **Ability / Aura Lab** | Фазы способности, атакующая геометрия, контакт, hitbox и игровые события | Не превращать косметический VFX в источник игрового контакта |
| **Project N** | Позднее — связывание одобренных модулей с игровыми событиями и политикой PvP | Не импортировать незаквалифицированные эффекты или физику в authoritative simulation |

**Важное различие:** волосы/воротник/заполнители суставов в `character_lab/appearance.gd` — это дополнительные поверхности базового персонажа, которые используют общий 3D raster/depth path. Это не Character VFX и не Ability VFX. Их не следует смешивать с эмиттерами и боевыми эффектами.

## 3. Что уже существует и должно быть переиспользовано

### Character Lab

- `godot/lab/spatial_lab/spatial_fk.gd` хранит решённые `joint_xyz`, `joint_basis`, `points`, `point3()` и порядок суставов.
- Среди существующих имён есть `head`, `chest`, `hips`, `shoulder_near/far`, `elbow_near/far`, `hand_near/far`, `thigh_near/far`, `knee_near/far`, `foot_near/far`.
- `character_lab/appearance.gd` показывает, как дополнительные 3D-формы могут использовать тот же пространственный rig и native depth path, что и тело.
- Текущий Character Lab профиль остаётся профилем анатомии/материалов/ограниченных appearance layers. Его schema v1 сейчас не расширяем эффектами.

### PixelFX / Creature SDK

- `godot/addons/pixelfx/composer/preset.gd` уже описывает schema 1 для `smoke`, `sparks`, `glow`, `trail`, `tendril`, `organic_mass`, `shockwave`, `beam`, `vortex`, `orb`, `rift`, кривых и continuous emitters.
- `composer/renderer.gd` принимает provider `anchor + time -> Vector2`; он не знает о 3D скелете.
- `godot/addons/creature/vfx_bindings.gd` хранит валидированные снимки пресетов по существующим ролям боя.
- `godot/addons/creature/vfx_runtime.gd` — visual-only runtime с фиксированным шагом 120 Hz; он записывает движение 2D-якоря, не наносит урон и не меняет физику.
- `godot/addons/creature/vfx_preview.gd` уже умеет показывать VFX-маркеры на авторском клипе через отдельный sampler.
- Creature SDK `kind: "vfx"` — это один VFX preset. Не расширять его до профиля персонажа и не менять строгий SDK envelope ради Character VFX.

### Aura / Ability

Aura Lab остаётся отдельной лабораторией способностей. В частности, атакующая энергетическая рука, если её геометрия участвует в контакте, принадлежит Ability/Aura runtime, а не декоративному Character VFX. Косметический эффект может сопровождать эту атаку, но не определяет попадание.

## 4. Целевая схема

```text
Character Profile (Character Lab)
  anatomy / proportions / materials / base appearance
                 |
                 | read-only solved pose + socket transforms
                 v
       Character Attachment Adapter
          /                    \
         v                      v
 Character VFX             Character Attachments
 smoke / aura / particles   wings / tails / extra forms
         \                      /
          \                    /
           +-- shared presentation/depth contract --+
                                                    |
Ability / Aura events ------------------------------+
                                                    v
                                         PixelFX / native raster
                                                    |
                                                    v
                                           rendered character
```

Character Lab остаётся владельцем исходного rig. Character VFX/Attachments только читают его результат. Ни один из новых модулей не пересчитывает и не записывает позу обратно в Character Lab.

## 5. Контракт точек крепления (proposal)

### 5.1 Существующие сокеты

В качестве начальных имён использовать существующие FK IDs без переименования:

`head`, `chest`, `hips`, `shoulder_near`, `shoulder_far`, `elbow_near`, `elbow_far`, `hand_near`, `hand_far`, `thigh_near`, `thigh_far`, `knee_near`, `knee_far`, `foot_near`, `foot_far`.

`near/far` — это глубина/положение относительно камеры в текущем пространственном риге, а не универсальные anatomical `left/right`. Не менять их смысл из-за facing персонажа.

### 5.2 Производные сокеты

Для крыльев у лопаток и эффектов основания шеи могут понадобиться `back_near`, `back_far`, `neck_base`. Это **производные точки**, а не новые кости. Их положение должно вычисляться адаптером из уже решённой груди, плеч и их базисов. Точная формула и художественное смещение согласуются с владельцем Character Lab; не добавлять эти ID в `spatial_fk.gd` без его решения.

### 5.3 Минимальный read-only API

После стабилизации текущей разработки Character Lab должен по запросу отдавать:

```gdscript
{
    "position": Vector3, # координаты модели в art pixels
    "basis": Basis     # ориентация сокета в том же пространстве
}
```

Концептуальный интерфейс: `get_attachment_pose(socket_id) -> Dictionary`. Для движущихся эффектов/трейлов позднее потребуется `sample_attachment_pose(socket_id, simulation_tick)`, либо эквивалентный исторический provider.

Правила:

- Снимок читается после всех применённых к персонажу пропорций, поворотов и IK/pose corrections, непосредственно из того же solved/display rig, по которому построено тело.
- Запрос не вызывает повторный FK, не меняет исходный rig и не создаёт второй скелет.
- Transform эффекта локален сокету: `world_position = socket.position + socket.basis * local_offset`; `world_basis = socket.basis * local_basis`.
- Отсутствующий сокет — явный unsupported result/отключённый элемент, а не незаметный fallback в `origin`.
- Проекция 3D-сокета в 2D Composer выполняется адаптером через ту же камеру/проекцию, что использует текущая сцена. Composer не должен самостоятельно угадывать глубину или проекцию.

Это контракт на границе систем, а не требование прямо сейчас менять `spatial_fk.gd` или `character_lab/body.gd`.

## 6. Профили и данные

### 6.1 Отдельный sidecar

Постоянные эффекты и дополнительные элементы хранятся в отдельном **Character VFX Profile**, связанном с `character_profile_id`. Это отдельный versioned asset, а не новые поля существующего Character Lab profile v1.

Почему sidecar:

- не ломает обратную совместимость текущих character JSON;
- не заставляет Character Lab менять схему во время текущей анатомической работы;
- один профиль тела можно сочетать с несколькими наборами эффектов (например, обычный вид, усиленная форма, временный косметический вариант);
- можно отдельно версионировать и валидировать визуальные эффекты.

Предлагаемая структура профиля:

| Поле | Назначение |
|---|---|
| `schema`, `id`, `name` | Версия и стабильная идентичность профиля |
| `character_profile_id` | Ссылка на Character Lab profile; не копия его анатомии |
| `ambient[]` | Постоянные эффекты: сокет, transform, enabled, render pass, playback и валидированный Composer preset snapshot |
| `attachments[]` | Дополнительная геометрия: один или несколько сокетов, локальный transform, asset/процедурные параметры, собственный animation reference и depth policy |

В `ambient[].playback.period` хранится интервал между началами эмиссионных окон. Для `one_shot` он равен нулю. При `loop` runtime сохраняет хвосты старых окон, а не сбрасывает весь эффект на границе цикла. Черновые schema и пример данных лежат в `docs/schemas/character-vfx-profile.schema.json` и `docs/examples/character-vfx-profile.example.json`.

Боевые cue не копируются в этот sidecar. Их владельцем остаётся ability/animation event data и существующие `vfx_bindings`/phase VFX. Если понадобится индивидуальная настройка внешнего вида атаки для конкретного персонажа, добавляется явная ссылка/override с fallback на ability preset, но не второй независимый event timeline.

### 6.2 Повторное использование Composer

Для дымки головы и плеч сначала использовать существующий `P.valid(preset)` и `renderer.gd`, а не создавать новые particle/emitter реализации. Один и тот же preset можно назначить нескольким сокетам с разными локальными offset/seed.

У Composer `follow=true` держит частицы относительно текущего сокета; `follow=false` размещает каждую частицу у исторического положения сокета в момент рождения. Для рассеивающегося дыма обычно нужен второй режим и исторический provider; для светящейся оболочки, которая должна оставаться на теле, — первый.

Профиль должен содержать снимок валидированного preset либо ссылку, которая разрешается и preloads до начала боя. Runtime не читает JSON/файлы и не ищет ассеты во время атаки.

Тонкость постоянных эмиттеров: Composer сейчас задаёт конечное окно эмиссии `duration`, а `P.duration()` включает хвост жизни частиц. Нельзя просто делать `fmod(time, P.duration())`: между окнами появится пауза или скачок. В sidecar `playback.period` означает интервал между началами циклов; Character VFX runtime должен одновременно отрисовывать ещё живые хвосты предыдущих циклов. Например, при окне эмиссии 1.4 s и жизни частиц около 1.1 s следующий цикл может начинаться через 1.2 s, пока хвост предыдущего ещё виден. Шов и плотность потока всё равно проверяются реальными кадрами.

Существующий `creature/vfx_runtime.gd` предназначен для ограниченных событийных эффектов и не предоставляет готового постоянного loop-emitter manager. Его можно переиспользовать как образец записи истории сокетов, но не считать готовым runtime для бесконечной дымки.

### 6.3 Крылья и другие пространственные элементы

Крылья не сводить к дымовым частицам или плоскому billboard. Это отдельная пара пространственных attachment surfaces с:

- креплением к `back_near` / `back_far`;
- локальной геометрией и собственным циклом/авторской анимацией;
- контролируемым изгибом/раскрытием;
- глубиной, согласованной с телом;
- опциональными PixelFX-акцентами поверх или вокруг поверхности.

Если attachment должен перекрываться отдельными частями тела, его геометрия должна попасть в общий 3D depth path. Двумерный Composer сам по себе не обеспечивает межслойную окклюзию по глубине.

## 7. Слои и порядок рендеринга

Установить явные политики:

1. `behind_body` — эффект/attachment целиком за персонажем.
2. `shared_depth` — пространственная геометрия участвует в том же z-buffer/depth pass, что и тело; применять для крыльев и объёмных дополнительных форм, если это поддерживает выбранный raster path.
3. `front_body` — эффект поверх персонажа.

Composer VFX в первой интеграции поддерживает только явные `behind_body` или `front_body` passes. Не обещать ему per-pixel occlusion. Для дыма, который должен частично заходить за плечо и частично выходить перед ним, можно использовать два эмиттера/две проекции или позже добавить отдельный mask/depth-aware compositor.

Все слои должны использовать одну систему координат, facing, pixel scale и camera projection. Не привязывать эффект к экранным координатам редактора.

## 8. Время, детерминизм и PvP

- Ambient VFX и attachments — presentation-only: они не меняют hitbox, collision, урон, движение, баланс, authoritative state или результат матча.
- Эффекты не используют случайность, зависящую от render frame или порядка вызова. Seed фиксируется от profile/effect identity; для событийной косметики — также от стабильного event ID/tick.
- Для scrub/replay позиция и вид эффекта вычисляются из времени/истории сокета, а не из неограниченного накопления `delta`.
- Нужно явно согласовать часы с host: существующий Creature VFX runtime использует 120 Hz; это не означает, что Character Lab обязан перейти на 120 Hz. Визуальный sampling не должен менять частоту authoritative simulation.
- Косметические слои исключаются из gameplay snapshot/hash. При rollback predicted effect может быть удалён/перестроен; один подтверждённый event не должен породить дубликаты при resimulation.
- Если дополнительная конечность когда-либо влияет на реальный контакт, она перестаёт быть только Attachment/VFX: её геометрия, хитбокс и состояние должны быть отдельно специфицированы и квалифицированы в Ability/Combat.

## 9. План внедрения без блокировки Character Lab

| Этап | Работа | Граница готовности |
|---|---|---|
| **0 — сейчас** | Зафиксировать архитектуру и read-only контракт | Документ согласован; существующие Character Lab/Aura worktrees не менялись |
| **1 — после checkpoint Character Lab** | Согласовать список сокетов и выдачу `AttachmentPose` | Один snapshot соответствует тому же solved rig, что и тело; нет повторного FK и записи назад |
| **2** | Отдельный sidecar schema + validator | Старые Character Lab v1 профили roundtrip без изменений; неизвестные сокеты/поля дают явную ошибку |
| **3 — первый визуальный срез** | Head haze + shoulder smoke на одном персонаже | Реальные кадры Godot, корректное следование при повороте/позе, отсутствие pop при loop/scrub, 1x и 0.5x |
| **4** | Энергетические крылья как пространственные attachments | Пара корректно крепится к спине, depth/occlusion проверены на повороте, тело не деформируется побочно |
| **5** | Связать Character VFX с Ability/Aura cues | Существующие phase/event timing сохранены; декоративный эффект не создаёт и не отменяет контакт |
| **6** | Нагрузка и rollback/presentation qualification | Два бойца, несколько одновременных эффектов, prewarm/pooling, p50/p95/p99/max; визуальные эффекты не меняют state/event hashes |

На каждом визуальном этапе — реальный Godot capture, равные условия, GIF 1x/0.5x, декодирование и отдельная художественная оценка владельца. Headless/schema pass не является визуальной приёмкой или доказательством 60 FPS.

## 10. Протокол параллельной работы

Текущий Character Lab находится в активной разработке. На момент создания этого документа:

- `worktrees/character-001`, branch `local/character-001`, HEAD `6cf8c203d5bee5fbaa68a26c16377f71f961ef96`;
- рабочая копия была dirty: изменения в `character_lab/body.gd`, `profile.gd`, `studio.gd`, существующих тестах, новый `profiles/enlightened.json` и два новых теста;
- эти изменения не входят в базовый commit `6cf8c20` и не должны быть затёрты, cherry-pick-нуты поверх или использованы как основание для скрытой миграции;
- отдельная чистая ветка документа `local/character-vfx-contract` создана от commit `6cf8c20`; в ней не редактируются `character_lab/*`, `spatial_lab/*`, `Aura Lab`, `Creature SDK runtime`, `Project-N` или `main`.

При финальной read-only перепроверке Character Lab оставался на том же HEAD `6cf8c20`, но активная работа продолжилась: появились дополнительные untracked `preview_poses.gd` и `character_legacy_parity.gd`, а существующий diff вырос. Это ещё одна причина не переносить и не интегрировать данный контракт автоматически.

Правила до завершения текущего Character Lab этапа:

1. Один writer продолжает Character Lab в `local/character-001`; его незакоммиченные изменения принадлежат ему.
2. Character VFX работа ограничена собственной веткой. Владелец отдельно разрешил изолированный рабочий прототип совместимости; это не разрешение менять Character Lab или вливать ветки. Не запускать Godot, native build или тесты параллельно с активным Character Lab/Unified прогоном.
3. Не менять `profile.gd`, `body.gd`, `studio.gd`, `appearance.gd`, `spatial_fk.gd`, `vfx_runtime.gd`, `vfx_bindings.gd` и Aura 0.03 в рамках этого контракта.
4. Не создавать новые сокеты в основном риге и не менять его topology до согласования с Character Lab owner.
5. Изолированный прототип может использовать последний чистый checkpoint и read-only адаптер. После чистого Character Lab checkpoint передать этот документ его владельцу для согласования socket IDs и snapshot API перед интеграцией.
6. Никаких автоматических merge/push. Документальная ветка не заменяет ревью и не считается интеграцией.

## 11. Что подтверждено, а что пока нет

**Подтверждено текущим кодом:** spatial FK хранит позиции/базисы суставов; Character Lab уже добавляет ограниченные 3D appearance surfaces; Composer умеет дым/частицы/органические формы/трейлы; Creature VFX runtime — visual-only и фиксированного шага; VFX role bindings и clip markers уже существуют.

**Архитектурное решение владельца:** три направления — постоянные эффекты персонажа, дополнительные пространственные элементы, боевые эффекты способностей — должны оставаться раздельными, но использовать согласованный интерфейс крепления и рендеринга.

**Предложение, ещё требующее согласования:** sidecar schema, точный API `get_attachment_pose`, производные `back_*`/`neck_base` sockets, depth passes, формат attachment geometry и runtime для постоянных циклических эффектов.

**Статус после реализации:** см. раздел 12 и отдельный handoff. Character Lab UI для выбора VFX profile, interleaved depth для Composer, два одновременно оснащённых VFX бойца, произвольные attachment assets, квалификация текущего незакоммиченного Character Lab и сетевого PvP ещё не выполнены.

## 12. Изолированный compatibility prototype — 28.11.2026

Разрешён владельцем отдельным заданием. Реализация живёт в `godot/lab/character_vfx/`, только в `local/character-vfx-contract`. Чистая база Character Lab: `6cf8c203d5bee5fbaa68a26c16377f71f961ef96`. Aura 0.03 зафиксирована на `71eab0e`, код `4946342a`. Закреплённая цепочка исходников перенесена отдельным коммитом `cd849a4` для локального совместного запуска; сам Aura World и contact resolver не переписаны. Не объединять этот snapshot с активными ветками автоматически.

| Компонент | Работающий срез |
|---|---|
| `sockets.gd` | Снимок решённых Vector3/Basis, именованные суставы, производные neck_base, shoulder_surface_near/far и back_near/far. Плечевые эмиттеры ориентированы по грудному поясу, а не вращению руки. |
| `bridge.gd` | Тот же размеренный риг и те же Character Lab mesh primitives для сокетов и тела; четырём существующим профилям обеспечена точная primitive parity. Для Aura — presentation-only lift planar solved points: сохраняет авторитетные X/Y и hand_far marker, реконструирует Z/Basis. В бою пока только unit anatomy. |
| `profile.gd`, `profiles/control_fx.json` | Независимый sidecar, три smoke-эмиттера, один pair attachment. Строгие binding/transform/period checks, Composer P.valid, уникальные IDs и ограничение перекрытия окон. Character Lab profile не изменяется. |
| `runtime.gd` | Фиксированный 60 Hz presentation clock, до 960 тиков истории сокетов, детерминированные seeds, несколько живых окон на эмиттере, follow/birth position, локальные transforms. Сохраняет корректный префикс при rewind, перестраивает визуальное представление без воздействия на World. При отсутствии старых samples история ограничивается доступными позициями (warm-start, не точная история за пределами окна). |
| `wings.gd` | Две анимированные swept surfaces из XYZ-треугольников, стабильные part IDs 100/101, shared body raster depth. Материалы пока непрозрачные, не физическая мембрана. |
| `view.gd` | За/перед телом — Composer smoke, shared depth — крылья, Aura hand geometry + штатный native aura compositor — кулак без повторного расчёта контакта. Original cloak выключен для этого среза, чтобы не обводить крылья. Exact pose cache и integer crop без изменения пиксельной сетки. |
| `scene.tscn` | Отдельный интерактивный preview: T turn/duel, 1–3 timings, Q/W/E individual smoke, F wings, A fist visual, R reset, Space pause. Не редактирует редактор Character Lab. |

### Доказательства

Кандидат `c1d509e`: PASS, 466 PNG. Повторный кандидат `240a1d85ad087a91b091b7f69e13676679b0f820`: PASS, чистый HEAD, `artifacts/test-240a1d8-20261128T201208972463Z`. Реальный native Godot 4.4.1, Windows; DLL SHA256 `5ce19010bc005a2a0bf435148458fdca70eeab82afab50d131b8a51a0388c4a1` из проверенного локального Aura 003 baseline с совпадающими исходниками runtime extension. Не отдельный rebuild/межплатформенный CI.

- 120 turn frames (360° и moving root), 3 × 115 duel frames, один off frame. Native 792×360, 60 ticks/s. В каждом сценарии исходные PNG сохранены.
- 2 643 независимых пикселя пересечения body/wings, 0 ошибок native depth ownership. Видимость обеих сторон: 22 593 / 26 602 пикселя по выбранным кадрам. Максимум 462 примитива при лимите 512.
- Независимые переключатели; off и repeated same-tick raster; 11 точных сравнений cropped/full; 4 существующих Character Lab profiles дают точную mesh parity, исходные rig/profile не меняются.
- A/B/C: hit ticks 16/19/23, hit-stop 3/5/7, HP цели 76, отбрасывание 65.1 art px, максимальная высота 10.71 art px, приземление. Balanced miss/block — HP 100, без импульса. Byte-exact World state на каждом тике с рендером/без него, same-input restore/replay; 51 выбранный кадр после rollback совпадает побайтово. Нет утверждения о cross-platform/сетевом rollback.
- До 45 живых частиц и 6 окон эмиссии одновременно; один оснащённый FX боец и один оппонент.

### Производительность (локальный CPU capture, без PNG encode, не FPS игры)

| Сценарий | p95 первого среза, мс | p95 повторного среза, мс | p99 повторного среза, мс |
|---|---:|---:|---:|
| A sharp | 61.634 | 40.687 | 45.816 |
| B balanced | 45.080 | 35.956 | 38.087 |
| C heavy | 45.561 | 38.467 | 41.462 |
| Turn | 31.058 | 40.949 | 42.234 |

Сравнение описательное: кроме exact cache/crop изменена интенсивность/ориентация плечевого дыма, так что не приписывать весь эффект одному механизму. У B p95 bridge 12.068 ms, body+wings 12.871 ms, smoke+composite 13.812 ms, fist 3.030 ms (p95 этапов не складываются как p95 кадра). Цель 60 FPS пока НЕ пройдена. Следующий технический приоритет — native/cache geometry и локальный/двухбуферный composite, отдельно измерить smoke draw vs compositing; не менять механику или artistic timing ради benchmark.

### Границы

Эффекты могут жить вместе, но художественный результат — геометрические бирюзовые крылья, мягкий серо-голубой дым, исходный оранжевый fist — ещё экспериментальный. Smoke имеет явные front/behind passes, не interleaved Z; крылья используют настоящий Z. Shape retarget боевого рига, transparent depth sorting, новые хвосты/крылья как assets, двусторонний FX stress, GPU upload, сетевой PvP, полная интеграция в Character Studio и 60 FPS не квалифицированы. Точную геометрию и события Aura менять только в её авторитетном модуле, не в presentation adapter.

## 13. Character VFX v2 — модернизация Unified Foundation (29.11.2026)

Основание: диагностика A–D в `experiment/astra-performance-001`, commit `30b1f93`: legacy preset дорог из-за числа частиц/окон/истории; универсальный Composer уже содержит современные формы, но Character adapter ограничивал их дымом. Решение владельца — модернизировать адаптер силами Sol и workers, не выполнять старую smoke-only задачу Astra. База `9416477cdeec5fa460d4ed9dddc521daf7d9112d`, Foundation tag не перемещается.

### Контракт, который реализован

- Schema 1 и `profiles/control_fx.json` неизменны: прежний smoke-only validator, прежний color-only pass, прежние крылья и default appearance. [Schema 2](schemas/character-vfx-profile-v2.schema.json) — явный opt-in; вложенный Composer preset по-прежнему schema 1, не новый генератор.
- Все 15 существующих Composer type names проходят runtime: smoke, sparks, droplets (stream/non-stream), trail, lightning, glow, ring, slash, tendril, organic_mass, shockwave, beam, vortex, orb, rift. Действует семантика конкретного типа Composer. Общие поля, которые в Composer являются placeholders, не приобретают новую функциональность (например, stream count определяется rate/life/duration; speed не управляет геометрическими fields; field rotation — угловая скорость; slash glow по curve). Не трактовать это как поддержку каждого общего параметра для каждого типа. Unknown fields, invalid ranges/types, collision, trail follow=true, unsupported anchors и aim-on-target-anchor запрещены.
- `ambient.socket` — origin с локальным transform. Опциональный `target_socket` — именованный raw socket **того же персонажа**, обязателен для anchor=target или aimed organic/field. Это не сокет противника, не hitbox и не gameplay contact. Aimed angle — относительно направления origin→target, без повторного поворота basis. Ненаправленные формы используют проекцию basis на старте окна. Параметры размеров/скорости/гравитации/offset/curves и типовые emitter, trail, organic, field dimensions масштабируются с clamp в Composer ranges; времена, rate, count, угол не масштабируются.
- Runtime admission: max 32 ambient bindings/32 overlapping windows/64 layer-window instances, <=8 overlap одного binding; оценки 16384 primitive ops и 8M pixel-work units на актёра после scaling, включены даже disabled layers. Это эвристика допуска, **не** измеренное время, точная верхняя граница растеризации или обещание 60 FPS. Дополнительная проверка scaled preset через P.valid.
- Read-only origin/target history 60 Hz/960 ticks; sample(id,seconds,anchor="origin") и sample_position(id,seconds,fallback,anchor="origin"). Окно с отсутствующим обязательным сокетом пропускается. Последний missing tick вычисляется из сохранённого t-1 в том же history — O(1) admission при draw, корректная перезапись текущего тика и rewind. Gap очищает epoch; pre-epoch clamp к первому доступному sample. Точные тики не требуют следующего sample. Это same-instance presentation replay, не сериализация полного VFX history для fresh-process rollback.
- Два явных прохода behind_body/front_body, shared-depth attachments не меняются. Modern color coverage определяется actual alpha (включая direct lightning), light composition отдельно от color bounds. Нативный add_light_scaled + scalar fallback повторяют Aura semantics: насыщающее RGB сложение, alpha=255 только при ненулевом RGB light. Это не физическое освещение окружения и не interleaved depth. Legacy не читает light buffer.
- `View.configure_sidecar(profile)` после setup: валидирует идентичность текущих двух control rigs, готовит два runtime и атомарно переключает обе стороны; неверный профиль оставляет оба runtime/history без изменения. Профиль выбирается только явно. Reset сбрасывает presentation history, но сохраняет выбранный профиль; не изменяет World.

### Как проверить лично

- В существующем launcher X — Character VFX; M — legacy ↔ modern; T — turn/duel; 1–3 — timings; Q/W/E — первые три binding; F — wings; A — fist; R — reset. Modern test profile намеренно без attachments, чтобы изолировать новые эффекты; это не утверждённый дизайн персонажа. Старый профиль по умолчанию с крыльями.
- В Unified Combat и Aura + Ability 0.28 (тот же scene) F7 — переключение legacy ↔ modern для обоих бойцов, без reset боя. F12 — Character FX toggle. В режиме modern HUD показывает V2. R сохраняет выбранный профиль. Профиль `godot/lab/character_vfx/profiles/modern_demo_fx.json`: sparks от origin/target, ribbon trail, aimed tendril и beam. Это технический демонстратор, не художественная приёмка и не перенос в Project-N.

### Фактическая локальная проверка

Godot 4.4.1, Windows, Intel Arc 140T GL Compatibility, existing Native+Original DLL (C++/Composer/World не менялись). Тесты выполнены на базе 9416477 с dirty-кандидатом, не на последующем commit SHA. Worker4 — единственный writer runtime; worker3 — независимый тест/fixture; worker5 — read-only audit; Prime исправил exact sample и workload proxy, интегрировал preview, провёл Godot проверки.

| Проверка | Результат | Локальный artifact в MAIN AI/artifacts |
|---|---|---|
| character_vfx_modern --output, финальный расширенный тест | 661 checks, 0 failures, все 15 types, native_available=true | test-9416477-20261129T202306817914Z |
| character_vfx_profile_switch --graphical --output | PASS: оба runtime, F7/M, World bytes, reset сохраняет выбор | test-9416477-20261129T202016471970Z |
| character_vfx_compat --output | PASS, 481/481 PNG exact к baseline, 11 crop checks, 2643 overlap pixels, 0 depth errors | test-9416477-20261129T202033423092Z |
| unified_character_vfx --graphical --output | PASS, 5/5 PNG exact к baseline, в том числе viewport и trade | test-9416477-20261129T202055564562Z |

Сравнение PNG SHA256/bytes с предыдущими тестами на идентичном runtime 9416477 (экспериментальные prep commit 23a4c29): `test-23a4c29-20261129T193358527608Z` (481), `test-23a4c29-20261129T193419734908Z` (5). Реально просмотрены modern, disabled, target geometry, two actors, standalone preview; видны новые эффекты. Финальный тест расширил 651→661 проверку после добавления post-scale validation и точных sample при missing neighbor; schema1 render path после прежних capture tests не изменялся. Проверка World save bytes на каждом тике 30-frame Unified sequence, repeat, two-pass Native/Scalar RGBA+light parity на 5 тиках, same-tick correction, rollback vs fresh sequential trace, missing target, invalid input и workload rejection. Не заявлять full-game cross-platform determinism или 60 FPS.

Команды из canonical worktree:

```powershell
cmd.exe /d /c ..\..\workspace.cmd test unified-native-pixelfx character_vfx_modern --output
cmd.exe /d /c ..\..\workspace.cmd test unified-native-pixelfx character_vfx_profile_switch --graphical --output
cmd.exe /d /c ..\..\workspace.cmd test unified-native-pixelfx character_vfx_compat --output
cmd.exe /d /c ..\..\workspace.cmd test unified-native-pixelfx unified_character_vfx --graphical --output
```

CI workflow `unified-aura-028.yml` включает новые contract/legacy checks и graphical switch. Результат remote CI сверять по точному опубликованному SHA; локальные PASS его не заменяют. Общая задача Astra по generator/evaluation/command construction остаётся отдельным будущим решением; никаких новых native optimization loops здесь нет.

## Источники

- `docs/CHARACTER_LAB_001_RU.md` — текущее назначение и ограничения Character Lab; отдельно запрещает смешивать Aura-VFX с геометрией базового персонажа.
- `docs/VFX_WORKSHOP.md` — существующий Composer, emitters, trails, organic layers, field layers, role bindings и authored VFX markers.
- `godot/addons/creature/SDK.md`, `template.schema.json`, `vfx_runtime.gd`, `vfx_preview.gd`, `vfx_bindings.gd` — действующие SDK/runtime контракты.
- `godot/lab/spatial_lab/spatial_fk.gd`, `spatial_body.gd`, `godot/lab/character_lab/appearance.gd` — текущие пространственные координаты, basis и общий depth path.
- N-KB: `docs/knowledge/DETERMINISM.md` (OG-05), `VISUAL_QA.md` (OG-04), `WORKFLOW.md` (OG-12).
