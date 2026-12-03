# ThermalVTK (`thermal-vtk`) — архитектура и грабли

Мод лежит в `mods/thermal-vtk/mods/ThermalVTK/`, автолоад — `ThermalVTK` (`mod.txt`). Внутри `.vmz` папка называется `ThermalVTK`.

**Не устанавливать вместе с Vostok Toolkit:** оба патчат один и тот же ванильный материал NVG и будут драться за него.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `ThermalVTK.gd` | автолоад: MCM, состояние, кадровый апдейт, установка оверлея |
| `VTKNVG.gd` | владеет квадом палитры, пушит стопы и дневной гейн, применяет конфиг |
| `VTKPaletteQuad.gd` | квад палитры на текущей камере |
| `VTKPalettes.gd` | четыре палитры и их стопы |
| `VTKDaylight.gd` | модель дневного гейна (`quad_gain`, `QUAD_FLOOR`) |
| `VTKOutline.gd` | контуры ESP и кольца |
| `VTKESP.gd` | сбор NPC, дистанции, видимость, X-ray |
| `VTKLabels.gd` / `VTKLabelLayer.gd` | подписи NPC |
| `VTKTracker.gd` | состояние/смерть ботов для контуров и яркости |
| `VTKStates.gd` | состояния awareness |
| `VTKStats.gd` | debug-статистика |
| `VTKOPTIC.gd` / `VTKScopeDebug.gd` | состояние оптики и её отладка |
| `VTKWeaponOcclusion.gd` | патч прозрачного корпуса `Scope.gdshader` |
| `VTKEspPanel.gd` / `VTKLivePanel.gd` | живые панели F8/F9 |
| `VTKDebug.gd` | debug-лог |
| `VTKSettings.gd` | типизированные настройки |
| `VTKShaders.gd` | шейдеры мода |
| `VTKSceneProbe.gd` | проба сцены (MSAA выключен) |
| `VTKPaths.gd` | жёсткие пути игры и `mod_version()` |

## Хуки

```
res://Scripts/AI.gd = "Activate, Deactivate, ChangeState, PlayFire, PlayCombat, PlayIdle, PlayFootstep, PlayReload, Grenade"
```

Все перечисленные методы `AI.gd` — void, поэтому post-колбэки идут без `_result` (общее правило в корневом `AGENTS.md`). `AI.Death` намеренно не хукается: RTV Mini HUD считает неизвестный ему `ai-death-post` поводом выключить счётчик киллов до конца запуска, а ESP и так читает флаг `dead` узла. Хуки регистрируются best-effort (`VTKESP._register_hooks`), пока `RTVModLib` не готов; до этого работает polling-фолбэк.

## Палитра мира

`VTKPalette.gdshader` — полноэкранный spatial-проход одного квада с `hint_screen_texture`: берёт копию кадра после opaque-прохода и раскрашивает мир. Квад висит на текущей камере (`VTKPaletteQuad.gd`), `POSITION` пишется в clip space, `custom_aabb` не даёт вылететь из фрустума, depth не читает и не пишет.

Порядок transparent-очереди: квад мира (-128) → оптика ванили (0/11) → тела и кольца ESP (20/21) и ракушки мин (20). Поэтому прицел остаётся чистым, а контуры и мины — точных цветов и видны в прицеле. Оптика намеренно без палитры.

Прозрачные материалы в Godot 4 вообще не попадают в `screen_texture`: квад после оптики либо закрашивал прицел целиком (`ALPHA = 1.0`), либо делал его полупрозрачным. Второй проход поэтому удалён. `screen_texture` нужна только для яркости мира.

Квад видит линейный до-тонмап кадр, поэтому перед рампой применена гамма 1/2.2. Четыре палитры (Classic/Amber/Forest/Ice) всё равно требуют визуального ретюна стопов. Classic — эталон; Forest/Ice держат прежнюю яркость каждого стопа, но верхние стопы сдвинуты по оттенку, чтобы жар читался как смена цвета; Amber — натуральный янтарь без красной заливки. `paletteStrength` как живой рычаг удалён: палитра всегда полная.

Дневной гейн квада — отдельная модель `VTKDaylight.quad_gain` с `QUAD_FLOOR = 0.50`. Старый пол калибровался под пост-тонмап canvas и душил тепловыделение в линейном кадре. Тримминги `DAY_TRIM`/`SNOW_TRIM` и `_day_factor` остаются на прежней калибровке. Сброс дневной модели (`_reset_daylight`) — только при смене карты: снятие/одевание NVG и переключение daylight в MCM не ресидят его, иначе первый кадр мигал теплом и сразу обрезался.

Ограничение: прозрачные эффекты мира (дым, частицы, стекло), отрисованные после квада, остаются непалитрованными — проверять в игре.

## NVG-оверлей

Ванильный `ShaderMaterial` NVG не трогается: ваниль держит его tint/show/hide/exposure. `VTKNVG.gdshader` отвечает только за тон, шумы и очки.

