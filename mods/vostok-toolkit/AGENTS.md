# Vostok Toolkit (`vostok-toolkit`) — архитектура и грабли

Мод лежит в `mods/vostok-toolkit/mods/VTK/`, автолоад — `VTKUI` (`mod.txt` → `[autoload]`). Внутри `.vmz` папка называется `VTK`.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `VTKUI.gd` | автолоад и диспетчер окна: вкладки, `refresh`, ввод, общие примитивы UI. Знает про ресурсы игры, поэтому его логика выбора вынесена в чистые модули |
| `VTKFeatureHost.gd` | хост фич: владеет ленивыми узлами (`_hooks`/`_nvg_node`/`_travel`/`_kc_node`/`_feed_node`/`_hud_canvas`/`_mines`) и тумблерами; применяет MCM-конфиг разом через `apply_config` |
| `VTKMCMBridge.gd` | мост MCM: регистрация настроек, свёртка `config.ini`, разбор в `VTKConfig`, делегирование в хост |
| `VTKConfig.gd` | типизированный срез MCM-конфига; поля объявлены через `DEFAULTS`, `read(cfg)` читает и клампит |
| `VTKHooks.gd` | оркестрация игры: автоэкип, киллы, мины, сезоны, deposits, телепорт; держит `OBSERVER_CONTRACT` |
| `VTKTravel.gd` | телепорт и загрузка сцен |
| `VTKFeed.gd` / `VTKKillCounter.gd` | HUD-виджеты килфида и счётчика |
| `VTKHud.gd` | общие части HUD: `plaque_style`, `in_shelter`, `class Ticker` |
| `VTKBlasts.gd` | кольцо недавних взводов мин: восстанавливает убийцу взрыва при `id == null` |
| `VTKMines.gd` | NPC-мины: `Area3D`-детекторы на минах и пул дыма |
| `VTKRazor.gd` | урон NPC от колючей проволоки |
| `VTKDeposits.gd` | чистая логика леджера вкладов |
| `VTKNotes.gd` | чистая логика Notes: группировка, признак сдачи, ряды иконок, прогресс |
| `VTKSeasons.gd` / `VTKSeasonDriver.gd` | чистая логика сезонов и её применение к `Simulation` |
| `VTKPicker.gd` / `VTKDraft.gd` | чистая логика выбора предметов и черновика сета |
| `VTKEquip.gd` | раскладка экипировки и имена слотов |
| `VTKItemStore.gd` | каталог предметов: список, индекс `resource_path`, кеши info и иконок |
| `VTKSurface.gd` | слоёные SVG/PNG-поверхности и палитра |
| `VTKLook.gd` | строители окна и карточек |
| `VTKRefresh.gd` | единственный набор битмасок перерисовки (`EQUIP`/`GEAR`/`DONE`/`OVERLAY`/`LIST`/`PREVIEW`/`PAGES`) |
| `VTKTeleportTab.gd` | вкладка «Телепорт» |
| `VTKSetsRail.gd` | вкладка «Сеты», рейл-половина: список, выбор, хоткей, превью |
| `VTKLoadoutSession.gd` | состояние редактора сета |
| `VTKEditor.gd` | редактор сета: мастер шагов, сетка экипировки, каталог, обвесы, «Готово» |
| `VTKPaths.gd` | все жёсткие пути внутрь игры и чтение версии мода (`mod_version()`) |
| `VTKData.gd` | `prop()` и прочая безопасная работа с игровыми ресурсами |
| `VTKLog.gd` / `VTKLoc.gd` | debug-лог и словарь строк |

`VTKPicker.gd` и `VTKDraft.gd` не грузят файлы игры: только данные и `Texture2D`/`Image`, приходящие аргументом. Поэтому они тестируются headless, и это правило нельзя нарушать.

## Привязки, которые рвут молча

