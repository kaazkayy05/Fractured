extends Location
## TransitStation.tscn — Location 3 (Megan). Rooms: N2 Transit Station (Nova) / V2 Flooded Station (Veyra)
## + W2 concourse (east), W3 west tunnel, and N3 / V3 Residential Atrium / Survivor Sanctuary (rotated, west).
## Scene 4 "The Forgotten Station": clear the concourse, manipulate structures, power 3 nodes (reinforcements
##   arrive as you go), run the stabilizer (protects Nova, damages Veyra).
##   Node 01: an electrified field powered by three linked unstable conduits -> Chain Reaction [G] (or E each).
##   Node 02: sealed behind a Nova security shutter -> reach it from Veyra.
##   Node 03: caged behind an unstable wall -> Structural Manipulation [E] x4.
## Scene 5 "Someone on the Other Side": locked in Veyra, survive the quiet storm, investigate the damage, follow
##   the west tunnel to the Survivor Sanctuary, meet Mira, defend the sanctuary -> reactor.

const NOVA := RealityManager.Reality.NOVA
const VEYRA := RealityManager.Reality.VEYRA
const SANCTUARY_OFFSET := Vector3(-45, 0, -7)          # bl(-45, 7): N3/V3 rotated +90 deg

var nova_room: Node3D
var veyra_room: Node3D
var nodes_on := 0
var node_lights: Array = []
var node_its: Array = []
var stabilizer: Interactable
var clues := 0
var mira: Interactable
var _mira_stage := 0
var concourse_gate: StaticBody3D
var tunnel_gate: StaticBody3D
var concourse_cleared := false
var storm_cleared := false
var sanctuary_cleared := false
var _scene4_signs: Array = []


func scene_titles() -> Dictionary:
	return {4: "The Forgotten Station", 5: "Someone on the Other Side"}


static func s3(x: float, y: float, z: float) -> Vector3:
	## a Blender-frame point inside the rotated N3 / V3 sanctuary -> Godot world
	return SANCTUARY_OFFSET + Palette.bl(x, y, z).rotated(Vector3.UP, PI / 2)


func start(n: int) -> void:
	kill_y = -12.0
	environment(Color(0.05, 0.07, 0.09), Color(0.78, 0.84, 0.92), 0.85, 0.7)
	nova_room = load_room("N2_TransitStation", Vector3.ZERO, NOVA)
	veyra_room = load_room("V2_FloodedTransitStation", Vector3.ZERO, VEYRA)
	load_wing("W2")
	load_wing("W3")
	load_room("N3_ResidentialAtrium", SANCTUARY_OFFSET, NOVA, PI / 2)
	load_room("V3_SurvivorSanctuary", SANCTUARY_OFFSET, VEYRA, PI / 2)
	for p in [Vector3(12, 6, 0), Vector3(-4, 8, 0), Vector3(-14, 8, -4), Vector3(4, 6, 6), Vector3(14, 6, -7)]:
		omni(p, Color(0.9, 0.95, 1.0), 1.3, 16.0)
	for p in [Palette.bl(24, -7, 6), Palette.bl(34, -14, 6), Palette.bl(34, 2, 6), Palette.bl(42, -7, 6), Palette.bl(-26, 7, 3.5)]:
		omni(p, Color(0.9, 0.95, 1.0), 1.5, 18.0)
	for p in [s3(0, -6, 5), s3(0, 4, 6), s3(-8, 2, 4), s3(8, 2, 4)]:
		omni(p, Palette.LANTERN, 1.4, 16.0)
	# the sanctuary's side entrance opens onto nothing: a wall of rubble just outside it
	blocker(s3(-16.2, -1, 1.6), Vector3(0.6, 3.2, 3.6).rotated(Vector3.UP, PI / 2).abs(), Palette.VCONCRETE)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if n <= 4:
		_scene4()
	else:
		_scene5()


# ---------------------------------------------------------------- Scene 4

