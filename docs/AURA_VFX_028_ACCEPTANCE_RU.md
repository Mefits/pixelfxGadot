# Historical standalone evidence — not Unified Foundation qualification

Source: `experiment/aura-vfx-027` / `dce26b5`. Its controls, performance and CI are historical; Unified entry is Z. See current integration document.

# Aura + PixelFX 0.28 — кандидат на приёмку

Статус на 29.11.2026: функционально подтверждённый кандидат, не стабильный релиз. Ветка `experiment/aura-vfx-027`, main не затронут.

## Доказательства

- Run 46261240086, commit d5d2c6c: headless без ошибок, 7/7 одиночных способностей, по 287 rollback-проверок на каждую и на двойной Electric. Native/Scalar Ember Bolt: 180/180 кадров идентичны. Два impact mask: 572/569 px, пересечение 0%, расстояние центров 27.44, dot нормалей -0.99286. Electric trade: оба в DOWN, скольжение 5.04 art px, восстановление на tick 159. Артефакт 15310116787 содержит настоящие PNG и метрики.
- Commit 43570fc исправляет движение anchor в Workshop, добавляет проверки rush на близкой дистанции и при одновременном старте. Run 46264254973: новые Ability-регрессии пройдены, но absolute CPU frame budget неустойчив.
- P95 simulation + render (ms), run #9: bolt 9.204, blade 10.324, dash 9.951, electric 10.264, beam 9.223, vortex 9.719, wave 9.721, trade 13.733. Run #10 attempt 1: trade 16.915; attempt 2: blade 17.149, electric 17.228, trade 22.433. Порог 16.67 ms не ослаблен. CI runner не является эталоном GPU/presentation полного игрового кадра.

## Приёмка

В launcher E выбирает Aura + Ability 0.28. M — ручной режим, 1–7 / Shift+1–7 — выбор атак слева/справа, Space/Enter — старт, G — guard справа, -/= — дистанция, 0 — variant, R — reset, V — VFX, B — реакция, Esc — выход. Для запуска необходим Windows Native PixelFX бинарник, собранный из соответствующего исходного кода; не использовать неподтверждённый DLL другой ветки.

Художественные замечания для backlog: Bolt/Vortex недостаточно различаются по силуэту, Beam и Ground Breaker требуют проверки читаемости длины/пути и синхронизации с контактом. Баланс профилей экспериментальный. Приёмка владельцем ещё не проведена.

Открытые блокеры: графическая регрессия после исправления trail ещё не подтверждена; полный CI decode GIF/MP4 после нового коммита не подтверждён; Windows DLL ещё не получен; абсолютный P95 на CI неустойчив. Не объявлять 0.28 стабильной по одному удачному замеру.
