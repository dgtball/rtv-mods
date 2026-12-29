# Any Weapon Slots

**Version:** 1.1.0

Make your loadout fit the way you want: carry a rifle and a carbine, put a small
SMG in the knife slot, or use a pistol as a third weapon.

## What it does

- Pistols and SMGs up to 4x2 can go in the primary, secondary, and knife slots.
- Rifles, shotguns, and SMGs from 5x2 to 6x2 can go in the primary and secondary slots.
- The biggest guns (7x2 and 8x2, including bolt-action rifles and the SVD) stay primary-only.
- A gun in the knife slot works like a drawn weapon: draw it with the knife key, fire, aim, reload, and inspect.
- Harmonica can also go in the knife slot (it keeps primary and secondary too) and is drawn and played there like a normal harmonica, without draining arm stamina.
- Pistols and SMGs drawn from the knife slot now drain arm stamina by the same rules as weapons in primary and secondary slots.
- Attachments and magazines work as usual.
- Knives and grenades behave exactly as before.

## Install

1. Copy `AnyWeaponSlots.vmz` into the game's `mods` folder.
2. Enable the mod in the mod loader and start the game.

## Known behavior

- Swapping a magazine by dragging it onto a drawn gun in the knife slot updates the model but skips the magazine animation.
- Do not enable this together with Knife or Pistol: both change the same slots and hooks. This mod detects it and turns itself off, but use one or the other.

## Build (from the repo)

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod any-weapon-slots
```
