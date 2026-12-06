# **Gimme the Loot**

**Version:** 1.3.14  
**Mod ID:** `gimme-the-loot`  
**Author:** CaptiveAI


## What it does

The mod adds passive skills for weapons and clothing, divided into rarity levels, which can be found by searching containers, corpses, or simply by picking up items lying on the ground.

- **Common** - blue background, 1-2 skills
- **Rare** - purple background, 2-3 skills
- **Legendary** - gold background, 3-5 skills

Affixes are **real** (not cosmetic), e.g. carry capacity, insulation, sprint
speed, stamina/hunger/thirst/mental drains, regen, damage, recoil, aim wobble,
never jam, unbreakable gear, frost resistance, hit damping and slower battery
drain.

## Installation
1. Install Metro Mod Loader for Road to Vostok
2. Download `GimmeTheLoot.vmz`
3. Drop it into `Road to Vostok\mods`
4. Launch the game

## Contents summary

- Per-instance tier + affixes survive pick-up, save/load and map travel.
- Nested implants and plates can receive `protection` and `Wear` affixes.


## Affix values by tier

`-` in a tier cell means the affix does not roll at that tier. Negative values
are bonuses: drain, recoil, aim wobble and AI detection range go down.

### Weapons

| Stat | Common | Rare | Legendary |
| --- | --- | --- | --- |
| Damage | +1-5% | +6-10% | +10-20% |
| Recoil | -1-5% | -6-10% | -10-20% |
| Aim Wobble | -1-5% | -6-10% | -10-20% |
| Wear Resistance | 5-10% | 10-15% | 20-50% |
| Low HP Damage | +5-10% | +10-15% | +20-50% |
| Ammo Save | 5-10% | 10-15% | 20-50% |
| Never Jam | - | Yes | Yes |
| Unbreakable | - | - | Yes |

### Clothing, Armor & Gadgets

| Stat | Common | Rare | Legendary |
| --- | --- | --- | --- |
| HP Regen | 0.01 HP/s | 0.02-0.04 HP/s | 0.05-0.1 HP/s |
| Low HP Regen | 0.02 HP/s | 0.04 HP/s | 0.1 HP/s |
| Capacity | +1-2 kg | +2-4 kg | +5-10 kg |
| Insulation | 1-5% | 5-15% | 20-50% |
| Stamina Drain | -1-5% | -5-10% | -15-25% |
| Thirst Drain | -1-5% | -5-10% | -15-25% |
| Hunger Drain | -1-5% | -5-10% | -15-25% |
| Mental Drain | -1-5% | -5-10% | -15-25% |
| Noise | -1-5% | -5-10% | -15-25% |
| Sprint Speed | +1-5% | +5-15% | +15-25% |
| Walk Speed | +1-5% | +5-15% | +15-25% |
| Extra Loot | 1% | 2-3% | 5-10% |
| Protection | - | +1 level | +1 level |
| Max HP | +1-5% | +5-15% | +15-30% |
| Frost Resistant | - | - | Yes |
| Hit Damping | 1-5% | 6-10% | 10-20% |
| Battery Save | 5-10% | 20-50% | 70-90% |
| Wear Resistance | 5-10% | 10-15% | 20-50% |
| Unbreakable | - | - | Yes |

Notes:
- There are no balance caps any more: stacking several Legendary pieces can
  push a value all the way to its natural limit (a drain to 0, a chance to 100%).
- Noise is floored at ~4 m.
- `Extra Loot` and `Mental Drain` also roll on the watch, the map and the cassette player.
- `Hit Damping` only rolls on helmets and rigs.
- `Aim Wobble` only rolls on firearms.
- `Wear Resistance` and `Unbreakable` can roll on weapons, helmets and armor plates.
- `Never Jam` needs a working weapon: at 0% condition it still jams.
- `Unbreakable` holds condition at the value the item was found with; a repair raises that value.
- `Frost Resistant` prevents frostbite only while the item is worn.

## MCM settings

### 01. Display
- Paint item cells
- Show affix block in tooltip

### 02. Balance
- Rarity frequency (0.5-2.0x)
- Container context hint

Debug section is **dev-only** (requires `user://rtl_dev` file).


## ⚠️ Compatibility/Known difficulties

**ItemClarity**  
For **IC**, it is recommended to set the color Сoding option to "none."  
Since both mods apply colors to item backgrounds, this is an excellent configuration for using them together.  

**Evolve**  
Evolve and GTL compete over increasing health and reducing noise. I haven’t fully resolved this issue yet, other than by setting the priority for GTL lower than that of Evolve; if the priorities are equal, the one that reaches the hook first wins.  The rest of Evolve's progression system doesn't cause any issues.



## Changelog

See `CHANGELOG.md`.

## Links
- nexusmods.com / moddb: search **Gimme the Loot**
- GitHub repo: RTVMOD (branch main, folder `mods/gimme-the-loot`)
