# Changelog

## [1.5.0] - 2026-12-24

### Added
- Freeze Vehicle now also stops the trader bus; its engine, drive and road sounds are silenced while frozen and return on unfreeze.
- "Pause Time" toggle on JCM's World tab.
- Freezing or unfreezing vehicles and pausing or resuming time now show a notification.

### Changed
- The pause hotkey now works even when Time Scale is off.
- Paused time never survives a restart: the game always starts with time running.

## [1.4.5] - 2026-12-15

### Added
- Time Scale now has a speed slider (1.0x to 10.0x) to speed up in-game time while enabled.

### Fixed
- Restored the working time-speed controls in the source build.

## [1.4.4] - 2026-11-30

### Fixed
- The time-back, time-forward and pause keys now appear in MCM and can be reassigned without resetting the config file.

## [1.4.3] - 2026-11-29

### Fixed
- Rewinding a day now updates the day shown on the character screen.

## [1.4.2] - 2026-11-29

### Changed
- Time Scale no longer stops time; it only enables the time hotkeys.
- Ctrl+Shift+Pause freezes or unfreezes time without changing Time Scale.
- The Time Scale guide appears only while the toggle is on, and its duplicate tooltip is gone.

## [1.4.1] - 2026-11-29

### Added
- A bottom notification now confirms each time step, and JCM's Day/Time labels update immediately.

### Changed
- Time hotkeys work only while Time Scale is on.
- The Time Scale guide lists step sizes without naming the bound keys.

## [1.4.0] - 2026-11-29

### Added
- "Time Scale" toggle on JCM's World tab freezes and unfreezes in-game time.
- Hotkeys step time back or forward by 1 hour, 10 hours with Shift, or 1 day with Ctrl.
- Ctrl+Shift plus the pause hotkey freezes or unfreezes time; the hotkeys can be reassigned.
- A short guide under the Time Scale toggle explains all time controls.

## [1.3.0] - 2026-11-03

### Added
- Freeze Vehicle now also freezes the police car in place.
- The police car's idle, drive, road, music, and siren loops are silenced while frozen and restored on unfreeze.

### Changed
- Renamed "Freeze BTR & Heli" toggle to "Freeze Vehicle".

## [1.2.0] - 2026-10-19

### Added
- Freezing the helicopter now also mutes its rotor sound, returning it on unfreeze (matching the BTR behavior).

## [1.1.0] - 2026-10-19

### Added
- "Freeze BTR & Heli" toggle on JCM's AI tab: freezes the BTR and the event helicopter in place.
- The BTR's engine, drive, and road loops are silenced while frozen and restored on unfreeze.
- Configurable hotkey (default Numpad 4) to toggle Freeze NPC without opening the menu.

## [1.0.0] - 2026-10-19

### Added
- "Freeze NPC" toggle on JCM's AI tab: stops NPCs in place by halting their AI update.
