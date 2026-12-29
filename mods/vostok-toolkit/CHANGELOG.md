# Changelog

## [5.8.4] - 2026-12-29

### Fixed

- VTK kill counter, SkyWatch and kill feed now sit under mod panels, like the vanilla HUD, instead of covering them.
- Driver teleport now places you at the next bus stop on his route so you can board the bus when it pulls up.

## [5.8.3.15] - 2026-12-29

### Changed

- Renamed the remote trade state label to "Call" and removed the tooltip on trade buttons.
- Teleporting to Hunter or Driver now waits for their event to start and places you right next to the trader.

## [5.8.3.14] - 2026-12-29

### Fixed

- Remote trade windows now show the trader's goods instead of an empty grid.
- Remote calls are limited to the game's actual trader schedule: traders appear on their unlock days, Driver on Wednesdays, Hunter on Saturdays with enough reputation, and stationary traders are away between days 30 and 40.

## [5.8.3.13] - 2026-12-28

### Changed

- Remote trader trade can now be opened from another map when you have a VIRVE radio.

## [5.8.3.12] - 2026-12-28

### Added

- Added a remote trade button next to each trader in Teleport.
- Remote trader trade is available when you have a VIRVE radio and the trader is active.

## [5.8.3.11] - 2026-12-28

### Added

- Added Driver to the trader teleport list on Highway.

### Fixed

- Hunter teleport and remote trade now work for any of his Nomad Gatherings spawn points.
- Hunter and Driver teleport/remote trade are unavailable when the trader is not active.

## [5.8.3.10] - 2026-12-28

### Added

- Added Hunter to the trader teleport list on Village.
- Added a button to open Hunter's trade window without walking up to him while Nomad Gatherings is active.

## [5.8.3.8] - 2026-12-28

### Fixed

- Kill counter and SkyWatch now use the exact same font, size and styling as the game's HUD info.
- Changing the kill feed font size no longer changes the counter or SkyWatch.
- HUD styling is applied even when the game HUD becomes available after the mod loads.

## [5.8.3.6] - 2026-12-28

### Fixed

- HUD is now hidden while a location is loading and no longer shows over the loading screen.
- SkyWatch no longer flickers when opening the map or menu and in shelter.
- SkyWatch text now uses the configured HUD font size, matching the counter and game info.

### Changed

- SkyWatch now stays visible in shelter, showing day and time without the weather segment.

## [5.8.3.5] - 2026-12-27

### Added

- Added a SkyWatch HUD line showing weather, day, and time.
- Added a hotkey to show or hide the VTK HUD (default F2).

### Changed

- Kill counter now uses the same HUD style as the top-left game info, with the format `Killed / Enemies / Nomads`.
- Kill counter and SkyWatch share HUD position settings; kill feed has its own position settings.
- Kill feed distance is shown with a bullet separator.
- HUD and kill feed settings were reorganized.

### Fixed

- SkyWatch line stays below the visible MAP/FPS rows and no longer overlaps the kill feed in the default top-left layout.
- SkyWatch line is hidden in shelter.
- VTK HUD is hidden during location loading and when the vanilla HUD is hidden.


## [5.8.2.5] - 2026-12-25

### Fixed

- The Pin to Notes button on crafting recipes no longer fails to appear.

## [5.8.2.4] - 2026-12-25

### Fixed

- The Pin to Notes button on crafting recipes no longer fails to appear.

## [5.8.2.3] - 2026-12-24

### Fixed

- Notes groups keep their open or closed state when the Notes list refreshes.

## [5.8.2.2] - 2026-12-24

### Changed

- Trader and Crafts groups in Notes start collapsed by default.

### Fixed

- The Deposit button no longer stays visible after completing a task.
- Notes from other traders no longer disappear after switching tabs.

## [5.8.2.1] - 2026-12-24

### Fixed

- Depositing part of a task's items no longer leaves the Start Delivery button active.
- A task is added to Notes automatically after a partial deposit if it was not there yet.
- Pinned crafting recipes are cleared only when starting a new game.

## [5.8.2] - 2026-12-20

### Added

- Crafting recipes can be pinned to Notes, with ingredients that can be marked as set aside.
- Task notes are grouped by trader, and each group can be collapsed or expanded.
- The Crafts block in Notes can be collapsed or expanded.

### Changed

- The ingredient list in Notes now appears before the progress bar.
- Notes groups use Show/Hide buttons and side spacing, matching the crafting list style.
- Pinned crafting notes use the same card style and spacing as trader task cards.

### Fixed

