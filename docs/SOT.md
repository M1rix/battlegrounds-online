# Source of Truth — Battlegrounds Online

Версия: 0.1.57 | Дата: 2026-12-06 | Статус: M00 ACCEPTED; M01 ACCEPTED; M02 ACCEPTED (CI + Windows manual 12/12 PASS); M03 ACCEPTED (CI + Windows manual 13/13 PASS); M04 ACCEPTED (CI + Windows manual 18/18 PASS); M05 IN_PROGRESS (source-only runtime locked; historical SQL scope review, restricted source damage/regen/CC cast and pushback integrated in test preview; pinned acquisition and extension packs; restricted racial modifiers, explicit learned ownership, rank-two and dynamic intellect projection integrated in preview; pinned channel/racial trigger audit and independent channel clock golden tests; restricted learned channel authorization, child projectile damage, pushback, HUD DTO and racial mechanic immunity integrated in preview; Windows locked-runtime owner acceptance 11/11 and automated 351/351 PASS; live combat acceptance open; active WASM E2E PASS; Windows owner reports previously listed active mechanics now work after v0.1.40; animations and visible projectiles absent; per-item evidence not re-reported; full acceptance remains open).

## 1. Цель
Самостоятельная session-based 3D PvP-игра: единый UI/UX и таргетная боевая система по референсу WoW WotLK 3.3.5a (build 12340), без открытого мира, PvE и танковой физики. Не FPS: основа боя — выбор цели, позиционирование, способности, контроль и экипировка. Web-first; позднее Windows/macOS/Linux.

## 2. Статус и нормативность
- REQUIRED: требования владельца проекта и инварианты безопасности; обязательны.
- PROPOSED: проектные решения и количественные бюджеты, введённые архитектором; требуют подтверждения или измерения на соответствующем milestone.
- TBD: неизвестные данные/решения; не подменять догадками.
- M00: bootstrap/network probe; M01: audited offline data pipeline; M02: login, authoritative lobby and PostgreSQL profile. M03: practice arena with authenticated match transition and shared deterministic planar motor. M04: server-authoritative CTF vertical slice and prototype combat, acceptance tracked in M04.md. Production deployment и полный боевой движок остаются целевыми. Web runtime проверяется в CI по HTTPS/WSS.
- При конфликте требований этот документ задаёт границы продукта, тематические документы уточняют детали, ADR фиксируют технические решения. Код не отменяет SoT. Менять контракт через коммит с обновлением документации и тестов; несовместимость данных/протокола требует новой версии.

## 3. REQUIRED: функциональный контракт
1. MainLobby: верхняя панель — рейтинг/звание, Honor, Gold; вкладки «Битвы», «Герой / Снаряжение», «Магазин», «Профессии и Таланты». Слева новости, общий чат, поиск группы; центр — список БГ с «Создать БГ»/«В бой!» либо герой в SubViewport с экипировкой.
2. Матч: WASD (A/D strafe), удержание ПКМ — поворот камеры и персонажа; Tab — выбор ближайшего допустимого врага, ЛКМ — выбор цели; 1–9 — action bar. Дальность, GCD (базово 1500 мс, исключения/модификаторы по правилам 3.3.5a), касты, cooldown, смерть и респаун.
3. Warsong Gulch (map ID 489 / PVPZone03), Alliance vs Horde, CTF, победа при 3 захватах. Подбор, перенос, сброс при смерти, возврат, захват — атомарные серверные переходы.
4. Экипировка, сокеты, чарки и таланты основаны на проверенных ID build 12340. Honor/Gold и инвентарь сохраняются сервером.
5. Godot 4.3+, GDScript с явными типами, Compatibility/WebGL 2.0, WASM без потоков на клиенте. Точная версия движка и export templates фиксируются M00. Десктоп использует тот же gameplay contract.