| Что | Где |
|---|---|
| ключ автолоада `VTKUI` | `mod.txt`, секция `[autoload]` |
| `name = "VTKUI"` | `VTKUI.gd` |
| `get_node_or_null("/root/VTKUI")` | `VTKKillCounter.gd`, `VTKTravel.gd`, `VTKFeed.gd` |
| `name = "VTKHooks"` + `Paths.HOOKS` | `VTKHooks.gd` (узел-ребёнок VTKUI); ищут `VTKTravel.gd`, `VTKFeed.gd`, `VTKKillCounter.gd` |

`/root/VTKUI` — единственное место, где промах не бросает ошибку: `get_node_or_null` вернёт `null`, и мод молча перестанет работать. Стенд `.check` такое не ловит. Дети VTKUI обязаны создаваться через `_root.add_child`, чтобы оставаться под `/root/VTKUI`; вынести `add_child` из VTKUI нельзя.

Имена файлов меняются только вместе с `preload`: путь резолвится на этапе компиляции и запечён в `.vmz`. Сверять: `Select-String -SimpleMatch 'preload(' VTKUI.gd`.

## Порядок инициализации

`Features.new(self)`, `SetsRail.new(self)`, `Session.new()` и `Editor.new(self)` создаются в `_init_later` **до** `_build_ui`, потому что вкладки и тумблеры берут у них узлы. `_input` первым делом проверяет `_rail != null`: в отложенной инициализации его ещё нет.

`RefCounted`-поля возвращают Variant. `var x := _features.nvg()` не компилируется — аннотировать явно (`var nvg: Node = ...`).

## MCM и совместимость данных

- `user://MCM/vostok-toolkit/config.ini` синхронизируется по ключам, а не по версии: устаревшие ключи удаляются, существующие значения живут, секция `Info` перезаписывается. Дефолты — только в `VTKConfig.DEFAULTS`; их читают объявления полей, регистрация MCM и тест.
- `read()` клампит значения, потому что `config.ini` правится руками. Границы дней сезона — `SEASON_MIN_DAYS`/`SEASON_MAX_DAYS` (те же числа в `minRange`/`maxRange`).
- Применение — `features.apply_config(c)` в порядке HUD → автоэкип → телепорт → пропсы NVG → термал, с ранним выходом, когда NVG ещё не поднялся (тогда термал не применяется).
- `rebuild_ui`/`set_key_ui_toggle` — инъекция `Callable` из `VTKUI.gd`.

## Сеты и файлы сохранений

- Сеты лежат в `user://MCM/vostok-toolkit/VTKsets.json`. Формат переживает любой релиз, пока не менялся; при смене формата нужна миграция.
- Запись атомарная: `save_all` копирует предыдущую версию в `VTKsets.json.bak`, пишет `.tmp` и переносит его на место основного (`_replace`; на Windows rename поверх файла может упасть — тогда цель удаляется и rename повторяется).
- `get_all` при нечитаемом основном файле переносит его в `VTKsets.json.corrupt-<unixtime>` (байты сохраняются) и грузит `.bak`. Повторных дублей нет, потому что основной уже перемещён. `null` от `_read_payload` — «файл негоден», пустой массив — «сетов нет».
- Старое имя `loadouts.json` живёт только в `VTKData.LEGACY_SAVE_FILE`; `migrate_save_file` копирует `loadouts.json` и `.bak` в новые имена и выходит, если `VTKsets.json` уже есть. Формат не менялся — байты переносятся как есть. Вне этой функции старого имени в коде быть не должно, включая отладочную подпись пути.
- Старая папка `MCM/loadouts` нужна только одноразовой миграции `_migrate_mcm_dir` (`VTKUI.gd`): копирует содержимое и выходит, если папка назначения уже есть. Живые данные читаются из `MCM/vostok-toolkit`.

## Частичная сдача заданий (deposits)

Оркестрация — `VTKHooks.gd`, чистая математика — `VTKDeposits.gd`.

