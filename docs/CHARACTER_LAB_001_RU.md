# Character Lab 0.01 — Reference to Character

Дата 2026-11-28. База Choreography 001 dd071e87458054baa04a7383091e7798e7d6c1bb. Локальная ветка local/character-001. Отдельно от текущей Unified 0.10f; N, main, исходные движения и удалённые ветки не изменены. Motion Authoring — часть Choreography, не новое направление. PvE отложен до пригодного управления в дуэли.

## Назначение и пользовательский цикл
Запуск из корня D:\PROGRAMS\MAIN AI: START-CHARACTER.cmd (отдельная Godot сцена). Сначала выбрать контрольный/стройный/широкий профиль, затем загрузить PNG/JPG/WebP кнопкой «Референс», совместить с моделью масштабом, сдвигом и прозрачностью. Повернуть модель, сравнить силуэт и подогнать 14 параметров тела, 3 материала × 4 тона. Нейтральная поза, стойка D, Hook, пуск/пауза и кадр+. Сохранить новый ID профиля (предыдущие файлы не перезаписываются); загрузить через «Открыть профиль». JSON user://character_profiles в отдельном пользовательском каталоге worktree. _references в общей галерее — вход пользователя, не набор захватов.

## Архитектура
profile.gd строго валидирует v1, 14 коэффициентов 0.70..1.30, 3x4 packed RGBA. Профили control, lean, broad — технические примеры, не реконструкция чьего-либо референса. body.gd передаёт адаптированные строки 069 в общий spatial_body.gd (узкое выделение shape_rows/make_from_rows), сохраняет текущие решённые XYZ/базы, topology, part IDs и native PixelFXBodyRaster. Единичный профиль exact primitive parity. Нестандартные длины рассчитываются на отдельной копии рига по родительским локальным направлениям, сохраняют поворот и deepest heel/toe proxy по Y. Не подавать этот риг в Combat, не переносить контактные маркеры или хитбоксы автоматически; это не полноценный IK retarget, двусторонняя опора/физика подошвы не доказаны. Цвет/форма пока без самостоятельных слоёв одежды/волос. Не переписывать Choreography, не добавлять второй движок. Отдельный авторский референс владельца пока не предоставлен; первый полезный следующий этап — реально подогнать выбранный референс и исправить форму головы/корпуса/переходов суставов, потом одежду и волосы.

## Проверенный результат (Windows, Godot 4.4.1)
Core worker a486e74829ddf30418a12828fbda6d7cb4395d00; интеграция UI f7536d7; правка кадрирования 776bc6e; UI проверка 16b90f5. Второй worker не запустился (timeout CoS), UI/capture выполнены Prime. Native build PASS f7536d7 artifacts/build-f7536d7-20261128T184839351688Z; неизменённый C++ между build и последующими проверками.
- Logic test character_lab_001 PASS, artifacts/test-f7536d7-20261128T184826067775Z. 33 samples, max 421 primitives, max offset error 5.41e-6, max floor proxy error 1.19e-7, failures [].
- Capture initial 172 PNG на f7536d7, честный fail по top clipping Hook 26..36; исходники сохранены. После кадрирования fixed scale, PASS на 776bc6e, artifacts/test-776bc6e-20261128T185051695016Z. 60 turn + 48 guard + 64 Hook, 960x440, real PixelFXBodyRaster, exact primitive parity on control, all silhouettes visible/unclipped, source rig untouched. 1x/half GIF 1000/2000, 800/1600, 1070/2130 ms; полная декодировка, 172 исходных PNG. Порядок слева направо control/lean/broad. Нативный рендер осмотрен; анатомия пока манекен, особенно голова/плечи/пах, не художественная приёмка.
- Первый UI smoke выявил parse type inference пути; исправлено. Graphical character_ui PASS 16b90f5, artifacts/test-16b90f5-20261128T185234036796Z; Intel Arc 140T, viewport 1100x700, reference import/offset/alpha, slider/palette, save/read, preset reset, Hook age30, screenshots. Референс теста — собственный захват turn-015.png, а не художественный исходник. Папка user:// сохранения тестового ID очищена. Отдельный UI FPS/полная нагрузка, одежда/волосы, gameplay adaptation, cross-platform/rollback не проверялись.

## Визуальные результаты
D:\PROGRAMS\MAIN AI\visual-results\Character Lab
- 0.01--776bc6e--test-776bc6e-20261128T185051695016Z — 6 PNG, 6 GIF, manifest.json.
- 0.01-studio--16b90f5--test-16b90f5-20261128T185234036796Z — 2 viewport PNG, manifest.json.
Полные данные в artifacts; gallery не замещает evidence. Не выдавать локальные пути за sandbox. Не публиковать в GitHub автоматически.