func _scene4() -> void:
	set_scene(4, "Listen to Dr. Voss.")
	steps(["Clear the concourse", "Enter the station", "Power node 01 (electrified field)", "Power node 02 (security shutter)",
		"Power node 03 (collapsed wall)", "Activate the stabilizer (upstairs control room)"])
	RealityManager.set_reality(NOVA)
	place_player(Palette.bl(43, -7, 0), PI / 2)
	allow_instability_spawns = true
	add_stabilizer(Palette.bl(19, -4, 0))
	_build_node1()
	_build_node2()
	_build_cross_reality_pair()
	_build_transform_ramp()
	_build_tactical_barricade()
	_build_node3()
	stabilizer = interactable(Palette.bl(-4, 7.5, 5), "Activate the reality stabilizer", _activate_stabilizer, -1, 1.5, 2.6)
	stabilizer.enabled = false
	beacon(Palette.bl(-4, 7.5, 5) + Vector3(1.2, 0, 0), Palette.AMBER, 1.6)
	concourse_gate = gate(Palette.bl(18.45, -7, 2.0), Vector3(0.4, 4.0, 5.2))
	say([
		["Dr. Voss", "(comm) The transit station. Before the accident this was the anchor point for the city's reality stabilizer."],
		["Dr. Voss", "(comm) The concourse has gone into lockdown. Whatever tripped it is still in there with you."],
	], func():
		objective("Clear the concourse. The station doors are locked down until it's safe.")
		spawn_wave([Palette.bl(30, -16, 3), Palette.bl(30, 2, 3), Palette.bl(24, -7, 3),
			["creature", Palette.bl(34, -10, 0)], ["creature", Palette.bl(34, -3, 0)]], _concourse_cleared, true))


func _concourse_cleared() -> void:
	concourse_cleared = true
	step_done(0)
	open_gate(concourse_gate)
	checkpoint(Palette.bl(21, -7, 0), PI / 2)
	objective("Enter the station.", Palette.bl(16, -7, 0), "Station")
	trigger(Palette.bl(16, -7, 0), 3.0, _enter_station)


func _enter_station() -> void:
	step_done(1)
	checkpoint(Palette.bl(16, -7, 0), PI / 2, false)
	say([
		["Dr. Voss", "(comm) The stabilizer clamps the seam shut around Nova. Power its three nodes, then start it from the control room upstairs."],
		["You", "The station looks wrecked on both sides. Unstable supports everywhere."],
		["Dr. Voss", "(comm) Then use them. Careful, though: every extra reaction in a chain adds instability to the area."],
	], func():
		hud.tutorial("Structures and Chain Reactions", "Unstable structures glow amber as you damage them. Press [E] within 3 m to manipulate a structure (collapsing supports, triggering transforms, or wrecking machinery).\n\n[G] CHAIN REACTION pulses every linked structure within 6 m at once (10 s cooldown). Collapsing an unstable support with [E] can also trigger linked neighbors—and cross-reality braces carry damage across Nova and Veyra (+10 instability per extra reaction).")
		objective("Power the three nodes (0 / 3), then reach the control room.")
		_point_next_node())


func _point_next_node() -> void:
	for it in node_its:
		if not (it as Interactable).get_meta("done", false):
			waypoint((it as Interactable).global_position, (it as Interactable).prompt)
			return
	waypoint(Palette.bl(-4, 7.5, 5), "Stabilizer")


func _node_pos(i: int, fb: Vector3) -> Vector3:
	return Location.node_pos(nova_room, "SM_PowerNode_0%d" % i, fb)


func _make_node(i: int, pos: Vector3, reality := -1) -> Interactable:
	var it := interactable(pos, "Power node %02d" % i, _on_node, reality, 1.0, 2.4)
	it.marker_height = 2.2
	var l := beacon(pos + Vector3(0, 1.8, 0), Palette.AMBER, 0.4)
	node_lights.append(l)
	it.set_meta("light", l)
	it.set_meta("index", i)
	node_its.append(it)
	return it


