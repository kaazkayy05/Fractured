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
	if not merged and nova != null:
		await _build_rails()
		_scatter_nova()
	if veyra != null:
		heights_v = await _scan(VEYRA)
		rail_count_v = _make_rails(heights_v, VEYRA)
		await _scatter_veyra()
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


## Nova's city route runs on raised decks (4.5-6 m) over a ground plane at 2 m. Scan the decks and put railings
## (with collision) along every edge that drops to the ground, so the player can't walk off them.
const SCAN_MIN := Vector2(-186, 204)
const SCAN_MAX := Vector2(-44, 386)
var heights := {}             # Vector2i -> deck height (Nova)
var heights_v := {}           # Vector2i -> top surface height (Veyra)
var _under_t := 0.0
var rail_count := 0
var rail_count_v := 0
var _low_t := 0.0


func _cell_h(c: Vector2i) -> float:
	return heights.get(c, -INF)


func _scan(r: int) -> Dictionary:
	## top walkable surface height on a 1 m grid over the playable city, in reality r
	RealityManager.set_reality(r)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var out := {}
	var space := get_world_3d().direct_space_state
	var nx := int(SCAN_MAX.x - SCAN_MIN.x)
	var nz := int(SCAN_MAX.y - SCAN_MIN.y)
	for i in nx:
		for j in nz:
			var x := SCAN_MIN.x + i + 0.5
			var z := SCAN_MIN.y + j + 0.5
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 10.0, z), Vector3(x, 0.0, z), 1)
			var h := space.intersect_ray(q)
			if h and (h.normal as Vector3).y > 0.7:
				out[Vector2i(i, j)] = (h.position as Vector3).y
	return out


func _build_rails() -> void:
	heights = await _scan(NOVA)
	rail_count = _make_rails(heights, NOVA)


func _make_rails(grid: Dictionary, r: int) -> int:
	## Railings along every deck edge that drops to the ground. In Veyra the crossing route itself steps down
	## off the fracture deck onto the avenue, so edges near the route stay open there.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	var count := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for c in grid:
		var hc: float = grid[c]
		if hc < 3.4 or hc > 9.0:
			continue
		for d in dirs:
			var n1: float = grid.get(c + d, -INF)
			var n2: float = grid.get(c + d * 2, -INF)
			if n1 < 3.0 and n2 < 3.0:       # a real drop (2 cells wide), not a seam between deck pieces
				var centre := Vector3(SCAN_MIN.x + c.x + 0.5 + d.x * 0.45, hc, SCAN_MIN.y + c.y + 0.5 + d.y * 0.45)
				if r == VEYRA and _route_dist(centre) < 6.0:
					continue
				var along := Vector3(absf(d.y), 0, absf(d.x))       # rail runs perpendicular to d
				_rail_piece(st, centre, along)
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(1.02, 1.6, 0.12) if along.x > 0.5 else Vector3(0.12, 1.6, 1.02)
				cs.shape = bs
				cs.position = centre + Vector3(0, 0.8, 0)
				body.add_child(cs)
				count += 1
	var layer := Node3D.new()
	add_child(layer)
	if count > 0:
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		if r == NOVA:
			m.albedo_color = Palette.SILVER.darkened(0.1)
			m.metallic = 0.5
			m.roughness = 0.35
			m.emission_enabled = true
			m.emission = Palette.CYAN * 0.15
		else:                                   # Veyra: weathered wood with a mossy tint
			m.albedo_color = Color("#6b4f33")
			m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		layer.add_child(mi)
		layer.add_child(body)
	RealityManager.register_layer(layer, r)
	print("CITY rails (%s): %d segments" % ["nova" if r == NOVA else "veyra", count])
	return count


## Street detail from the W5 prop kit, scattered (deterministically) on flat ground near the crossing route
## but never on the walking line itself.
const ROUTE := [Vector3(-78, 6, 352), Vector3(-91, 5, 352), Vector3(-104, 4.5, 300), Vector3(-104, 4.5, 251.42),
	Vector3(-120, 5.5, 251.42), Vector3(-135.5, 6, 251.42), Vector3(-161.28, 6, 229.42)]
const NOVA_KINDS := [["Lamp", 3], ["Tree", 3], ["Bench", 2], ["Bollard", 2], ["Rubble", 2], ["Sign", 1],
	["Vending", 1], ["CrateStack", 1]]
const VEYRA_KINDS := [["Tree", 4], ["Bollard", 3], ["Vending", 2], ["Bench", 2], ["Rubble", 2], ["Sign", 1],
	["Crystal", 1]]
