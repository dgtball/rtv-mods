# Gimme the Loot (`gimme-the-loot`) — архитектура и грабли

Мод лежит в `mods/gimme-the-loot/mods/RoadToLoot/`, автолоад — `RTL` (`RTLBoot.gd`). Внутри `.vmz` папка называется `RoadToLoot`. Шипит `version.txt`.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `RTLBoot.gd` | автолоад: собирает модули, регистрирует хуки, раздаёт конфиг |
| `RTLConfig.gd` | типизированный срез MCM-конфига (`paint_cells`, `show_affix_block`, `freq_mult`, debug-поля) |
| `RTLCategory.gd` | категории (`weapon`/`clothing`/`gadget`/`other`) и профили (`weapon_firearm`, `weapon_melee`, `rig`, …) |
| `RTLPool.gd` | тиры `VANILLA`/`COMMON`/`RARE`/`LEGENDARY` и пулы аффиксов |
| `RTLRoll.gd` | бросок тира и аффиксов; веса контекста (`default`/`rare`/`corpse`/`joker`) |
| `RTLStats.gd` | `KNOWN_STATS` и расчёт итогов |
| `RTLRows.gd` | строки тултипа: чистая логика, без `load()` и путей в игру |
| `RTLText.gd` | подписи статов |
| `RTLAffixPanel.gd` | панель аффиксов из итогов |
| `RTLDisplay.gd` | рамка/тултип предмета |
| `RTLStore.gd` | per-instance данные на предмете |
| `RTLSidecar.gd` / `RTLSidecarIO.gd` | sidecar-мета и её файл |
| `RTLPersist.gd` / `RTLRestore.gd` | сохранение и восстановление после загрузки |
| `RTLWorld.gd` / `RTLWorldCarry.gd` | лут на карте, перенос предметов и пластин |
| `RTLStatsApplicator.gd` | `Node`, применяющий статы к игроку, оружию и гаджетам через хуки |
| `RTLGTLTool.gd` | интеграция в игровое меню Tools |
| `RTLLog.gd` / `RTLDebug.gd` | лог (`user://MCM/gimme-the-loot/gtl.log`) и debug-переключатели |

## Хуки

```
res://Scripts/LootContainer.gd = CreateLoot, AILoot, Storage, Interact
res://Scripts/LootSimulation.gd = SpawnItems
res://Scripts/Item.gd = Initialize
res://Scripts/Loader.gd = SaveCharacter, LoadCharacter, NewGame, LoadShelter
res://Scripts/Interface.gd = Drop, UpdateStats, PlateCheck, HelmetCheck, CasetteConsumption, Open, HideAllTools
res://Scripts/Character.gd = Stamina, Energy, Hydration, Mental, Health, _physics_process
res://Scripts/Damage.gd = _physics_process
res://Scripts/Noise.gd = _physics_process
res://Scripts/WeaponRig.gd = FireEvent, FireInput, Malfunction
res://Scripts/Tooltip.gd = Update, Info
res://Scripts/Flashlight.gd = Consumption
res://Scripts/NVG.gd = Consumption
```

`RTLStatsApplicator` держит эффект на pre/post-хуках. Replace-хуков ровно три и они принадлежат разным владельцам: шум, max HP и `WeaponRig.Malfunction`. Арность post-колбэков — общее правило репозитория (см. корневой `AGENTS.md`).

## Хранение и совместимость

- Аффиксы живут на конкретном экземпляре предмета и переживают подбор, save/load и переход между картами. Вложенные импланты и пластины могут получать `protection` и `Wear`.
- Sidecar-файл — `user://roadtoloot_moddata.json`, временный — `.tmp`, `SIDECAR_VERSION = 4`. Идентичность предмета держится только на мете `rtl_uid`, формат uid — `<file>|<ticks>|<rand>`; пластина — на `rtl_plate`. Позиционные ключи (`Nth item with this file`) и `by_ft` (`file|tier`) идентичностью не являются: v4 их не пишет и на чтении отбрасывает; v2-файлы больше не мигрируются (старые роллы из них не восстанавливаются). Читаются только v3 и v4. При смене формата поднимать версию и писать миграцию, иначе сохранения игроков перестанут восстанавливаться.
- Роллить можно только предметы, для которых `RTLCategory.rollable()` истинно; `RTLStore` отказывает `stamp`/`mirror`/`adopt` для `OTHER` и чистит у них чужую мету/uid при чтении. Это общий барьер, а не проверка в одном пути восстановления.
- `LootSimulation` пересобирает пикапы на каждой загрузке карты, поэтому роллить можно только заново созданные предметы. Форс-таблица зовёт `SpawnItems()` по разу на предмет и оставляет прежних детей — отсюда фильтр `is_stamped` в `RTLWorld.fresh_slots`.
- Лог пишется в `user://MCM/gimme-the-loot/gtl.log`; это MCM-папка мода, не путать с папкой сетов VTK.

## Тесты

`.check/project/tests/gimme-the-loot/`: `test_rtl_applicator`, `test_rtl_category`, `test_rtl_config`, `test_rtl_non_rollable`, `test_rtl_persist`, `test_rtl_plate_carrier`, `test_rtl_plate_inheritance`, `test_rtl_pool`, `test_rtl_reroll`, `test_rtl_roll`, `test_rtl_rows`, `test_rtl_sidecar_identity`, `test_rtl_stats`, `test_rtl_text`, `test_rtl_wear_armor`, `test_rtl_world`, `test_sidecar`, `test_store`; рядом лежат опоры `rtl_probe_save.gd` и `rtl_probe_slot.gd`. `check.ps1` находит все `test_*.gd` в этой папке автоматически.
