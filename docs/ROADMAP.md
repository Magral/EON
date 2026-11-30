# Дорожная карта EON

Канонические требования, зависимости, критерии завершения, тесты, визуальная приёмка и бюджет производительности описаны в [PLANS.md](../PLANS.md). Этот файл показывает фактическое состояние Goal. Статус меняется только после проверки коммита и добавления ссылок на SHA, CI, кадры и профиль; отсутствие доказательства отмечается явно.

## Выпуски и текущая база

- [x] Genesis Core: детерминированный RNG, схема сохранений 2, базовая карта, биосфера и мигратор 1 → 2.
- [x] Планета: сетка 16×8, десять биомов, четыре сезона, климатические циклы, катастрофы, восстановление, восемь стартовых видов, трофическая сеть, адаптация и видообразование.
- [x] Наблюдение: интерактивные регионы, слои климата и биосферы, миграции, дерево эволюции, история до 240 снимков.
- [x] Цивилизации: разумные виды, поселения, демография, конечные ресурсы, культура, политика, торговля, союзы, конфликты и мир.
- [x] Зрелость: пять эпох до предкосмической, школы и университеты, открытия, энергетика, загрязнение, экологические движения.
- [x] Создатель и история: контекстные вмешательства с Эхо, причинная хроника, расцвет, распад, возрождение и пять планетарных исходов с бесконечным наблюдением.
- [x] Автоматические проверки: 101 Lua тест на базе аудита, 64 мира по 1000 лет, сборка Defold 1.14.1 ARM64, Linux smoke и Android smoke на эмуляторе.
- [x] Публичные версии [v0.2.0 и v0.2.1](https://github.com/Magral/EON/releases) уже существуют. Следующий целевой стабильный планетарный выпуск — **1.0.0**.
- [ ] Реальное контрольное сохранение Genesis Core 0.1.0, ручные испытания на доступной среде без Poco X8 Pro, количественная проверка 60 FPS, звуковая система и визуальная приёмка по утверждённым референсам.

База аудита: EON [9e9e82b](https://github.com/Magral/EON/commit/9e9e82bf197f904d0384ef04f2b60a31ea3923ca), [успешный CI](https://github.com/Magral/EON/actions/runs/46265088693); Defold-Visual-Core [9b511d4](https://github.com/Magral/Defold-Visual-Core/commit/9b511d4b4faaefc529e934558c131989d27f8518), [успешный CI](https://github.com/Magral/Defold-Visual-Core/actions/runs/46264696561). Эти проверки подтверждают существующую базу, но не выпускные критерии G16–G17.

## Goal до стабильной версии 1.0.0

| Goal | Приоритет | Зависимости | Состояние | Проверяемый результат |
| --- | --- | --- | --- | --- |
| G00. База, аудит и пересекающиеся ветки | P0 | — | **Программная часть завершена**: PR-сверка и реестр в [G00-AUDIT.md](G00-AUDIT.md), коммиты [`d75a925`](https://github.com/Magral/EON/commit/d75a9258b955e795f16674533b65eaae3eed011d) и [`52bb8f9`](https://github.com/Magral/EON/commit/52bb8f93f50f7ecb964adbf744083df07dd3ddd1). Ручные кадры и профили вынесены в M00. **G00 не повторять.** | PR #47/#58/#61–63 сверены; успешная базовая CI EON и библиотеки указана выше; последующий docs-only CI 46292384342 — частичный успех, Android runtime smoke упал в обеих попытках (см. TECH-ANDROID-SMOKE-001) |
| G01. Единый источник визуальных модулей | P0 | Программная часть G00 | **Программная часть завершена** на SHA [`b236fec`](https://github.com/Magral/EON/commit/b236fec8b469b0807a53942d853cc097d7c9c90e), PR [#67](https://github.com/Magral/EON/pull/67) | Lua 5.1/детерминизм, ARM64 package, Linux smoke, Android emulator runtime и все четыре балансных сегмента — success в [CI run 46297965094](https://github.com/Magral/EON/actions/runs/46297965094); стандарт Defold — success в [run 46297965079](https://github.com/Magral/EON/actions/runs/46297965079). Все проверки на Poco X8 Pro исключены. |
| G02. Сохранения и контракт seed | P0 | G00 | **Программная часть реализована** на SHA [`77ccda6`](https://github.com/Magral/EON/commit/77ccda606dd4a2794ea383158e04e8bef9248715), PR [#69](https://github.com/Magral/EON/pull/69); итог Goal открыт до реальных fixtures из [issue #68](https://github.com/Magral/EON/issues/68) | Lua 5.1, ARM64, Linux save/slot smoke и четыре балансных сегмента — success в [CI run 46302756380](https://github.com/Magral/EON/actions/runs/46302756380); Android emulator runtime — **failure**, отдельно [issue #66](https://github.com/Magral/EON/issues/66). Реальные миграции v0.2.x/0.1.0 не подтверждены. |
| G03. Причинный профиль планеты | P1 | Программный контракт G02 | **Программная часть завершена** на SHA [`2bdc858`](https://github.com/Magral/EON/commit/2bdc858a554838c0357732397fc6d1d76454f217), PR [#70](https://github.com/Magral/EON/pull/70); ручной осмотр в M00 | Lua 5.1, ARM64, Linux и четыре балансных сегмента — success в [CI 46305085581](https://github.com/Magral/EON/actions/runs/46305085581); Defold standard — [46305085539](https://github.com/Magral/EON/actions/runs/46305085539). Android smoke — **failure**, отдельно [#66](https://github.com/Magral/EON/issues/66); 1000 seed и legacy v2 прошли. |
| G04. Атмосфера, климат и биомы | P1 | Программная часть G03 | **Программная часть завершена** на SHA [`2c717ab`](https://github.com/Magral/EON/commit/2c717abdd7333f606bfebf89b1acd9962171e9de), PR [#71](https://github.com/Magral/EON/pull/71); ручная приёмка в M00 | Lua 5.1 (114 tests), ARM64, Linux и четыре balance jobs — success в [CI 46306796659](https://github.com/Magral/EON/actions/runs/46306796659); Defold standard — [46306796654](https://github.com/Magral/EON/actions/runs/46306796654). Android runtime — **failure**, #66. Poco полностью исключён. |
| G05. Разнообразие организмов | P1 | Программная часть G04 | **Программная часть завершена** на SHA [`8ce8ebf`](https://github.com/Magral/EON/commit/8ce8ebf8117edf425681575b6bcb2cd3c8a471ed), PR [#72](https://github.com/Magral/EON/pull/72); ручной визуальный осмотр в M00 | Lua 5.1 (116 tests), ARM64, Linux и четыре balance jobs — success в [CI 46344771702](https://github.com/Magral/EON/actions/runs/46344771702); Defold standard — [46344771661](https://github.com/Magral/EON/actions/runs/46344771661). Android runtime — **failure**, #66. Poco полностью исключён. |
| G06. Экосистемы и естественный отбор | P1 | G05 | **Программная часть завершена** на [`99c7f38`](https://github.com/Magral/EON/commit/99c7f38db567cc6d445b303963b365f860e3ac69), PR [#73](https://github.com/Magral/EON/pull/73); кадры и устройство — M00 | 1000 seed × 1 год и целевые кризисные/миграционные сценарии; [CI 46347030982](https://github.com/Magral/EON/actions/runs/46347030982): Lua, ARM64, Linux, 4 balance jobs — success; Android — **failure**, #66. Defold standard [46347030946](https://github.com/Magral/EON/actions/runs/46347030946) — success. Poco исключён. |
| G07. Происхождение разумных видов | P1 | G06 | **Программная часть завершена** на [`8d7545b`](https://github.com/Magral/EON/commit/8d7545b6a428f81409e4e687fb8fe0e7a736eb4c), PR [#74](https://github.com/Magral/EON/pull/74); визуал — M00 | 64 мира × 1000 лет: 106 обществ, 4 корневые линии, 2 роли, 3 уклада; миграция/жизнеспособность — success. [CI 46348224598](https://github.com/Magral/EON/actions/runs/46348224598): Lua, ARM64, Linux, four balance jobs — success; Android — **failure**, #66. Defold standard [46348224594](https://github.com/Magral/EON/actions/runs/46348224594) — success. Все проверки на Poco исключены. |
| G08. Цивилизации и воздействие на планету | P1 | G07 | **Программная часть завершена** на [`5f14c2a`](https://github.com/Magral/EON/commit/5f14c2a82e54fa84f71d407f4dfc1e0255e4e539), PR [#75](https://github.com/Magral/EON/pull/75); сцены — M00 | 64 мира × 1000 лет: ресурсно-демографические инварианты прошли; наблюдались 13 sustainable / 16 fragile / 1 collapse / 23 unrealized / 11 pending. [CI 46349897956](https://github.com/Magral/EON/actions/runs/46349897956): Lua, ARM64, Linux и 4 balance jobs — success; Android — **failure**, #66. Defold standard [46349897927](https://github.com/Magral/EON/actions/runs/46349897927) — success. Poco исключён. |
| G09. Технологические эпохи и наука | P1 | G08 | **Программная часть подтверждена** на SHA [`5f14c2a`](https://github.com/Magral/EON/commit/5f14c2a82e54fa84f71d407f4dfc1e0255e4e539); проверено имеющимся CI [46349897956](https://github.com/Magral/EON/actions/runs/46349897956), без повторного запуска. Карточки — M00. | Контролируемый сценарий достигает четыре последовательные эпохи после аграрной; естественные достижения по 64 мирам: 42/32/32/30/29; Lua, ARM64, Linux и баланс — success; Android — **failure**, #66. Poco исключён. |
| G10. Экономика, дипломатия и конфликты | P1 | G08–G09 | Запланирован | Достижимые торговля, союз, война и мир без нарушения балансов |
| G11. Создатель и планетарный итог | P1 | G08–G10 | Запланирован | Проверенные последствия вмешательств и пять исходов |
| G12. Планета и биомы по визуальному эталону | P1 | G01, G03–G04 | Запланирован | Принятые кадры 16:9/20:9 и библиотечные компоненты |
| G13. Организмы и эволюция на экране | P1 | G05–G07, G12 | Запланирован | Иллюстрированное наблюдение вместо перегруженных графиков |
| G14. Цивилизация, хроника, архив и UI | P1 | G08–G13 | Запланирован | Удобные адаптивные экраны и сенсорный ввод |
| G15. Звук | P1 | G12–G14 | Запланирован | Контекстное сопровождение и сохраняемые настройки |
| G16. Баланс, профиль и стабильность | P0 | G03–G15 | Запланирован | 1000 seed, длительный тест на Android-устройстве, кроме Poco X8 Pro, и бюджет 60 FPS |
| G17. Стабильный выпуск 1.0.0 | P0 | G16 | Запланирован | Один проверенный SHA и подписанный ARM64 пакет |

## После 1.0.0: космическая эпоха

| Goal | Приоритет | Зависимости | Состояние | Проверяемый результат |
| --- | --- | --- | --- | --- |
| G18. Планеты и звёздная система | P2 | G17 | Запланирован | Независимые процедурные миры и миграция 1.0.0 |
| G19. Экспансия и межпланетные связи | P2 | G18 | Запланирован | Экспедиции, колонии, обмен и конфликты |
| G20. Космический интерфейс и Создатель | P2 | G19 | Запланирован | Наблюдение и решения на уровне системы |
| G21. Стабильный космический выпуск | P2 | G18–G20 | Запланирован | Проверенный полный космический цикл |

## Порядок обновления

Для завершённого Goal укажите статус, SHA коммита, ссылку на CI, артефакты визуальной проверки и профиль устройства. Если обязательная проверка не выполнена, оставьте Goal открытым с причиной. Повторы и остановка определены в [PLANS.md](../PLANS.md). Промежуточные APK не публикуются.

Успешные CI исходных баз: EON `9e9e82bf197f904d0384ef04f2b60a31ea3923ca`, [run 46265088693](https://github.com/Magral/EON/actions/runs/46265088693); Defold-Visual-Core `9b511d4b4faaefc529e934558c131989d27f8518`, [run 46264696561](https://github.com/Magral/Defold-Visual-Core/actions/runs/46264696561). Детали аудита: [docs/G00-AUDIT.md](G00-AUDIT.md).

Документальный SHA G00 `52bb8f93f50f7ecb964adbf744083df07dd3ddd1`: [run 46292384342](https://github.com/Magral/EON/actions/runs/46292384342) проверил Lua 5.1, ARM64, 64 мира × 1000 лет и Linux smoke успешно; Android runtime smoke — **failure**, две попытки, подробности в отдельной [TECH-ANDROID-SMOKE-001 (#66)](https://github.com/Magral/EON/issues/66). Этот факт не отменяет успешную программную часть G00 и не является основанием повторять его.

## Отдельные ручные и технические задачи

| ID | Состояние | Объём и доказательства |
| --- | --- | --- |
| M00 — ручная приёмка визуала и среды | Отложен до доступности среды | Проверки на Poco X8 Pro полностью исключены. Реальные кадры изменённых экранов 16:9/20:9, сравнение с двумя концепт-листами, touch/safe areas, p95/p99 кадра, память и 30-минутная стабильность выполняются на эмуляторе и/или другом физическом Android-устройстве; результаты маркировать отдельно. Требуется до G17, не блокирует независимые программные Goal. |
| [G02 — реальные save fixtures (#68)](https://github.com/Magral/EON/issues/68) | Открыта, внешний вход | В текущих checkout/репозитории нет фактических файлов v0.2.0/v0.2.1 и Genesis Core 0.1.0; реальные миграции не подтверждены. Синтетические проверки можно продолжать. |
| [TECH-ANDROID-SMOKE-001 — Android runtime smoke (#66)](https://github.com/Magral/EON/issues/66) | Открыта | G00 run [46292384342](https://github.com/Magral/EON/actions/runs/46292384342), SHA `52bb8f9`: пропущены `MATURE year=100` и `VIEW worlds`. В G02 runs [46300674275](https://github.com/Magral/EON/actions/runs/46300674275), [46301207582](https://github.com/Magral/EON/actions/runs/46301207582), [46301329875](https://github.com/Magral/EON/actions/runs/46301329875), [46301835619](https://github.com/Magral/EON/actions/runs/46301835619) и [46302756380](https://github.com/Magral/EON/actions/runs/46302756380) runtime smoke также failed на переходе/маркере seed. Детали и ошибки не скрыты; последняя версия CI больше не собирает кадры и не профилирует. Не повторять без изменения кода, среды или входных данных. |
