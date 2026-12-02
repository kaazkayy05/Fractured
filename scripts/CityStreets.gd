extends Location
## CityStreets.tscn — Location 2 (Kayla), reused for the ending.
## Uses the team's Nova / Veyra city meshes (same coordinates as playtest/crossing.gd).
## Scene 3 "A City Out of Place": the full crossing route, waterfront promenade -> fracture -> avenue ->
##   station east entrance, with four encounters (drones, Veyra creatures, a command-drone elite).
##   Teaches Combat + Defensive Counter + Echo / Recall, and that each enemy type is weak in the other reality.
## Scene 8 "A World Reborn": merged city, talk with Mira, reach the final viewpoint -> credits.

const NOVA := RealityManager.Reality.NOVA
const VEYRA := RealityManager.Reality.VEYRA
# web-weight copies of playtest/worlds/{nova,veyra}.glb made by art/scripts/build_city_web.py
const CITY_NOVA := "res://cities/nova_web.glb"
const CITY_VEYRA := "res://cities/veyra_web.glb"

# route points from playtest/crossing.gd
const STATION_CRYSTAL := Vector3(-161.28, 6, 229.42)
const STATION_EAST := Vector3(-135.5, 6, 251.42)
const FRACTURE := Vector3(-104, 4.5, 251.42)
const PROMENADE := Vector3(-78, 6, 352)
const PROMENADE_LINK := Vector3(-91.1, 5.1, 352)
const AVENUE := Vector3(-120, 5.5, 251.42)

var _saw_both_modes := {}
var _discovered := false
var _mira_talked := false
var station_gate: StaticBody3D
var encounters_done := 0


func scene_titles() -> Dictionary:
	return {3: "A City Out of Place", 8: "A World Reborn"}


func start(n: int) -> void:
	kill_y = -20.0
	if n >= 8:
		environment(Color(0.55, 0.62, 0.78), Color(0.95, 0.9, 1.0), 0.95, 1.1)
	else:
		environment(Color(0.40, 0.58, 0.70), Color("#e5f1ff"), 0.85, 1.0)
	var merged := n >= 8
	var nova := load_city(CITY_NOVA, NOVA, not merged)
	var veyra := load_city(CITY_VEYRA, VEYRA, true)
	if nova == null or veyra == null:
		_fallback_city()
	_promenade_link()
	await get_tree().physics_frame
	await get_tree().physics_frame
	if merged:
		_scene8()
	else:
		_scene3()


func _promenade_link() -> void:
	var link := StaticBody3D.new()
	add_child(link)
	link.position = PROMENADE_LINK
	link.rotation.z = atan2(1.5, 8.0)
	var m := Palette.box(Vector3(8.5, 0.3, 4.0), Color("#94a9ad"))
	link.add_child(m)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(8.5, 0.3, 4.0)
	cs.shape = bs
	link.add_child(cs)


func _fallback_city() -> void:
	## If the LFS city meshes are missing, build a simple street so the scene stays playable.
	toast("City meshes not found (run `git lfs pull`). Using a placeholder street.", 6.0)
	var floor_body := blocker(Vector3(-110, 3.5, 300), Vector3(140, 1, 180), Palette.CHARCOAL)
	floor_body.position.y = FRACTURE.y - 0.5
	for i in 8:
		blocker(Vector3(-160 + i * 12, 10, 236), Vector3(8, 12, 6), Palette.SILVER, NOVA)
		blocker(Vector3(-160 + i * 12, 7, 266), Vector3(6, 6, 6), Palette.VCONCRETE, VEYRA)


func _dress_route() -> void:
	## cover + set dressing from the W5 city prop kit along the encounter spaces
	var specs := [
		["Barricade", FRACTURE + Vector3(-5, 0, 4), 0.3], ["CrateStack", FRACTURE + Vector3(-3, 0, -5), 1.2],
		["Lamp", FRACTURE + Vector3(4, 0, 6), 0.0], ["DroneDock", FRACTURE + Vector3(-10, 0, -6), 0.0],
		["Barricade", AVENUE + Vector3(2, 0, -4), -0.2], ["CrateStack", AVENUE + Vector3(-2, 0, 5), 0.4],
		["Kiosk", AVENUE + Vector3(4, 0, 6), PI], ["Lamp", AVENUE + Vector3(-6, 0, -6), 0.0],
		["Barricade", STATION_EAST + Vector3(6, 0, 3), 1.5], ["CrateStack", STATION_EAST + Vector3(8, 0, -4), 0.0],
		["DroneDock", STATION_EAST + Vector3(12, 0, 4), 0.0], ["Lamp", STATION_EAST + Vector3(4, 0, -6), 0.0],
	]
	for s in specs:
		prop(s[0], s[1], s[2])
	for p in [FRACTURE + Vector3(-7, 0, 2), AVENUE + Vector3(0, 0, -5), STATION_EAST + Vector3(10, 0, 6), PROMENADE + Vector3(-4, 0, 3)]:
		prop("Crystal", p, randf() * TAU, VEYRA, false)


