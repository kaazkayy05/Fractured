# Prompt: Zion's mechanics, Reality-Based Enemy Behavior and the Instability System

Copy everything below the line into Claude Code (or another coding agent) opened in the root of the Fractured repository.

---

You are working in **Fractured**, a Godot 4.7.2 (GDScript, GL Compatibility, Jolt physics) third-person action game in this repository. Implement **exactly two mechanics** as specified below: **Reality-Based Enemy Behavior** and the **Instability System**. Do not change, rebalance or remove any other mechanic (Reality Shift, Fracture Energy/Burst, Structural Manipulation, Chain Reaction, Echo Projection, Rift Recall, guard/counter, the blaster, the story). Where my rules touch another mechanic, only add the hook described here.

## Read first

- `README.md`: campaign, controls, mechanic owners.
- `scripts/EnemyAI.gd`: all enemy kinds (DRONE, ELITE, CREATURE, GUARDIAN), their AI, damage, HP and detection (`aggro_range`).
- `scripts/InstabilityManager.gd` (autoload `InstabilityManager`): the 0–100 meter, decay, the `critical` signal.
- `scripts/RealityManager.gd` (autoload): `active`, `merged`, `shifted` signal, `register_layer`, `present()`.
- `scripts/Location.gd`: base class of every level: `spawn()`, `spawn_wave()`, `set_scene()`, `interactable()`, `prop()`, `respawn_player()`.
- `scripts/Projectile.gd`: enemy bolts. `scripts/Structure.gd`: breakable structures (`stability`, `_break()`, `collapsed` signal). `scripts/Hazard.gd`: damage zones.
- `scripts/Main.gd` (scene loading, lose screen), `scripts/HUD.gd` (instability bar `_inst`, `toast`, `show_lose`), `scripts/Controls.gd` (input map built in code).
- `tests/playthrough_test.gd`: headless full-campaign test. It must keep passing.

## What already exists (keep it, then change it to match the spec)

**Enemies today**
- Drones: 40 HP, Nova = ranged bolts (8 dmg, ~1.9 s), Veyra = melee rush.
- Creatures: 70 HP, Veyra = lunge (16 dmg), Nova = slow bite (8 dmg).
- Elite: 110 HP. Guardian boss: 420 HP. Scene 1 training drones: 30 HP.
- Detection: `aggro_range = 18` (scripted waves force it to 60).
- Aggression scales smoothly with instability: `1 + 0.6 * ratio`.
- Targeting: the echo if within 12 m, otherwise the player.
- Nova enemies hover in place while idle. Nothing happens to an enemy's tracking after a shift.

**Instability today**
- One global meter. `Main.gd` resets it when a location loads.
- Increases: shift +5, burst +15, chain reaction +10 per extra reaction. Structure collapse adds nothing.
- Decreases: enemy kill −4, convergence node −25, respawn caps it at 60. After 10 s without an increase it decays 1 per 3 s.
- In the final fight `critical_enabled` makes 100 an instant loss.
- Not built yet: distortions, extra spawns, a 90+ overlap state and player-usable stabilizers. The transit station "reality stabilizer" is a story object, not this mechanic.

## Mechanic 1: Reality-Based Enemy Behavior (automatic)

Responds to Reality Shift (Q) and the current district's instability.

1. **Enemies attack only in their own reality.**
   - Nova enemies (drones, elite drones) attack only while Nova is active.
   - Veyra enemies (creatures) attack only while Veyra is active.
   - In the other reality an enemy is still visible and can still be damaged. It does not attack; it holds position or drifts back to its patrol or home point.
   - While `RealityManager.merged` (Scene 8) both kinds may attack.
   - Remove the current "drones go feral and melee in Veyra" attack, but keep its visual (green eye) as the "out of its reality" look.