- Pinned crafting notes no longer duplicate when ingredients are marked as set aside.
- Pinned recipes are removed after crafting finishes.
- Pin and Remove buttons now match the size of the original buttons.
- "Add to Notes" no longer becomes active again after stopping delivery when the task is already in Notes.
- Depositing during delivery no longer leaves the delivery button active.
- Recipe card refreshes no longer cause an occasional crafting UI error.
- Start/Stop and Deposit no longer reset the task note buttons.

## [5.7.13] - 2026-12-05

### Fixed

- Add to Notes now stays marked as added after starting delivery, and Remove clears it.
- Depositing part of a task's items now ends delivery mode again, so the task returns to Start Delivery.
- Depositing the last required items now completes the task immediately again, without a second Complete click.
- Depositing a magazine that still has rounds in it now takes the whole magazine again instead of removing a single round.

## [5.7.12] - 2026-12-05

### Fixed

- Take and Split now work for items in equipment slots that do not stack.

## [5.7.11] - 2026-12-05

### Fixed

- Take and Split now work for partial match stacks in equipment slots.


## [5.7.9] - 2026-12-05

### Fixed

- Depositing a magazine that still has rounds in it now takes the whole magazine
  instead of removing a single round, and no longer treats it as a stack of
  magazines.

## [5.7.8] - 2026-12-05

### Changed

- Depositing part of a task's items now ends delivery mode, so the task returns
  to Start Delivery instead of staying in Stop Delivery.
- Depositing the last required items now completes the task immediately, without
  a second Complete click.

## [5.7.7] - 2026-11-29

### Changed

- Barbed-wire damage to NPCs now defaults to 3 HP/s and can be set from 1 to 5 HP/s in MCM.

## [5.7.6] - 2026-11-28

### Changed

- Mine and barbed wire settings are now grouped under a single Hazards category in MCM.

## [5.7.5] - 2026-11-28

### Added

- NPCs can now take damage from barbed wire (MCM toggle, on by default).

## [5.7.4] - 2026-11-23

### Fixed

- The Add to Notes button no longer becomes active again after starting delivery or depositing items for a task.
- Partially deposited task items and task notes no longer get lost after starting a new game in the same session.

## [5.7.3] - 2026-11-16

### Fixed

- Food that froze in winter now thaws after the season changes to spring, summer
  or autumn while dynamic seasons are on, instead of staying frozen in your
  inventory no matter where you are.

## [5.7.2] - 2026-11-16

### Added

- Kill feed has its own headshot icon, redrawn from your sketch.
- The mine icon in the kill feed is now gold, matching the other kill icons.

### Changed

- Mine trigger radius now runs from 1 to 5 m in half-metre steps, defaulting to
  1.5 m (was 3–10 m, default 6 m).

### Fixed

- The half-metre step for mine trigger radius now works in MCM.
- Loadout hotkeys bound to the arrow keys no longer fire when you press a numpad
  navigation key with Num Lock off.

## [5.7.1] - 2026-11-13

### Fixed

- NPCs no longer walk through mines without detonating them. Mine detection now
  uses the AI's ID area (layer 4096) instead of its collision body (layer 2),
  which Godot's physics engine does not track during teleportation-based movement.
- Mine-related kills (both from NPCs and from you shooting a mine) are now
  correctly attributed in the kill feed and kill counter.
- Smoke after detonation works again: a bug in the modloader caused mine hooks
  to never register, so detonation events never reached the smoke subsystem.
  This is now handled directly by the mine detector, without depending on hooks.
- Shooting a mine no longer goes unnoticed: a post-hook on `WeaponRig.Raycast`
  catches hits on mines and records them as your kills.

## [5.7.0] - 2026-11-13

### Added

- Mines appear in the kill feed with their own icon instead of disappearing.
  Shooting a mine that kills an enemy counts as your kill; a mine that goes off
  on its own is credited to the mine and does not add to your count or streak.
- NPCs now trip mines (MCM: NPC-triggered mines and trigger radius).
- A smoke cloud rises after a mine detonates (MCM: Smoke after detonation).

## [5.6.6] - 2026-11-13

### Fixed

- Kill feed distance is now measured from your character, so it matches the
  distance shown by the ESP instead of reading about 20 m too far.

## [5.6.5] - 2026-11-11

### Fixed

- Dynamic seasons no longer jump when the settings menu is opened or closed: a
  new starting season is applied only when you actually pick one, and `Random`
  keeps the season it rolled for the run.
- Turning dynamic seasons off no longer turns itself back on after a map change.

## [5.6.4] - 2026-11-10

### Changed