# ---------------------------------------------------------------- Scene 3

func _scene3() -> void:
	set_scene(3, "Find out what is happening in the city.")
	steps(["Survive the drone patrol on the promenade", "Reach the fracture (south)", "Clear the fracture plaza",
		"Push down the avenue", "Break the blockade at the station entrance", "Enter the transit station"])
	RealityManager.set_reality(VEYRA)
	await get_tree().physics_frame          # collision layers toggle deferred
	await get_tree().physics_frame
	place_player(ground(PROMENADE + Vector3(0, 0.5, 0)), PI)
	_dress_route()
	station_gate = gate(STATION_EAST + Vector3(-1.5, 2.0, 0), Vector3(0.6, 4.0, 6.0), "SEALED: clear the blockade")
	RealityManager.reality_changed.connect(_note_reality)
	say([
		["You", "The loading dock spat me out on the waterfront... in Veyra. The whole promenade is overgrown."],
		["Dr. Voss", "(comm) The surge spread across the district. Every system tied to the city grid is failing. Including security."],
		["Dr. Voss", "(comm) The patrol drones have lost their identification layer. They're flagging everything as a threat."],
		["You", "Including me. I can hear them coming."],
		["Dr. Voss", "(comm) On this side their targeting is scrambled: no armour, they just charge. Guard, counter, strike."],
	], _wave1)


func spawn_drone(pos: Vector3) -> EnemyAI:
	var drone := super.spawn_drone(pos)
	drone.readable_nova_shots = scene_no == 3
	return drone


func _wave1() -> void:
	objective("Defeat the drone patrol on the promenade.")
	_saw_both_modes[RealityManager.active] = true
	var c := PROMENADE
	spawn_wave([c + Vector3(-8, 3, 3), c + Vector3(-9, 3, -4), c + Vector3(-12, 3, 0)], _wave1_cleared, true)


func _wave1_cleared() -> void:
	step_done(0)
	encounters_done = 1
	say([
		["You", "That's the first patrol down."],
		["Dr. Voss", "(comm) More are converging on the fracture, south of you, where the two cities overlap worst. The transit station is past it, to the west."],
		["Dr. Voss", "(comm) One more thing: your neural trace shows a residual echo. You can use it."],
	], func():
		objective("Head south to the fracture.", FRACTURE, "Fracture")
		trigger(FRACTURE + Vector3(0, 0, 14), 12.0, _wave2))


func _wave2() -> void:
	step_done(1)
	checkpoint(ground(FRACTURE + Vector3(0, 0.5, 12)), PI)
	waypoint(null)
	var walkway_line := "Stay in Nova. The raised walkway west to the station is here." if RealityManager.is_nova() else "Press [Q] to switch back to Nova. The raised walkway west to the station is only there in Nova."
	say([["Dr. Voss", walkway_line]], func():
		hud.tutorial("Echo Projection [C]", "Press [C] to create an echo that retraces what you did over the last 8 seconds. You need 8 seconds of recorded history before you can use it. Nearby enemies will chase the echo, giving you room to move.")
		hud.tutorial("Rift Recall [V]", "Press [V] to return to your echo's current position. Your echo must be in the same reality as you. If you have no active echo, you return to where you were 4 seconds ago. Recall costs 25 Fracture Energy.", _start_plaza_wave))


func _start_plaza_wave() -> void:
	objective("Clear the fracture plaza. Drones are weak in Veyra; creatures are weak in Nova.")
	var c := FRACTURE
	spawn_wave([c + Vector3(-6, 3, -3), c + Vector3(-9, 3, 4), ["creature", c + Vector3(-4, 0, 2)], ["creature", c + Vector3(-8, 0, -2)]],
		_wave2_cleared, true)


func _note_reality(r: int) -> void:
	if scene_no != 3:
		return
	for e in enemies:
		if is_instance_valid(e) and (e as EnemyAI).alive and (e as EnemyAI).state == EnemyAI.State.CHASE:
			_saw_both_modes[r] = true
	if _saw_both_modes.size() >= 2 and not _discovered:
		_discover()


func _discover() -> void:
	_discovered = true
	say([
		["You", "Did you see that? In Nova the drones keep their distance and shoot, and the creatures stagger around half-blind."],
		["You", "In Veyra it flips. The drones charge without armour, but the creatures get fast and tough."],
		["Dr. Voss", "(comm) Each one is built for its own world's rules. Use it. Shift to whichever side makes your target weak."],
	])