- Леджер — мета `vtk_deposits` на `TraderSave` (`user://Traders.tres`): `{task_key: {slot_index: amount}}`. `task_key` — `resource_path` ресурса `TaskData`, фолбек — `name::trader`. Ключ совпадает у карточки Tasks и карточки Notes.
- `Notes` (variant A) строится из `Loader.LoadTaskNotes()` → `traders.taskNotes`; это те же `TaskData`, что и в Tasks, поэтому ключи сходятся. Прогресс — по строкам иконок с чипом `got / need`.
- `VTKDeposits.commit` сперва сохраняет леджер (`_ledger_set` → `ResourceSaver.save`, результат проверяется) и только при успехе отдаёт `take` на списание (`_consume`). Сбой сохранения возвращает пустой `take` — предметы остаются у игрока. Обратный порядок приводил к потере предметов без записи вклада.
- Кнопка `Deposit` живёт в `Task/Margin/Elements/Buttons` (`GridContainer`, `columns = 3`): ванильные `Input`/`Complete` плюс третий столбец. `_balance_buttons` выравнивает ширины по максимуму `get_combined_minimum_size()`, иначе content-based столбцы разъезжаются. Зовётся в конце `_make_deposit_button`.
- `Deposit` после успешного вклада не оставляет доставку висеть. Если леджер покрыл задачу, `_finish_card` завершает её ванильным путём (`StartInput` → `Completed` → `Interface.Complete`), чтобы не нажимать `Complete` второй раз. Перед `StartInput`/`ResetInput` кнопка `Input` принудительно сбрасывается в `Start Delivery` (локально, без `_on_input_toggled`), иначе ванильный `StartInput()` мог снова взять карточку в доставку. Если предметов ещё не хватает, `Interface.ResetInput()` выходит из доставки; если задача ещё не в Notes и не завершена, VTK сам добавляет её через `Loader.SaveTaskNotes(..., true)` и перестраивает Notes. Повторный `_render_task_card` после сброса выключает `Deposit`, потому что `inputTarget` уже `null`; отдельный `card.CanComplete()` не нужен и только сбивал бы состояние. Хук `_on_task_complete_pressed` делит с этим путём `_complete_card`/`_finish_card` и вызывает `skip_super` только когда карточка действительно покрыта леджером.
- Notes-карточку обновлять **на месте** после вклада (`_refresh_notes_for` из `_on_deposit_pressed`), иначе открытая вкладка показывает старый прогресс. `VTKNotes.augment_note` идемпотентен: `_remove_blocks` сносит прежние блоки `VTKNoteDeliver`/`VTKNoteReward` перед вставкой, иначе ряд растёт. Карточку целиком удалять нельзя — она ванильная; удаляем только свои блоки.
- `_on_notes_rendered`/`_render_all_tasks` обходят только `_live_children` (`is_queued_for_deletion()` отфильтрован): `TaskList` держит фантомные ячейки, помеченные на `queue_free`, и по ним прогресс строился бы из мёртвых данных.
- Сданная заметка снимается сразу: `_on_task_completed` зовёт `_drop_open_note_card`, и карточка с теми же `name`+`trader` (`Notes.find_note`) уходит из `notesList` через `queue_free`. Ваниль перестраивает список только по кнопке вкладки Notes, а панель инструментов и `tasksUI` торговца могут быть видны одновременно. `_on_notes_rendered` остаётся страховкой для задач, сданных в обход `Trader.CompleteTask`; его арность — 1 (`_result = null`), потому что `InitializeNotes` loader считает не-void из-за `return` внутри лямбды `sort_custom`.
- `amount` у нестакающихся предметов — не количество: у обоймы это патроны, у прочего заряд или 0 (`Task.Initialize` проставляет `amount` только при `defaultAmount != 0` и не для `Magazine`). Поэтому зачёт считает `VTKDeposits.deposit_amount`: `amount` берётся только у `stackable`-предметов, всё остальное — один предмет на ячейку. `_selected_stacks` кладёт это число в `offered`, а `_consume` для нестакающегося предмета удаляет ячейку целиком (как ванильный `DestroyInputItems`), не вычитая `amount`. Иначе обойма с 20 патронами сдавалась бы как 20 обойм, а после вклада оставалась бы в инвентаре с 19 патронами.
- GC леджера (`_gc_ledger_once` из `_on_tasks_rendered`, чистая часть — `VTKDeposits.prune_missing`) выкидывает ключи-`resource_path`, чей ресурс больше не существует (след апдейта игры). Проверка — по `ResourceLoader.exists`, а не по `traders.taskNotes`: задача может быть сдана с карточки Tasks, не попав в Notes, и прунинг по списку стёр бы валидный вклад. Ключи-фолбэки (`name::trader`) не проверяются. Запись — только если что-то удалилось. Проход один за сессию (`_gc_done`); пустой леджер флаг не ставит, потому что вклад мог появиться позже.
- Add to Notes/Remove меняют только `notesList`, а `noted` у карточки в `taskList` остаётся прежним. Ванильные `Task._on_add_pressed`/`_on_remove_pressed` modloader не оборачивает, поэтому хука на них нет: состояние выравнивает `_sync_task_notes`/`_sync_card_note` из post-хука `InitializeNotes` (его зовут оба обработчика). Отдельные хуки на Add/Remove не нужны. Группы заметок по трейдерам и блок Crafts перестраиваются инкрементально (сохраняют Show/Hide), а Pin-кнопки рецептов вешаются на `recipeList.child_entered_tree`, без глобального `tree.node_added`. Craft-пины сбрасываются только на новой игре/пермадэт-рестарте (`Loader.NewGame`); обычная смерть и загрузка сейва их не трогают.

