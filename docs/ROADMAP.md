# Дорожная карта Lab — 2026-11-26

Текущая цель — [Lab 1.0 RC1](LAB_100_RU.md), интеграция накопленных R&D технологий в инструментарий. Принятое ядро Astra 0.91, тело 069 C, бег 090 C; сохранить оба кандидата ткани 074. Реакции 092 C пока отдельный стенд. Не путать исследовательские номера и версии приложения.

- RC1: доступный из меню стенд, сохранение старых маршрутов, нативный smoke и документация.
- RC2: торможение, реакция/баланс и переходы внутри единого ядра, управляемое падение/полёт; сохранение rollback-состояния.
- Авторинг: формат целей и фаз, редактирование процедурных и авторских движений на общем исполнителе (вторая задача Astra отложена).
- Боевая приёмка: два бойца, реальные контакты, прерывания, производительность и replay. Сетевой транспорт и интеграция в Project N — отдельное решение.
- Релиз: переносимая сборка, Windows/Linux, визуальная приёмка и проверка пользователя.

## Историческая дорожная карта PixelFX (не удалять)

# Roadmap and gates
- M0: locked upstream, portable repository and agent contract.
- M1: original JS export, separate color/light, channel parity test against composite, Godot playback and lab. Verify with CI, then inspect rendered screenshots.
- M2: automated original versus Godot capture comparison on dark/bright backgrounds, stress benchmark and paging.
- M3: native Painter, 4x4 Bayer, palette, deterministic RNG, fixed-step simulation; reference pixel tests.
- M4: shared Painter/Batch/RNG/Particles/Color/Light primitives plus authored ports. Verified at `5af3221`: Sword Slash, Blunt Hit, Arcane Beam, Critical Hit, Frost Nova and Small Explosion; strict GDScript/C++ parity on Linux and Windows, 14 Original fixtures, GL captures and packaged retest. Crystal opcode 12 is shared across GDScript/replay/C++.
- M4b: Big Explosion full port and acceptance. Default/transformed 217-frame fixtures, Composer mixed test, GL capture/GIF and 4096-particle peak/drop assertion are registered. The first CI run found a nested-class lobe dispatch parse error; `11b3889` fixed the Callable boundary and proved 914/951 peak particles with zero drops, but GDScript draw p95 was 222–282 ms. Shared organic-lobe opcode 13 (24-slot ABI) now routes Plume/Column through C++; strict backend parity, captures and post-kernel timing are pending. Do not mark accepted until all gates pass.
- M5: representative high-intensity multi-instance performance, full timing split (simulation/draw/clear/conversion/upload/readback/encode), depth/mask contract and verified installable package. Integrate into Project N Lab only after the Native module passes these gates; Combat/Character remain external authorities.
No milestone is accepted simply because code exists. Record passed/failed/not-run separately. A bounded one-channel RGB cross-runtime budget is not exact pixel parity; alpha, Light and same-engine GDScript/C++ remain strict. Do not infer 60 FPS from CPU draw p95. The original JS source is never replaced by a similar algorithm.