const NO_COLLIDE := ["Bollard", "Rubble", "Crystal"]


func _route_dist(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var best := INF
	for i in ROUTE.size() - 1:
		var a := Vector2(ROUTE[i].x, ROUTE[i].z)
		var b := Vector2(ROUTE[i + 1].x, ROUTE[i + 1].z)
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))
	return best


func _pick(rng: RandomNumberGenerator, table: Array) -> String:
	var total := 0
	for e in table:
		total += int(e[1])
	var roll := rng.randi_range(0, total - 1)
	for e in table:
		roll -= int(e[1])
		if roll < 0:
			return e[0]
	return table[0][0]


func _scatter_nova() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3141
	var n := 0
	for i in range(2, int(SCAN_MAX.x - SCAN_MIN.x) - 2, 5):
		for j in range(2, int(SCAN_MAX.y - SCAN_MIN.y) - 2, 5):
			var c := Vector2i(i + rng.randi_range(-1, 1), j + rng.randi_range(-1, 1))
			var hc := _cell_h(c)
			if hc < 3.4 or hc > 9.0:
				continue
			var flat := true
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					if absf(_cell_h(c + Vector2i(dx, dz)) - hc) > 0.25:
						flat = false
			var p := Vector3(SCAN_MIN.x + c.x + 0.5, hc, SCAN_MIN.y + c.y + 0.5)
			var d := _route_dist(p)
			if not flat or d < 3.5 or d > 26.0 or rng.randf() > 0.5:
				continue
			var kind := _pick(rng, NOVA_KINDS)
			prop(kind, p, rng.randi_range(0, 3) * PI * 0.5, NOVA, not NO_COLLIDE.has(kind))
			n += 1
	print("CITY detail nova: %d" % n)


func _scatter_veyra() -> void:
	RealityManager.set_reality(VEYRA)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 2718
	var n := 0
	for i in range(3, int(SCAN_MAX.x - SCAN_MIN.x) - 2, 5):
		for j in range(3, int(SCAN_MAX.y - SCAN_MIN.y) - 2, 5):
			var x := SCAN_MIN.x + i + rng.randf_range(-1.2, 1.2)
			var z := SCAN_MIN.y + j + rng.randf_range(-1.2, 1.2)
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 12, z), Vector3(x, 0, z), 1))
			if not h or (h.normal as Vector3).y < 0.9:
				continue
			var p: Vector3 = h.position
			var flat := true
			for o in [Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1.5), Vector3(0, 0, -1.5)]:
				var hh := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + o + Vector3(0, 2, 0), p + o - Vector3(0, 2, 0), 1))
				if not hh or absf((hh.position as Vector3).y - p.y) > 0.3:
					flat = false
					break
			var d := _route_dist(p)
			if not flat or d < 3.5 or d > 26.0 or rng.randf() > 0.5:
				continue
			var kind := _pick(rng, VEYRA_KINDS)
			prop(kind, p, rng.randf() * TAU, VEYRA, not NO_COLLIDE.has(kind))
			n += 1
	print("CITY detail veyra: %d" % n)


func _rail_piece(st: SurfaceTool, c: Vector3, along: Vector3) -> void:
	var across := Vector3(along.z, 0, along.x)
	# post + two bars
	_box(st, c + Vector3(0, 0.55, 0) - along * 0.45, Vector3(0.08, 1.1, 0.08))
	_box(st, c + Vector3(0, 1.08, 0), along * 1.0 + across * 0.07 + Vector3(0, 0.06, 0))
	_box(st, c + Vector3(0, 0.55, 0), along * 1.0 + across * 0.04 + Vector3(0, 0.04, 0))


