# ThermalVTK (`thermal-vtk`) — архитектура и грабли

Мод лежит в `mods/thermal-vtk/mods/ThermalVTK/`, автолоад — `ThermalVTK` (`mod.txt`). Внутри `.vmz` папка называется `ThermalVTK`.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `ThermalVTK.gd` | автолоад: MCM, состояние, кадровый апдейт, установка оверлея |
| `VTKNVG.gd` | владеет жизненным циклом палитры, пушит стопы и дневной гейн, применяет конфиг |
| `VTKRender.gd` | координатор рендера: маска ESP-слоя камеры, CompositorEffect палитры, ESP overlay SubViewport |
| `VTKPaletteEffect.gd` | `CompositorEffect` POST_TRANSPARENT: полноэкранная палитра 3D-кадра |
| `VTKPalettes.gd` | четыре палитры и их стопы |
| `VTKDaylight.gd` | Legacy daylight model, not used by the current simple NVG profile. |
| `VTKOutline.gd` | контуры ESP и кольца на ESP-дубликатах |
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
| `TVKPaths.gd` | жёсткие пути игры и `mod_version()` |

## Хуки

```
res://Scripts/AI.gd = "Activate, Deactivate, ChangeState, PlayFire, PlayCombat, PlayIdle, PlayFootstep, PlayReload, Grenade"
```

Все перечисленные методы `AI.gd` — void, поэтому post-колбэки идут без `_result` (общее правило в корневом `AGENTS.md`). `AI.Death` намеренно не хукается: RTV Mini HUD считает неизвестный ему `ai-death-post` поводом выключить счётчик киллов до конца запуска, а ESP и так читает флаг `dead` узла. Хуки регистрируются best-effort (`VTKESP._register_hooks`), пока `RTVModLib` не готов; до этого работает polling-фолбэк.

## Палитра мира

`VTKPaletteEffect.gd` — `CompositorEffect` на камере в `POST_TRANSPARENT`: палитризует полный 3D-кадр (включая декали и прозрачный мир) через compute-проход по цветному буферу. `VTKRender.gd` ставит/снимает эффект и держит маску ESP-слоя камеры.

ESP-контуры и мины рисуются как дубликаты `MeshInstance3D` на выделенном ESP-слое (бит 20) с `material_override`; исходные меши не трогаются. Основная камера исключает ESP-слой из cull mask, а отдельный overlay `SubViewport`/`Camera3D` (тот же world, `own_world_3d=false`, прозрачный фон) рендерит только ESP-слой и выводится `TextureRect` в `CanvasLayer` ниже HUD/NVG. Так ESP/мины остаются точных цветов поверх палитризованного мира.

Кадр перед рампой переводится гаммой 1/2.2. Четыре палитры (Classic/Amber/Forest/Ice) требуют визуального ретюна стопов. Classic — эталон; Forest/Ice держат прежнюю яркость каждого стопа, но верхние стопы сдвинуты по оттенку; Amber — натуральный янтарь. `paletteStrength` удалён: палитра всегда полная.

NVG uses a simple fixed profile: `_refresh_input_gain()` sets input gain from `set_world` (clamped), with no day/night compensation, snow/day trims, or exposure normalization. `_reset_daylight()`/`refresh_daylight_now()` remain as minimal scene/reset hooks and keep gain stable.

PIP-камеры прицелов — отдельный контракт: эффект и маска ESP-слоя должны ставиться и на PIP-камеры, иначе мир/ESP в прицеле теряют контракт. Требует in-game проверки.

## NVG-оверлей

Ванильный `ShaderMaterial` NVG не трогается: ваниль держит его tint/show/hide/exposure. `VTKNVG.gdshader` отвечает только за тон, шумы и очки.

Установка событийная: `node_added`/`_reseed` находят ванильный `NVG.gd`, `.shader` подменяется по инспекции. Если `Overlay` ещё не готов (await-based `_ready` ждёт ~0.1 c), добор идёт следующим `node_added` под найденным NVG-корнем (`_deferred_check` → `_try_install_shader`), без кадрового бюджета. Установка повторяется только при пересборке карты.

