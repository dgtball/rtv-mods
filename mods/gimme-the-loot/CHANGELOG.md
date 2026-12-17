# Changelog

## [1.3.24] - 2026-12-17

### Changed
- Bonuses recorded by the oldest version of the mod are no longer restored. Gear found with recent versions keeps its bonuses.

## [1.3.23] - 2026-12-17

### Changed
- Reduced the strength of rolled clothing bonuses: insulation, stamina/hunger/thirst/mental drain, movement speed and noise now cap at 20% instead of 25-50%.

## [1.3.22] - 2026-12-17

### Fixed
- Fixed a crash when opening a container holding a damaged item that could not be repaired when the shelter was loaded.

## [1.3.21] - 2026-12-17

### Added

- Extra diagnostic details for broken item slots (slot position, container path, and stack context) to pinpoint where a broken slot comes from.

## [1.3.20] - 2026-12-17

### Added

- Extra diagnostic logging for broken shelter saves and broken item slots, to help pinpoint crash sources that happen after loading.

## [1.3.19] - 2026-12-16

### Fixed
- Prevented an old item's loot bonus from attaching to a different item whose identity could not be read.

## [1.3.17] - 2026-12-16

### Fixed
- Fixed an error when opening a container that held a damaged item saved by an older version.

## [1.3.16] - 2026-12-16

### Fixed
- Fixed a rare case where stored loot could become corrupted and trigger an error when opening a container.

## [1.3.15] - 2026-12-09

### Fixed
- Fixed the GTL affixes panel not opening when Evolve is installed.

## [1.3.14] - 2026-12-06

### Fixed
- Fixed rolls being lost, swapped or duplicated between similar items after saving and loading; affected containers could error when stored or opened.
- Fixed items that cannot roll, such as first aid kits, juice and splints, showing a rarity border and affixes after loading a save.

## [1.3.8] - 2026-12-06

### Fixed
- Fixed false overweight warnings when carried weight was within bonus capacity.

## [1.3.7] - 2026-12-06

### Fixed
- Fixed false overweight warnings when carried weight was within bonus capacity.

### Changed
- Rolled percent affix values now use whole-percent steps for consistent totals.

## [1.3.6] - 2026-12-06

### Fixed
- Fixed false overweight warnings when carried weight was within bonus capacity.

## [1.3.5] - 2026-12-06

### Fixed
- Fixed carry capacity from affixes being lost in some cases and causing overweight warnings.
- Fixed carry capacity and insulation bonuses showing the wrong values in the affix panel.

## [1.3.4] - 2026-12-06

### Fixed
- Fixed carry capacity from affixes not being applied in some cases.

## [1.3.3] - 2026-12-06

### Fixed
- Fixed a rare case where an item without affixes could gain affixes from another dropped item of the same type.

## [1.3.2] - 2026-12-06

### Fixed
- Carry capacity affixes now raise the inventory capacity shown on screen and used by the weight check.

## [1.3.1] - 2026-12-02

### Fixed
- Fixed the overweight warning playing repeatedly when carried weight was within bonus capacity.
- Carry capacity affixes now raise the inventory capacity shown on screen and used by the weight check.

### Changed
- Updated the affix reference in README.

## [1.3.0] - 2026-12-02

### Changed
- Improved loot save and restoration reliability.
- Minor performance and stability improvements.

## [1.2.25] - 2026-12-02

### Fixed
- Fixed a case where items without affixes could break weapon reloading.

## [1.2.24] - 2026-12-02

### Fixed
- Improved loot save reliability to reduce the chance of lost or broken item affixes.

## [1.2.23] - 2026-12-02

### Fixed
- Armor plates no longer lose or inherit affixes when moved in and out of a rig.
- Rig tooltips merge plate protection into one protection line.

## [1.2.22] - 2026-12-02

### Fixed
- Armor plates keep their affixes when inserted into or removed from a rig.
- Rig tooltips show inserted plate affixes reliably.

## [1.2.21] - 2026-12-02

### Changed
- Armor plate affixes now apply to the rig while the plate is inserted and the rig is equipped, and they are shown in the rig tooltip.
- Armor plates now roll only Protection, Wear Resistance, Unbreakable, Max HP, Regen, and Low HP Regen.
- Rigs can no longer roll Protection, Wear Resistance, or Unbreakable.
- Gadget affixes now match the gadget type.

### Fixed
- Plate Unbreakable now protects the rig's condition.

## [1.2.20] - 2026-12-01

