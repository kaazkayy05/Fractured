# Fractured

Fractured is a third-person action adventure about Nova and Veyra, two versions of the same city merging. Explore, fight, shift realities, and manipulate the environment to open routes, manage instability, and discover why the worlds were separated.

## Play the story

Open the repository root `project.godot` in Godot 4.7.2 and press **F5**. Install Git LFS and run `git lfs pull` first if the imported 3D assets are missing. The story is an ordered eight-scene campaign:

1. **The Experiment — Research Facility:** Talk with Dr. Voss and activate three consoles. The experiment fails and reveals Veyra.
2. **The First Shift — Research Facility:** Learn Reality Shift and Fracture Energy; shift around blocked routes and escape.
3. **A City Out of Place — City Streets:** Fight hostile security and reach the transit station. Enemies react to the active reality.
4. **The Forgotten Station — Transit Station:** Manipulate structures, trigger linked reactions, activate three power nodes, and reach the control room.
5. **Someone on the Other Side — Veyra Station and Sanctuary:** Investigate the damage, defend the survivors, meet Mira, and learn the route to the reactor.
6. **The Breaking Point — Central Reactor:** Fight through overlapping areas, watch instability, and reach the reactor chamber.
7. **The Heart of the Fracture — Central Reactor:** Defeat the guardian and activate three convergence nodes before critical instability.
8. **A World Reborn — Merged City:** Speak with Mira, explore the changed city, reach the viewpoint, and roll credits.

Each chapter presents a title card, a current objective, a checklist, tutorial cards as mechanics unlock, and a waypoint with distance. The pause menu includes the objective, controls, tips, and checkpoint options. Health reaching zero returns the player to the last checkpoint. During the final encounter, critical instability that reaches 100 ends the attempt; stabilize the reactor before that happens. Completing the guardian encounter and all convergence nodes merges the realities.

To start at a particular scene for development, run `Godot --path . -- --scene=4`. In game, **F9** skips to the next scene for testing.

## Controls

| Input | Action | Available |
| --- | --- | --- |
| WASD, Space, Shift, Mouse | Move, jump, sprint, look | Scene 1 |
| Esc | Pause menu | Scene 1 |
| E | Interact; hold on power and convergence nodes | Scene 1 |
| LMB / RMB | Attack / guard; time guard to counter | Scene 1, after field kit |
| Q | Reality Shift | Scene 2 |
| F | Fracture Burst | Scene 2 |
| C | Echo Projection | Scene 3 |
| V | Rift Recall | Scene 3 |
| E / G | Structural Manipulation / Environmental Chain Reaction | Scene 4 |
| F9 | Skip to next scene (testing) | Any scene |

## Mechanics

- **Reality Shift (Hali, Q):** 3-second cooldown; preserves position and momentum, finds a safe landing spot, adds 5 instability. At 60 or higher instability, a shift gives 10 Fracture Energy.
- **Fracture Energy and Burst (Hali, F):** Energy is capped at 100; successful hits grant 5. Burst costs 40, deals 25 damage within 4 m, interrupts attacks, affects unstable structures, has a 5-second cooldown, and adds 15 instability.
- **Structural Manipulation (Megan, E):** Within 3 m, reduce a structure's 0–100 stability by 25. At zero it collapses or transforms; linked structures can affect the other reality.
- **Environmental Chain Reaction (Megan, G):** A 6 m pulse affects connected unstable structures, has a 10-second cooldown, and adds 10 instability for each reaction after the first. Destroying generators can disable linked defenses and doors.
- **Echo Projection (Kayla, C):** Replays recent movement to distract enemies and activate triggers; the echo lasts 8 seconds. Rift Recall makes its location a teleport anchor.
- **Rift Recall (Kayla, V):** Costs 25 energy and has a 12-second cooldown. Without an echo, returns to the position from 4 seconds earlier; with an echo, moves to it and refreshes its lifetime by 4 seconds.
- **Reality-based enemies and instability (Zion):** Enemies respond to the active reality and rising instability. Shifts, bursts, reactions, structure collapses, and enemy damage to structures affect the 0–100 meter. After 10 seconds without an increase, instability decays by 1 every 3 seconds. Distortions begin at 30; enemies intensify at 60; hazards activate at 90. Stabilizers and convergence nodes provide ways to lower it.

## Direction and architecture

Nova uses clean geometry, cool light, and cyan technology. Veyra reuses recognizable landmarks with damaged concrete, roots, vegetation, and warmer light. Amber marks danger and instability; violet marks shifts and fracture effects. Keep route markers, interaction prompts, enemy windups, and objective text readable during combat.

`Main.gd` owns the persistent player, HUD, and scene progression. Each location scene owns its chapter objectives and dialogue. Player abilities hold their own mechanic state; `RealityManager` and `InstabilityManager` coordinate world state. `EnemyAI`, `Structure`, and `HUD` read these shared systems to react and present feedback. See the scripts under `scripts/` and the four location scenes under `scenes/`.

## Verify the campaign

Run the automated full playthrough in Godot after the first editor scan/import:

```text
Godot --headless --editor --path . --quit
Godot --headless --path . res://tests/Playthrough.tscn
```

The playthrough checks the eight-scene route, objectives, usable interactions, combat, mechanic unlocks, encounter progression, and floor access at mission points.
