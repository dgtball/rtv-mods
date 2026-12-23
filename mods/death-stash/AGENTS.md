# Death Stash (`death-stash`) — local notes

Mod that saves player loot on a non-permadeath death into a recoverable stash crate.

## Layout

- `mods/death-stash/mods/DeathStash/` — scripts packed into the `.vmz` as `DeathStash`.
- Player-facing docs: `README.md`, `CHANGELOG.md`. Version lives only in `mod.txt`.

## Hooks

- `res://Scripts/Loader.gd = ResetCharacter` — `pre` hook (`loader-resetcharacter`): capture death snapshot and place stash before the normal respawn/reset flow.
- `res://Scripts/LootContainer.gd = Interact` — `pre` hook (`lootcontainer-interact`): only for crates marked as death-stash crates; handles opening the stash UI.
- `res://Scripts/LootContainer.gd = Storage` — `post` hook (`lootcontainer-storage`): sync stash state after storage interactions.

## Runtime data / assets

- Save file: `user://death_stash_save.tres` (a `DeathStashState` resource holding `Array[SlotData]`).
- Container scene: `res://Assets/Crate_Wood/Crate_Wood.tscn`; its meshes are hidden and replaced by a tombstone visual built at runtime from `mods/DeathStash/Tombstone.obj` + `TombstoneStone.webp` (model source: Sketchfab "Tombstone - Low poly (medieval)", CC0, https://sketchfab.com/3d-models/tombstone-low-poly-medieval-cc0-e50d6d4df6104b4880fdfd9b5111d1f9). The loader projects UVs triplanarly for the stone texture.
- Marker pattern reused/adapted from `referens/CorpseMarker.vmz`.

## Behavior notes

- Non-permadeath deaths only.
- Stash contains three tabs: Inventory / Equipment / Furniture (default: Inventory).
- MCM option controls whether to keep only the last stash (default) or keep all stashes.

## Verification

- Tests: `powershell -NoProfile -ExecutionPolicy Bypass -File .check\check.ps1` (add `-Godot <path>` if Godot 4.6.3 is not on PATH).
- Manual test checklist:
  1. Die with permadeath off: stash crate appears at death location.
  2. Marker is visible and points to the stash.
  3. Interact opens stash with Inventory/Equipment/Furniture tabs; Inventory is default.
  4. Recover items from each tab; state persists after save/load.
  5. With "keep only last stash" enabled (default), a new death replaces the previous stash; with it disabled, older stashes remain.
  6. Permadeath death does not create a recoverable stash.