Кадровая покраска выходит рано, когда `set_thermal` или `gameData.NVG` выключены; при off работает только дешёвый `_off_frame_upkeep`. `node_added` батчится в `_pending` и разбирается раз за кадр первой строкой `_process`.

Кэш фракции живёт в записи бота (`friendly_resolved`); свип мешей — по смене `child_count`.

## ESP и контуры

`VTKOutline.refresh` пишет юниформы в оба материала цепочки (`entry["mat"]` и `entry["ring"]`). `refresh` сам сохраняет флаги `xray`/`depth_bypass` при смене материала; `apply` садит юниформы в том же кадре вызовом `refresh`. `_recollect` пересобирает список мешей только по смене `child_count`. Контуры живут на ESP-дубликатах (`material_override` на дубликате, ESP-слой 20), исходные `material_overlay` не пишутся. `clear` на неизвестном id молча выходит; `clear_all` — это `clear_not_in({})`.

Дистанция контура и дистанция мин считаются от одной точки — `gameData.playerPosition` (как `VTKNVG` и ваниль); группа `Player` — фолбэк. MSAA мод не выставляет.

## PIP-оптика и `VTKWeaponOcclusion`

PIP-оптика (ACOG/HMR/VDU) держит отдельный `SubViewport` со своей камерой. Palettization идёт CompositorEffect'ом, поэтому PIP-камерам нужен тот же эффект и та же маска ESP-слоя; это отдельный контракт, проверять в игре.

Корпус оптики ванильно прозрачный (`Scope.gdshader` пишет `ALPHA = 1.0`). `VTKWeaponOcclusion` находит поверхности со `Scope.gdshader` под `Attachments` и ставит рантайм-копию шейдера без строки `ALPHA = 1.0;`. Это нужно пересмотреть после in-game спайка CompositorEffect: если POST_TRANSPARENT даёт нужный результат без патча, патч можно убрать, но только с подтверждением.

`Mask`, `Objective`, ретика и `Alpha`-труба не трогаются. `set_scope_mode` — no-op. `_reset` возвращает ванильные материалы. Если строки `ALPHA = 1.0;` в шейдере нет (апдейт игры), патч не применяется, а в debug-лог уходит строка.

ESP внутри PIP-линзы остаётся точных цветов — это требование, а не баг.

## Настройки и отладочные клавиши

- F6 - palette cycle, F8 - ESP panel, F9 - simple NVG status panel, F10 - NPC state debug cycle when debug log is on.
- F9 panel is read-only status (no daylight tuning).
- `NPC labels` выключены по умолчанию (`VTKSettings.npc_labels`, `VTKESP.p_npc_labels`, MCM-дефолт); рисуются только при включённом debug log.
- F10 ищет бота по телу/голове в экранных координатах и липко держит назначенное состояние до следующего F10.
- `ThermalVTK._apply_defaults()` — это `_mcm_apply(ConfigFile.new())`: установка без MCM впервые получает дефолты всех модулей.
- Тумблер мин применяет `VTKNVG.apply_config` через `set_mines`.
- `TVKPaths.gd` — единственный читатель версии мода (`VERSION_FILE` + `mod_version()`). Версия только отображается.

## Тесты

`.check/project/tests/thermal-vtk/`: `test_daylight`, `test_daylight_runtime`, `test_debug`, `test_esp`, `test_labels`, `test_nvg`, `test_optic`, `test_outline`, `test_palettes`, `test_preset`, `test_profile`, `test_render`, `test_settings`, `test_shaders`, `test_states`, `test_stats`, `test_tracker`, `test_weapon`.

Контракты рендера/слоя — в `test_render.gd`. PIP-патч держат `t_scope_body_leaves_transparent_pass`, `t_other_optic_surfaces_keep_vanilla_materials`, `t_patch_restores_on_reset`, `t_resweep_repairs_a_reassigned_material`, `t_shader_without_alpha_is_left_alone` в `test_weapon.gd`. `check.ps1` находит все `test_*.gd` в этой папке автоматически.
