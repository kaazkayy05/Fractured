extends Location
## CentralReactor.tscn — Location 4 (Zion). Rooms R1 Control Hall -> R2 Turbine Chasm -> R3 Convergence Chamber,
## physically joined by the W4 link corridors (art/scripts/build_wings.py), so the reactor is one walkable complex.
## Scene 6 "The Breaking Point": instability rises on its own; fight through the control hall (lockdown), an
##   ambush in the link corridor and the chasm, read Voss's log, reach R3.
##   At 100 instability (not yet critical) the reactor bleeds your health.
## Scene 7 "The Heart of the Fracture": confront Dr. Voss, fight the guardian, hold [E] on 3 convergence
##   nodes before instability hits the critical limit (lose condition).
## Reads EnemyAI + InstabilityManager per the architecture.

const R1 := Vector3(0, 0, 0)
const R2 := Vector3(48, 0, 3)          # R2's west door meets link A's east end
const R3 := Vector3(97.86, 0, 3)       # R3's west door meets link B's east end

var r1: Node3D
var r2: Node3D
var r3: Node3D
var guardian: EnemyAI
var nodes_done := 0
var r1_gate: StaticBody3D
var _shield_gen := 0
var _log_read := false
var _r2_cleared := false
var _hurt_t := 0.0


func scene_titles() -> Dictionary:
	return {6: "The Breaking Point", 7: "The Heart of the Fracture"}