## Динамические сезоны

Сезон выводится из `Simulation.day` и меты `vtk_season` на `TraderSave`: `{dynamic, start_choice, start_offset, cycle_days}`. Оркестрация — `VTKHooks.gd`, чистая логика — `VTKSeasons.gd`. Текущий сезон в сейве не лежит: он всегда `SEASONS.resolve_index(day, cycle_days, start_offset)`.

- `_season_new_run` (`loader-newgame-post`) — единственное место рождения параметров: `random` перекатывается здесь один раз (`start_offset_for`), выбор нормализуется `SEASONS.choice_key`, выбор + offset + цикл уходят в мету (`_season_meta_write`).
- `apply_season_config` зовётся MCM на каждом закрытии меню и на каждом `on_value_changed`, поэтому стартовый сезон меняется только при явной смене выбора — `SEASONS.rebind_needed(saved_choice, choice)`. Иначе каждое открытие MCM переигрывало бы цикл, а `random` перекатывался бы заново. При rebind выбор/offset пишутся в мету; смена `Days per season` персистится так же.
- `_season_resume` (`loader-loadcharacter-post`) обязан проверять `cfg.season_enabled`: без этого выключенный тумблер включался обратно после любого перехода. Тумблер, выключенный посреди забега, включается из MCM через тот же resume — новый забег не нужен.
- Мета старых версий хранила только `start_offset`. Такой сейв получает выбор из `SEASONS.seed_choice` (фикс-сезон совпадёт сам с собой, `random` фиксируется как `random`), иначе первый `apply` переиграл бы забег. `start_choice` попадает в мету при следующей записи — смене выбора или цикла.
- `_season_apply` пишет `Simulation.season` только при смене индекса (`idx == _dyn_last_idx` → ранний выход). Сторонний писатель (`juuzoz-jcm` пишет `Simulation.season` напрямую) живёт до ближайшей границы сезона или загрузки карты, VTK его по кадрам не гоняет. Цена — тона листвы/травы остаются от сезона VTK, пока ванильный `season` держит чужое значение.

## Киллы, мины, колючая проволока