## 3.1. REQUIRED: единый WoW WotLK UI/UX
Решение владельца 2026-12-05: **весь клиент** (login/character selection, lobby/PvP, character/equipment, shop, talents/professions, match HUD, chat, overlays, tooltips, results, settings/errors) использует визуальную и интерактивную систему WoW WotLK 3.3.5a. Это заменяет прежний Tanki Online UI-референс. Не вводить независимый SaaS/dashboard/mobile стиль.
- Знакомая композиция: верхние левые unit frames player/target с HP/resource, верхний правый minimap, верхний центр CTF objective/timer, нижний левый чат, нижний центр action bar с иконками, хоткеями, GCD/cast/cooldown feedback. Модальные окна, предметные слоты и меню по аналогии с WoW; фокус, Escape, tooltips, RMB/Tab/WASD остаются предсказуемыми.
- Login и lobby адаптированы под session-based игру: окно PvP/Battlegrounds, character panel, chat; create/join/ready остаются функциональными расширениями, не выдавать их за оригинальную механику WoW.
- Собственные графические ресурсы до подтверждения прав: тёмный камень/металл, золотистая окантовка, красно-золотые кнопки, цветовые коды ресурсов/фракций, читаемые шрифты. Не копировать защищённые текстуры, логотипы или иконки без права использования.
- UI отражает server read model; неизвестные значения не имитируются. Нереализованные подсистемы явно disabled/marked. Каждый будущий milestone обязан пройти UX acceptance на соответствующих экранах; отсутствие ассетов/механик отмечать как gap, не как визуальную идентичность.
- Минимум 960×540 logical viewport; тестировать Web и Windows, отсутствие пересечений с игровым вводом, чат блокирует hotkeys, не ухудшать доступность/читабельность. Подробный контракт [UI_UX.md](UI_UX.md).

## 3.2. REQUIRED: только исходные игровые данные WoW 3.3.5a
Решение владельца 2026-12-05: все spells/skills, ranks, items/equipment, talents, professions, recipes, gems, enchants, sockets, sets, классы/расы, характеристики, ресурсы, ауры, CC, proc, cooldown, GCD, cast, damage/heal, requirements, цены/награды и правила боя должны происходить из закреплённых источников WoW 3.3.5a build 12340. Запрещены выдуманные ID, игровые цифры, формулы, эффекты, баланс и silent fallback.
- Первичный источник DBC из M1rix/TrinityCore-3.3.5-data-multilang, commit b21c94991a28d3fde14f2e73b993fa74492063b7. Для полей и серверных правил, отсутствующих в DBC (item stats, base class/race/level stats, acquisition, proc, spell scripts, coefficients, prices/rewards, mitigation/DR etc.), использовать pinned TrinityCore 0a2fca1aed4f2926c73f906769ff92918f7e2dbd + официальный TDB335.21081 и проверенные применимые SQL updates. Не считать отсутствующее поле нулём без доказательства.
- Каждый доступный элемент должен иметь проверенный исходный ID/таблицы/поля и цепочку joins, совместимость build, hash/version, реализованные эффекты/правила, golden-тесты и проверку server authority. Данные ≠ исполнимая механика. Unknown/unsupported/неаудированный effect, aura, rank, stat, recipe или formula => disabled/rejected до проверки; никакой замены похожим эффектом.
- REAL runtime читает только pinned validated data; синтетические значения допускаются исключительно в отдельной явной тестовой фикстуре (--dev-fixture + synthetic catalog hash, loopback) и не являются игровыми данными. Изолированный raw-effect preview допускается только в тестах; не объявлять его полной боевой системой.
- До полной проверки M05 обычный CTF использует SOURCE_LOCKED: реальные базовые характеристики и метаданные, spell actions отклоняются без side effects. Прежний M04 fixture combat не является доступным обычным режимом. Нет фиктивного урона или регенерации. Предметы/таланты/магазин/профессии не активировать до подтверждения правил.
- Технические параметры приложения (разрешение, сетевые лимиты, tickrate, оригинальная placeholder-геометрия, локальный тестовый формат 1v1, длительность result UI, авторизация) отделены от WoW gameplay rules; не выдавать их за оригинальную механику. Модификаторы и режимы движения (базовые run/back из TrinityCore), реальный радиус взаимодействия, respawn/WSG подготовка и правила наград требуют отдельного аудита перед релизом. Новая gameplay-цифра без источника запрещена.
- Ограничение scope (пока Human/Undead Mage 10) — выбор поддерживаемого подмножества, а не кастомный баланс. Новые игровые сущности расширять только из данных и проверенных правил. UI отображает actual server/catalog read model, не генерирует фиктивные статы.
Подробный контракт [SOURCE_DATA_POLICY.md](SOURCE_DATA_POLICY.md). Обязательный gate для каждого milestone.

