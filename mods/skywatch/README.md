# SkyWatch

**Version:** 0.1.2

A small HUD mod that adds a single line under the FPS counter with the weather,
day number, and (when you wear a watch) the time.

## What it shows

- Always: `Weather: [icon] Day: N` (weather icon: clear, overcast, rain, snow in
  winter, storm, wind, aurora, fog).
- With any watch equipped: a clock icon and the time are added (`HH:MM`, 24-hour).
- With a Tactical Watch: the day of the week is also shown and the watch icon changes.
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
