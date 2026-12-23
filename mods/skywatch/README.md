# SkyWatch

**Version:** 0.1.1

A small HUD mod that adds a single line under the FPS counter: the current day,
an icon for the weather, and (when you wear a watch) the time and the day of the
week.

## What it shows

- Always: `Day N` and a weather icon (clear, overcast, rain, snow in winter,
  storm, wind, aurora, fog).
- With any watch equipped in the watch slot: the time is added (`HH:MM`, 24-hour).
- With a Tactical Watch: the day of the week is added too.
- No watch means no time and no day of the week, just like the game's own clock.

The line uses the same font and color as the FPS counter and hides together with
the HUD (for example when the inventory is open).

## Settings

Settings are available in the Mod Configuration Menu (MCM). MCM is optional: the
mod works with its defaults without it.

- Enable or disable the line.
- Horizontal and vertical position on screen.
- Font size (`-1` = same as the FPS counter).

## Install

1. Copy `SkyWatch.vmz` into the game's `mods` folder.
2. Enable the mod in the mod loader and start the game.

## Build (from the repo)

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod skywatch
```
