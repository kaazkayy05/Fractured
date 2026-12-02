extends Node
## Isolated mechanic verification suite for Structural Manipulation [E], Chain Reactions [G],
## and Transit Station (Scenes 4 & 5) integrations.
## Run:  Godot --headless --path . res://tests/StructureTest.tscn

const NOVA := RealityManager.Reality.NOVA
const VEYRA := RealityManager.Reality.VEYRA

var main: Node
var hud: HUD
var player: Player
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(180.0, true, false, true).timeout.connect(func():
		print("TEST FAIL  watchdog timeout")
		get_tree().quit(2))
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	_run()


func ok(cond: bool, what: String) -> void:
	if cond:
		print("TEST PASS  ", what)
	else:
		fails += 1
		print("TEST FAIL  ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func loc() -> Location:
	return main.location


func wait_loaded(scene: int, timeout := 600) -> bool:
	for i in timeout:
		if main.location and not main._loading and main.location.scene_no == scene:
			await frames(5)
			return true
		await get_tree().process_frame
	return false


func flush() -> void:
	if player and player.dead:
		player.revive()
		hud.hide_overlay()
	for i in 120:
		if hud.in_tutorial():
			hud._close_tutorial()
		elif hud.in_dialogue():
			hud._advance()
		else:
			break
		await get_tree().process_frame
	await frames(2)


func press_key(keycode: Key, hold_frames := 2) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(hold_frames)
	var rel := InputEventKey.new()
	rel.keycode = keycode
	rel.physical_keycode = keycode
	rel.pressed = false
	Input.parse_input_event(rel)
	await frames(2)


func shift_with_q(expected_reality: int) -> bool:
	player.reality_shift.cooldown_left = 0.0
	await press_key(KEY_Q)
	for i in 45:
		if not player.reality_shift.in_progress and RealityManager.active == expected_reality:
			await frames(3)
			return true
		await get_tree().physics_frame
	return RealityManager.active == expected_reality


func _find_structure(label_sub: String) -> Structure:
	for n in get_tree().get_nodes_in_group("structure"):
		var s := n as Structure
		if s and s.label.find(label_sub) >= 0:
			return s
	return null


func _find_interactable(prompt_exact: String) -> Interactable:
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it and it.prompt == prompt_exact:
			return it
	return null


func _find_conduits() -> Array[Structure]:
	var out: Array[Structure] = []
	for n in get_tree().get_nodes_in_group("structure"):
		var s := n as Structure
		if s and s.mode == Structure.Mode.MACHINERY and s.label.find("conduit") >= 0:
			out.append(s)
	return out


func _find_security_gate() -> StaticBody3D:
	for n in loc().get_children():
		if n is StaticBody3D:
			for c in n.get_children():
				if c is Label3D and (c as Label3D).text.begins_with("SECURITY DOOR"):
					return n as StaticBody3D
	return null


func _run() -> void:
	await frames(5)
	hud = main.hud
	player = main.player
	hud.hide_overlay()
	hud.title_dismissed.emit()
	await wait_loaded(1)
	await frames(5)
	player.unlock(["combat", "guard", "blaster", "shift", "burst", "echo", "structure", "chain"])
	main.go_to(4)
	ok(await wait_loaded(4), "Scene 4 loaded directly")
	await flush()
	player.interact_block_until = 0
	loc().clear_enemies()

	# ---- Tests 1, 2 & Veyra 1.25x multiplier (placed on solid concourse floor) ----
	var rig := Node3D.new()
	loc().add_child(rig)
	var s_nova := Structure.create(Vector3(1.2, 2.0, 1.2), Palette.CYAN, Structure.Mode.COLLAPSE, 100.0)
	s_nova.reality = NOVA
	s_nova.label = "unit nova beam"
	rig.add_child(s_nova)
	s_nova.global_position = Palette.bl(38.0, -7.0, 0) + Vector3(0, 1.0, 0)

	# Test 1a: out-of-range E (> 3m) does not damage structure
	player.teleport(s_nova.global_position + Vector3(0, -1.0, 4.6), 0.0)
	await frames(3)
	await press_key(KEY_E)
	ok(is_equal_approx(s_nova.stability, 100.0), "1a. [E] beyond 3 m range does not reduce stability")

	# Test 1b: in-range E (<= 3m) reduces stability by 25
	player.teleport(s_nova.global_position + Vector3(0, -1.0, 1.8), 0.0)
	await frames(3)
	await press_key(KEY_E)
	ok(is_equal_approx(s_nova.stability, 75.0), "1b. [E] within 3 m range reduces stability (100 -> 75)")

	# Veyra 1.25x multiplier check (25 * 1.25 = 31.25 -> still requires 4 hits from 100)
	var s_veyra_mult := Structure.create(Vector3(1.2, 2.0, 1.2), Palette.AMBER, Structure.Mode.COLLAPSE, 100.0)
	s_veyra_mult.reality = VEYRA
	s_veyra_mult.label = "unit veyra beam"
	rig.add_child(s_veyra_mult)
	s_veyra_mult.global_position = Palette.bl(42.0, -7.0, 0) + Vector3(0, 1.0, 0)
	ok(await shift_with_q(VEYRA), "Shifted to Veyra via [Q] for multiplier test")
	player.teleport(s_veyra_mult.global_position + Vector3(0, -1.0, 1.8), 0.0)
	await frames(3)
	await press_key(KEY_E)
	ok(is_equal_approx(s_veyra_mult.stability, 68.75), "Veyra hit 1 reduces 100 -> 68.75 (31.25 dmg)")
	await press_key(KEY_E)
	ok(is_equal_approx(s_veyra_mult.stability, 37.5), "Veyra hit 2 reduces 68.75 -> 37.5")
	await press_key(KEY_E)
	ok(is_equal_approx(s_veyra_mult.stability, 6.25) and not s_veyra_mult.broken,
		"Veyra hit 3 reduces 37.5 -> 6.25 without premature collapse (4 hits required)")
	await press_key(KEY_E)
	await frames(3)
	ok(is_equal_approx(s_veyra_mult.stability, 0.0) and s_veyra_mult.broken and s_veyra_mult.shape.disabled,
		"2. Structure collapses cleanly at zero stability on hit 4")
	ok(await shift_with_q(NOVA), "Shifted back to Nova via [Q]")
	rig.queue_free()
	await frames(3)

	# ---- Tests 3 & 4: Power Node 03 blocked behind intact wall, unlocked after collapse ----
	var node3 := _find_interactable("Power node 03")
	var wall := _find_structure("collapsed support wall")
	ok(node3 != null and wall != null, "Located Power node 03 and support wall")
	ok(not node3.enabled and not wall.broken, "3a. Power node 03 starts disabled behind intact wall")
	# Stand at z+0.7 from wall -> 2.2m from node3 (inside node3.radius=2.4) so only disabled state blocks node3
	player.teleport(wall.global_position + Vector3(0, -1.25, 0.7), 0.0)
	await frames(3)
	await press_key(KEY_E)
	ok(not node3.get_meta("done", false) and is_equal_approx(wall.stability, 75.0),
		"3b. [E] cannot activate Power node 03 through intact wall and damages wall instead")
	for _i in 3:
		await press_key(KEY_E)
	await frames(6)
	ok(wall.broken and wall.shape.disabled and node3.enabled,
		"4a. Wall collapse enables Power node 03")
	player.teleport(node3.global_position + Vector3(0, 0, 1.0), 0.0)
	await frames(3)
	await press_key(KEY_E, 72)
	await frames(4)
	await flush()
	player.interact_block_until = 0
	loc().clear_enemies()
	ok(node3.get_meta("done", false), "4b. Power node 03 becomes interactable via [Hold E] after wall collapses")

	# ---- Tests 5 & 13: [E] initiates collapse chain + Tactical barricade changes enemy movement ----
	var b1 := _find_structure("linked cargo barricade")
	var b2: Structure = null
	for n in get_tree().get_nodes_in_group("structure"):
		var st := n as Structure
		if st and st != b1 and st.label == "linked cargo barricade":
			b2 = st
			break
	ok(b1 != null and b2 != null, "Located linked tactical cargo barricades")
	# Reality-Based Enemy Behavior (Zion): creatures only pursue in Veyra, so run this lane check there
	# (the barricades exist in both realities).
	RealityManager.set_reality(RealityManager.Reality.VEYRA)
	await frames(3)
	var creature := EnemyAI.make_creature()
	creature.aggro_range = 30.0
	loc().add_child(creature)
	creature.global_position = Vector3(b1.global_position.x, 0.0, b1.global_position.z - 1.8)
	# Keep player South of barricade but slightly back so creature pushes against b1 without stopping early
	player.teleport(Vector3(b1.global_position.x, 0.0, b1.global_position.z + 2.0), 0.0)
	# While intact, the creature must never pass straight THROUGH the barricade's lane (going around it is fine:
	# the Veyra creature is fast enough to route around a 2.6 m barricade in this window).
	var through := false
	var blocked_z := creature.global_position.z
	for _i in 65:
		await get_tree().physics_frame
		var cp := creature.global_position
		if absf(cp.x - b1.global_position.x) < b1.size.x * 0.5 - 0.2 and cp.z > b1.global_position.z - 0.15:
			through = true
			blocked_z = cp.z
	ok(not through,
		"13a. Intact barricade physically impedes direct enemy approach across lane (z=%.2f < %.2f)" % [blocked_z, b1.global_position.z - 0.15])

	# Now hit b1 with real [E] within 3m (already at z+2.0 from b1 center -> ~1.65m from face!)
	await press_key(KEY_E)
	await get_tree().create_timer(0.35).timeout
	await frames(3)
	ok(b1.broken and b2.broken, "5. [E] collapsing barricade initiates chain reaction onto linked partner")
	# Hold position South of lane; creature now walks straight through opened z = b1.z
	for _i in 90:
		if player.dead:
			player.revive()
		await get_tree().physics_frame
	ok(creature.global_position.z > b1.global_position.z - 0.1,
		"13b. Enemy advances directly through opened pathway after barricade collapses (z=%.2f)" % creature.global_position.z)
	creature.queue_free()
	RealityManager.set_reality(RealityManager.Reality.NOVA)
	await frames(3)

	# ---- Tests 6, 7, 14, 15, 16: [G] <=6m, >6m exclusion, +10 instability, 10s cooldown, cyclic links ----
	var g_rig := Node3D.new()
	loc().add_child(g_rig)
	var ca := Structure.create(Vector3(1.0, 2.0, 1.0), Palette.CYAN, Structure.Mode.COLLAPSE, 50.0)
	var cb := Structure.create(Vector3(1.0, 2.0, 1.0), Palette.CYAN, Structure.Mode.COLLAPSE, 50.0)
	var cc := Structure.create(Vector3(1.0, 2.0, 1.0), Palette.CYAN, Structure.Mode.COLLAPSE, 50.0)
	for st in [ca, cb, cc]:
		st.reality = NOVA
		g_rig.add_child(st)
	ca.global_position = Palette.bl(30.0, -7.0, 0) + Vector3(0, 1.0, 0)
	cb.global_position = Palette.bl(34.5, -7.0, 0) + Vector3(0, 1.0, 0)       # 4.5m <= 6m from A
	cc.global_position = Palette.bl(42.0, -7.0, 0) + Vector3(0, 1.0, 0)       # 7.5m > 6m from B
	ca.linked = [cb]
	cb.linked = [ca, cc]                                # cycle A <-> B plus out-of-range link to C
	cc.linked = [cb]
	var breaks := {"a": 0, "b": 0}
	ca.collapsed.connect(func(_s): breaks["a"] += 1)
	cb.collapsed.connect(func(_s): breaks["b"] += 1)

	InstabilityManager.reset()
	player.chain.cooldown_left = 0.0
	player.teleport(ca.global_position + Vector3(0, -1.0, 1.5), 0.0)
	await frames(3)
	await press_key(KEY_G)
	await get_tree().create_timer(0.3).timeout
	ok(is_equal_approx(ca.stability, 25.0) and is_equal_approx(cb.stability, 25.0),
		"6 & 16a. [G] propagates within 6 m once per cyclic node (A=25, B=25)")
	ok(is_equal_approx(cc.stability, 50.0),
		"7. Link beyond 6 m (7.5 m) does not propagate")
	ok(is_equal_approx(InstabilityManager.value, 10.0),
		"14. Chain reaction adds +10 instability per additional reaction (10.0)")

	# 10s cooldown check
	var cd_before := player.chain.cooldown_left
	await press_key(KEY_G)
	await frames(4)
	ok(cd_before > 8.0 and is_equal_approx(ca.stability, 25.0) and is_equal_approx(cb.stability, 25.0),
		"15. [G] 10-second cooldown blocks immediate second pulse (cooldown=%.1fs)" % cd_before)

	# Second pulse after cooldown completes collapses both A and B cleanly once under cycle
	player.chain.cooldown_left = 0.0
	await press_key(KEY_G)
	await get_tree().create_timer(0.35).timeout
	ok(ca.broken and cb.broken and breaks["a"] == 1 and breaks["b"] == 1,
		"16b. Cyclic links emit exactly one collapse per structure (A=%d, B=%d)" % [breaks["a"], breaks["b"]])
	g_rig.queue_free()
	await frames(3)

	# ---- Tests 8 & 9: Cross-reality Nova <-> Veyra persistence + unflagged exclusion ----
	var xr_nova := _find_structure("Nova resonance brace")
	var xr_veyra := _find_structure("Veyra resonance brace")
	ok(xr_nova != null and xr_veyra != null, "Located Scene 4 cross-reality linked pair")
	var unflagged_veyra := Structure.create(Vector3(1.0, 2.0, 1.0), Palette.VCONCRETE, Structure.Mode.COLLAPSE, 50.0)
	unflagged_veyra.reality = VEYRA
	unflagged_veyra.cross_reality = false
	unflagged_veyra.label = "unflagged veyra brace"
	loc().add_child(unflagged_veyra)
	unflagged_veyra.global_position = xr_nova.global_position + Vector3(0, 0, -2.5)
	xr_nova.linked.append(unflagged_veyra)

	player.chain.cooldown_left = 0.0
	player.teleport(xr_nova.global_position + Vector3(0, -1.1, 1.8), 0.0)
	await frames(3)
	await press_key(KEY_G)
	await get_tree().create_timer(0.3).timeout
	ok(is_equal_approx(xr_nova.stability, 25.0) and is_equal_approx(xr_veyra.stability, 25.0),
		"8a. Cross-reality [G] pulse damages both Nova and opt-in Veyra structure (25 each)")
	ok(is_equal_approx(unflagged_veyra.stability, 50.0),
		"9. Unflagged Veyra structure stays immune to cross-reality propagation (50)")

	ok(await shift_with_q(VEYRA) and is_equal_approx(xr_veyra.stability, 25.0),
		"8b. Damaged Veyra structure state (25) persists when shifting to Veyra via [Q]")
	ok(await shift_with_q(NOVA), "Shifted back to Nova via [Q]")
	player.teleport(xr_nova.global_position + Vector3(0, -1.1, 1.8), 0.0)
	await frames(3)
	await press_key(KEY_E)
	await get_tree().create_timer(0.35).timeout
	ok(await shift_with_q(VEYRA) and xr_veyra.broken,
		"8c. Collapsing Nova brace in Nova via [E] shatters linked Veyra brace across shift")
	ok(await shift_with_q(NOVA), "Shifted back to Nova")
	unflagged_veyra.queue_free()
	await frames(3)

	# ---- Test 10: Structural transformation bridge creates physically traversable route ----
	var bridge := _find_structure("locked track bridge")
	ok(bridge != null and bridge.mode == Structure.Mode.TRANSFORM, "Located Scene 4 transformable track bridge")
	player.teleport(bridge.global_position + Vector3(0, -2.0, 2.0), 0.0)
	await frames(3)
	await press_key(KEY_E)
	await press_key(KEY_E)
	await get_tree().create_timer(1.15).timeout
	await frames(4)
	ok(bridge.broken and bridge.global_position.y < 0.5 and absf(bridge.rotation.x) < 0.05,
		"10a. Bridge transforms horizontally into lowered position (y=%.2f)" % bridge.global_position.y)
	# Walk physically along the transformed deck surface
	player.teleport(bridge.global_position + Vector3(0, 0.35, -1.8), PI)
	await frames(25)
	var start_on_deck := player.is_on_floor() and player.global_position.y >= 0.3
	Input.action_press("move_forward")
	await frames(45)
	Input.action_release("move_forward")
	await frames(5)
	ok(start_on_deck and player.is_on_floor() and player.global_position.z > bridge.global_position.z + 0.3,
		"10b. Player physically stands on and traverses transformed bridge (z=%.2f, y=%.2f)" % [player.global_position.z, player.global_position.y])

	# ---- Tests 11 & 12: Machinery destruction opens security gate & stuns nearby enemies 4s ----
	var conduits := _find_conduits()
	var sec_gate := _find_security_gate()
	var node1 := _find_interactable("Power node 01")
	ok(conduits.size() == 3 and sec_gate != null and node1 != null,
		"Located Node 01, 3 conduits, and connected SECURITY DOOR gate")
	var drone := EnemyAI.make_drone()
	loc().add_child(drone)
	drone.global_position = node1.global_position + Vector3(-2.5, 1.5, -1.0)
	await frames(3)

	player.chain.cooldown_left = 0.0
	player.teleport(node1.global_position + Vector3(0, 0, -4.4), 0.0)
	await frames(3)
	await press_key(KEY_G)
	await get_tree().create_timer(0.5).timeout
	await frames(5)
	var all_broken := true
	for c in conduits:
		if not c.broken:
			all_broken = false
	var gate_opened := not is_instance_valid(sec_gate)
	if not gate_opened:
		for cs in sec_gate.find_children("*", "CollisionShape3D", true, false):
			if (cs as CollisionShape3D).disabled:
				gate_opened = true
	ok(all_broken and node1.enabled and gate_opened,
		"11. Machinery destruction breaks conduits, unlocks Node 01, and opens connected security gate")
	ok(is_instance_valid(drone) and drone.stun_left >= 2.8,
		"12. Nearby enemy receives ~4-second stun (remaining=%.2fs)" % (drone.stun_left if is_instance_valid(drone) else 0.0))
	if is_instance_valid(drone):
		drone.queue_free()

	# ---- Test 17: Existing teammate / TransitStation mechanics (Node 01, Node 02 in Veyra, Stabilizer) ----
	player.teleport(node1.global_position, 0.0)
	await frames(3)
	await press_key(KEY_E, 72)
	await frames(4)
	await flush()
	player.interact_block_until = 0
	loc().clear_enemies()

	var node2 := _find_interactable("Power node 02")
	var stab := _find_interactable("Activate the reality stabilizer")
	ok(node2 != null and stab != null, "Located Node 02 and control room stabilizer")
	ok(await shift_with_q(VEYRA) and node2.can_use(),
		"17a. Node 02 accessible in Veyra while shutter blocks Nova")
	player.teleport(node2.global_position, 0.0)
	await frames(3)
	await press_key(KEY_E, 72)
	await frames(5)
	await flush()
	player.interact_block_until = 0
	loc().clear_enemies()
	ok(stab.enabled and node1.get_meta("done", false) and node2.get_meta("done", false) and node3.get_meta("done", false),
		"17b. All 3 nodes powered and control room stabilizer enabled cleanly")

	print("STRUCTURE TEST SUMMARY: %d failure(s)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