- Счётчик считает только доказанно смертельный удар. Гейт — pre-хук `_on_ai_death`: он видит состояние **до** ванильного `AI.Death` и выходит, если жертва уже была мёртвой. Оружейный урон зовёт `Death` только при `health <= 0`; взрыв зовёт `Death` напрямую, не трогая health, поэтому для него достаточно перехода `dead` false → true. Предикат — `KC.death_is_lethal(dead_before, health, explosion)`: для взрыва (флаг `grenade` в `_last_damager`) достаточно перехода dead, для оружия ещё и `health <= 0`; `null`/строка/NaN здоровьем не считаются. Пост-хук не нужен: ваниль ставит dead первой строкой `Death`.
- Дедуп `_seen_deaths` ставится в pre до гейта, иначе повтор по трупу прошёл бы заново. `reset_kills` чистит дедуп вместе с записями.
- Дистанция килла считается от тела игрока — `Paths.CONTROLLER` (`/root/Map/Core/Controller`), как `gameData.playerPosition`, а не от `Controller/Character`: у `Character` локальный сдвиг `(-5, 0, 20)`, и дистанция завышалась на ~20 м.
- Атрибуция мин: `ExplosionDamage` присылает минный взрыв с `id == null`. Оба хука взвода — `mine-detonate-pre` и `mine-instantdetonate-pre` — pre, void и **без аргументов**: мина лежит в `_lib._caller`. Они пишут запись в кольцо `VTKBlasts` (1000 мс, 11 м, 8 записей), а `_on_ai_explosion` при `id == null` ищет накрывающую запись по позиции жертвы. `grenade` остаётся `true` в обоих случаях — это флаг гейта, а не отображения; маркер отображения — отдельное поле `mine`. Мина сама даёт `killer_kind = "mine"` с пустым именем (счётчик и серия не растут), выстрел по мине — обычный `"player"`.
- NPC-мины (`VTKMines.gd`): мина опознаётся парой `has_method("Detonate") and "isDetonated" in node`, а не по классу или пути — у гранаты `Detonate()` тоже есть. Зона — `Area3D` `VTK_NPC_Detector` **ребёнком мины** (мировая позиция наследуется), `collision_layer = 0` (ванильные `Explosion.CheckID`/`CheckAlert` её не видят), `collision_mask = 2` (слой тела AI). Ретрофит — через `node_added` с `call_deferred`, когда узел ещё вне дерева, иначе зона встанет в мировой ноль. `TRIGGER_GRACE_FRAMES` (2 физических кадра) глушит `body_entered` по уже пересекающимся телам. Труп (`dead`) и не-агент отсеиваются. Пул дыма принадлежит `set_smoke`: включение создаёт лениво, выключение освобождает; смещение твина — от абсолютной точки, иначе дым улетает на ~130 м.
- Колючая проволока (`VTKRazor.gd`): урон NPC 1–5 HP/s, дефолт 3, значение из MCM.

## Телепорт

`Loader.SaveWorld()` обязан идти **до** `Loader.LoadScene()`: при загрузке карты `Compiler.Spawn()` зовёт `Loader.LoadWorld()`, а тот восстанавливает `Simulation.*` (время/день/погоду) из `user://World.tres`. Без предварительной записи телепорт откатывает время к последнему сохранению мира. Проверка по логу: `SAVE: World` должен идти перед `LOAD: World`.

## UI и выбор предметов