### Fixed
- Standalone armor plates found in loot can now roll and show affixes.

## [1.2.19] - 2026-12-01

### Added
- Wear Resistance can now roll on helmets and armor plates.
- Armor plates inside rigs can now roll and keep their own affixes.

### Changed
- Armor plate affixes are shown in the rig tooltip.

## [1.2.18] - 2026-12-01

### Fixed
- The GTL panel now shows the current mod version.
- Walk Speed can now roll on clothing as intended.

## [1.2.17] - 2026-12-01

### Fixed
- The GTL panel now refreshes its stats while it stays open.
- Reopening the inventory with TAB no longer leaves the GTL panel empty.

## [1.2.16] - 2026-12-01

### Changed
- The GTL panel now groups stats into Vitality, Survival, and Loot & Mobility.
- The panel shows the full stat list in each group, including Regen and Low HP Regen.
- Insulation and Frost Resistant are shown in Survival.
- Protection and Battery Save are no longer shown in the panel.

### Fixed
- Protection bonuses from gear no longer stack onto other equipped items during protection checks.

## [1.2.15] - 2026-12-01

### Added
- `Walk Speed` affix for clothing, separate from `Sprint Speed`.

### Changed
- The GTL panel now shows all stats in a compact format: `Before -> After`
  for Insulation, Max HP, Noise, and Capacity; other stats show their current
  value directly.

## [1.2.14] - 2026-11-30

### Changed
- The GTL panel uses a clearer card layout, closer to the smel tool style.
- Insulation is shown as points (for example `+6 pts`) instead of a misleading
  percent total.

## [1.2.13] - 2026-11-30

### Changed
- The GTL panel now shows its title as a centered header, including when no
  affixes are equipped.
- Group headers are easier to distinguish, and group/row text uses clearer
  font sizes.

## [1.2.12] - 2026-11-30

### Added
- A `GTL` button in the inventory Tools panel shows your equipped affix stats
  grouped by Defense, Survival, and Loot & Speed.

## [1.2.11] - 2026-11-30

### Changed
- Minor performance improvements.

## [1.2.10] - 2026-11-29

### Fixed
- `Protection` on helmets and plate carriers works again: taking a hit no
  longer leaves the gear's protection value altered.

## [1.2.9] - 2026-11-29

### Fixed
- `Frost Resistant` now keeps warmth at full during winter instead of letting
  it fall back to freezing between frames.

## [1.2.8] - 2026-11-29

### Fixed
- The unbreakable durability check no longer scans equipped items every frame.

## [1.2.7] - 2026-11-29

### Changed
- Reduced per-frame work when tracking newly created inventory UI elements.

## [1.2.6] - 2026-11-29

### Added
- `Hit Damping` affix for helmets and rigs: reduces the camera shake you take
  from hits. Only newly found gear can roll it.
- `Aim Wobble` affix for weapons: reduces aim wobble while aiming. Only newly
  found weapons can roll it.

### Changed
- `Sanity Drain` has been renamed to `Mental Drain`.
- `Mental Drain` can now roll on the cassette player, in addition to clothing,
  the watch and the map.
- Existing items with the old `Sanity Drain` affix keep working.

## [1.2.5] - 2026-11-28

### Fixed
- Items without affixes no longer pick up another item's affixes after loading
  a save or entering the shelter. Gear you already own keeps its own rolls.

## [1.2.4] - 2026-11-20

### Changed
- Rebalanced affix values: Legendary gear now rolls much stronger bonuses —
  up to +20% damage, +50% wear and low-HP damage, +25% sprint and drain reduction,
  10 kg carry capacity and 0.1 HP/s low-HP regen. Only newly found loot is affected;
  gear you already own keeps the rolls it was found with.

## [1.2.3] - 2026-11-20

### Changed
- Rarity colour choice has been removed from the settings; item rarity borders
  now always use the default blue, purple and gold colours.
- Minor performance improvements.

## [1.2.2] - 2026-11-19

### Added
- `Frost Resistant` affix for Legendary clothing: while worn, you cannot get
  frostbite. Only newly found gear can roll it.

### Changed
- `Max HP` affix now grants 1-5% / 5-15% / 15-30% by tier (was 1% / 2-3% / 3-4%).

### Fixed
- The debug re-roll key now works on repeated presses without having to move the
  mouse first.

## [1.2.1] - 2026-11-18

### Changed
- `Unbreakable` now follows the equipment slot the item actually sits in, so a
  weapon, helmet or rig moved to another slot keeps its bonus.

