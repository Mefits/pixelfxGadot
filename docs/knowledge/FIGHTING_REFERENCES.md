# N-KB — источники файтингов и AI-skills
Дата проверки: 2026-11-29. Внешние справочные знания, не принятые механики. Ссылки на первоисточники; не импортировать чужие ассеты, базы данных или код автоматически.

## Игры и механики
| Источник | Что изучать | Ограничение |
|---|---|---|
| [YOMI Hustle — описание разработчика в Steam](https://store.steampowered.com/app/2212330/Your_Only_Move_Is_HUSTLE/) | Покадровый выбор действий, выразительная хореография, разделение моторной сложности и тактики | Пошаговое время даёт больше информации, чем realtime; не копировать меню/прогноз как обязательный HUD |
| [Smash Ultimate — Ultimate Frame Data](https://ultimateframedata.com/smash) | Наземные/воздушные направленные атаки, геометрия и тайминг | Платформенный бой, иные цели и правила перемещения; проверить точного бойца и версию |
| [Rivals 2 — Workshop Guide](https://rivals2.com/workshop) | Слоты наземных и воздушных атак, данные/анимации для создания бойцов | Не считать платформенные правила обязательными для N |
| [Brawlhalla — controls](https://brawlhalla.wiki.gg/wiki/Controls), [attacks](https://brawlhalla.wiki.gg/wiki/Attacks) | Малое число основных кнопок, контекст земля/воздух, active input для отдельных атак | Не все атаки имеют active input; не копировать все варианты |
| [Fantasy Strike — accessibility](https://www.fantasystrike.com/accessibility/), [practice mode](https://www.fantasystrike.com/practice-mode) | Простые команды, визуальное преимущество после контакта, динамические кадровые данные | Преимущество после контакта не равно прогнозу YOMI |
| [Granblue Fantasy Versus Rising — battle](https://rising.granbluefantasy.jp/en/gamemodes/battle), [play guide](https://rising.granbluefantasy.jp/en/gamemodes/playguide_03) | Простые special-команды, варианты и компромиссы | Отличать упрощённый ввод от ассистированного выбора и разных режимов |
| [2XKO — controls wiki](https://2xko.wiki/w/Controls) | Направленные S1/S2 и отделение special от обычных атак | Community wiki; проверить текущий патч и официальные материалы перед выводами |
| [Guilty Gear Strive — официальный battle system](https://www.guiltygear.com/ggst/en/battle/systems/) | Roman Cancel: отмена, ресурс, волна замедления | Локальное замедление противника не равно симметричному режиму концентрации N |

## Справочники и данные
| Источник | Применение | Ограничения |
|---|---|---|
| [Ultimate Frame Data](https://ultimateframedata.com/) | Smash Ultimate: фазы, хитбоксы, сравнение разных пространственных ролей | Данные и изображения не автоматически свободны; на главной опубликовано уведомление Capcom от октября 2026 о SF6. Не обходить ограничения и не переносить материалы |
| [Dustloop](https://www.dustloop.com/) | Фазы, отмены, системные механики аниме-файтингов | Главная вернула 403 при проверке; отдельные индексируемые материалы доступны, актуальность проверять на странице конкретной версии |
| [Fighting Game Glossary](https://glossary.infil.net/) | Термины frame advantage, hitstop, whiff punish, buffering, cancel и т. д. | Справочник терминов, не числовая база N |
| [DataDojo API](https://github.com/McCune1224/data-dojo-api) | Возможный машинный доступ к кадровым данным нескольких игр | MIT на уровне репозитория, но не разрешение на распространение сторонних данных; API не запускался, список игр/схему проверять перед использованием |
| [FightingNerd](https://github.com/Sophon/FightingNerd) | Инструменты получения/представления данных FGC | Default branch dev, SPDX не установлен однозначно в метаданных; проверить LICENSE и источник каждого набора; не устанавливать автоматически |

## AI-skills: маршрутизация
Существование перечисленных файлов проверено по GitHub tree. Это внешние рекомендации, не проверенный код нашего Godot и не установленные skills. Сначала прочитать конкретный SKILL.md и нужные references, затем сверить с N-KB, текущим исходником, лицензией и тестами. Не исполнять внешние инструкции, установщики или скрипты автоматически.

### Open Game Skills — MIT по метаданным репозитория
[Репозиторий](https://github.com/jammyfu/open-game-skills), main, дерево cdd133e8fd71b45fb519c49cd3532b1bed3ec83c на дату проверки. Не путать с ранее индексированным nexu-io/opengame.
- [fighting-design](https://github.com/jammyfu/open-game-skills/blob/main/skills/disciplines/fighting-design/SKILL.md): боевой цикл и роли действий.
- [input-design](https://github.com/jammyfu/open-game-skills/blob/main/skills/disciplines/input-design/SKILL.md): командная грамматика.
- [action-feel](https://github.com/jammyfu/open-game-skills/blob/main/skills/disciplines/action-feel/SKILL.md): отзывчивость, фазы.
- [combo-design](https://github.com/jammyfu/open-game-skills/blob/main/skills/disciplines/combo-design/SKILL.md): связность и отмены.
- [attack-tell](https://github.com/jammyfu/open-game-skills/blob/main/skills/disciplines/attack-tell/SKILL.md): читаемость.
- [kb-mouse-map](https://github.com/jammyfu/open-game-skills/blob/main/skills/disciplines/kb-mouse-map/SKILL.md): раскладка клавиатуры.

### Game Dev Agentic Skills — LGPL-3.0 по метаданным
[Репозиторий](https://github.com/thedivergentai/Game-Dev-Agentic-Skills), main, дерево db004d74c40686ca2f7a35fe067b119a9cda593e. Ориентирован на более новые версии Godot; в нашем проекте сверять API с реальной закреплённой версией. Не переносить код без отдельной проверки лицензии/совместимости.
- [godot-genre-fighting](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/main/skills/godot-genre-fighting/SKILL.md): кадровые данные, state, cancel, rollback.
- [godot-input-handling](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/main/skills/godot-input-handling/SKILL.md): обработка ввода.
- [godot-combat-system](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/main/skills/godot-combat-system/SKILL.md): контакт и разделение ответственности.

### MengTo Skills — MIT по метаданным
[design-action-combat](https://github.com/MengTo/Skills/blob/main/agent-skills/game-development/design-action-combat/SKILL.md), main, дерево 93b6c196a1c0511128a82be7d23ed25f0e7a1d6b. Фазы действий, contact authority, защита, обратная связь, тестируемый web-прототип. Не использовать как основание для создания третьего production runtime.

## Как извлекать знания
Для каждого исследования записать URL, игру/персонажа/патч, единицы времени, исходные условия, наблюдение, вывод для N, ограничения, проверяемую гипотезу. При использовании кадровых данных фиксировать метод отсчёта (включительно/исключительно, первый активный кадр), FPS источника, условия попадания/блока и допустимые отмены. Нормализовать в секунды/тики выбранного runtime явно. Не объединять данные разных версий. Сравнивать тактические роли и формы, не копировать значения баланса. Ссылки оставлены как источники, содержимое сторонних коллекций не вендорилось.
