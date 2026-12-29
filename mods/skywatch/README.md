# SkyWatch

**Version:** 0.2.1

A small HUD mod that adds a single line under the FPS counter with the weather,
day number, and (when you wear a watch) the time.

## What it shows

- Always: `Weather: Neutral  •  Day N` (weather name; winter rain is shown as Snow).
- With any watch equipped: the time is added (`HH:MM`, 24-hour).
- With a Tactical Watch: the day of the week is also shown.
- No watch means no time and no day of the week, just like the game's own clock.

The line uses the same HUD label style as the map/FPS line and hides together
with the HUD (for example when the inventory is open).

## Position and style

The line is placed under the FPS counter and uses the same HUD label style as the
map/FPS line. No configuration needed.

## Install

1. Copy `SkyWatch.vmz` into the game's `mods` folder.
2. Enable the mod in the mod loader and start the game.

## Build (from the repo)

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod skywatch
```