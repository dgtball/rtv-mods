# Changelog

## [0.3.4] - 2026-12-15

### Fixed
- Death stash marker no longer shows through the inventory screen.

## [0.3.3] - 2026-12-15

### Fixed
- Marker settings now update immediately.

## [0.3.2] - 2026-12-15

### Fixed
- Stash settings from the mod menu now apply correctly.

## [0.3.1] - 2026-12-12

### Added
- Added a "Take all" button for stash tabs.
- Added a setting to change how far the death stash marker is visible.
- The death marker now shows the day of death.
- "Take all" on the Equipment tab now tries to equip items automatically.

### Fixed
- The death marker no longer appears in shelters or on other maps for new stashes.

### Changed
- Furniture items taken from the stash no longer break inventory slots.

## [0.2.13] - 2026-12-12

### Fixed
- The death marker no longer appears in shelters or on other maps.
- Taking items from the Furniture tab no longer causes inventory slots to get stuck.

## [0.2.12] - 2026-12-12

### Fixed
- An empty death stash now disappears after you take everything out.

## [0.2.11] - 2026-12-12

### Changed
- Gave the tombstone a more natural stone look.
- The stash is now labeled "Death Stash" when you approach it and in the container window.

## [0.2.10] - 2026-12-12

### Changed
- Replaced the grave marker with a cleaner tombstone model.

## [0.2.9] - 2026-12-12

### Fixed
- The grave marker no longer turns dark/black at close range.

## [0.2.8] - 2026-12-12

### Added
- The grave marker now has an "RIP / Death Stash" inscription on both sides.

### Fixed
- The grave marker no longer turns black when you walk up close to it.

## [0.2.7] - 2026-12-12

### Changed
- The death stash grave marker now has a stone texture and a small base.

## [0.2.6] - 2026-12-10

### Changed
- Adjusted the death stash grave marker size and orientation.

## [0.2.5] - 2026-12-10

### Fixed
- Improved headstone model loading for packed mods.

## [0.2.4] - 2026-12-10

### Fixed
- Improved stash saving when switching tabs and closing the container.
- Reduced inventory glitches when reopening a death stash.

## [0.2.3] - 2026-12-10

### Fixed
- Fixed items being lost when switching stash tabs.
- Fixed container grid layout using the wrong column count.

## [0.2.2] - 2026-12-10

### Changed
- Death stash uses a gravestone model when available.

### Fixed
- Improved gravestone model loading.

## [0.2.1] - 2026-12-10

### Fixed
- Improved gravestone loading fallback.

## [0.2.0] - 2026-12-10

### Changed
- Death stash now uses a gravestone marker object instead of a wooden crate.

### Fixed
- Inventory items no longer open in a broken stacked layout.

## [0.1.17] - 2026-12-10

### Fixed
- Death stash items are placed the same way as normal containers when no saved layout is available.

## [0.1.16] - 2026-12-10

### Fixed
- Death stash items are repositioned after loading so they no longer appear stacked in one spot.

## [0.1.15] - 2026-12-10

### Fixed
- Fixed death stash items being stacked on top of each other when saved item positions were missing.
- Improved item position capture for death stash contents.

## [0.1.14] - 2026-12-10

### Fixed
- Death stash items no longer pile up in the top-left corner when item positions are missing.
- Switching tabs no longer leaves previous tab items behind in the container grid.

## [0.1.13] - 2026-12-10

### Fixed
- Added diagnostics for item grid positions in death stash captures.

## [0.1.12] - 2026-12-10

### Fixed
- Fixed duplicate items when opening a death stash.
- Added item position diagnostics for stacked/stuck stash items.

## [0.1.11] - 2026-12-10

### Fixed
- Fixed death stash items not appearing in the container.
- Prevented failed container refreshes from wiping saved stash contents.

## [0.1.10] - 2026-12-10

### Changed
- Death stash tabs are smaller and aligned to avoid covering the container name.

### Fixed
- Added diagnostics for empty death stash containers.

## [0.1.9] - 2026-12-10

### Changed
- Death stash items are now saved as native game item data instead of a custom JSON format.

### Fixed
- Fixed death stash containers opening empty after a successful capture.
- Improved reliability of saved item contents, including nested attachments.

## [0.1.8] - 2026-12-10

### Changed
- Death stash now uses a wooden crate for more reliable container size.

### Fixed
- Fixed item duplication when opening or changing tabs in the death stash.
- Death stash changes are saved reliably when closing the container.

## [0.1.7] - 2026-12-10

### Fixed
- Changes made inside the death stash are saved while the container is open, so taken items do not return after reopening.
- Added grid-size diagnostics and stronger container width forcing for testing.

## [0.1.6] - 2026-12-10

### Fixed
- Furniture taken from the death stash goes to the furniture catalog instead of the player inventory.

## [0.1.5] - 2026-12-10

### Fixed
- Death stash container uses a larger inventory-sized grid.
- Items taken from the death stash no longer reappear in the container.
- Weapons keep their attached magazines, scopes, and plates in the death stash.

## [0.1.4] - 2026-12-10

### Fixed
- Death stash items are placed into the container grid directly so they appear when opened.
- The container grid is resized toward the inventory layout and items are auto-placed for the stash view.
- Removed a death-stash spawn error caused by setting position before the container entered the scene.

## [0.1.3] - 2026-12-10

### Fixed
- Death stash contents are loaded into the container after opening it.
- Stash contents are no longer lost when the container UI fails to show them.
- Death stash tabs are positioned above the container and the container grid uses the inventory-sized layout.
- The death stash marker no longer lingers after leaving the map.

## [0.1.2] - 2026-12-10

### Fixed
- Death stash is now saved correctly after death.
- The option to keep only the last stash or all stashes is shown in settings.

## [0.1.1] - 2026-12-10

### Added
- After a non-permadeath death, a stash appears at the place you died so you can recover your belongings.
- The stash keeps your backpack, equipped items, and furniture in three separate tabs.
- A marker shows where your death stash is.
- Option to keep only the most recent stash (default) or keep all stashes.