func _build_node1() -> void:
	var p := _node_pos(1, Palette.bl(6, -8.9, 0))
	var floor_p := Vector3(p.x, 0, p.z)
	var it := _make_node(1, floor_p)
	it.enabled = false
	var conduits: Array = []
	for off in [Vector3(-2.8, 0.75, -1.6), Vector3(2.8, 0.75, -1.6), Vector3(0, 0.75, -3.2)]:
		var s := structure(floor_p + off, Vector3(0.6, 1.5, 0.6), Palette.SILVER, Structure.Mode.MACHINERY, 25.0, -1, "overloaded conduit")
		conduits.append(s)
	for s in conduits:
		for o in conduits:
			if o != s:
				s.linked.append(o)
	var hz := Hazard.new()
	hz.radius = 2.2
	hz.height = 3.0
	hz.dps = 25.0
	hz.sources = conduits
	add_child(hz)
	hz.global_position = floor_p
	# Connected security alcove opened when Node 01's machinery conduits collapse.
	var booth_pos := floor_p + Vector3(5.5, 0, 0.2)
	blocker(booth_pos + Vector3(0, 1.25, 1.1), Vector3(2.4, 2.5, 0.25), Palette.CHARCOAL)
	blocker(booth_pos + Vector3(-1.1, 1.25, 0), Vector3(0.25, 2.5, 2.0), Palette.CHARCOAL)
	blocker(booth_pos + Vector3(1.1, 1.25, 0), Vector3(0.25, 2.5, 2.0), Palette.CHARCOAL)
	var conduit_gate := gate(booth_pos + Vector3(0, 1.25, -1.0), Vector3(2.0, 2.5, 0.25), "SECURITY DOOR: break Node 01 conduits")
	var cache := Pickup.make_energy(25.0)
	add_child(cache)
	cache.global_position = booth_pos
	var cb := func(_s):
		if not hz.active and not it.get_meta("unlocked", false):
			it.set_meta("unlocked", true)
			it.enabled = true
			open_gate(conduit_gate)
			var stunned := 0
			for e in get_tree().get_nodes_in_group("enemy"):
				var ai := e as EnemyAI
				if ai and ai.alive and ai.global_position.distance_to(floor_p) <= 12.0:
					ai.stun(4.0)
					stunned += 1
			var msg := "Node 01 field collapsed and connected security door unlocked."
			if stunned > 0:
				msg = "Conduit surge stunned %d nearby defense unit(s) and opened the security door." % stunned
			toast(msg)
	for s in conduits:
		(s as Structure).collapsed.connect(func(x): cb.call(x), CONNECT_DEFERRED)


func _build_node2() -> void:
	var p := _node_pos(2, Palette.bl(-12.5, 9, 5))
	_make_node(2, p)
	# Nova security shutter boxes the node in; it does not exist in Veyra.
	var c := Palette.SILVER.darkened(0.2)
	blocker(p + Vector3(0, 1.3, 1.5), Vector3(3.2, 2.6, 0.2), c, NOVA)
	blocker(p + Vector3(-1.6, 1.3, 0.2), Vector3(0.2, 2.6, 2.6), c, NOVA)
	blocker(p + Vector3(1.6, 1.3, 0.2), Vector3(0.2, 2.6, 2.6), c, NOVA)
	var sign := Label3D.new()
	sign.text = "SECURITY LOCKDOWN\n(not in Veyra?)"
	sign.modulate = Palette.AMBER
	sign.font_size = 48
	add_child(sign)
	sign.global_position = p + Vector3(0, 2.0, 1.65)
	RealityManager.register_layer(sign, NOVA)


func _station_sign(pos: Vector3, text: String, color := Palette.CYAN, reality := -1) -> Label3D:
	var sign := Label3D.new()
	sign.text = text
	sign.modulate = color
	sign.font_size = 38
	sign.outline_size = 8
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(sign)
	sign.global_position = pos
	RealityManager.register_layer(sign, reality)
	_scene4_signs.append(sign)
	return sign


func _build_cross_reality_pair() -> void:
	## Linked Nova <-> Veyra structural pair demonstrating cross-reality and [E] collapse propagation.
	var p_nova := Palette.bl(-10.5, -6.0, 0) + Vector3(0, 1.1, 0)
	var p_veyra := Palette.bl(-14.0, -6.0, 0) + Vector3(0, 1.1, 0)
	var s_nova := structure(p_nova, Vector3(1.1, 2.2, 1.1), Palette.CYAN, Structure.Mode.COLLAPSE, 50.0, NOVA, "Nova resonance brace (linked to Veyra)")
	var s_veyra := structure(p_veyra, Vector3(1.1, 2.2, 1.1), Palette.AMBER, Structure.Mode.COLLAPSE, 50.0, VEYRA, "Veyra resonance brace (linked to Nova)")
	s_nova.cross_reality = true
	s_veyra.cross_reality = true
	s_nova.chain_on_collapse = true
	s_veyra.chain_on_collapse = true
	s_nova.linked = [s_veyra]
	s_veyra.linked = [s_nova]
	s_veyra.collapsed.connect(func(_s):
		if RealityManager.active == NOVA:
			toast("Cross-reality resonance: collapsing the Nova brace shattered its Veyra counterweight."), CONNECT_DEFERRED)
	_station_sign((p_nova + p_veyra) * 0.5 + Vector3(0, 1.5, 0), "CROSS-REALITY LINK\n[E] collapse or [G] pulse cascades to linked Veyra brace", Palette.CYAN)


