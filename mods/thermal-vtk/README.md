# ThermalVTK

**Version:** 2.11.29

Standalone NVG / thermal-vision mod for Road to Vostok. It is the thermal
feature of Vostok Toolkit, packaged on its own.

> **Do not run this together with Vostok Toolkit.** Both mods patch the same
> in-game NVG material and will fight over it. Install one or the other.

## What it does

- Replaces the night-vision picture with a thermal view that recolours the
  whole world and your weapon in one pass. Optics, NPC highlights and mine
  markers keep their own exact colours.
- NPCs are highlighted on the character by awareness state (idle, in combat,
  defending); friendly Nomads get a small marker. Highlights stay hidden
  behind walls by default. The optional *X-ray Triggers* setting briefly
  reveals them after gunfire, voices, footsteps, reloads, pain cries or
  grenades. Bodies cool and fade after death.
- Mines light up while thermal vision is on.
- Four world palettes (Classic, Amber, Forest, Ice) cycle with a hotkey
  (default F6). Daylight compensation keeps detail in bright sun and snow while
  night stays close to the unmodified night vision; *Highlight softness* bends
  the brightest snow and sky down so they keep texture.
- A hotkey turns the thermal layer on and off; both hotkeys can be rebound in
  the mod menu.
- With the debug log enabled, live panels (default F8 for NPC highlights, F9
  for the thermal image) let you tune the picture in game. They pause the game
  and keep changes for the current session only. F10 cycles the highlighted
  state of the NPC under the crosshair when the debug log is on.

## Install

1. Copy `ThermalVTK.vmz` into the game's `mods` folder.
2. Make sure Mod Configuration Menu is installed.
3. Open the MCM menu, set `ThermalVTK` up (bind the toggle hotkey there).

## Build (from the repo)

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod thermal-vtk
```