2. **Nova enemies use ranged attacks and patrol fixed areas.** Each Nova enemy patrols a small loop (3–4 points within ~6 m of its spawn) while idle, and returns to it after losing the player. Ranged attack: **8 damage every 2 seconds**.
3. **Veyra enemies pursue aggressively at close range.** Creatures chase and use a telegraphed lunge for **15 melee damage**.
4. **Health 50–100.**
   - Drones: **50 HP**. Creatures: **100 HP**. Elite drones: clamp to **100 HP**.
   - Leave the Reactor Guardian boss (Scene 7) and the Scene 1 training drones as they are, and add a comment explaining why they are exceptions.
5. **Detection.**
   - Enemies detect the player within **10 m**.
   - They **lose track 3 seconds after a Reality Shift**: on `RealityManager.shifted`, start a 3 s timer. If the target is not re-detected inside 10 m (15 m at high instability) by then, return to IDLE and patrol.
   - Scripted story waves that call `spawn_wave(..., aggro = true)` keep their forced aggro so objectives still work.
6. **High instability (60+).**
   - Detection range becomes **15 m**.
   - Attack range rises **50%**: bolt range 16 → 24 m, melee and lunge reach × 1.5.
   - Attack cooldowns drop **25%** (× 0.75).
   - This replaces the smooth `1 + 0.6 * ratio` aggression multiplier with a clear threshold, and HUD/enemy visuals should make it readable: e.g. eyes glow brighter or turn red at 60+.
7. **Targeting.** Target the **nearest** of the player or an active echo (group `"echo"`, visible) by distance, instead of "echo first if within 12 m".
8. **Hits on unstable structures add 5 instability.**
   - When an enemy bolt (`Projectile`) or a creature lunge/slam hits a `Structure` that is not broken and has `stability < max_stability`, call `InstabilityManager.add(5)`.
   - Rate-limit it to once per structure per second so a volley doesn't add 25 at once.

## Mechanic 2: Instability System

Instability changes automatically through gameplay. Players lower it with stabilizers: **X** within **3 m**.

1. **Per-district meter, 0–100, starts at 0.** A district is one chapter/scene: reset the meter when `Location.set_scene()` starts a new scene, not only when a location loads.
2. **Increases (exactly these):**
   - Reality Shift +5 (exists).
   - Fracture Burst +15 (exists).
   - Each additional chain reaction +10 (exists).
   - Structure collapse **+20**: add it in `Structure._break()` or on the `collapsed` signal through `InstabilityManager`. Don't change how structures break.
   - Enemy hit on an unstable structure +5 (from Mechanic 1).
3. **Decay:** after 10 s without an increase, drop 1 every 3 s (exists; keep it).
   - Remove the "enemy kill −4" reduction: it is not in my spec.
   - Keep the Scene 7 convergence-node reduction and the reactor's scripted rise: they are story events.
4. **Thresholds.** Add a signal `threshold_changed(level: int)` with levels 0 / 30 / 60 / 90, and react to it:
   - **30+: visual distortions.**
     - Screen-space wobble or chromatic flicker that grows with the value: a full-screen `ColorRect` shader on the HUD is fine. It must work on the GL Compatibility and Web export.
     - Plus occasional brief flickers of the other reality's layer.
     - It must stay readable: subtle at 30, stronger at 60 and 90, and never covering the crosshair or text.
   - **60+: stronger enemies** (Mechanic 1, rule 6) **and extra spawns.**
     - Spawn **1 extra enemy every 20 seconds, maximum 3 alive extras per district**.
     - Spawn the kind that belongs to the active reality (drone in Nova, creature in Veyra), on the floor (use `Location.floor_near`), 12–20 m from the player and out of direct view if possible.
     - Only spawn in districts that already have combat (opt in with a `Location` flag such as `allow_instability_spawns := true`; set it in City Streets, Transit/Veyra Station and Central Reactor, not in Scene 1 or Scene 8).
     - Extras don't count toward wave objectives.
   - **90+: dangerous overlap state.**
     - Both realities' hazards are active at once: give `Hazard` a `reality` field (-1 = both) and gate it with `RealityManager.present()`. At 90+, treat both as present for hazards.
     - Show the other reality's layer as a faint ghost.
     - The player takes **2 damage per second**: unblockable, `take_damage(2 * delta, null, true)`.
     - Show the HUD warning "OVERLAP: lower instability".
