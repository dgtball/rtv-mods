# Freeze for JCM (`jcm-freeze`) — архитектура и грабли

Мод лежит в `mods/jcm-freeze/mods/jcm-freeze/`. Зависит от `juuzoz-jcm` и `doinkoink-mcm` (`[dependencies]`). Внутри `.vmz` папка называется `jcm-freeze`.

## Карта скриптов

| Скрипт | Назначение |
|---|---|
| `Main.gd` | автолоад `jcmFreeze`: заморозка NPC, транспорта и времени, горячие клавиши |
| `FreezeMCM.gd` | автолоад `jcmFreezeMCM`: биндинги клавиш и их сохранение |

Константы режимов — `NPC_ID`, `VEHICLES_ID`, `TIME_ID`; вкладка времени — `TIME_TAB = "World"`. Чистые помощники (`matches_key`, `step_hhmm`) статические и покрыты headless-тестами, поэтому их нельзя тащить в код, которому нужна сцена.

## Хуки

```
res://Scripts/AI.gd = _physics_process
res://Scripts/BTR.gd = _physics_process
res://Scripts/Helicopter.gd = _physics_process
res://Scripts/Police.gd = _physics_process
res://Scripts/Bus.gd = _physics_process
res://Scripts/Simulation.gd = _process
```

Заморозка — это остановка тика: у NPC перестаёт идти AI (анимации, патрули, атаки), у BTR/вертолёта/полицейской машины/автобуса торговца — движение и звук. Ракеты вертолёта продолжают лететь; замороженный вертолёт не убирается со сцены, пока его не разморозить.

## Клавиши и MCM

Ключи MCM: `freezeNpcKey` (дефолт Numpad 4), `timeBackKey` (`,`), `timeForwardKey` (`.`), `pauseTimeKey` (`Z`). Сигнал `bindings_changed` оповещает MCM/UI о смене биндинга. Хоткеи игнорируются, пока открыто меню, настройки или текстовое поле.

Шаги времени: 1 час, Shift — 10 часов, Ctrl — 1 день; Ctrl+Shift не двигает время. Шаги работают только при включённом **Time Scale**; сам тумблер время не меняет. Пауза — отдельный тогл **Pause Time** во вкладке World: она не зависит от Time Scale, хоткеи Ctrl+Shift+Pause переводят тогл через `set_enabled`, тост «Time paused/resumed» стреляет из колбэка тогла. Пауза принудительно выключается при старте и не переживает перезапуск; биндинги и остальные тумблеры сохраняются между сессиями.

## Тесты

`.check/project/tests/jcm-freeze/`: `test_time_keys`, `test_mcm_keys`, `test_time_freeze`, `test_time_input`, `test_time_feedback`, `test_time_hint`. `check.ps1` находит все `test_*.gd` в этой папке автоматически.
