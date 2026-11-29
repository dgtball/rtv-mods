# Freeze for JCM

**Version:** 1.4.2

An addon for **JCM (JuuZo's Cheat Menu)** that freezes the game's moving
pieces on demand — NPCs, vehicles, and in-game time. Useful for screenshots,
testing, or pausing the action without touching the console.

## What it does

- **Freeze NPC** — stops every NPC in place. Frozen characters become static:
  the AI simply stops ticking, so animations, patrols, and attacks all halt
  until you switch it back on.
- **Freeze Vehicle** — freezes the BTR, the event helicopter, and the police car
  mid-flight/drive. The BTR's engine loop, the helicopter's rotor sound, and the
  police car's idle/drive/road loops are muted while frozen and return the moment
  you unfreeze, so a stopped vehicle is also silent.
- **Time Scale** — enables the time hotkeys on JCM's **World** tab. It does not
  change time itself; with the toggle off, all time hotkeys are ignored.
- **Hotkey** — bind a key in MCM to toggle **Freeze NPC** without opening the
  menu. Default is **Numpad 4**; the hotkey is ignored while a menu, the
  settings screen, or a text field is open.
- **Time controls** — **Time back** (`,`) and **Time forward** (`.`) move the
  clock by 1 hour, by 10 hours with **Shift**, or by 1 day with **Ctrl**.
  **Ctrl+Shift+Z** freezes or unfreezes time; all three keys are rebindable in
  MCM and work only while **Time Scale** is on. A short guide under **Time
  Scale** lists the step sizes while the toggle is on.
- Freeze toggles live on JCM's **AI** tab, **Time Scale** on the **World** tab;
  hotkeys are ignored while a menu, the settings screen, or a text field is open.
  Your bindings and toggle choices are saved between sessions; the time pause
  resets when the game restarts.

## Requirements

- **JCM (JuuZo's Cheat Menu)** — the menu this addon plugs into.
- **MCM (Mod Configuration Menu)** — required for the hotkey binding.

## Install

1. Install JCM and MCM first.
2. Copy `Freeze.vmz` into the game's `mods` folder.
3. Enable the mod in the mod loader and start the game.
4. Open JCM, use the **AI** and **World** tabs, and flip the toggles you want.

## Controls

- `Freeze NPC` / `Freeze Vehicle` — toggles on the AI tab.
- `Time Scale` — toggle on the World tab; enables the time hotkeys without
  changing time itself.
- `Toggle Freeze NPC` hotkey — **Numpad 4** by default; rebindable in MCM under
  *Hotkeys*.
- `Time back` / `Time forward` — **`,`** / **`.`** by default; **Shift** makes
  them move 10 hours, **Ctrl** moves them 1 day, and **Ctrl+Shift** does nothing.
- `Pause Time` — **Z** by default; hold **Ctrl+Shift** with it to freeze or
  unfreeze time. All three time keys are rebindable in MCM under *Hotkeys* and
  only work while **Time Scale** is on.

## Known behavior

- A frozen helicopter won't clean itself up while frozen — unfreeze it to let
  it resume and leave the area normally.
- Rockets fired by the helicopter keep flying; only the vehicle itself is
  frozen.
- Time changes follow the game's own clock and reset when the map reloads;
  the pause itself resets when the game restarts.

## Build (from the repo)

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1
```
