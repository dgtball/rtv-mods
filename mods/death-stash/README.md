# Death Stash

**Version:** 0.3.1

Recovers your belongings after a non-permadeath death.

## What it does

- After you die with permadeath turned off, a stash appears at the place where you died so you can recover your belongings.
- The stash holds your backpack, equipped items, and furniture in three separate tabs. The **Inventory** tab opens by default.
- **Take all** moves items from the current tab. On the **Equipment** tab it tries to equip items first; anything that can't be equipped goes to your inventory.
- A marker shows where your death stash is and the day you died.
- In MCM you can choose whether to keep only the most recent stash (default) or keep all stashes, and set the marker visibility/radius.

## Install

1. Copy `DeathStash.vmz` into the game's `mods` folder.
2. Enable the mod in the mod loader and start the game.

## Build (from the repo)

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1 -Mod death-stash
```
