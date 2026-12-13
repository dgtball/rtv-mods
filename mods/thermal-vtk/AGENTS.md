# ThermalVTK (`thermal-vtk`) — архитектура и грабли

Мод лежит в `mods/thermal-vtk/mods/ThermalVTK/`, автолоад — `ThermalVTK` (`mod.txt`). Внутри `.vmz` папка называется `ThermalVTK`.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `ThermalVTK.gd` | автолоад: MCM, состояние, кадровый апдейт, установка оверлея |
| `VTKNVG.gd` | владеет оверлеем: палитра, дневной гейн, подсветка мин |
| `VTKPalettes.gd` | четыре одноцветные палитры (`TINTS`, `OUTPUT`) |
| `VTKDaylight.gd` | дневная модель для гейна канваса; сцена/`load()` не трогает |
| `VTKOutline.gd` | контур ESP: тело, кольцо и alpha-маркер |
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
res://Scripts/AI.gd = "Activate, Deactivate, ChangeState, PlayFire, PlayCombat, PlayIdle, PlayFootstep, PlayReload"
```

Все перечисленные методы `AI.gd` — void, поэтому post-колбэки идут без `_result` (общее правило в корневом `AGENTS.md`). `AI.Death` намеренно не хукается: RTV Mini HUD считает неизвестный ему `ai-death-post` поводом выключить счётчик киллов до конца запуска, а ESP и так читает флаг `dead` узла. Хуки регистрируются best-effort (`VTKESP._register_hooks`), пока `RTVModLib` не готов; до этого работает polling-фолбэк.

## Палитра мира

Палитра живёт в `VTKNVG.gdshader` (canvas_item) и накладывается на уже собранный кадр, поэтому декали и прозрачный мир тоже попадают под неё. Математика BetterNVG: яркость — `max(r, g, b)`, цвет — `normalize(tint) * v * paletteOut`. `VTKPalettes.TINTS` хранит по одному оттенку на режим: Classic (фиолетовый), Amber, Forest (зелёный), Ice (синий); порядок F6 `0..3` не менялся, `OUTPUT = 0.7`. Пятиступенчатой рампы и полноэкранного spatial-квада больше нет.

Перед палитрой кадр проходит тот же C1-shoulder (`inputKnee`), что и раньше. Гамма `pow(v, 1.0 / 2.2)` не нужна: canvas уже в display space.

Гейн канваса: `base = set_world * _snow_trim * _day_trim * exposure_norm(exposure)`, затем `gain = base * _target_factor()`. `_target_factor()` — это `Daylight.strength_factor(Daylight.night_gate(_factor_a, _sun_down), strength)`, где strength обнуляется при выключенной дневной компенсации. Дневная модель по-прежнему one-sided: `FLOOR = 0.12`, `TARGET = 0.22`, ночь не трогается. `daylight_compensation`, `daylight_strength`, `highlight_knee`, снежный/дневной трим и нормировка экспозиции сохранены. Тирoв `tonemap_exposure`/`tonemap_white` из BetterNVG нет.

## Точные цвета ESP и мин

ESP-контуры и подсветка мин должны оставаться точных цветов в любой палитре. Поэтому их материалы несут `next_pass` с `VTKEspMark.gdshader` / `VTKEspMarkXray.gdshader`: `blend_sub`, `ALBEDO = vec3(0.0)`, `ALPHA = 1.0`. Этот проход вычитает альфу кадрового буфера ровно по силуэту, не меняя видимый цвет. Canvas читает `screen_texture.a < 0.9` и для таких пикселей возвращает исходный `pixelColor.rgb`. Проверка включена только при `espGuard = true`, а флаг ставит `ThermalVTK._sync_nvg_esp()` из `_esp.contour_layer or _esp.xray_layer`: при выключенном ESP случайная прозрачная геометрия не проходит мимо палитры.

LOS-маркер повторяет ручное сравнение линейных глубин кольца (`hint_depth_texture` + `INV_PROJECTION_MATRIX` + `discard`), поэтому стена скрывает и маркер. X-ray-маркер идёт сквозь стены вместе с телом/кольцом. Мины используют LOS-маркер на обоих материалах (обычном и scoped), поэтому выбранный игроком цвет не подменяется.

## NVG-оверлей

Ванильный `ShaderMaterial` NVG не трогается: ваниль держит его tint/show/hide/exposure. `VTKNVG.gdshader` отвечает за палитру, тон, шумы, очки и `nvgWhite`. `VTKNVG._apply_uniforms()` пушит `paletteTint`, `paletteOut`, `inputGain`, `inputKnee`, `espGuard`, `noise`, `thermalMode`, `nvgWhite`.

Установка событийная: `node_added`/`_reseed` находят ванильный `NVG.gd`, `.shader` подменяется по инспекции. Если `Overlay` ещё не готов (await-based `_ready` ждёт ~0.1 c), добор идёт следующим `node_added` под найденным NVG-корнем (`_deferred_check` → `_try_install_shader`), без кадрового бюджета. Установка повторяется только при пересборке карты.

Кадровая покраска выходит рано, когда `set_thermal` или `gameData.NVG` выключены; при off работает только дешёвый `_off_frame_upkeep`. `node_added` батчится в `_pending` и разбирается раз за кадр первой строкой `_process`.

Кэш фракции живёт в записи бота (`friendly_resolved`); свип мешей — по смене `child_count`.

## ESP и контуры

`VTKOutline.refresh` пишет юниформы в оба материала цепочки (`entry["mat"]` и `entry["ring"]`). `refresh` сам сохраняет флаги `xray`/`depth_bypass` при смене материала; `apply` садит юниформы в том же кадре вызовом `refresh`. `_recollect` пересобирает список мешей только по смене `child_count`. Контуры живут на исходных мешах как `material_overlay` (ESP-дубликатов больше нет), приоритеты 20/21, alpha-маркер — в `ring.next_pass`. `clear` на неизвестном id молча выходит; `clear_all` — это `clear_not_in({})`.

Дистанция контура и дистанция мин считаются от одной точки — `gameData.playerPosition` (как `VTKNVG` и ваниль); группа `Player` — фолбэк. MSAA мод не выставляет.

## PIP-оптика и `VTKWeaponOcclusion`

PIP-оптика (ACOG/HMR/VDU) держит отдельный `SubViewport` со своей камерой. Палитра теперь canvas-проход по финальному кадру, поэтому PIP-линза попадает в неё как часть кадра; отдельный CompositorEffect больше не ставится. Контракт цветов ESP/мин внутри линзы держится тем же alpha-маркером, но требует in-game проверки.

Корпус оптики ванильно прозрачный (`Scope.gdshader` пишет `ALPHA = 1.0`). `VTKWeaponOcclusion` находит поверхности со `Scope.gdshader` под `Attachments` и ставит рантайм-копию шейдера без строки `ALPHA = 1.0;`. Это отдельный контракт, не связанный с палитрой; менять его без in-game подтверждения нельзя.

`Mask`, `Objective`, ретика и `Alpha`-труба не трогаются. `set_scope_mode` — no-op. `_reset` возвращает ванильные материалы. Если строки `ALPHA = 1.0;` в шейдере нет (апдейт игры), патч не применяется, а в debug-лог уходит строка.

ESP внутри PIP-линзы остаётся точных цветов — это требование, а не баг.

## Настройки и отладочные клавиши

- F6 - palette cycle, F8 - ESP panel, F9 - live tuning panel (world brightness, highlight softness), F10 - NPC state debug cycle when debug log is on.
- `NPC labels` выключены по умолчанию (`VTKSettings.npc_labels`, `VTKESP.p_npc_labels`, MCM-дефолт); рисуются только при включённом debug log.
- F10 ищет бота по телу/голове в экранных координатах и липко держит назначенное состояние до следующего F10.
- `ThermalVTK._apply_defaults()` — это `_mcm_apply(ConfigFile.new())`: установка без MCM впервые получает дефолты всех модулей.
- Тумблер мин применяет `VTKNVG.apply_config` через `set_mines`.
- `TVKPaths.gd` — единственный читатель версии мода (`VERSION_FILE` + `mod_version()`). Версия только отображается.

## Тесты

`.check/project/tests/thermal-vtk/`: `test_daylight`, `test_daylight_runtime`, `test_debug`, `test_esp`, `test_labels`, `test_nvg`, `test_optic`, `test_outline`, `test_palettes`, `test_preset`, `test_profile`, `test_settings`, `test_shaders`, `test_states`, `test_stats`, `test_tracker`, `test_weapon`.

Палитру держат `test_palettes.gd` (четыре оттенка, clamp, `output() == 0.7`), `test_shaders.gd` (`max()`-яркость, `normalize(paletteTint)`, alpha-маркеры, отсутствие рампы/квада) и `test_nvg.gd` (юниформы канваса, `set_esp_guard`, маркер на минах). PIP-патч держат `t_scope_body_leaves_transparent_pass`, `t_other_optic_surfaces_keep_vanilla_materials`, `t_patch_restores_on_reset`, `t_resweep_repairs_a_reassigned_material`, `t_shader_without_alpha_is_left_alone` в `test_weapon.gd`. `check.ps1` находит все `test_*.gd` в этой папке автоматически.