## [1.2.0] - 2026-11-18

### Added
- `Never Jam` affix for firearms from Rare upward: a weapon above 0% condition
  no longer jams. A broken weapon still jams and still needs repair.
- `Unbreakable` affix for Legendary weapons, helmets and rigs: condition never
  drops below the value the item was found with, and repairs still work.
  On helmets and rigs it means the armour never wears out at all.
- `Battery Save` affix for the flashlight, NVG and cassette player: the battery
  drains 5-10% / 20-50% / 70-90% slower by tier.
- `Extra Loot` and `Sanity Drain` now also roll on the watch and the map.

### Changed
- `Wear` now slows weapon wear instead of speeding it up: it is a chance not to
  lose condition on a shot, shown as `Wear Resistance` (10-20% / 20-35% /
  35-60% by tier).
- Balance caps are gone from every affix, so strong Legendary sets can now
  stack far past the old limits.

### Fixed
- Carry capacity and insulation values in the tooltip no longer stay white
  after a coloured affix is shown.
- Debug mode can be enabled by adding `debug_enabled=true` to `config.ini`,
  and the line is no longer dropped when the game rewrites the file.

## [1.1.0] - 2026-11-12

### Added
- `ammo_save` affix for firearms: a chance that a shot does not spend a round
  (5-10% / 10-15% / 15-50% by tier).

### Changed
- Rarity frequency now defaults to 0.5, so roughly half as many items are
  enchanted.
- Tier affix counts are ranges: Common 1-2, Rare 2-3, Legendary 3-5. Items with
  fewer distinct stats get as many as they have.
- Legendary firearms can now carry five affixes.

### Fixed
- The `wear` affix now works on weapons that have no damage or recoil affix.

## [1.0.0] - 2026-11-08

### Added
- Registry author + host source for vostokmods metadata.

## [0.7.1] - 2026-11-08

### Changed
- Trimmed affix ranges (roughly ×2.5) to keep builds balanced without hard caps.

## [0.7.0] - 2026-11-08

### Added
- `noise` affix for clothing: reduces AI hearing distance when the affix is
  present.
- `vitality` affix for clothing: increases maximum health (scaled).

### Changed
- RTL now loads before Evolve (priority -1) so noise and vitality replace
  hooks land first.

## [0.6.1] - 2026-11-08

### Added
- `wear` affix for weapons: increases the chance that the weapon loses
  condition when fired (no knives).

## [0.6.0] - 2026-11-08

### Added
- Protection affixes on helmets now do something: an extra level of armor
  protection applies for the duration of the hit check and resets afterward.
- Perception affixes give a chance to roll an extra item when you open a
  container.

### Fixed
- Health regeneration no longer caps at 100 when your maximum health is
  raised by another mod.

## [0.5.0] - 2026-11-08

### Added
- Passive affixes on worn clothing now work: carry capacity, insulation, sprint
  speed, slower stamina/hunger/thirst/sanity drain, and health regeneration
  that gets stronger below 30% health.
- Passive affixes on weapons now work: damage, recoil and fire rate, with a
  damage bonus while your health is below 30%.

### Changed
- Noise and protection affixes are still informational only for now.

## [0.4.1] - 2026-10-29

### Fixed
- Dropped weapons and clothing keep their rarity and affixes: on the ground,
  after picking them up again, and after leaving and re-entering a shelter.

## [0.4.0] - 2026-10-29

### Added
- Weapons and clothing lying on the ground now roll a rarity and passive
  affixes, the same way items found in containers do.
- The roll is kept when you pick the item up, and it stays on the item after
  saving and loading.

## [0.3.4] - 2026-10-29

### Fixed
- Rarity and affixes no longer reset when travelling to another map or leaving a shelter.
- The mod menu now shows the current version instead of an old one.
- The loader no longer logs an error about a hook that could never fire.

## [0.3.2] - 2026-10-29

### Fixed
- Rarity and affixes no longer disappear from a container's contents after closing and reopening it.

## [0.3.1] - 2026-10-29

### Fixed
- Removed two leftover debug listeners that could never fire; this clears the loader warnings about them in the log. No gameplay change.

## [0.3.0] - 2026-10-28

### Added
- Knives and belt pouches can now drop with a rarity and passive affixes.

### Changed
- Armour plates and weapon attachments no longer drop with a rarity.

### Fixed
- Affixes now actually roll on found items (previously the roll failed and items came out without them).
- Knives no longer roll recoil or fire rate bonuses, which they cannot use.