- Minor internal improvements.

## [5.6.3] - 2026-11-09

### Added

- Exposed a stable observation contract marker (`OBSERVER_CONTRACT`) for
  integrators such as RTV Mini HUD, bumped only when observation semantics
  change.

### Changed

- The kill feed HUD now follows the selected screen position reliably and the
  kill counter stays pinned in the top-left corner; the default feed font size
  is 16.

## [5.6.2] - 2026-11-09

### Added

- Kill feed now shows the shot distance in meters (`… 120m`) for player kills,
  controlled by the new `Show kill distance` setting.
- New session achievement toasts: `New longest kill: Xm` when you beat your
  current best, and `Long shot: Xm` for kills at or above the
  `Long-shot distance` threshold (75–150 m, default 100). The record survives
  map changes and shelter trips and resets on death or a new game.
- `Long-shot distance` and `Show kill distance` exposed in MCM.

### Changed

- The kill counter and feed now use the same font styling even after the HUD
  font size is changed on the fly.
- `Starting season`, `Days per season`, `Dynamic seasons` and `Seasonal colours`
  now apply in the running session when changed in MCM (previously only on a
  new game).

## [5.5.4] - 2026-11-09


- The kill feed block starts at font size 16.

### Fixed

- The HUD position setting now moves the kill counter, streak and feed together
  across all nine screen anchors; the counter no longer stays pinned in the top
  left corner.

## [5.5.3] - 2026-11-09

### Fixed

- Corpses no longer add kills to the counter or the feed: a kill now only counts
  when the hit is confirmed lethal, so a second explosion on a dead body stays
  silent.

## [5.5.2] - 2026-11-07

### Added
- Kill streak and best streak in the kill feed panel.
- Configurable HUD position, offsets and one font size for the whole kill feed block.

## [5.5.1] - 2026-11-06

### Fixed

- A fresh install or an install update no longer hides new MCM settings until you
  press Save: new keys (such as the player name in Kill Feed) are written to
  `config.ini` the moment the mod loads, so they appear in the UI immediately.

## [5.5.0] - 2026-11-06

### Added

- You can set your own name in the mod settings; the kill feed shows it instead of Player.

## [5.4.0] - 2026-11-01

### Changed

- The mod archive is renamed from `Loadouts.vmz` to `VostokToolkit.vmz`.
  Delete the old `Loadouts.vmz` before installing: while both files sit in
  `mods`, the game loads the mod twice (duplicate autoload, hooks and kill
  counter).

## [5.3.13] - 2026-11-01

### Fixed

- A fast-travel trip that fails to load no longer leaves the game thinking you are
  already on the destination map.
- The kill counter no longer resets itself while you are inside a shelter or with
  the HUD switched off.
- Closing the toolkit panel no longer resumes the game while another menu is still
  open.
- A preset that cannot be written to disk now shows an error instead of looking
  saved.

### Changed

- Minor performance improvements.

## [5.3.12] - 2026-11-01

### Fixed

- The kill counter no longer keeps stale counts from a previous run after loading
  a save.
- Item names and icons stay consistent when the item catalogue is rebuilt.
- Seasonal colours in a Dynamic run no longer drift off schedule.
- The game's pause state is restored correctly when closing the toolkit panel.
- Internal file paths are no longer shown in release builds.

### Changed

- Minor performance improvements.

## [5.3.11] - 2026-10-31

### Changed

- Saving a set now shows the saved set right away, so it is clear the set was
  stored.
- Items you receive in a task note now use the same framed cells as the items
  you hand in.

## [5.3.10] - 2026-10-31

### Fixed

- The cassette player can now be picked for the player slot when building a set.

## [5.3.9] - 2026-10-31

### Changed

- Minor performance improvements.

## [5.3.8] - 2026-10-31

### Fixed

- The panel can now be opened with F3 by default, even when the settings menu is not installed.
- The kill counter no longer shows a count from a previous run when it was
  turned off during the restart.
- An item worn in an equipment slot no longer stays highlighted in the
  inventory step after you move the mouse over it.
- Filter chips and the Reset button no longer flash the game's own grey
  highlight on hover.
- Closing the panel no longer unpauses the game when the panel was opened over
  the vanilla pause menu.
- Seasonal colours are no longer left applied when you leave a Dynamic run to
  the main menu.
- The empty presets list no longer shows an internal file path.

## [5.3.7] - 2026-10-31

### Changed

- Minor internal cleanups.

## [5.3.6] - 2026-10-31

### Fixed

- Completed tasks of a trader added by a game update now count as done, so
  their notes no longer stay in Notes forever.
