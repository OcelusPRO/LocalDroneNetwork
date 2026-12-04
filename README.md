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
- Placement preview: a real roboport in the cursor belongs to the player's
  force, so the engine would preview its link to the global network. The item
  therefore places a plain stand-in entity, swapped for the local roboport on
  build. Local roboports also skip the engine's (orange) area overlay: local
  areas are drawn purple by script while a local roboport or logistic chest is
  held (with dashed links between connected local roboports), and when
  hovering a local roboport, a Local chest or a Both chest. Areas are drawn as
  a union, so overlaps do not darken.
- Coverage of local networks is drawn on the map (chart render mode) and in
  the world while the logistic network display (L) is on. The game does not expose that view's state, so it is tracked from
  the key presses (custom input linked to the `logistic-networks` control).
  Coverage is rebuilt only when a local roboport changes, debounced to 30 ticks.
- Each local force mirrors its owner's research with `LuaForce.copy_from`
  (relations re-applied afterwards), so robot speed, battery and cargo bonuses
  match. It raises no research event.
- Robots only charge at roboports of their own network. Every roboport of
  the owner force (charging towers from other mods included: roboports without
  area) whose center lies inside local coverage gets a hidden charger on the
  local force: same charging pads, no area, no robots, no graphics. It joins
  the local network covering it and draws power only while charging.
  Chargers are reconciled with the coverage overlay (30-tick debounce).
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
  scripts/             forces, chests, chargers, roboports, deconstruction, gui, overlays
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