func _build_transform_ramp() -> void:
	## Tilted counterweight that transforms into a walkable horizontal service bridge over the central track.
	var pivot_base := Palette.bl(-5.0, -1.0, 0)
	var ramp := structure(pivot_base + Vector3(0, 2.0, 0), Vector3(2.4, 0.35, 5.0), Palette.SILVER, Structure.Mode.TRANSFORM, 50.0, -1, "locked track bridge")
	ramp.rotation.x = PI * 0.44
	ramp.transform_to = Transform3D(Basis.IDENTITY, pivot_base + Vector3(0, 0.22, 0))
	ramp.collapsed.connect(func(_s): toast("Track bridge lowered into position."), CONNECT_DEFERRED)
	_station_sign(pivot_base + Vector3(0, 2.6, 0), "TRANSFORMABLE BRIDGE\nPress [E] twice (or [G] nearby) to drop ramp", Palette.SILVER)


func _build_tactical_barricade() -> void:
	## Linked cargo barricades affecting ground enemy routing and opening a direct lane when collapsed via [E] or [G].
	var p1 := Palette.bl(1.5, 0.5, 0) + Vector3(0, 1.0, 0)
	var p2 := Palette.bl(4.5, 0.5, 0) + Vector3(0, 1.0, 0)
	var b1 := structure(p1, Vector3(2.6, 2.0, 0.7), Palette.CHARCOAL.lightened(0.15), Structure.Mode.COLLAPSE, 25.0, -1, "linked cargo barricade")
	var b2 := structure(p2, Vector3(2.6, 2.0, 0.7), Palette.CHARCOAL.lightened(0.15), Structure.Mode.COLLAPSE, 25.0, -1, "linked cargo barricade")
	b1.chain_on_collapse = true
	b2.chain_on_collapse = true
	b1.linked = [b2]
	b2.linked = [b1]
	b1.collapsed.connect(func(_s): toast("Barricade breached—direct station lane opened."), CONNECT_DEFERRED)
	_station_sign((p1 + p2) * 0.5 + Vector3(0, 1.5, 0), "LINKED BARRICADES\nDetours ground hostiles | [E] or [G] collapses both", Palette.AMBER)


func _build_node3() -> void:
	var p := _node_pos(3, Palette.bl(16, 8.6, 0))
	var floor_p := Vector3(p.x, 0, p.z)
	var it := _make_node(3, floor_p)
	it.enabled = false
	var c := Palette.CHARCOAL
	var wall := structure(floor_p + Vector3(0, 1.25, 1.5), Vector3(3.2, 2.5, 0.3), Palette.VCONCRETE, Structure.Mode.COLLAPSE, 100.0, -1, "collapsed support wall")
	wall.collapsed.connect(func(_s):
		it.enabled = true
		FX.ring(self, floor_p + Vector3(0, 0.2, 0), 2.5, Palette.CYAN, 0.4)
		toast("Support wall collapsed. Power node 03 is accessible."), CONNECT_DEFERRED)
	blocker(floor_p + Vector3(-1.6, 1.25, 0.3), Vector3(0.3, 2.5, 2.4), c)
	blocker(floor_p + Vector3(1.6, 1.25, 0.3), Vector3(0.3, 2.5, 2.4), c)


func _on_node(it: Interactable) -> void:
	var l: MeshInstance3D = it.get_meta("light")
	var m := l.material_override as StandardMaterial3D
	m.albedo_color = Palette.CYAN
	m.emission = Palette.CYAN
	it.set_meta("done", true)
	nodes_on += 1
	step_done(1 + int(it.get_meta("index")))
	objective("Power the three nodes (%d / 3), then reach the control room." % nodes_on)
	_point_next_node()
	if nodes_on == 1:
		say([
			["You", "Node online. Doctor, when I broke that wall in Nova, the same wall in Veyra cracked too."],
			["Dr. Voss", "(comm) The two sides share structure at this anchor point. Push on one and the other feels it."],
			["You", "So everything we do here hurts somebody over there?"],
			["Dr. Voss", "(comm) ...Let's focus on the nodes. And watch the doors, the power surge woke up more of the patrol."],
		], func():
			spawn_wave([Palette.bl(14, -4, 3), Palette.bl(14, -10, 3), Palette.bl(10, -7, 3)], func(): toast("Reinforcements down."), true))
	elif nodes_on == 2:
		spawn_wave([["creature", Palette.bl(0, -4, 0)], ["creature", Palette.bl(6, 2, 0)], ["elite", Palette.bl(10, 0, 4)]], func(): toast("Area clear."), true)
		toast("Something's coming through the seam. Get ready!", 3.0)
	elif nodes_on == 3:
		stabilizer.enabled = true
		objective("All nodes powered. Activate the stabilizer in the upstairs control room.", Palette.bl(-4, 7.5, 5), "Stabilizer")
		say([["Dr. Voss", "(comm) All three nodes are live! Get to the control room. Upstairs, west side."]])


