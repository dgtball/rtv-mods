# Road to Vostok mods

Road to Vostok mods live in one repository so they share the same layout and build tools.
Each folder under `mods/` is a **separate mod**: they are packed into
separate `.vmz` archives and can be installed on their own — there is no shared runtime.

| Mod | What it does | Version | README |
|---|---|---|---|
| **Vostok Toolkit** (`vostok-toolkit`) | Loadout presets, dynamic seasons, partial task hand-in, Notes icon rows, kill stats and killfeed with mine kills, fast travel | 5.7.7 | [mods/vostok-toolkit/README.md](mods/vostok-toolkit/README.md) |
| **ThermalVTK** (`thermal-vtk`) | Standalone thermal vision / NVG overlay with heat glow and ESP, plus in-game tuning panels | 2.11.32 | [mods/thermal-vtk/README.md](mods/thermal-vtk/README.md) |
| **Gimme the Loot** (`gimme-the-loot`) | Per-instance rarity tiers and affixes for looted weapons, clothing and gadgets | 1.3.1 | [mods/gimme-the-loot/README.md](mods/gimme-the-loot/README.md) |
| **Freeze for JCM** (`jcm-freeze`) | Freezes NPCs, the BTR and the helicopter on demand (JCM addon) | 1.4.4 | [mods/jcm-freeze/README.md](mods/jcm-freeze/README.md) |
| **Knife or Pistol** (`knife-or-pistol`) | Third weapon slot: the knife slot takes a knife or a pistol, and the pistol works normally when drawn | 1.0.1 | [mods/knife-or-pistol/README.md](mods/knife-or-pistol/README.md) |
| **Stop Spitting** (`stop-spitting`) | Stops the nomads from spitting by removing the two spit clips from their idle voice | 1.0.0 | [mods/stop-spitting/README.md](mods/stop-spitting/README.md) |
| **Battery Extractor** (`battery-extractor`) | Removes batteries from electronics through the context menu and adds them to your inventory | 1.0.0 | [mods/battery-extractor/README.md](mods/battery-extractor/README.md) |
| **More Cat Food** (`more-cat-food`) | Swaps beef for cat food on a few maps and may add some cat companions | 1.1.0 | [mods/MoreCatFood/README.md](mods/MoreCatFood/README.md) |
| **SkyWatch** (`skywatch`) | Day/weather/time line under the FPS counter | 0.2.0 | [mods/skywatch/README.md](mods/skywatch/README.md) |

The mod name and its folder inside the `.vmz` are not always the same (see the table) — this
matters when you place the files by hand.

## Repository layout

- `mods/<slug>/` — one mod: `mod.txt` (metadata + autoload/hooks), `mods/<Folder>/` (the
  scripts that get packed), README/CHANGELOG/AGENTS.
- `dist/` — built `.vmz` archives (created by the build, not tracked in git).
- `pack.ps1` — builds a mod or all mods into `dist/`. Reads `mods.psd1` (the mod
  list and the sets of extensions/ignored extensions) and prints the version it packs.
- `.check/check.ps1` — local headless parse/compile gate (Godot 4.6.3, no game launch).

Mods with `VersionFile = $true` in `mods.psd1` (`vostok-toolkit`, `thermal-vtk`,
`gimme-the-loot`) also carry a generated `version.txt` next to their scripts.

## Build

Requires PowerShell 5.1 (Windows) and Python 3 for the checks.

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -All          # all archives
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod thermal-vtk
```

Archives land in `dist/` and use the names below, so they drop straight into the game's
`mods/` folder:

| Mod | Archive |
|---|---|
| Vostok Toolkit | `dist/VostokToolkit.vmz` |
| ThermalVTK | `dist/ThermalVTK.vmz` |
| Gimme the Loot | `dist/GimmeTheLoot.vmz` |
| Freeze for JCM | `dist/Freeze.vmz` |
| Knife or Pistol | `dist/KnifeOrPistol.vmz` |
| Stop Spitting | `dist/StopSpitting.vmz` |
| Battery Extractor | `dist/BatteryExtractor.vmz` |
| More Cat Food | `dist/MoreCatFood.vmz` |
| SkyWatch | `dist/SkyWatch.vmz` |

The build writes `version.txt` next to each mod's scripts for mods that ship it (Vostok Toolkit,
ThermalVTK and Gimme the Loot) and keeps the `**Version:**` line of that mod's README in sync.
Shipped GDScript is stripped of comments and blank lines; the sources in this repository are
untouched.

To verify the scripts before/after a change:

```powershell
py -3 .check\layout_check.py
powershell -NoProfile -ExecutionPolicy Bypass -File .check\check.ps1
```

`check.ps1` fails when it finds `SCRIPT ERROR` / `Parse Error` / `Invalid call`, when
`tests passed` is missing, or when the exit code is non-zero.