func _box(st: SurfaceTool, c: Vector3, size: Vector3) -> void:
	var s := Vector3(maxf(size.x, 0.04), maxf(size.y, 0.04), maxf(size.z, 0.04)) * 0.5
	var v := [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
		Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]
	var faces := [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	var normals := [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]
	for fi in faces.size():
		var p: Array = []
		for k in faces[fi]:
			p.append(c + (v[k] as Vector3) * s)
		st.set_normal(normals[fi])
		for tri in [[0, 2, 1], [0, 3, 2]]:
			for t in tri:
				st.add_vertex(p[t])


var _waiting_for_plaza_step := false
var _plaza_walk_offset := Vector2.ZERO


func _physics_process(delta: float) -> void:
	super(delta)
	if player == null or player.dead or (scene_no != 3 and scene_no != 8):
		return
	if _waiting_for_plaza_step and player.control_enabled and player.is_on_floor() and not player.reality_shift.in_progress:
		var walk_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if not walk_input.is_zero_approx():
			var movement := player.get_position_delta()
			_plaza_walk_offset += Vector2(movement.x, movement.z)
			if _plaza_walk_offset.length() >= 0.75:
				_waiting_for_plaza_step = false
				_show_plaza_tutorials()
	var p := player.global_position
	var nova_on := RealityManager.active == NOVA and scene_no == 3
	var grid: Dictionary = heights if nova_on else heights_v
	if grid.is_empty() or not player.is_on_floor():
		_low_t = 0.0
		_under_t = 0.0
		return
	# 1) in Nova nothing on the route is at ground level: if you end up down there (and don't climb back),
	#    you're put back up on the nearest walkway
	if nova_on and p.y < 3.2:
		_low_t += delta
		if _low_t > 1.6:
			_low_t = 0.0
			_put_back(grid, "You slipped off the walkway. Back up you go.")
	else:
		_low_t = 0.0
	# 2) either reality: standing underneath a deck / the street surface (the "under the map" view) ->
	#    back on top of it straight away
	var cell := Vector2i(int(floor(p.x - SCAN_MIN.x)), int(floor(p.z - SCAN_MIN.y)))
	var top: float = grid.get(cell, -INF)
	if top > p.y + 1.6 and top < 9.5 and _overhead(p, top):
		_under_t += delta
		if _under_t > 0.5:
			_under_t = 0.0
			_put_back(grid, "You slipped under the street. Back up you go.")
	else:
		_under_t = 0.0


func _overhead(p: Vector3, top: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), Vector3(p.x, top + 0.3, p.z), 1)
	q.exclude = [player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _put_back(grid: Dictionary, msg: String) -> void:
	var back := _nearest_deck(player.global_position, grid)
	if back != Vector3.INF:
		player.teleport(back + Vector3(0, 0.3, 0), player.rotation.y)
		toast(msg, 2.5)


func _nearest_deck(p: Vector3, grid: Dictionary = {}) -> Vector3:
	## closest walkway cell (not under anything, not at an edge) above the player's feet.
	## Nova: raised decks only. Veyra: any open surface at least as high as the player.
	if grid.is_empty():
		grid = heights
	var nova_grid := grid == heights
	var here := Vector2(p.x - SCAN_MIN.x, p.z - SCAN_MIN.y)
	var best := Vector3.INF
	var best_d := INF
	for c: Vector2i in grid:
		var h: float = grid[c]
		if h > 9.0 or (nova_grid and h < 3.4) or (not nova_grid and h < p.y + 1.0):
			continue
		var d := here.distance_squared_to(Vector2(c) + Vector2(0.5, 0.5))
		if d >= best_d:
			continue
		var inner := true
		for o in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, -1)]:
			if absf(float(grid.get(c + o, -INF)) - h) > 0.25:
				inner = false
				break
		if inner:
			best_d = d
			best = Vector3(SCAN_MIN.x + c.x + 0.5, h, SCAN_MIN.y + c.y + 0.5)
	return best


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
	allow_instability_spawns = true
	add_stabilizer(ground(FRACTURE + Vector3(3, 0.5, 9)))
	add_stabilizer(ground(AVENUE + Vector3(2, 0.5, 3)))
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
	if RealityManager.is_nova():
		say([["Dr. Voss", "Stay in Nova. The raised walkway west to the station is here."]], _wait_for_plaza_step)
	else:
		say([["Dr. Voss", "Press [Q] to switch back to Nova. The raised walkway west to the station is only there in Nova."]], func():
			RealityManager.shifted.connect(_on_plaza_shifted))


func _on_plaza_shifted(reality: int) -> void:
	if reality != NOVA:
		return
	RealityManager.shifted.disconnect(_on_plaza_shifted)
	say([["Dr. Voss", "Good. You’re in Nova now. The raised walkway west to the station is here."]], _wait_for_plaza_step)


func _wait_for_plaza_step() -> void:
	_plaza_walk_offset = Vector2.ZERO
	_waiting_for_plaza_step = true


func _show_plaza_tutorials() -> void:
	hud.tutorial("Echo Projection [C]", "Press [C] to create an echo that retraces what you did over the last 8 seconds. You need 8 seconds of recorded history before you can use it. Nearby enemies will chase the echo, giving you room to move.")
	hud.tutorial("Rift Recall [V]", "Press [V] to return to your echo's current position. Your echo must be in the same reality as you. If you have no active echo, you return to where you were 4 seconds ago. Recall costs 25 Fracture Energy.", _start_plaza_wave)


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
