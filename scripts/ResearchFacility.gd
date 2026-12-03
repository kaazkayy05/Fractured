extends Location
## ResearchFacility.tscn — Location 1 (Hali). Rooms: N1 Research Facility (Nova) / V1 Reclaimed Facility (Veyra)
## + the W1 research wing (south corridor, armory, calibration hall, loading dock).
## Scene 1 "The Experiment": talk to Dr. Voss, pick up the field kit, pass the calibration drill (training
##   drones = combat tutorial), activate the three consoles -> explosion.
## Scene 2 "The First Shift": learn Reality Shift + Fracture Energy, break out through the crystal, fight
##   through the overrun calibration hall (drones + Veyra creatures), escape via the loading dock.

const NOVA := RealityManager.Reality.NOVA
const VEYRA := RealityManager.Reality.VEYRA

var nova_room: Node3D
var consoles_done := 0
var console_lights: Array = []
var voss: Interactable
var barrier: Structure
var debris: Array = []
var hall_gate: StaticBody3D
var kit: Interactable
var drill_done := false
var hall_cleared := false
var _met_voss := false
var _first_veyra := false
var _energy_hint := false


func scene_titles() -> Dictionary:
	return {1: "The Experiment", 2: "The First Shift"}


func start(n: int) -> void:
	environment(Color(0.04, 0.06, 0.08), Color(0.78, 0.86, 0.95), 0.85, 0.7)
	nova_room = load_room("N1_ResearchFacility", Vector3.ZERO, NOVA)
	load_room("V1_ReclaimedResearchFacility", Vector3.ZERO, VEYRA)
	load_wing("W1")
	omni(Vector3(0, 7, 0), Color(0.85, 0.95, 1.0), 2.0, 20.0)
	omni(Vector3(-9, 4, 3), Color(0.9, 0.95, 1.0), 1.2, 14.0)
	omni(Vector3(9, 4, 3), Color(0.9, 0.95, 1.0), 1.2, 14.0)
	omni(Vector3(0, 3, 6), Palette.CYAN, 1.0, 8.0)
	# research wing lighting
	for p in [Palette.bl(0, -14, 3.5), Palette.bl(7, -15, 3.2), Palette.bl(-8, -27, 5.5), Palette.bl(8, -27, 5.5),
			Palette.bl(-8, -39, 5.5), Palette.bl(8, -39, 5.5), Palette.bl(0, -49, 4.0)]:
		omni(p, Color(0.88, 0.94, 1.0), 1.4, 14.0)
	# the lab's east side door opens onto nothing: seal it
	blocker(Palette.bl(14.6, -7, 1.6), Vector3(0.4, 3.2, 3.0), Palette.CHARCOAL)
	RealityManager.set_reality(NOVA)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if n <= 1:
		_scene1()
	else:
		_scene2(true)


# ---------------------------------------------------------------- Scene 1

func _scene1() -> void:
	set_scene(1, "Talk to Dr. Voss.")
	steps(["Talk to Dr. Voss", "Collect your field kit from the armory", "Pass the calibration drill (0 / 3)",
		"Activate the three consoles (0 / 3)"])
	place_player(Palette.bl(0, -7.4, 0), 0.0)
	player.reality_shift.locked = true
	voss = npc(Palette.bl(-5.0, -3.2, 0), "Dr. Voss", Palette.SILVER, _talk_voss, -1, deg_to_rad(-120))
	waypoint(Palette.bl(-5.0, -3.2, 0), "Dr. Voss")
	var fallbacks := [Palette.bl(-2.6, -4.503, 0), Palette.bl(0, -5.2, 0), Palette.bl(2.6, -4.503, 0)]
	for i in 3:
		var pos := Location.node_pos(nova_room, "SM_Console_0%d" % (i + 1), fallbacks[i])
		pos.y = 0.0
		var it := interactable(pos, "Activate console %d" % (i + 1), _on_console, NOVA, 0.0, 2.1)
		it.enabled = false
		it.marker_height = 1.9
		var light := beacon(pos + Vector3(0, 1.3, 0), Palette.AMBER, 0.3)
		console_lights.append(light)
		it.set_meta("index", i)
	# field kit on the armory desk
	kit = interactable(Palette.bl(8.4, -15, 0), "Take your field kit (baton + guard gauntlet)", _take_kit, -1, 0.0, 2.2)
	kit.enabled = false
	kit.marker_height = 1.6
	var case := Palette.box(Vector3(0.7, 0.2, 0.45), Palette.CHARCOAL)
	case.position = Vector3(0.9, 1.15, 0)
	kit.add_child(case)
	var glow := Palette.box(Vector3(0.5, 0.04, 0.3), Palette.CYAN, 2.5)
	glow.position = Vector3(0.9, 1.27, 0)
	kit.add_child(glow)