## 4. Scope / release gates
PROPOSED: M00–M04 — технический vertical slice с оригинальными placeholder-ассетами, двумя живыми игроками, минимумом проверенных способностей; затем M05–M09 — MVP с полной петлёй lobby → match → reward → equip → match. Целевая вместимость WSG — до 10v10 (проверить по reference); закрытый тест возможен 1v1/2v2, не выдавать за полноценный WSG. Не обещать все 10 классов, все таланты, предметы и формулы на первом релизе. Конкретный class/race/spec, набор spell/item ID, reward rules, стартовые валюты и правила рейтинга TBD после аудита, не выдумывать. Публичный релиз блокируется правами на ассеты/данные.

## 5. Навигация
| Документ | Ответственность |
|---|---|
| [PRODUCT.md](PRODUCT.md) | UX, player journey и продуктовый scope |
| [UI_UX.md](UI_UX.md) | обязательный WoW UI/UX контракт и текущий визуальный аудит |
| [ARCHITECTURE.md](ARCHITECTURE.md) | модули, границы доверия, persistence и runtime |
| [NETWORK.md](NETWORK.md) | multiplayer, команды, репликация и reconnect |
| [COMBAT.md](COMBAT.md) | бой, stats, способности, экипировка |
| [WSG.md](WSG.md) | правила и state machine CTF |
| [SOURCE_DATA_POLICY.md](SOURCE_DATA_POLICY.md) | обязательное происхождение данных, запрет фиктивной игровой механики |
| [DATA_ASSETS.md](DATA_ASSETS.md) | источники, схемы, импорт, права, список файлов |
| [ROADMAP.md](ROADMAP.md) | M00–M10, зависимость и acceptance |
| [QUALITY.md](QUALITY.md) | тесты, performance, security и release gates |
| [M02.md](M02.md) | запуск лобби, архитектурный аудит, acceptance evidence |
| [M03.md](M03.md) | arena movement, prediction, acceptance и Windows runbook |
| [M04.md](M04.md) | CTF vertical slice, боевые ограничения, Windows runbook и CI |
| [M05.md](M05.md) | source combat audit, runtime preview, open acceptance gates |
| [ADR.md](ADR.md) | журнал предлагаемых технических решений |

## 6. Текущий статус
M00 ACCEPTED: CI и ручная приёмка 7/7 PASS; см. [M00.md](M00.md) и [DATA_AUDIT.md](DATA_AUDIT.md). M01 ACCEPTED (Windows manual smoke PASS): [проверка каталога, SQL и WDBC](M01.md). M02 ACCEPTED (CI + Windows manual 12/12 PASS); M03 ACCEPTED (CI + Windows manual 13/13 PASS); M04 ACCEPTED (CI + Windows manual 18/18 PASS); M05 IN_PROGRESS (source-only runtime locked; historical SQL scope review, formula/CC, channel and racial preview plus read-only spellbook implemented; Windows locked-runtime manual 11/11 and automated 351/351 PASS; live combat acceptance open). Публичный релиз, production authentication, полное применение SQL-обновлений и проверка зависимых таблиц и asset rights остаются отдельными gates.

## CI policy (REQUIRED)
Запрещены GitHub Actions Artifacts: upload/download. Только локальные файлы runner, CI logs, exit codes, результаты в Git docs. Не коммитить raw/generated third-party data.