func _wave2_cleared() -> void:
	step_done(2)
	encounters_done = 2
	checkpoint(ground(FRACTURE + Vector3(-4, 0.5, 0)), PI / 2)
	say([["Dr. Voss", "(comm) Good. The avenue runs west to the station. There's a command drone directing the others. Take it out."]], func():
		objective("Push west down the avenue.", AVENUE, "Avenue")
		trigger(AVENUE + Vector3(8, 0, 0), 8.0, _wave3))


func _wave3() -> void:
	objective("Defeat the command drone (ELITE) and its escort.")
	waypoint(null)
	var c := AVENUE
	spawn_wave([["elite", c + Vector3(-6, 3.5, 0)], ["creature", c + Vector3(-3, 0, 4)], ["creature", c + Vector3(-3, 0, -4)], c + Vector3(-9, 3, 3)],
		_wave3_cleared, true)
	hud.tutorial("Elite enemies", "ELITE enemies have far more health and a stronger attack pattern.\n\nThe command drone fires 3-round bursts in Nova and makes dash strikes in Veyra (watch for the amber ring). Its armour is even heavier in Nova.\n\nTip: a Fracture Burst [F] always ignores armour and interrupts attacks.")


func _wave3_cleared() -> void:
	step_done(3)
	encounters_done = 3
	checkpoint(ground(AVENUE + Vector3(0, 0.5, 0)), PI / 2)
	objective("Break the blockade at the station's east entrance.", STATION_EAST + Vector3(8, 0, 0), "Station")
	trigger(STATION_EAST + Vector3(10, 0, 0), 7.0, _wave4)


func _wave4() -> void:
	objective("Break the blockade. The station door is sealed until the area is clear.")
	waypoint(null)
	var c := STATION_EAST
	spawn_wave([c + Vector3(6, 3, 4), c + Vector3(8, 3, -4), ["creature", c + Vector3(4, 0, 3)], ["creature", c + Vector3(5, 0, -3)],
		c + Vector3(10, 3, 0)], _wave4_cleared, true)


func _wave4_cleared() -> void:
	step_done(4)
	encounters_done = 4
	open_gate(station_gate)
	var lines := [["You", "The entrance is clear."]]
	if not _discovered:
		_discovered = true
		lines.append(["Dr. Voss", "(comm) Did you notice? Drones are armoured in Nova and weak in Veyra. The creatures are the opposite. Remember that."])
	lines.append(["Dr. Voss", "(comm) The transit station has a reality stabilizer. If we can get it running, we can stop this spreading. Get inside."])
	say(lines, func():
		objective("Enter the transit station.", STATION_EAST, "Station")
		exit_marker(ground(STATION_EAST + Vector3(0, 0.5, 0)))
		trigger(STATION_EAST, 2.5, func():
			step_done(5)
			completed.emit()))


# ---------------------------------------------------------------- Scene 8

func _scene8() -> void:
	set_scene(8, "Explore the merged city and find Mira.")
	steps(["Find Mira near the fracture", "Reach the viewpoint on the waterfront promenade"])
	RealityManager.set_merged(true)
	player.reality_shift.locked = true
	player.reality_shift.lock_reason = "The realities are one now. There is nothing left to shift between."
	place_player(ground(FRACTURE + Vector3(0, 0.5, 0)), PI)
	var mira_pos := ground(FRACTURE + Vector3(3.0, 0.5, 4.0))
	npc(mira_pos, "Mira", Palette.FOREST, _talk_mira, -1, deg_to_rad(150))
	waypoint(mira_pos, "Mira")
	var view := ground(PROMENADE + Vector3(0, 0.5, 0))
	exit_marker(view, Palette.VIOLET)
	trigger(PROMENADE, 3.0, _viewpoint)
	toast("Nova and Veyra now share one city.", 4.0)


func _talk_mira(_i: Interactable) -> void:
	if _mira_talked:
		say([["Mira", "The waterfront promenade, north of here. You can see the whole city from there."]])
		return
	_mira_talked = true
	step_done(0)
	say([
		["Mira", "You did it. Look, Nova's towers, and our trees growing between them. Nothing is fading anymore."],
		["You", "It's strange. Both cities, standing in the same place, and neither one is breaking."],
		["Mira", "My people were sure Veyra was dying. It turns out we were just being pushed out of the light."],
		["You", "What happens now?"],
		["Mira", "Now we learn to share it. Two councils, two histories, one street map. It'll be messy. It'll be ours."],
		["Mira", "Come on. There's a viewpoint on the waterfront promenade. I want you to see it all."],
	], func(): objective("Reach the viewpoint on the waterfront promenade (north).", PROMENADE, "Viewpoint"))


func _viewpoint() -> void:
	step_done(1)
	say([
		["You", "...From up here you can't tell where Nova ends and Veyra begins."],
		["Mira", "Good. That's the point."],
	], func(): completed.emit())