func _talk_voss(_i: Interactable) -> void:
	if not _met_voss:
		_met_voss = true
		say([
			["Dr. Voss", "There you are. The resonance vessel is charged, and today we find out whether my life's work holds together."],
			["You", "Remind me what we're actually trying to prove?"],
			["Dr. Voss", "That reality has a seam. Nova sits on one side of it. If we can read that seam, we can reinforce it and keep the city stable forever."],
			["You", "The overnight logs showed energy readings that weren't ours. Something answering from the other side of the vessel."],
			["Dr. Voss", "Echoes. Instrument noise. ...Probably. But after last week's surges, security insists nobody runs the vessel without a field kit."],
			["Dr. Voss", "Your kit is in the armory, down the south corridor. Grab it and run the calibration drill in the hall next door. Then the consoles."],
		], func():
			step_done(0)
			kit.enabled = true
			objective("Collect your field kit from the armory (south corridor, east door).", Palette.bl(8.4, -15, 0), "Armory"))
	elif not drill_done:
		say([["Dr. Voss", "Field kit first, then the calibration drill. Armory's down the south corridor."]])
	elif consoles_done < 3:
		say([["Dr. Voss", "Three consoles, three phases. Don't keep the vessel waiting."]])


func _take_kit(_i: Interactable) -> void:
	player.unlock(["combat", "guard", "blaster"])
	step_done(1)
	objective("Run the calibration drill in the hall: defeat 3 training drones.", Palette.bl(0, -30, 0), "Calibration hall")
	hud.tutorial("Combat", "Click [Left Mouse] to strike with your baton. Up to three clicks in a row make a combo; the third hit is the strongest.\n\nEnemies show a health bar. Damage numbers pop out of every hit. Landing hits also charges your Fracture Energy (the violet bar).")
	hud.tutorial("Rift Blaster", "Your kit also has a Rift Blaster sidearm. Press [2] (or Tab / mouse wheel) to draw it and [1] to go back to the baton.\n\nHold [Left Mouse] to fire at the crosshair. Every shot builds HEAT (the cyan bar). Let go and it vents; max it out and the blaster OVERHEATS and locks until it's cool.\n\nThe blaster is great for drones out of reach. The baton hits harder up close and charges Fracture Energy faster.")
	trigger(Palette.bl(0, -24, 0), 3.5, _start_drill)


func _start_drill() -> void:
	checkpoint(Palette.bl(0, -23.5, 0), PI)
	say([["Dr. Voss", "(intercom) Calibration drones are live. They fire stun bolts. Hold [RMB] to guard, and time it right for a counter."]], func():
		hud.tutorial("Guard and Counter", "Hold [Right Mouse] to guard: you take 75% less damage.\n\nStart guarding JUST before a hit lands (within 0.3 s) for a PERFECT COUNTER: you take nothing, the attacker is stunned, and your next strike deals 2.5x damage.\n\nHealth slowly regenerates when you avoid damage for a few seconds.")
		spawn_wave([["training", Palette.bl(-6, -36, 2.2)], ["training", Palette.bl(0, -40, 2.2)], ["training", Palette.bl(6, -36, 2.2)]],
			_drill_cleared, true)
		_drill_counter())


func _drill_counter() -> void:
	while is_inside_tree() and not drill_done:
		var alive := 0
		for e in get_tree().get_nodes_in_group("enemy"):
			alive += 1
		step_text(2, "Pass the calibration drill (%d / 3)" % (3 - alive))
		await get_tree().create_timer(0.3).timeout


func _drill_cleared() -> void:
	drill_done = true
	step_text(2, "Pass the calibration drill (3 / 3)")
	step_done(2)
	say([
		["Dr. Voss", "(intercom) Calibration passed. Not bad for a lab tech."],
		["Dr. Voss", "(intercom) Now come back to the vessel and bring the three consoles online."],
	], func():
		checkpoint(Palette.bl(0, -7.4, 0), 0.0, false)
		objective("Activate the consoles (0 / 3).", Palette.bl(0, -4.8, 0), "Consoles")
		for it in get_tree().get_nodes_in_group("interactable"):
			if it.has_meta("index"):
				it.enabled = true)


func _on_console(it: Interactable) -> void:
	var i: int = it.get_meta("index")
	var light: MeshInstance3D = console_lights[i]
	var m := light.material_override as StandardMaterial3D
	m.albedo_color = Palette.CYAN
	m.emission = Palette.CYAN
	consoles_done += 1
	objective("Activate the consoles (%d / 3)." % consoles_done)
	step_text(3, "Activate the three consoles (%d / 3)" % consoles_done)
	match consoles_done:
		1:
			say([["Dr. Voss", "Phase one is stable. Readings are nominal..."]])
		2:
			say([["Dr. Voss", "Phase two. Wait. That spike again, those are the readings from the logs. Keep going, carefully."]])
		3:
			step_done(3)
			waypoint(null)
			say([
				["Dr. Voss", "Phase three online. Containment at... no. No, that's impossible, the field is folding inward!"],
				["You", "Doctor, the vessel is splitting! I can see something through it, a forest?"],
				["Dr. Voss", "Get away from the core! GET DOWN!"],
			], _explosion)


