# Road to Vostok mods

Independent mods for **Road to Vostok**, each in its own folder under `mods/`. They ship as
separate `.vmz` archives and can be installed on their own — there is no shared runtime code.

| Mod | What it does | Version | README |
|---|---|---|---|
| **Vostok Toolkit** (`vostok-toolkit`) | Loadout presets, dynamic seasons, partial task hand-in, Notes icon rows, kill stats and killfeed with mine kills, fast travel | 5.7.7 | [mods/vostok-toolkit/README.md](mods/vostok-toolkit/README.md) |
| **ThermalVTK** (`thermal-vtk`) | Standalone thermal vision / NVG overlay with heat glow and ESP, plus in-game tuning panels | 2.11.0 | [mods/thermal-vtk/README.md](mods/thermal-vtk/README.md) |
| **Gimme the Loot** (`gimme-the-loot`) | Per-instance rarity tiers and affixes for looted weapons, clothing and gadgets | 1.3.1 | [mods/gimme-the-loot/README.md](mods/gimme-the-loot/README.md) |
| **Freeze for JCM** (`jcm-freeze`) | Freezes NPCs, the BTR and the helicopter on demand (JCM addon) | 1.4.4 | [mods/jcm-freeze/README.md](mods/jcm-freeze/README.md) |
| **Knife or Pistol** (`knife-or-pistol`) | Third weapon slot: the knife slot takes a knife or a pistol, and the pistol works normally when drawn | 1.0.1 | [mods/knife-or-pistol/README.md](mods/knife-or-pistol/README.md) |
| **Stop Spitting** (`stop-spitting`) | Removes the two spitting sounds from the nomads' idle voice set | 1.0.0 | [mods/stop-spitting/README.md](mods/stop-spitting/README.md) |
| **Battery Extractor** (`battery-extractor`) | Takes the battery back out of flashlights, NVG and the cassette player with its remaining charge | 1.0.2 | [mods/battery-extractor/README.md](mods/battery-extractor/README.md) |
| **More Cat Food** (`more-cat-food`) | Extra cat food at the feeder and a 60-second OIIA cat dance | 1.0.9 | [mods/MoreCatFood/README.md](mods/MoreCatFood/README.md) |
| **Any Weapon Slots** (`any-weapon-slots`) | Pistols, small SMGs and the Harmonica in the knife slot, 5x2–6x2 guns in the secondary slot, the biggest guns primary-only | 1.1.0 | [mods/any-weapon-slots/README.md](mods/any-weapon-slots/README.md) |
| **SkyWatch** (`skywatch`) | Weather, day number and (with a watch) time line under the FPS counter | 0.2.1 | [mods/skywatch/README.md](mods/skywatch/README.md) |

## Layout

```
mods/<slug>/       one folder per mod
  mod.txt          id, version, autoload, hooks  (slug = id, except MoreCatFood)
  mods/<Folder>/   the scripts that end up inside the .vmz
  README.md        player-facing description
  CHANGELOG.md     release history
  AGENTS.md        mod architecture and local pitfalls (not packed)
  OBSERVER_CONTRACT.md   VTK only: kill-event contract for other mods
CONTEXT.md         shared Godot and game pitfalls (root)
.check/            headless Godot stand: parse check + tests
dist/              built archives (not in git)
pack.ps1           builds all (or one) mod into dist/
mods.psd1          shared mod manifest (build + check)
```

## Building

Requires PowerShell 5.1 (Windows) and Python 3 for the checks.

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -All          # all archives
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod thermal-vtk
```

Archives land in `dist/` and use the names below, so they drop straight into the game's
`mods` folder:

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
| Any Weapon Slots | `dist/AnyWeaponSlots.vmz` |
| SkyWatch | `dist/SkyWatch.vmz` |

The build writes `version.txt` next to each mod's scripts for mods that ship it (Vostok Toolkit,
ThermalVTK and Gimme the Loot) and keeps the `**Version:**` line of that mod's README in sync.
Shipped GDScript is stripped of comments and blank lines; the sources in this repository are
untouched.

The build reads `mods.psd1`; a file whose extension is not in its `PackExtensions` or
`PackIgnoreExtensions` lists stops the build instead of being skipped.

## Checking

```powershell
py -3 .check\layout_check.py
powershell -NoProfile -ExecutionPolicy Bypass -File .check\check.ps1
```

`check.ps1` recursively copies every mod's sources into the headless Godot project under
`.check/project/`, parse-checks each script, and runs every `test_*.gd` it finds under that mod's
test folder. Godot **4.6.3** must be on `PATH`, otherwise pass
`-Godot <path to Godot_*_console.exe>`.

`layout_check.py` guards the Toolkit loadout UI against layout regressions: symbols that must not
come back, symbols that must stay, and the bodies of the functions that carry them.

## License

MIT — see [LICENSE](LICENSE).