- `Picker.slot_list(slots, unique := false)` — единственный нормализатор слотов: отсеивает `null`/пустые строки/не-массив, `unique` сливает повторы. `VTKItemStore.item_slots` (порядок как в ресурсе) и `VTKEquip.slot_names` (`unique = true`) делегируют сюда; новый потребитель тоже обязан звать `slot_list`.
- `Picker.item_art` — кроп прозрачных полей иконки: `AtlasTexture` на **оригинальном** ресурсе (`filter_clip` снимает размытие по краю), кэш по `instance_id`. Живёт в `VTKPicker.gd` и остаётся чистой логикой.
- `type` в данных игры не согласован: `Consumable` (2 предмета) рядом с `Consumables` (39), у `Sticks` — `" Misc"` с ведущим пробелом. `Picker.subcategory_of()` делает `strip_edges().to_lower()` и ищет папку в `SUB_FOLDERS`; сводить надо там, а не в подписи, иначе фасет «Еда» распадается на две строки.
- Слоты `Primary`/`Secondary` занимает не только оружие: удилище (`Fishing`), гитара и губная гармошка (`Instrument`) тоже помечены ими. Фильтр слотов живёт в `VTKPicker.gd`, чтобы тестироваться headless.
- Левая колонка шага «Экипировка» — сетка с силуэтом тела: широкие клетки оружия `_make_weapon_cell`, зона тела `_make_body_zone` + `BodySilhouette` (Panel'ы со `StyleBoxFlat`, без текстур), мелкие слоты `_make_equip_cell`. Раскладка зон — `Picker.equip_layout()`, чистая и headless-тестируемая. Клетки прозрачны (рамка `_equip_cell_style`), высота зоны тела запечена (4×`EQ_CELL_H` + 3×`EQ_GAP`), иначе `GridContainer` схлопнет ряды. Клик — тот же `_on_slot_row_input`, занятая клетка получает ✕ сверху слева.
- Область предметов должна тянуться по всей цепочке (`_page_wrap`, `_page_columns`, `_editor_panel`) **и** иметь пол по высоте (`shelves_scroll.custom_minimum_size`): у `ScrollContainer` минимальная высота 0. Потеря флага схлопывает полки в ноль. Проверяется `FUNCS` в `layout_check.py` по телу функции, не по вхождению строки.
- Число колонок сетки — от ширины в `_make_grid_columns`, пересчёт на `resized`: на первом показе ширина нулевая, иначе получается одна колонка.
- Категориальных цветов в UI нет: только точки занятости в строке слота и подсветка активной строки фасета. Палитра `_type_colors` удалена намеренно.
- Аннотации переменных-узлов влияют на парсинг: `_page_columns` возвращает `HBoxContainer`, поэтому `_equip_box`/`_gear_box` объявлены как `HBoxContainer`, а `_done_summary` — тоже.
- `LineEdit.gui_input` обрывается при потере фокуса: живой поиск — на `text_changed`.
- Сплайс больших кусков `VTKUI.gd` — только поиском конца **вперёд** от начала: секционные маркеры `# ============== TAB:` встречаются и выше функции. Откат — снапшот в `%TEMP%\opencode\vtk-snap-*`.

## Локализация

Английский — исходный язык: **ключ словаря сам является английской строкой**, поэтому отсутствующий перевод деградирует до читаемого английского, а не ломает вёрстку. Переключатель — MCM `Dropdown` (`[Dropdown] language` в `config.ini`, значение — ключ словаря `"en"`/`"ru"`), по умолчанию `en`.

1. Локализуется только обвязка мода. Имена предметов, типы (`Consumable`/`Consumables`), названия карт, убежищ и трейдеров приходят из `Database` и используются как есть: перевод сломал бы поиск по предметам.
2. Функция называется `Loc.txt()`, а не `tr()`. `Object.tr()` — встроенный ремаппинг переводов Godot, перекрытие даёт Parse Error.
3. Строка, содержащая кавычку, пишется в одинарных кавычках (`'a "b"'`). В двойных `"a \"b\""` кавычка закрывается раньше времени и ломает словарь.
4. Новая строка в UI = новая запись в `RU` того же прохода. `.check/loc_check.py` ловит рассинхрон: ключ есть в вызовах, но нет в словаре — русский молча остался бы английским.
5. Локализуется только собственное окно мода. Строки, которые мод вставляет в интерфейс игры (кнопка `Deposit`, подписи в карточках задач/заметок) и в HUD-уведомления (`Loader.Message()`), остаются английскими литералами: ни `Loc.txt`, ни записи в `RU`, чтобы не мешать английскому UI игры.
6. `VTKLoc.gd` держит только живые ключи: `.check/loc_check.py` помечает неиспользуемые как stale. Удалённый ключ убирать из словаря.

## `layout_check.py`

Стенд смотрит все `mods/vostok-toolkit/mods/VTK/*.gd` (глоб, не только `VTKUI.gd`):

- `GONE`/`GONE_RE` — символы, которых быть не должно (удалённая кнопка `+ Add`, старые префиксы, список слотов). Проверяются в каждом модуле; упоминание имени в комментарии тоже считается провалом.
- `PRESENT` — символы, которые обязаны существовать хотя бы в одном модуле.
- `FUNCS` — подстроки в теле конкретной функции; `DUP` — предупреждение, если функция объявлена больше чем в одном модуле.
- `HOOKS_GONE` — удалённые символы фолбек-панели смерти.
- `HOOKS` — каждый литерал `_lib.hook("…")` из `VTKHooks.gd` объявлен в `[hooks]` `mod.txt`; `HOOK_CLASS` — единственная ручная часть. Печатается `HOOKS: N`, и расхождение с `HOOK_COUNT` — провал (иначе переименованный файл отчитался бы нулём). Проверка односторонняя и регистронезависимая, поэтому опечатку в регистре `[hooks]` стенд не поймает.
- `HEX` — литерал `Color("#…")` вне `VTKSurface.gd` валит проверку: палитра живёт только там.
- Отдельный проход ищет NUL во всех `mods/**/*.gd`.

## Хуки в `mod.txt`

```
res://Scripts/Controller.gd = _physics_process
res://Scripts/AI.gd = WeaponDamage, ExplosionDamage, Death
res://Scripts/Trader.gd = CompleteTask
res://Scripts/Context.gd = Update
res://Scripts/Pickup.gd = Interact
res://Scripts/Interface.gd = ContextTake, ContextSplit, InitializeNotes, InitializeTasks, StartInput, FastTransfer, ContextTransfer, Grab, Release, EnableTools
res://Scripts/Task.gd = _on_complete_pressed
res://Scripts/Death.gd = _ready, _on_load_pressed
res://Scripts/Loader.gd = NewGame, LoadCharacter
res://Scripts/Compiler.gd = Spawn
res://Scripts/WeaponRig.gd = Raycast
```

Автоэкип висит на `Pickup.Interact()` (pre/post), а не на дельте инвентаря: при перекладывании игра временно пересобирает узлы, и дельта это ловила. Оба хука void → колбэки без `_result` (см. `t_post_callback_arity`). Take/Split в слоте экипировки — replace-хуки `interface-contexttake`/`interface-contextsplit` (`skip_super` только когда `contextGrid == null`).

## Тесты

`.check/project/tests/vostok-toolkit/`: `test_blasts`, `test_composite`, `test_config`, `test_data`, `test_death_gate`, `test_deposits`, `test_draft`, `test_equip`, `test_feed`, `test_hooks`, `test_items`, `test_look`, `test_mines`, `test_notes`, `test_picker`, `test_razor`, `test_seasons`, `test_session`, `test_spawn`, `test_travel`.

- `test_hooks.gd` запускает тело на первом кадре (`process_frame`): `_on_restart_pressed` делает `get_node_or_null("/root/Loader")`, а абсолютный путь работает только из активного дерева.
- `t_post_callback_arity` держит список арностей post-колбэков; `t_kill_event`/`t_explosion_kill`/`t_mine_kill`/`t_kill_distance_from_player_body` — киллы, мины и дистанцию; `_die_native` повторяет ванильный порядок: урон → pre → `dead = true`.
- `test_death_gate.gd` — предикат `death_is_lethal` и событие в pre; `test_blasts.gd` — кольцо; `t_hud_shared` в `test_feed.gd` — общие части HUD; `t_slot_list_shared` в `test_picker.gd` — оба контракта слотов.
- `check.ps1` находит все `test_*.gd` в этой папке автоматически.