func _explosion() -> void:
	Sound.play("sfx_explosion", null, 3.0)
	hud.flash(Palette.VIOLET, 1.2)
	FX.sphere(self, Vector3(0, 2, 0), 18.0, Palette.VIOLET, 1.0)
	player.control_enabled = false
	await get_tree().create_timer(0.6).timeout
	await hud.fade_out(0.8)
	voss.queue_free()
	await get_tree().create_timer(0.8).timeout
	_scene2(false)
	await hud.fade_in(1.2)


# ---------------------------------------------------------------- Scene 2

func _scene2(direct: bool) -> void:
	set_scene(2, "Get your bearings.")
	steps(["Shift into Veyra [Q]", "Collect Fracture Energy in Veyra (0 / 40)", "Shatter the crystal with a Fracture Burst [F]",
		"Fight through the overrun calibration hall", "Escape through the loading dock"])
	player.control_enabled = true
	player.reality_shift.locked = false
	if direct:
		for i in 3:
			beacon(Palette.bl([-2.6, 0.0, 2.6][i], [-4.503, -5.2, -4.503][i], 1.3), Palette.CYAN, 0.3)
	if kit and is_instance_valid(kit):
		kit.queue_free()
	place_player(Palette.bl(-4.0, -6.6, 0), deg_to_rad(20))
	# damaged lab (Nova): debris has sealed the main exit
	debris.append(blocker(Palette.bl(0, -8.1, 1.5), Vector3(5.5, 3.0, 1.4), Palette.CHARCOAL, NOVA))
	debris.append(blocker(Palette.bl(-1.8, -7.0, 0.5), Vector3(1.6, 1.0, 1.2), Palette.SILVER.darkened(0.4), NOVA))
	debris.append(blocker(Palette.bl(1.6, -7.2, 0.4), Vector3(1.2, 0.8, 1.6), Palette.CHARCOAL, NOVA))
	omni(Palette.bl(0, -7.5, 1.0), Palette.AMBER, 2.0, 7.0)
	# Veyra: the way is open, but a fracture crystal grew across the doorway
	barrier = structure(Palette.bl(0, -8.3, 1.5), Vector3(4.8, 3.0, 0.5), Palette.VIOLET, Structure.Mode.COLLAPSE, 100.0, VEYRA, "fracture crystal")
	barrier.burst_only = true
	barrier.collapsed.connect(func(_s): _crystal_broken())
	# Fracture shards only exist in Veyra
	for p in [Palette.bl(-7, -5, 0), Palette.bl(7, 3, 0), Palette.bl(-11.8, 6.0, 4.53), Palette.bl(6, -6.5, 0)]:
		var pk := Pickup.make_energy(15.0, VEYRA)
		add_child(pk)
		pk.global_position = p
	# the calibration hall exit is locked down until the hall is cleared
	hall_gate = gate(Palette.bl(0, -45.15, 2.25), Vector3(5.2, 4.5, 0.4))
	RealityManager.reality_changed.connect(_on_reality)
	player.fracture.changed.connect(_on_energy)
	say([
		["You", "...ugh. My ears are ringing. Doctor? Dr. Voss!"],
		["Dr. Voss", "(over the comm, static) ...can you hear me? I'm... somewhere else. The blast threw me through the seam."],
		["You", "The lab is wrecked. Debris has buried the main exit."],
		["Dr. Voss", "Listen. The vessel's energy passed through you. Your readings show you are anchored to BOTH sides of the seam."],
		["Dr. Voss", "Focus on the other place you saw, the overgrown one. We called it Veyra in the theory papers. Try to step into it. [Q]"],
	], func():
		objective("Use Reality Shift [Q] to step into Veyra.")
		hud.tutorial("Reality Shift [Q]", "Press [Q] to swap between NOVA and VEYRA in the same place. This is a reality change, not a time jump.\n\nUse it when the route is blocked or an enemy is armored: paths, cover, and enemy strengths change with the active reality. The shift checks for open space and solid ground. If no safe landing exists, move onto a clear floor and try again.\n\nA successful shift adds 5 instability. At 60+ instability it also grants 10 Fracture Energy. Instability cools by 1 every 3 seconds after 10 seconds without an increase. Shift cooldown: 3 seconds."))