Установка событийная: `node_added`/`_reseed` находят ванильный `NVG.gd`, `.shader` подменяется по инспекции. Если `Overlay` ещё не готов (await-based `_ready` ждёт ~0.1 c), добор идёт следующим `node_added` под найденным NVG-корнем (`_deferred_check` → `_try_install_shader`), без кадрового бюджета. Ваниль никогда не переприсваивает материал, поэтому per-frame re-inspect не нужен; установка повторяется только при пересборке карты.

Кадровая покраска выходит рано, когда `set_thermal` или `gameData.NVG` выключены; при off работает только дешёвый `_off_frame_upkeep` (чистит мёртвых и лэтчит death clock). `node_added` не дёргает `call_deferred` на каждый узел, а батчится в `_pending` и разбирается раз за кадр первой строкой `_process` (`_drain_pending`): иначе узлы, появившиеся посреди карты, не находились бы, а очередь росла бы всю сессию.

Кэш фракции живёт в записи бота (`friendly_resolved`); свип мешей — по смене `child_count`.

## ESP и контуры

`VTKOutline.refresh` пишет юниформы в оба материала цепочки (`entry["mat"]` и `entry["ring"]`). `refresh` сам сохраняет флаги `xray`/`fill_mode` при смене материала; `apply` садит юниформы в том же кадре вызовом `refresh`. `_recollect` пересобирает список мешей только по смене `child_count`. Все записи `material_overlay` идут через один `_apply_to(meshes, mat)`. `clear` на неизвестном id молча выходит; `clear_all` — это `clear_not_in({})` через `_clear_pool`.

Дистанция контура и дистанция мин считаются от одной точки — `gameData.playerPosition` (как `VTKNVG` и ваниль); группа `Player` — фолбэк. MSAA мод не выставляет: `VTKSceneProbe` держит `MSAA_DISABLED`.

## PIP-оптика и `VTKWeaponOcclusion`

PIP-оптика (ACOG/HMR/VDU) держит отдельный `SubViewport` со своей камерой; квад, будучи ребёнком основной камеры, попадает и в этот вьюпорт, поэтому палитра мира внутри прицела есть.

Корпус оптики ванильно прозрачный (`Scope.gdshader` пишет `ALPHA = 1.0`), а прозрачные материалы в Godot 4 в `hint_screen_texture` не попадают — сам по себе он палитрой не красится, тогда как корпус коллиматора (`Standard.gdshader`, opaque) красится. `VTKWeaponOcclusion` делает ровно одно: находит поверхности со `Scope.gdshader` под `Attachments` и ставит рантайм-копию шейдера без строки `ALPHA = 1.0;`. Визуально ничего не меняется (альфа и так 1.0), но корпус уходит в opaque-проход и палитра перекрашивает его как оружие.

`Mask`, `Objective`, ретика и `Alpha`-труба не трогаются. `set_scope_mode` — no-op: патч от состояния прицела не зависит. `_reset` возвращает ванильные материалы. Если строки `ALPHA = 1.0;` в шейдере нет (апдейт игры), патч не применяется, а в debug-лог уходит строка.

Следствие: при выключенном PIP ванильный depth-барьер маски прячет внутри линзы всё, что рисуется после неё, включая LOS-контуры ESP и мины. ESP внутри PIP-линзы остаётся точных цветов — это требование, а не баг: перекрашивать его палитрой нельзя.

## Настройки и отладочные клавиши

- F6 — палитра, F8 — панель ESP, F9 — `Daylight comp`, F10 — подсветка NPC под прицелом при включённом debug log.
- В F9-панели источник света только Hybrid: ветки Game light и Measured frame вырезаны.
- `NPC labels` выключены по умолчанию (`VTKSettings.npc_labels`, `VTKESP.p_npc_labels`, MCM-дефолт); рисуются только при включённом debug log.
- F10 ищет бота по телу/голове в экранных координатах и липко держит назначенное состояние до следующего F10 (флаг на записи, без таблицы и сохранения).
- `ThermalVTK._apply_defaults()` — это `_mcm_apply(ConfigFile.new())`: установка без MCM впервые получает дефолты всех модулей, а не только NVG.
- Тумблер мин применяет `VTKNVG.apply_config` через `set_mines`; отдельного `_mines_enabled` нет.
- `VTKPaths.gd` — единственный читатель версии мода (`VERSION_FILE` + `mod_version()`). Версия только отображается (MCM `Info`, шапка debug-лога); логика на неё не завязана.

## Тесты

`.check/project/tests/thermal-vtk/`: `test_daylight`, `test_daylight_runtime`, `test_debug`, `test_esp`, `test_labels`, `test_nvg`, `test_optic`, `test_outline`, `test_palettes`, `test_preset`, `test_profile`, `test_settings`, `test_shaders`, `test_states`, `test_stats`, `test_tracker`, `test_weapon`.

PIP-патч держат `t_scope_body_leaves_transparent_pass`, `t_other_optic_surfaces_keep_vanilla_materials`, `t_patch_restores_on_reset`, `t_resweep_repairs_a_reassigned_material`, `t_shader_without_alpha_is_left_alone` в `test_weapon.gd`. `check.ps1` находит все `test_*.gd` в этой папке автоматически.