- Days per season is capped at 120, so an edited config can no longer stretch a
  single season forever.

## [5.3.5] - 2026-10-31

### Fixed

- A completed note now leaves Notes while the tab is open, instead of staying
  on screen until you switch tabs.

## [5.3.4] - 2026-10-31

### Fixed

- Saving a set no longer fails silently: if the file cannot be written, you
  see a message and the set stays in the editor.
- Renaming a set is saved in one step, so a crash in between cannot drop it.
- A set file written in an older layout is read as it is instead of being
  moved aside.
- A set that is missing its equipment or inventory half now loads the half it
  still has.
- A completed note now disappears from Notes straight away.
- Handing in task items no longer counts an item that is already being removed
  from the inventory.
- Teleporting no longer leaves you on a map you never reached when loading
  fails.

## [5.3.3] - 2026-10-30

### Changed

- Subcategory filters in the equipment step sit on their own row, so they no
  longer mix with the category chips.

## [5.3.2] - 2026-10-30

### Changed

- The equipment step now lists only the items that fit a slot, sorted into
  Weapons, Clothing, Gear and Hobby.
- The gear step is now called Inventory and sorts the whole catalogue into
  eight groups: Weapons, Ammo & attachments, Clothing, Gear, Medical, Food,
  Tools & sundries and Furniture.
- Unknown item folders no longer create their own filter; the tarp now sits
  with tools and sundries.

## [5.3.1] - 2026-10-30

### Added

- Locked teleport destinations now show a padlock instead of a plain dot.

### Changed

- The panel uses more of a 1080p screen, so the set preview and the Done page show without scrolling.
- Teleport rows are larger and easier to hit.
- The Sets and Teleport tabs sit in the middle of the header and look like tabs instead of buttons.

## [5.3.0] - 2026-10-30

### Changed

- The panel opens as a centered window instead of covering the whole screen.
- The Sets and Teleport tabs moved into the window header, with the version and a close button on the right.
- Card headers share one style, with a small gold tick before the title.
- Teleport cards rearrange into two or three columns to fit the window width.
- The set preview shows equipment and inventory side by side, with the set buttons above them.

### Fixed

- Game notifications such as "Shelter locked" are no longer hidden behind the panel.

## [5.2.3] - 2026-10-30

### Changed

- In the kill feed, a death from an old wound now reads as the victim's name followed by the skull icon.

## [5.2.2] - 2026-10-30

### Fixed

- Kill feed shows a nomad's own name instead of the generic faction label.
- An NPC that dies of an old wound is shown as a skull and its name, without a killer.
- Kills caused by another NPC's wound are no longer credited to the player, and no longer tick the kill counter.

## [5.2.1] - 2026-10-29

### Fixed

- The toolkit no longer writes a Unicode warning to the game log on startup.

## [5.2.0] - 2026-10-25

### Removed
- Thermal vision (NVG overlay, bot/mine heat, nomad marker, winter auto-dim) was removed from the toolkit. It is developed separately in the standalone **ThermalVTK** mod — install it for the feature. Loadouts config keys `thermal_*` / `nvg_*` are dropped on first run of this version.


## [5.1.2] - 2026-10-24

### Changed

- Minor performance improvements and internal cleanup.

## [5.1.1] - 2026-10-17

### Changed

- Seasonal colours now fade in and out smoothly over a few seconds instead of switching instantly.

### Fixed

- A Dynamic run keeps cycling seasons after a death restart instead of turning into a normal run.

## [5.1.0] - 2026-10-17

### Added

- Spring, summer and autumn now look distinct in a Dynamic run: trees, grass and light are recoloured for each season.
- MCM setting to turn the seasonal colours on or off.

## [5.0.1] - 2026-10-17

### Fixed

- Seasons in a Dynamic run now actually change when their time comes.

## [5.0.0] - 2026-10-17

### Added

- A new Dynamic season mode for new runs: seasons cycle on their own as in-game days pass, with the world reacting accordingly (winter cold, frozen food, and so on).
- MCM settings to enable the cycle, pick the starting season, and set how many days each season lasts.

## [4.17.23] - 2026-10-17

### Fixed

- The Restart button on the death screen now appears immediately and reliably (it could previously stay as the vanilla Load Game button).

## [4.17.22] - 2026-10-16

### Changed

- The mod package is about 40% smaller.

### Fixed

- A loadout hotkey can now be reassigned while editing a loadout.
- Stale item deposits from tasks that no longer exist are cleaned up.

## [4.17.21] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.20] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.19] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.18] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.17] - 2026-10-16