func _on_reality(r: int) -> void:
	if r == VEYRA and not _first_veyra and scene_no == 2:
		_first_veyra = true
		step_done(0)
		say([
			["You", "It's the same lab, but it's been abandoned for decades. Roots everywhere. And the debris is gone."],
			["Dr. Voss", "Two realities layered in the same space. The doorway is blocked by a fracture crystal, though. Do you see the violet shards on the floor?"],
			["Dr. Voss", "That's Fracture Energy. Collect it, then release it all at once [F]. It should shatter the crystal. Shards only appear on the Veyra side."],
		], func():
			objective("Collect Fracture Energy in Veyra (%d / 40)." % int(player.fracture.energy), Palette.bl(-7, -5, 0), "Energy shard"))


func _on_energy(v: float) -> void:
	if scene_no != 2 or barrier == null or barrier.broken:
		return
	step_text(1, "Collect Fracture Energy in Veyra (%d / 40)" % mini(int(v), 40))
	if v >= FractureEnergy.BURST_COST:
		step_done(1)
		if not _energy_hint:
			_energy_hint = true
			hud.tutorial("Fracture Burst [F]", "You have 40 Fracture Energy. Press [F] near a fracture crystal, structure, or group of enemies to release a 4 m blast.\n\nEach burst deals 25 damage, interrupts enemy attacks, and damages unstable structures, even through enemy armor. It costs 40 energy, has a 5-second cooldown, and adds 15 instability.\n\nSuccessful hits give 5 energy. Violet crystals also restore energy. The HUD shows your exact energy and Burst cooldown.")
		objective("Shatter the fracture crystal at the main exit with a Fracture Burst [F] (within 4 m, in Veyra).", Palette.bl(0, -7.2, 0), "Crystal")
	elif _first_veyra:
		objective("Collect Fracture Energy in Veyra (%d / 40)." % int(v))
		# point at the nearest remaining shard
		var best = null
		var bd := INF
		for n in find_children("*", "Pickup", true, false):
			var d := (n as Node3D).global_position.distance_to(player.global_position)
			if (n as Pickup).energy > 0.0 and d < bd:
				bd = d
				best = (n as Node3D).global_position
		waypoint(best, "Energy shard")


func _crystal_broken() -> void:
	step_done(2)
	checkpoint(Palette.bl(0, -12, 0), PI, false)
	say([
		["Dr. Voss", "(over the comm) The crystal shattered! The way south is open."],
		["Dr. Voss", "(comm) Wait. I'm reading movement in the calibration hall. Lots of it. Drones from Nova, and... something alive from Veyra."],
	], func():
		objective("Fight through the overrun calibration hall.", Palette.bl(0, -30, 0), "Calibration hall")
		trigger(Palette.bl(0, -21, 0), 3.0, _hall_fight))


func _hall_fight() -> void:
	checkpoint(Palette.bl(0, -19, 0), PI)
	spawn_wave([["creature", Palette.bl(-7, -35, 0)], ["creature", Palette.bl(7, -35, 0)], ["creature", Palette.bl(0, -41, 0)],
		["drone", Palette.bl(-10, -40, 2.5)], ["drone", Palette.bl(10, -40, 2.5)]], _hall_cleared, true)
	hud.tutorial("Reality changes the fight", "Enemies only attack in their OWN reality, and spot you within 10 m:\n\nSECURITY DRONES belong to Nova: they patrol, keep their distance and shoot (armoured). In Veyra they can't attack and lose their armour.\nVEYRA CREATURES belong to Veyra: fast, they lunge after an amber flash (armoured). In Nova they can't attack and are weak.\n\nShift [Q] and enemies lose track of you after 3 s. But every shift adds instability, and at 60+ enemies turn red: they see you from 15 m, reach farther and attack faster.\n\nGrey damage numbers = armoured. Gold numbers = weak.")
	objective("Defeat the drones and creatures in the calibration hall. The exit is in lockdown until they're gone.")
	waypoint(null)


func _hall_cleared() -> void:
	hall_cleared = true
	step_done(3)
	open_gate(hall_gate)
	checkpoint(Palette.bl(0, -43, 0), PI, false)
	say([
		["You", "That's the last of them. Those creatures... they came through the seam with the blast."],
		["Dr. Voss", "(comm) Then the seam is wide open. The loading dock leads out to the city. Go."],
	], func():
		objective("Escape through the loading dock.", Palette.bl(0, -51, 0), "Exit")
		exit_marker(Palette.bl(0, -51, 0), Palette.CYAN)
		trigger(Palette.bl(0, -51, 0), 2.6, _escape))


func _escape() -> void:
	step_done(4)
	for t in _triggers:
		t.active = false
	say([
		["You", "I'm out. There's daylight ahead, the city."],
		["Dr. Voss", "Good. The surge didn't stop at the lab. Head into the streets; I'll guide you as best I can."],
	], func(): completed.emit())
