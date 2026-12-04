# Local Drone Network (Factorio 2.1)

A compact 2x2 **local roboport** whose logistic robots form a network that never
merges with the main one, even where both overlap. Logistic chests choose
**Global**, **Local** or **Both**.

## How it works

- The engine merges every overlapping roboport *of the same force*. Each player
  force therefore gets an allied force `ldn-local-<force>`: local roboports (and
  Local chests) live there. Robot AI, pathing and delivery stay 100% native.
- **Global / Local** chests just change force: zero per-tick cost.
- **Both** chests get an invisible twin chest on the local force at the same
  position. A round-robin sweep (`ldn-sync-per-tick` chests per tick):
  - requester / buffer: the twin requests what the chest still misses; local
    deliveries are merged into the chest;
  - provider / storage: stock is split evenly between chest and twin.
  Items move stack by stack, so spoilage and item data are kept.
- Placement preview: while a player holds a local roboport they are moved to
  the local force (per-player setting, on by default), so the engine draws its
  own connection lines and areas for the local network. They go back as soon
  as the item leaves the cursor, on death or when leaving; a watchdog checks
  every 5 s. Recipes, qualities and robot bonuses are mirrored to the local
  force and the map is shared, so nothing looks different meanwhile. While a
  logistic chest is held, local areas are drawn by script (union, no overlap).
- Range (5 to 25 tiles square, steps of 5) = 5 roboport prototypes swapped in
  place (robots, energy, wires kept).
- Construction robots cannot deconstruct another force's entities, so
  deconstruction planners are handled by script: Local chests return to the
  owner force while marked; local roboports are swapped for a stand-in
  container holding their robots. Cancelling restores both.

## Layout

```
local-drone-network/   the mod
  shared.lua           names and constants shared by data and control
  prototypes/          roboport variants, graphics (swap here for a new asset), tech
  data-final-fixes.lua twin chests for every logistic chest (incl. other mods), tech cost
  scripts/             forces, chests, roboports, deconstruction, gui
tests/                 headless test harness
```

## Tests

```powershell
.\tests\run.ps1 -Profile base      # or spaceage, k2
```

Runs Factorio headless from `test-run/` (own config, data and mod folder), so
the regular install is untouched.

## Remote interface `local-drone-network`

`get_mode(entity)`, `set_mode(entity, mode)`, `set_range(entity, range)`,
`mark_for_deconstruction(entity, player?)`, `get_local_force(force)`.