### Fixed

- Teleporting no longer rolls the in-game time back to the last world save.

## [4.17.16] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.15] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.14] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.13] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.12] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.11] - 2026-10-16

### Fixed

- In a loadout, decreasing ammo with "−" now steps a whole box at a time and clears the ammo from the set when the last box is taken away, instead of jumping to a single round.
- The "Full" button for ammo cells now reads just "Full"; the extra dot and capacity number that made it stick out of the cell are gone.

## [4.17.10] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.9] - 2026-10-16

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.8] - 2026-10-15

### Changed

- Texts the mod draws inside the game's own interface (the deposit button on task cards and notification messages) are now always in English; only the Loadouts window follows the language setting.

### Fixed

- Your saved presets are no longer lost if the game is closed in the middle of saving; a damaged presets file is recovered from a backup instead of silently emptying the list.
- Depositing items toward a task can no longer take them from you without recording the deposit.

## [4.17.7] - 2026-10-15

### Changed

- Minor performance improvements and internal cleanup.

### Fixed

- Using map travel or shelter teleport with a panel open no longer grabs the item under the cursor.
- Restarting after death is more reliable and no longer overrides the run mode the game applies to the new scene.

## [4.17.6] - 2026-10-15

### Fixed

- Map travel and shelter teleport are more reliable across scene changes.

## [4.17.5] - 2026-10-15

### Fixed

- Depositing items into a task is more robust and no longer interferes with the vanilla task flow.

## [4.17.4] - 2026-10-15

### Fixed

- Kill attribution is more reliable for unusual weapon and explosion kills.

## [4.17.3] - 2026-10-15

### Changed

- The magazine Full/Empty toggle is shorter and fits the gear item's cell.
- Attachments now open from a gear icon in the cell's corner.
- The gear count is centered between − and +; click-to-type amount was removed.

### Fixed

- "Only selected" on the Gear tab no longer lists items already worn in equipment.
- Kill stats got a background so they stay readable in daylight.
- The kill feed no longer appends a number suffix to enemy or Nomad names.

## [4.17.2] - 2026-10-14

### Changed

- Minor performance improvements and internal cleanup.

## [4.17.1] - 2026-10-14

### Added

- Ammo is now added to and stepped by a whole box, with a Full button to top up a stack.
- Click a gear item's number to type an exact amount.
- The magazine Full/Empty control sits below the count and is clearly marked when on.

### Fixed

- Items added on the Gear tab now go to the backpack instead of the equipment slots.

## [4.17.0] - 2026-10-14

### Added
- Weapons in a loadout now show their installed attachments on the preview art.
- Equipment slots that hold a nested item (armor plate, NVG) show a small gear mark.

### Changed
- The remove button on equipment slots moved to the top-right corner and is easier to hit.

## [4.16.5] - 2026-10-14

### Added

- Auto-equip now also applies to equipment taken out of containers, however you move it (double-click, context Transfer, or drag into the inventory).

## [4.16.4] - 2026-10-13

### Changed

- Minor performance improvements and internal cleanup.
- Clearer visual marking for selected attachments and quick-assigned weapon attachments in the equipment view.

### Removed

- The "Spawn into inventory"/"Spawn into catalog" button on loadout gear cells.

## [4.16.2] - 2026-10-13

### Changed
- Minor performance improvements and internal cleanup.

## [4.16.1] - 2026-10-13

### Changed
- The item context menu now uses the game's own hold-to-confirm Delete button instead of the previous one-click Delete.

## [4.16.0] - 2026-10-13

### Fixed
- Take/Split now works on items worn in an equip slot.
- Stackables (e.g. Matches) picked up top up the equipped slot instead of bouncing back into the inventory.
- Rearranging items in the inventory no longer slips them into an equip slot.
- Deposit button font now matches the other task buttons.

### Changed
- Kill-stats HUD and killfeed now use the game's own font.
- Minor performance improvements and internal cleanup.

## [4.15.1] - 2026-10-12

### Added
- Initial public release on Vostok Mods
- Loadout presets with hotkey binding
- Auto-equip: items with slots are equipped on pickup (MCM toggle)
- Matches and other stackables top up the equipped slot without extra clicks
- Better Tasks: completed-quest auto-cleanup, partial hand-in, Notes icon rows
- Thermal vision (NVG): world heat glow, mine highlighting, friendly markers
- Kill stats HUD and dynamic killfeed
- Fast travel between maps, shelters and traders
- Ironman Restart button and the Apartments map
- RU / EN interface language switch in MCM
