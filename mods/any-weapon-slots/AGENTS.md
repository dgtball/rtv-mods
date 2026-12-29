# Any Weapon Slots (`any-weapon-slots`) — архитектура и грабли

Мод лежит в `mods/any-weapon-slots/mods/AnyWeaponSlots/`, автолоад — `AnyWeaponSlots`. Внутри `.vmz` папка называется `AnyWeaponSlots`.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `AnyWeaponSlots.gd` | автолоад: патч `slots`, проверка конфликта, подмена ножевого слота, алиас `primary` для стамины рук, подгонка иконки |
| `SlotRules.gd` | чистые правила слотов и масштаба иконки |

## Хуки

```
res://Scripts/WeaponRig.gd = _ready
res://Scripts/RigManager.gd = UpdateRig
res://Scripts/Item.gd = UpdateSprite
res://Scripts/Loader.gd = LoadCharacter
res://Scripts/Character.gd = Stamina
```

## Правило слотов

| Группа | Primary | Secondary | Knife |
|---|---|---|---|
| Пистолеты, ПП до 4x2 | да | да | да |
| Оружие 5x2–6x2 (включая дробовик) | да | да | нет |
| 7x2, 8x2 и любое оружие в 3 ряда | да | нет | нет |
| Ножи и гранаты | без изменений | без изменений | без изменений |
| Harmonica (`type = Instrument`, `file = Harmonica`) | сохраняется | сохраняется | дописывается |

Классификация — по `weaponType`, фолбэк — `subtype`; оба значения обрезаются и приводятся к нижнему регистру. У MP7 `subtype` пустой, но `weaponType = SMG`, поэтому он считается ПП.

`size` не меняется. Подгоняется только `sprite.scale`; коэффициент обвесов сохраняется как `applied_scale / vanilla_base`. Увеличивать иконку нельзя, только уменьшать.

В слоты только добавляем, ничего не удаляем. Патч идемпотентен: повторный вызов после `Loader.LoadCharacter` не даёт дубликатов. Правило применяется ко всем `Weapon`-предметам, включая оружие из других модов; предмет без положительного `size` не трогается. Для Harmonica проверяются только `type` и `file` (`size` не используется), `Guitar` и прочие инструменты не патчатся. Алиас в `UpdateRig` по-прежнему работает только для `is_gun`: Harmonica идёт через ванильный `DrawKnife` → `Harmonica_Rig` (`Instrument.gd`), который не читает `primary`/`weaponSlot`.

## Ножевой слот

Логика повторяет `knife-or-pistol`: `WeaponRig._ready` получает `knifeSlot` и его `slotData`, `RigManager.UpdateRig` на время кадра подменяет `gameData.primary` и `primarySlot`, после — восстанавливает. Поэтому оружие в ножевом слоте стреляет, целится, перезаряжается и осматривается.

## Стамина рук в ножевом слоте

Ванильный `Character.Stamina(delta)` тратит `armStamina` только при `gameData.primary || gameData.secondary` и одном из условий (`weaponPosition == 2`, `isAiming`, `isCanted`, `isInspecting`, `overweight`, плавание), а вне расхода регенит. `Character.Stamina` обёрнут модлоадером синхронно, `pre`/`post` получают ровно один аргумент `delta` (`_result` нет). Метод `Instrument.gd` модлоадером не обёрнут.

`character-stamina-pre` ставит `gameData.primary = true` только если `knife == true`, `primary == false`, `secondary == false` и в `caller.rigManager.knifeSlot` лежит `is_gun(itemData)` (`Rules.should_stamina_alias`). `character-stamina-post` сразу возвращает исходное значение (`_stamina_primary_prev`), плюс страховочный возврат в `_process`. Повторный `pre` при активном флаге `_stamina_alias_active` выходит сразу, чтобы не перезаписать `_stamina_primary_prev`. Ванильные цифры расхода/регена и покачивание от `armStamina` в `Noise.gd` не дублируются. Harmonica, ножи и гранаты в ножевом слоте алиас не получают и стамину не тратят. Уборка рига через ванильный `ClearRig()` сама сбрасывает `gameData.knife`/`isAiming`/`isInspecting`, поэтому при пустых руках расход не идёт.

## Конфликт с Knife or Pistol

Оба мода патчат одни и те же `slots` и вешают одинаковые хуки. Если в дереве есть `/root/KnifeOrPistol`, мод печатает одну строку и полностью выключается: без патча и без регистрации хуков. Проверка идёт в отложенном цикле, после готовности фреймворка, а не в `_ready`, потому что порядок автолоадов не гарантирован.

## Известное поведение

- Смена магазина перетаскиванием на достанное оружие в ножевом слоте обновляет модель, но пропускает анимацию магазина.

## Тесты

`.check/project/tests/any-weapon-slots/test_rules.gd` (правила слотов, Harmonica и предикат стамины) и `.check/project/tests/any-weapon-slots/test_stamina.gd` (хуки `Stamina` в автолоаде, регистрация и арность колбэков, запись в `mod.txt`). `check.ps1` находит все `test_*.gd` в этой папке автоматически.