func _activate_stabilizer(_i: Interactable) -> void:
	step_done(5)
	say([
		["Dr. Voss", "(comm) Stabilizer spinning up. Nova's grid is locking back into phase. It's working!"],
		["You", "Wait. Something's wrong. The Veyra side, the walls are crumbling, the water's rising."],
		["Dr. Voss", "(comm) An acceptable side effect. The stabilizer pulls its strength from the other reality."],
		["You", "You knew? Doctor? Doctor!"],
	], _stabilizer_fx)


func _stabilizer_fx() -> void:
	hud.flash(Palette.CYAN, 1.0)
	FX.sphere(self, Palette.bl(-4, 7.5, 5.5), 30.0, Palette.CYAN, 1.2)
	await get_tree().create_timer(0.8).timeout
	await hud.fade_out(0.6)
	clear_enemies()
	_scene5()
	await hud.fade_in(0.8)


# ---------------------------------------------------------------- Scene 5

func _scene5() -> void:
	set_scene(5, "Investigate the damaged Veyra station.")
	steps(["Survive the quiet storm", "Investigate the damage (0 / 3)", "Follow the west tunnel to the sanctuary",
		"Talk to the stranger", "Defend the sanctuary", "Take the service exit toward the reactor"])
	RealityManager.set_reality(VEYRA)
	player.reality_shift.locked = true
	player.reality_shift.lock_reason = "The stabilizer has pinned the seam shut. You are stuck in Veyra."
	if stabilizer:
		stabilizer.enabled = false
	for sign in _scene4_signs:
		if is_instance_valid(sign):
			sign.queue_free()
	_scene4_signs.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame
	place_player(ground(Palette.bl(-6.5, 6.0, 5.2)), PI)
	allow_instability_spawns = true
	add_stabilizer(ground(Palette.bl(-3.5, 4.0, 5.2)))
	# stabilizer damage in Veyra: collapsed debris + flicker lights
	for p in [Palette.bl(2, 2, 0.6), Palette.bl(-6, -2, 0.6), Palette.bl(10, 4, 0.6)]:
		blocker(p, Vector3(1.6, 1.2, 1.4), Palette.VCONCRETE.darkened(0.3), VEYRA)
	omni(Palette.bl(6, -8.0, 1.5), Palette.AMBER, 1.5, 6.0)
	tunnel_gate = gate(Palette.bl(-18.45, 7, 1.8), Vector3(0.4, 3.6, 3.6), "Investigate the damage first")
	say([
		["You", "The water's higher than before. Everything is cracking."],
		["You", "And something's moving down there. The stabilizer pulse has driven the creatures wild."],
	], func():
		objective("Survive the quiet storm: defeat the creatures. (You can't shift: you're stuck in Veyra.)")
		spawn_wave([["creature", Palette.bl(6, -4, 0)], ["creature", Palette.bl(-4, -6, 0)], ["creature", Palette.bl(12, 4, 0)]],
			_storm_cleared, true))