func start(n: int) -> void:
	kill_y = -14.0
	environment(Color(0.03, 0.03, 0.06), Color(0.75, 0.78, 0.95), 0.8, 0.6)
	r1 = load_room("R1_ReactorControlHall", R1)
	r2 = load_room("R2_TurbineChasm", R2)
	r3 = load_room("R3_ConvergenceChamber", R3)
	var fx := load_room("R3_ConvergenceChamber_FX", R3, RealityManager.Reality.VEYRA)
	fx.name = "R3_FX"
	load_wing("W4")
	for base in [R1, R2, R3]:
		omni(base + Vector3(0, 7, 0), Color(0.85, 0.9, 1.0), 2.2, 26.0)
		omni(base + Vector3(-10, 4, 0), Color(0.85, 0.9, 1.0), 1.0, 14.0)
		omni(base + Vector3(10, 4, 0), Color(0.85, 0.9, 1.0), 1.0, 14.0)
	for x in [16.0, 24.0, 72.0, 80.0]:
		omni(Palette.bl(x, -3, 4.5), Palette.AMBER, 1.3, 10.0)
	omni(R3 + Vector3(0, 3, 0), Palette.CYAN, 3.0, 12.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if n <= 6:
		_scene6()
	else:
		_scene7()


func _physics_process(delta: float) -> void:
	super(delta)
	if player == null or player.dead:
		return
	# Scene 6: maxed instability burns the player (only Scene 7 can be lost to "critical")
	if not InstabilityManager.critical_enabled and InstabilityManager.value >= InstabilityManager.MAX:
		_hurt_t += delta
		player.take_damage(5.0 * delta, null, true)
		if _hurt_t > 2.0:
			_hurt_t = 0.0
			toast("Instability is maxed and the reactor is burning you! Hold [X] at a stabilizer to lower it.", 2.0)


# ---------------------------------------------------------------- Scene 6

func _scene6() -> void:
	set_scene(6, "Fight through the reactor control hall.")
	steps(["Clear the reactor control hall", "Survive the link corridor", "Cross the turbine chasm", "Read Dr. Voss's research log",
		"Enter the convergence chamber"])
	InstabilityManager.rise_per_sec = 0.55
	place_player(R1 + Palette.bl(-12, -3, 0), -PI / 2)
	allow_instability_spawns = true
	add_stabilizer(R1 + Palette.bl(8, -1, 0))
	add_stabilizer(R2 + Palette.bl(-15, 2, 0))
	r1_gate = gate(R1 + Palette.bl(12.2, -3, 2.0), Vector3(0.4, 4.0, 4.8))
	say([
		["Mira", "(through the seam) Can you hear me? I made it to the reactor's Veyra side. Things from both worlds are tangled together in here."],
		["You", "I can feel the instability climbing. It's spreading through everything."],
		["Mira", "My grandmother told stories about this place. Our worlds weren't always two. They were split, on purpose, a long time ago."],
		["Mira", "Defeating the guards seems to calm the reactor. Don't let it boil over."],
	], func():
		hud.tutorial("Instability", "The reactor makes INSTABILITY (amber bar) rise on its own here.\n\nShifting, bursts, chain reactions and collapses raise it more. Hold [X] at a stabilizer to remove 30 (3 uses per district).\n\nIf it maxes out, the reactor burns you. In the final chamber, hitting 100 starts a 30-second countdown: get it back below 100 in time or the realities collapse.")
		objective("Defeat the reactor guards. Watch the instability meter.")
		spawn_wave([R1 + Vector3(-3, 2.5, 1), R1 + Vector3(2, 2.5, 3), R1 + Vector3(5, 3, -2), R1 + Vector3(0, 3, -4),
			["elite", R1 + Vector3(6, 3.5, 4)]], _r1_cleared, true))


func _r1_cleared() -> void:
	step_done(0)
	_open_doors(r1, "ToR2")
	open_gate(r1_gate)
	checkpoint(R1 + Palette.bl(10, -3, 0), -PI / 2)
	objective("Go through the east blast door toward the turbine chasm.", R1 + Palette.bl(16, -3, 0), "Link corridor")
	trigger(R1 + Palette.bl(15, -3, 0), 2.5, _link_a)


func _link_a() -> void:
	objective("Ambush! Survive the link corridor.")
	waypoint(null)
	spawn_wave([["creature", Palette.bl(25, -1.5, 0)], ["creature", Palette.bl(25, -4.5, 0)], ["creature", Palette.bl(22, -3, 0)],
		Palette.bl(26, -3, 3.5)], _link_a_cleared, true)


func _link_a_cleared() -> void:
	step_done(1)
	checkpoint(R2 + Palette.bl(-18.5, 0, 0), -PI / 2)
	objective("Cross the turbine chasm on the root bridge. Don't fall.", R2 + Palette.bl(19, 0, 0), "Far side")
	spawn_wave([R2 + Vector3(-6, 2.5, -4), R2 + Vector3(0, 2.5, -3), R2 + Vector3(6, 2.5, -4), ["elite", R2 + Vector3(10, 3.5, 2)]], func():
		_r2_cleared = true
		step_done(2)
		toast("Chasm clear."))
	var log_pos := floor_near(R2 + Palette.bl(18.4, 1.2, 0), 2.5)
	var it := interactable(log_pos, "Read Dr. Voss's research log", _read_log, -1, 0.0, 2.4)
	var term := Palette.box(Vector3(0.8, 1.2, 0.4), Palette.CHARCOAL)
	term.position.y = 0.6
	it.add_child(term)
	var scr := Palette.box(Vector3(0.6, 0.4, 0.05), Palette.CYAN, 2.5)
	scr.position = Vector3(0, 1.0, -0.22)
	it.add_child(scr)
	trigger(R2 + Palette.bl(17, 0, 0), 4.0, func():
		checkpoint(R2 + Palette.bl(18, 0, 0), -PI / 2, true)
		step_done(2)
		objective("Read Dr. Voss's research log.", log_pos, "Log"))


func _open_doors(room: Node3D, tag: String) -> void:
	for n in room.find_children("*BlastDoor_%s_Leaf*" % tag, "Node3D", true, false):
		var ex: Dictionary = n.get_meta("extras", {})
		var off := float(ex.get("open_offset_m", 1.9))
		var tw := create_tween()
		tw.tween_property(n, "position", (n as Node3D).position + (n as Node3D).transform.basis.x.normalized() * off, 1.0)


func _read_log(_i: Interactable) -> void:
	_log_read = true
	step_done(3)
	say([
		["Log", "VOSS, PERSONAL LOG: The original separation held for a century, but the seam is wearing thin. Veyra keeps leaking back in."],
		["Log", "The stabilizers buy time. The convergence chamber can do better: a permanent cut. Nova safe forever."],
		["Log", "Projected effect on the Veyra side: total collapse. Regrettable. Necessary."],
		["You", "The 'experiment' was never about reading the seam. He wanted to sever it and let Veyra die."],
		["Mira", "(through the seam) Then we stop him. The chamber is just ahead, past the last corridor."],
	], func():
		var exit := Palette.bl(80, -3, 0)
		objective("Enter the convergence chamber.", exit, "Chamber")
		exit_marker(exit, Palette.VIOLET)
		trigger(exit, 2.6, _to_r3))


func _to_r3() -> void:
	step_done(4)
	await hud.fade_out(0.4)
	clear_enemies()
	await get_tree().process_frame
	_scene7()
	await hud.fade_in(0.5)


# ---------------------------------------------------------------- Scene 7

func _scene7() -> void:
	set_scene(7, "Confront Dr. Voss.")
	steps(["Confront Dr. Voss", "Activate the convergence nodes (0 / 3)", "Defeat the Reactor Guardian"])
	InstabilityManager.rise_per_sec = 0.0
	InstabilityManager.value = maxf(InstabilityManager.value, 30.0)
	place_player(R3 + Palette.bl(-12.8, 0, 0), -PI / 2)
	allow_instability_spawns = true
	add_stabilizer(R3 + Palette.bl(-10, 3.5, 0))
	var voss := npc(R3 + Palette.bl(-6.5, 0, 0), "Dr. Voss", Palette.SILVER, func(_i): pass, -1, -PI / 2)
	voss.enabled = false
	waypoint(R3 + Palette.bl(-6.5, 0, 0), "Dr. Voss")
	trigger(R3 + Palette.bl(-6.5, 0, 0), 4.5, func(): _confront(voss))


func _confront(voss: Interactable) -> void:
	step_done(0)
	say([
		["Dr. Voss", "So you found the log. Then you know there's no time left for debate."],
		["You", "There are people in Veyra, Doctor. Families. You've been killing them a district at a time."],
		["Dr. Voss", "Two realities can't hold one space. Either we cut the seam cleanly, or both worlds tear apart together."],
		["You", "Or we stop pulling them apart. Let them converge. Let them coexist."],
		["Dr. Voss", "Coexist? You've seen the instability. Convergence is a gamble with every life in both cities."],
		["You", "Severing it is a guarantee that half of them die. I'll take the gamble."],
		["Dr. Voss", "Then you leave me no choice. GUARDIAN: defend the core!"],
	], func():
		voss.queue_free()
		_start_boss())


func _start_boss() -> void:
	objective("Activate the convergence nodes (0 / 3) and defeat the guardian before instability goes critical.")
	checkpoint(R3 + Palette.bl(-12.8, 0, 0), -PI / 2, false)
	InstabilityManager.critical_enabled = true
	InstabilityManager.rise_per_sec = 0.9
	guardian = EnemyAI.make_guardian()
	guardian.position = ground(R3 + Vector3(0, 1.0, 5.5), 2.0, 6.0) + Vector3(0, 0.1, 0) - global_position
	add_child(guardian)
	guardian.home = R3
	guardian.aggro_range = 80.0
	enemies.append(guardian)
	guardian.died.connect(func(_g):
		step_done(2)
		_check_win())
	var specs := [["A", Palette.bl(0, 7.6, 0)], ["B", Palette.bl(-6.58, -3.8, 0)], ["C", Palette.bl(6.58, -3.8, 0)]]
	for s in specs:
		var pos := Location.node_pos(r3, "SM_ConvergenceNode_%s" % s[0], R3 + s[1])
		var it := interactable(Vector3(pos.x, 0, pos.z), "Activate convergence node %s" % s[0], _on_convergence, -1, 2.5, 2.6)
		it.marker_height = 2.6
		it.set_meta("light", beacon(Vector3(pos.x, 0, pos.z) + Vector3(0, 2.0, 0), Palette.AMBER, 0.4))
	_point_next_node()
	hud.tutorial("Boss: the Reactor Guardian", "The guardian is SHIELDED. Hold [E] on a convergence node (amber beacon) to break its shield for 10 seconds, then hit it hard.\n\nIn Nova it fires bolt volleys (guard them). In Veyra it slams the ground: get out of the amber ring.\n\nEach node also lowers instability by 25. Activate all three and defeat the guardian to win.")


func _point_next_node() -> void:
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it.prompt.begins_with("Activate convergence") and it.enabled:
			waypoint(it.global_position, it.prompt.trim_prefix("Activate "))
			return
	if is_instance_valid(guardian) and guardian.alive:
		waypoint(null)


func _on_convergence(it: Interactable) -> void:
	nodes_done += 1
	it.enabled = false
	var l: MeshInstance3D = it.get_meta("light")
	(l.material_override as StandardMaterial3D).albedo_color = Palette.VIOLET
	(l.material_override as StandardMaterial3D).emission = Palette.VIOLET
	InstabilityManager.add(-25.0)
	hud.flash(Palette.VIOLET, 0.4)
	step_text(1, "Activate the convergence nodes (%d / 3)" % nodes_done)
	if nodes_done >= 3:
		step_done(1)
	objective("Activate the convergence nodes (%d / 3) and defeat the guardian before instability goes critical." % nodes_done)
	_point_next_node()
	if is_instance_valid(guardian) and guardian.alive:
		guardian.shield = false
		_shield_gen += 1
		if nodes_done >= 3:
			toast("All nodes converged. The guardian's shield is gone for good. Finish it!", 4.0)
		else:
			toast("Shield down! Strike the guardian now (10 s).", 3.0)
			var gen := _shield_gen
			get_tree().create_timer(10.0, false).timeout.connect(func():
				if gen == _shield_gen and is_instance_valid(guardian) and guardian.alive and nodes_done < 3:
					guardian.shield = true
					toast("The guardian's shield is back up."))
		# reinforcements: a drone and a creature
		spawn_drone(R3 + Vector3(8, 3, 8))
		spawn("creature", R3 + Vector3(-8, 0.5, -8))
	_check_win()


func _check_win() -> void:
	if nodes_done < 3:
		return
	if is_instance_valid(guardian) and guardian.alive:
		return
	InstabilityManager.critical_enabled = false
	InstabilityManager.rise_per_sec = 0.0
	clear_enemies()
	waypoint(null)
	say([
		["Dr. Voss", "(from the core) No... the seam is closing the wrong way. They're... merging."],
		["Mira", "(her voice is clear now, no static) I can see you. Actually see you, standing in the same room."],
		["You", "The realities are converging. Nova and Veyra, together."],
		["Dr. Voss", "...Then I hope you're right. For all our sakes."],
	], func():
		hud.flash(Color.WHITE, 1.5)
		RealityManager.set_merged(true)
		await get_tree().create_timer(1.0).timeout
		completed.emit())