5. **Stabilizers (player tool).**
   - A new `Stabilizer` interactable (a `Location.interactable` subclass or a new script) used with **X** within **3 m**. Add a `stabilize` action on `KEY_X` in `Controls.gd` and check it doesn't clash with existing keys.
   - Activation is a **2-second hold** with a progress ring. Moving away or taking a hit cancels it.
   - Effect: **−30 instability**.
   - **3 uses per district**, shared by all stabilizers in it. Show "Stabilizers 2/3" in the HUD near the instability bar.
   - Place 1–2 stabilizers in each combat district at readable spots near fights, with a cyan beacon. Add a short tutorial card the first time one is in range.
6. **Critical events.**
   - Where `InstabilityManager.critical_enabled` is true (the Scene 7 guardian/convergence fight), reaching **100** no longer loses instantly. It starts a **30-second countdown** shown big on the HUD.
   - Lowering instability below 100 before it ends (stabilizer, convergence node, decay) cancels it. If it runs out, call the existing lose path (`InstabilityManager.critical` → `hud.show_lose(...)`).

**How the two connect:** instability drives enemy aggression and spawns, and enemy attacks on unstable structures raise instability further. This connects to teammates' work:
- Megan: environmental destruction raises instability.
- Hali: shifting raises it.
- Kayla: her combat abilities (and echo targeting) have to adapt as enemies change.

## Rules for the code

- GDScript with **tabs** for indentation, never spaces. A mixed-indent merge broke `EnemyAI.gd` once already.
- Match the existing style: typed variables, `class_name` where other scripts use it, short `##` doc comments at the top of each script naming the owner (Zion) and what it reads and writes.
- Keep tunables as `const`s at the top of `EnemyAI.gd` and `InstabilityManager.gd`, e.g. `DETECT_RANGE := 10.0`, `DETECT_RANGE_HIGH := 15.0`, `HIGH := 60.0`, `STABILIZER_USES := 3`.
- Use the existing `Sound.play(...)` names for feedback; don't add audio files:
  - stabilizer: `sfx_console` while holding, `sfx_checkpoint` on success
  - extra spawn: `sfx_alert`
  - overlap: `sfx_hurt` at low volume
  - countdown: `sfx_toast`
- Don't break the web export: no new GDExtensions, and shaders must be Compatibility-safe.
- Update the "Reality-based enemies and instability (Zion)" bullet and the controls table in `README.md` (add X).

## Tests (add to `tests/playthrough_test.gd`, all must pass)

- Drone has 50 HP, creature 100, elite ≤ 100.
- An idle drone 12 m away does not detect the player; at 8 m it does. At instability 65 it detects at 14 m.
- After a shift, an alerted enemy outside detection range returns to IDLE within ~3.5 s.
- A Nova drone doesn't fire while Veyra is active; a creature doesn't attack while Nova is active.
- With an echo closer than the player, the enemy targets the echo.
- A structure collapse adds 20; an enemy bolt hitting a damaged structure adds 5.
- Crossing 30/60/90 emits `threshold_changed`. At 60+ an extra enemy appears within ~21 s, and there are never more than 3 extras. At 90+ the player loses ~2 HP per second.
- Stabilizer: a 2 s hold lowers instability by 30; the 4th use in the same district is refused; the count resets in the next district.
- In the critical fight, reaching 100 starts the 30 s countdown, and lowering instability cancels it.

Run the full test headless (`Godot --headless --path . res://tests/Playthrough.tscn`, ~4 min) and fix anything that fails before finishing. Then summarise what changed, file by file, and list anything in my spec you couldn't do exactly and why.