func _storm_cleared() -> void:
	storm_cleared = true
	step_done(0)
	checkpoint(ground(Palette.bl(-6.5, 6.0, 5.2)), PI, false)
	var clue_defs := [
		[Location.node_pos(veyra_room, "SM_PowerNode_01", Palette.bl(6, -8.9, 0)), "Inspect the drained power node", [
			["You", "This node is completely dark, burned out from the inside. It's the twin of the one I powered in Nova."],
			["You", "The stabilizer didn't make that energy. It took it from here."]]],
		[Location.node_pos(veyra_room, "SM_PowerNode_03", Palette.bl(16, 8.6, 0)), "Inspect the cracked generator bay", [
			["You", "The cracks are fresh. Same pattern as the wall I brought down, only far worse."]]],
		[Palette.bl(-9.5, 0, 0), "Inspect the survivors' belongings", [
			["You", "Blankets, lanterns, a child's drawing of the station. People were living here, today."],
			["You", "Footprints lead west, into the tunnel. They left in a hurry."]]],
	]
	for c in clue_defs:
		var pos: Vector3 = c[0]
		var lines: Array = c[2]
		var it := interactable(ground(Vector3(pos.x, pos.y + 0.5, pos.z)), c[1], func(i): _on_clue(i, lines), VEYRA, 0.0, 2.4)
		it.marker_height = 1.6
	objective("Investigate the damage the stabilizer caused (0 / 3).")
	_point_next_clue()


func _point_next_clue() -> void:
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it.prompt.begins_with("Inspect") and it.enabled:
			waypoint(it.global_position, "Clue")
			return
	waypoint(null)


func _on_clue(it: Interactable, lines: Array) -> void:
	clues += 1
	it.enabled = false
	step_text(1, "Investigate the damage (%d / 3)" % clues)
	say(lines, func():
		if clues >= 3:
			step_done(1)
			open_gate(tunnel_gate)
			_build_sanctuary()
			objective("Follow the footprints through the west tunnel.", s3(0, -9, 0), "Sanctuary")
		else:
			objective("Investigate the damage the stabilizer caused (%d / 3)." % clues)
			_point_next_clue())


func _build_sanctuary() -> void:
	mira = npc(ground(s3(0, -7.5, 0.5)), "Mira", Palette.FOREST, _talk_mira, VEYRA, PI / 2 + PI)
	for p in [s3(-3, -6, 0.5), s3(3.5, -5.5, 0.5)]:
		var lantern := beacon(ground(p), Palette.LANTERN, 0.5)
		lantern.scale = Vector3(1.5, 1, 1.5)
	trigger(s3(0, -9.5, 0), 4.0, func():
		step_done(2)
		checkpoint(ground(s3(0, -9.5, 0.5)), -PI / 2, false)
		objective("Talk to the stranger.", mira.global_position, "Stranger"))


func _talk_mira(_i: Interactable) -> void:
	match _mira_stage:
		0:
			_mira_stage = 1
			step_done(2)
			step_done(3)
			say([
				["Mira", "Don't move! You... you're one of them. A Nova ghost. Your stabilizer just tore the east platform in half."],
				["Mira", "I'm Mira. This is Veyra. It's not a theory or an echo, it's my home, and people live here. These people."],
				["You", "I didn't know. I was told this place was empty. A reflection."],
				["Mira", "Every time your city 'stabilizes', ours loses a district. We call them the quiet storms."],
				["You", "I saw the damage. The nodes, the cracks, the shelter. I'm sorry."],
				["Mira", "Sorry won't... wait. Listen. Those are drones. YOUR drones, coming through the breach the stabilizer tore open."],
				["Mira", "If you're really sorry, help us hold them off!"],
			], _defend)
		1:
			say([["Mira", "Hold them at the entrance! Don't let them reach the families!"]])
		2:
			say([
				["Mira", "You actually fought for us. Alright, Nova. I believe you."],
				["Mira", "The stabilizers are only the outer ring of it. Everything feeds into the central reactor, where the seam was first cut."],
				["Mira", "Take the old service exit on the west side. It runs straight down to the reactor. I'll meet you there."],
			], func():
				_mira_stage = 3
				var ex := ground(s3(-14.2, -1, 0.5))
				objective("Take the service exit toward the Central Reactor.", ex, "Service exit")
				exit_marker(ex, Palette.FOREST.lightened(0.4))
				trigger(s3(-14.2, -1, 0), 2.6, func():
					step_done(5)
					completed.emit()))
		_:
			say([["Mira", "The service exit, west side. Go."]])


func _defend() -> void:
	objective("Defend the sanctuary from the drones coming through the breach.")
	waypoint(null)
	var e := s3(0, -11, 0)
	spawn_wave([e + Vector3(4, 3, -3), e + Vector3(5, 3, 3), e + Vector3(8, 3.5, 0), ["elite", e + Vector3(10, 4, 0)],
		["creature", ground(Palette.bl(-26, 7, 0.5))]], func():
			sanctuary_cleared = true
			_mira_stage = 2
			step_done(4)
			objective("Talk to Mira.", mira.global_position, "Mira"), true)
