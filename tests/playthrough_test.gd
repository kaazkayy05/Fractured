extends Node
## Automated smoke test: drives the whole story (Chapters 1-8) through its objectives and encounters, and checks
## that the player stands on real floor at every spawn / objective point and that ground enemies land on floor.
## Run:  Godot --headless --path . res://tests/Playthrough.tscn
## Prints "TEST PASS" / "TEST FAIL" lines; exits with code 1 on any failure.

const NOVA := RealityManager.Reality.NOVA
const VEYRA := RealityManager.Reality.VEYRA

var main: Node
var hud: HUD
var player: Player
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(1500.0, true, false, true).timeout.connect(func():
		print("TEST FAIL  watchdog timeout")
		get_tree().quit(2))
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	_run()


func ok(cond: bool, what: String) -> void:
	if cond:
		print("TEST PASS  ", what, "   [t=%ds]" % (Time.get_ticks_msec() / 1000))
	else:
		fails += 1
		print("TEST FAIL  ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func loc() -> Location:
	return main.location


func wait_loaded(scene: int, timeout := 900) -> bool:
	for i in timeout:
		if main.location and not main._loading and main.location.scene_no == scene:
			await frames(5)
			return true
		await get_tree().process_frame
	return false


func flush() -> void:
	## click through dialogue and tutorial cards (and get back up if enemies won while the test idled -
	## the defeat screen pauses the game, which would also stop triggers)
	if player and player.dead:
		print("TEST NOTE  player was defeated while idle; reviving")
		player.revive()
		hud.hide_overlay()
	for i in 240:
		if hud.in_tutorial():
			hud._close_tutorial()
		elif hud.in_dialogue():
			hud._advance()
		await get_tree().process_frame


func settle(label: String) -> void:
	## let the player fall onto whatever is under them and verify it is a floor
	await frames(45)
	var y0 := player.global_position.y
	await frames(30)
	var on_floor := player.is_on_floor() and absf(player.global_position.y - y0) < 0.05
	ok(on_floor, "%s: standing on floor at %s" % [label, player.global_position.snapped(Vector3.ONE * 0.01)])


func shot(label: String) -> void:
	## with `-- --shots=<dir>` (non-headless) saves a screenshot of the current view
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			for i in 3:
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			img.save_png(a.trim_prefix("--shots=").path_join(label.replace(" ", "_") + ".png"))


const SOUNDS := ["sfx_blaster_shot", "sfx_blaster_hit", "sfx_blaster_overheat", "sfx_blaster_ready", "sfx_weapon_switch",
	"sfx_swing_0", "sfx_swing_1", "sfx_swing_2", "sfx_hit", "sfx_hit_armoured", "sfx_counter", "sfx_guard", "sfx_block",
	"sfx_hurt", "sfx_death", "sfx_step_0", "sfx_step_1", "sfx_step_2", "sfx_jump", "sfx_land", "sfx_climb",
	"sfx_enemy_shot", "sfx_drone_death", "sfx_creature_death", "sfx_creature_growl", "sfx_creature_bite", "sfx_elite_dash",
	"sfx_alert", "sfx_slam", "sfx_explosion", "sfx_shift", "sfx_burst", "sfx_chain", "sfx_echo", "sfx_recall", "sfx_collapse",
	"sfx_structure", "sfx_crystal_break", "sfx_pickup_energy", "sfx_pickup_health", "sfx_checkpoint", "sfx_gate_open",
	"sfx_interact", "sfx_ui_open", "sfx_ui_close", "sfx_toast", "sfx_dialogue", "sfx_objective", "sfx_lose", "sfx_win",
	"music_nova", "music_veyra", "music_combat"]


func check_blaster(d: EnemyAI) -> void:
	## Rift Blaster: unlocked with the field kit, bolts damage enemies, heat builds up and overheats
	ok(player.has_ability("blaster"), "S1 blaster unlocked by the field kit")
	var missing := []
	for s in SOUNDS:
		if Sound._stream(s) == null:
			missing.append(s)
	ok(missing.is_empty(), "all %d sounds load %s" % [SOUNDS.size(), missing])
	ok(Sound._music_on and (Sound._music["music_nova"] as AudioStreamPlayer).playing, "music is playing")
	ok(((Sound._music["music_nova"] as AudioStreamPlayer).stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"music loops")
	player.set_weapon("blaster")
	ok(player.weapon == "blaster", "S1 switched to the blaster")
	ok(player.rig.parts.has("Blaster") and (player.rig.parts["Blaster"] as Node3D).visible
		and not (player.rig.parts["Baton"] as Node3D).visible, "S1 blaster model shown, baton hidden")
	if not is_instance_valid(d) or not d.alive:
		return
	var hp0 := d.hp
	var bolt := BlasterBolt.new()
	bolt.shooter = player
	loc().add_child(bolt)
	var from := player.global_position + Vector3(0, 1.4, 0)
	d.global_position = from + player.aim_forward() * 6.0
	await frames(1)
	bolt.launch(from, (d.center() - from).normalized() * Blaster.BOLT_SPEED, 40.0)
	await frames(15)
	ok(is_instance_valid(d) and d.hp < hp0, "S1 blaster bolt damaged a training drone (%.0f -> %.0f)" % [hp0, d.hp if is_instance_valid(d) else -1.0])
	var shots := 0
	if is_instance_valid(d):
		d.hp = 1000.0                    # keep it alive for the guard checks that follow
	for i in 12:
		player.blaster._cd = 0.0
		if player.blaster.fire():
			shots += 1
	ok(player.blaster.overheated and shots < 12, "S1 blaster overheats after %d rapid shots" % shots)
	ok(not player.blaster.fire(), "S1 blaster won't fire while overheated")
	player.blaster.heat = 0.0
	player.blaster.overheated = false
	player.set_weapon("baton")
	await frames(30)


func _bolt_at_player(shooter: EnemyAI, dmg: float) -> Projectile:
	var p := Projectile.new()
	p.damage = dmg
	p.shooter = shooter
	loc().add_child(p)
	var aim := player.global_position + Vector3(0, 1.0, 0)
	p.global_position = aim + player.aim_forward() * 4.0
	p.velocity = (aim - p.global_position).normalized() * 13.0
	return p


func check_guard_and_drone_gap(d: EnemyAI) -> void:
	## Holding guard stops enemy bolts; a perfectly timed guard reflects the bolt into the drone that fired it.
	## Drones never park on top of the player's head.
	ok(is_instance_valid(d) and d.alive, "S1 training drone still alive for the guard checks")
	if not is_instance_valid(d) or not d.alive:
		return
	d.hp = d.max_hp                      # the stronger weapons nearly killed it in the checks above
	d.global_position = player.global_position + player.aim_forward() * 7.0 + Vector3(0, 1.5, 0)
	Input.action_press("guard")
	await frames(40)                     # past the parry window: a normal block
	var h0 := player.health
	var b := _bolt_at_player(d, 30.0)
	await frames(30)
	ok(player.defense.guarding and player.health >= h0 - 0.5 and not is_instance_valid(b),
		"S1 guarding blocks an enemy bolt (health %.0f -> %.0f)" % [h0, player.health])
	Input.action_release("guard")
	await frames(5)
	d.stun_left = 1.0
	var hp0 := d.hp
	var b2 := _bolt_at_player(d, 6.0)
	b2.global_position = player.global_position + Vector3(0, 1.0, 0) + player.aim_forward() * 1.2
	Input.action_press("guard")          # just in time: inside the 0.3 s parry window
	await frames(45)
	Input.action_release("guard")
	ok(is_instance_valid(d) and d.hp < hp0, "S1 perfect guard reflects the bolt into the drone (%.0f -> %.0f)" % [hp0, d.hp if is_instance_valid(d) else -1.0])
	if not is_instance_valid(d) or not d.alive:
		return
	d.stun_left = 0.0
	d.state = EnemyAI.State.CHASE
	d.global_position = player.global_position + Vector3(0.05, 1.6, 0.05)
	await frames(60)
	var gap := Vector2(d.global_position.x - player.global_position.x, d.global_position.z - player.global_position.z).length() if is_instance_valid(d) else 9.0
	ok(gap > 1.0, "S1 a drone on the player's head moves off it (gap %.2f m)" % gap)


func inst_set(v: float) -> void:
	InstabilityManager.add(v - InstabilityManager.value)


func _fwd_flat() -> Vector3:
	var f := player.aim_forward()
	f.y = 0.0
	return f.normalized()


func check_zion() -> void:
	## Zion's mechanics: Reality-Based Enemy Behavior + the Instability System
	await flush()
	if player.dead:
		player.revive()
		hud.hide_overlay()
	var L := loc()
	Stabilizer._taught = true      # the first-time tutorial card would pause the game mid-check
	await reality(NOVA)
	inst_set(0.0)
	# --- health 50-100
	ok(EnemyAI.make_drone().max_hp == 50.0 and EnemyAI.make_creature().max_hp == 100.0 and EnemyAI.make_elite().max_hp == 100.0,
		"Z enemy health: drone 50, creature 100, elite 100")
	# --- detection 10 m (15 m at 60+)
	var base := player.global_position
	var f := _fwd_flat()
	var d := L.spawn("drone", base + f * 12.0 + Vector3(0, 1.5, 0))
	d._patrol.clear()
	await frames(20)
	ok(d.state == EnemyAI.State.IDLE, "Z drone 12 m away does not detect the player (%.1f m)" % d.center().distance_to(base + Vector3(0, 1, 0)))
	d.global_position = base + f * 8.0 + Vector3(0, 1.5, 0)
	await frames(5)
	ok(d.state == EnemyAI.State.CHASE, "Z drone 8 m away detects the player")
	d._lose_track()
	inst_set(65.0)
	d.global_position = base + f * 14.0 + Vector3(0, 1.5, 0)
	await frames(5)
	ok(d.state == EnemyAI.State.CHASE and d.detect_range() == 15.0, "Z at 60+ instability a drone 14 m away detects the player")
	# --- 60+: extra enemies every 20 s, at most 3
	L._extra_t = L.EXTRA_EVERY - 0.2
	await frames(30)
	await flush()
	ok(L.extras_alive() >= 1, "Z at 60+ instability an extra enemy came through (%d)" % L.extras_alive())
	for i in 5:
		L._extra_t = L.EXTRA_EVERY
		await frames(3)
	ok(L.extras_alive() == L.EXTRA_MAX, "Z never more than %d extras (%d)" % [L.EXTRA_MAX, L.extras_alive()])
	for e in L._extras:
		if is_instance_valid(e):
			(e as EnemyAI).take_damage(9999.0, true)
	inst_set(0.0)
	await frames(10)
	# --- lose track 3 s after a shift
	d.global_position = base + f * 6.0 + Vector3(0, 1.5, 0)
	d._alert()
	await reality(VEYRA)
	RealityManager.shifted.emit(VEYRA)
	await frames(30)
	ok(d.state == EnemyAI.State.CHASE, "Z right after a shift the drone is still tracking")
	await frames(190)
	ok(d.state == EnemyAI.State.IDLE, "Z 3 s after a shift the drone lost track")
	# --- attacks only in their own reality
	inst_set(0.0)
	d.global_position = base + f * 6.0 + Vector3(0, 1.5, 0)
	d._alert()
	var bolts := [0]
	var count_bolts := func(n: Node):
		if n is Projectile:
			bolts[0] += 1
	get_tree().node_added.connect(count_bolts)
	for i in 4:
		d.attack_cd = 0.0
		await frames(15)
	ok(bolts[0] == 0, "Z a Nova drone doesn't fire while Veyra is active (%d bolts)" % bolts[0])
	await reality(NOVA)
	await flush()          # back in Nova near the plaza: Voss has a line (dialogue pauses the game)
	d.global_position = base + f * 6.0 + Vector3(0, 1.5, 0)
	d._alert()
	for i in 4:
		d.attack_cd = 0.0
		await frames(15)
	ok(bolts[0] > 0, "Z the same drone fires in Nova (%d bolts)" % bolts[0])
	get_tree().node_added.disconnect(count_bolts)
	# --- nearest of player / echo
	var fake := Node3D.new()
	L.add_child(fake)
	fake.global_position = d.global_position + f * 1.5
	fake.add_to_group("echo")
	ok(d._target() == fake, "Z an echo closer than the player is targeted")
	fake.queue_free()
	d.take_damage(9999.0, true)
	var c := L.spawn("creature", base + f * 2.5)
	await frames(10)
	var h0 := player.health
	c._alert()
	for i in 4:
		c.attack_cd = 0.0
		await frames(20)
	ok(player.health >= h0, "Z a Veyra creature doesn't attack while Nova is active (health %.0f -> %.0f)" % [h0, player.health])
	c.take_damage(9999.0, true)
	await frames(10)
	# --- instability sources: collapse +20, enemy fire on an unstable structure +5
	await flush()
	var st := L.structure(base + f * 4.0 + Vector3(0, 1.0, 0), Vector3(1, 2, 1), Palette.SILVER)
	await frames(3)
	inst_set(0.0)
	st.apply_damage(500.0)
	await frames(10)
	ok(absf(InstabilityManager.value - 20.0) < 1.0, "Z a structure collapse adds 20 (%.1f)" % InstabilityManager.value)
	var st2 := L.structure(base + f * 5.0 + Vector3(0, 1.0, 0), Vector3(2, 2, 0.5), Palette.SILVER, Structure.Mode.COLLAPSE, 60.0)
	await frames(3)
	inst_set(0.0)
	var p := Projectile.new()
	L.add_child(p)
	p.global_position = st2.global_position + f * 2.0
	p.velocity = -f * 13.0
	await frames(30)
	ok(absf(InstabilityManager.value - 5.0) < 1.0, "Z an enemy bolt hitting a damaged structure adds 5 (%.1f)" % InstabilityManager.value)
	st2.queue_free()
	# --- thresholds 30 / 60 / 90 and the overlap
	var levels: Array = []
	var rec := func(l: int): levels.append(l)
	InstabilityManager.threshold_changed.connect(rec)
	inst_set(35.0)
	inst_set(65.0)
	inst_set(95.0)
	InstabilityManager.threshold_changed.disconnect(rec)
	ok(levels == [30, 60, 90], "Z thresholds 30 / 60 / 90 fire (%s)" % [levels])
	L.allow_instability_spawns = false
	await flush()
	player.health = player.max_health
	var hp_before := player.health
	await frames(180)
	var lost := hp_before - player.health
	ok(lost >= 4.0 and lost <= 8.0, "Z at 90+ the overlap hurts ~2 per second (%.1f over 3 s)" % lost)
	L.allow_instability_spawns = true
	# --- stabilizer: hold X 2 s, -30, 3 uses per district
	var stab: Stabilizer = null
	var best := INF
	for n in get_tree().get_nodes_in_group("stabilizer"):
		var sd := (n as Node3D).global_position.distance_to(player.global_position)
		if sd < best:
			best = sd
			stab = n
	ok(stab != null, "Z the district has stabilizers")
	if stab:
		inst_set(80.0)
		player.teleport(stab.global_position + Vector3(1.2, 0.2, 0))
		await frames(10)
		await flush()          # first time near one: tutorial card
		inst_set(80.0)
		var left0 := InstabilityManager.stabilizers_left
		Input.action_press("stabilize")
		await frames(140)
		Input.action_release("stabilize")
		ok(InstabilityManager.stabilizers_left == left0 - 1 and InstabilityManager.value < 52.0,
			"Z holding X at a stabilizer removes 30 (80 -> %.1f, uses %d -> %d)" % [InstabilityManager.value, left0, InstabilityManager.stabilizers_left])
		InstabilityManager.stabilizers_left = 0
		var v0 := InstabilityManager.value
		ok(not InstabilityManager.stabilize() and InstabilityManager.value == v0 and not stab.can_use(), "Z a 4th stabilizer use is refused")
		InstabilityManager.stabilizers_left = InstabilityManager.STABILIZER_USES
	# --- critical: 100 starts a 30 s countdown, lowering it cancels
	var lost_game := [false]
	var on_crit := func(): lost_game[0] = true
	InstabilityManager.critical.connect(on_crit)
	InstabilityManager.critical_enabled = true
	inst_set(100.0)
	await frames(2)
	ok(InstabilityManager.countdown > 28.0, "Z at 100 in a critical event a 30 s countdown starts (%.1f)" % InstabilityManager.countdown)
	inst_set(85.0)
	await frames(2)
	ok(InstabilityManager.countdown < 0.0 and not lost_game[0], "Z lowering instability cancels the countdown")
	InstabilityManager.critical_enabled = false
	InstabilityManager.critical.disconnect(on_crit)
	inst_set(0.0)
	player.health = player.max_health
	await frames(5)
	await flush()


func check_city_edges() -> void:
	## Nova's raised decks: railings exist, a player who ends up on the ground below can climb a deck edge,
	## and is put back on the walkway automatically if they stay down there.
	await flush()
	if player.dead:       # the promenade drones may have won while the test idled; just get back up
		player.revive()
		hud.hide_overlay()
	ok(not get_tree().paused, "S3 not paused before the edge checks")
	var cs = loc()
	ok(cs.rail_count > 40, "S3 Nova deck railings built (%d)" % cs.rail_count)
	await reality(NOVA)
	var spot := Vector2i(-1, -1)
	var dir := Vector2i.ZERO
	var fr := Vector2i(int(cs.FRACTURE.x - cs.SCAN_MIN.x), int(cs.FRACTURE.z - cs.SCAN_MIN.y))
	var best := INF
	for c: Vector2i in cs.heights:
		var h: float = cs.heights[c]
		if h > 2.6:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var hn: float = cs._cell_h(c + d)
			if hn > 3.4 and hn < 6.2 and cs._cell_h(c - d) < 2.6 and cs._cell_h(c - d * 2) < 2.6:
				var dist := Vector2(c - fr).length()
				if dist < best:
					best = dist
					spot = c
					dir = d
	ok(spot.x >= 0, "S3 found a deck edge above the ground near the fracture (%s)" % spot)
	if spot.x < 0:
		return
	var p := Vector3(cs.SCAN_MIN.x + spot.x + 0.5 - dir.x * 0.3, 2.3, cs.SCAN_MIN.y + spot.y + 0.5 - dir.y * 0.3)
	player.teleport(p, atan2(-dir.x, -dir.y))
	await frames(20)
	var ledge: Vector3 = player._find_ledge(Vector3(dir.x, 0, dir.y))
	ok(ledge != Vector3.INF, "S3 player on the ground can climb the deck edge (ledge %s, player %s, deck %.1f)" % [ledge, player.global_position, cs._cell_h(spot + dir)])
	await shot("S3 nova ground under deck")
	await frames(150)
	ok(player.global_position.y > 3.4, "S3 player left on Nova ground is returned to the walkway (y=%.1f)" % player.global_position.y)
	player.teleport(cs.FRACTURE + Vector3(0, 0.8, 4))
	await frames(40)
	await shot("S3 nova deck fracture")
	await reality(VEYRA)
	await frames(10)
	await shot("S3 veyra fracture")
	# Veyra: standing on the ground UNDER a raised deck (the "under the map" view) puts you back on top
	ok(cs.rail_count_v > 20, "S3 Veyra deck railings built (%d)" % cs.rail_count_v)
	var under := Vector3.INF
	var bestv := INF
	for c: Vector2i in cs.heights_v:
		var h: float = cs.heights_v[c]
		if h < 4.0 or h > 7.0:
			continue
		var p2 := Vector3(cs.SCAN_MIN.x + c.x + 0.5, 0, cs.SCAN_MIN.y + c.y + 0.5)
		var dist := p2.distance_to(Vector3(cs.FRACTURE.x, 0, cs.FRACTURE.z))
		if dist >= bestv:
			continue
		var space := player.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(Vector3(p2.x, h - 0.3, p2.z), Vector3(p2.x, 0, p2.z))
		var g := space.intersect_ray(q)
		if g and (g.position as Vector3).y < 2.6 and h - (g.position as Vector3).y > 2.5:
			bestv = dist
			under = g.position
	ok(under != Vector3.INF, "S3 found ground under a Veyra deck (%s)" % under)
	if under != Vector3.INF:
		player.teleport(under + Vector3(0, 0.2, 0))
		await frames(12)
		await flush()          # standing here sets off the fracture trigger, whose dialogue pauses the game
		player.teleport(under + Vector3(0, 0.2, 0))
		await frames(12)
		var y_under := player.global_position.y
		await frames(90)
		ok(y_under < 3.0 and player.global_position.y > 3.4,
			"S3 player under a Veyra deck is put back on top (%.1f -> %.1f)" % [y_under, player.global_position.y])


func goto(pos: Vector3, label: String) -> void:
	player.teleport(pos + Vector3(0, 0.3, 0))
	await settle(label)


func reality(r: int) -> void:
	RealityManager.set_reality(r)
	await frames(3)


func interactables(filter := "") -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if filter == "" or it.prompt.contains(filter):
			out.append(it)
	return out


func use_at(it: Interactable, label: String) -> void:
	## walk-test: stand next to the interactable, then use it
	var best := it.global_position
	var st := player.reality_shift
	for off in [Vector3(0, 0, -1.4), Vector3(0, 0, 1.4), Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), Vector3(0, 0, -2.0), Vector3(0, 0, 2.0)]:
		var c: Vector3 = it.global_position + off
		var down := PhysicsRayQueryParameters3D.create(c + Vector3(0, 1.0, 0), c - Vector3(0, 2.0, 0), 1)
		var has_floor := not player.get_world_3d().direct_space_state.intersect_ray(down).is_empty()
		if has_floor and st.find_safe_position(c) == c:
			best = c
			break
	player.teleport(best + Vector3(0, 0.3, 0))
	await settle(label)
	ok(it.can_use(), "%s: usable" % label)
	it.use()
	await frames(2)
	await flush()


func enemy_count() -> int:
	return get_tree().get_nodes_in_group("enemy").size()


func check_ground_enemies(label: String) -> void:
	## creatures must land on a floor (not fall through the level)
	await frames(60)
	var n := 0
	var bad := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		var en := e as EnemyAI
		if en.kind == EnemyAI.Kind.CREATURE or en.kind == EnemyAI.Kind.GUARDIAN:
			n += 1
			if en.global_position.y < en.spawn_pos.y - 3.0:     # fell through (lunges hop, so no is_on_floor check)
				bad += 1
				print("   off-floor enemy at ", en.global_position.snapped(Vector3.ONE * 0.1), " spawn ", en.spawn_pos.snapped(Vector3.ONE * 0.1))
	if n > 0:
		ok(bad == 0, "%s: %d ground enemies on floor" % [label, n - bad])


func kill_all() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		var en := e as EnemyAI
		if en.kind != EnemyAI.Kind.GUARDIAN:
			en.take_damage(99999, true)
	await frames(10)
	await flush()


func _run() -> void:
	await frames(5)
	hud = main.hud
	player = main.player
	# ---- title -> Scene 1
	hud.hide_overlay()
	hud.title_dismissed.emit()
	ok(await wait_loaded(1), "Scene 1 loaded")
	await flush()
	await settle("S1 spawn")
	await shot("S1 spawn")
	ok(hud.steps_text.contains("Talk to Dr. Voss"), "S1 checklist shown")
	ok(hud._wp_pos != null, "S1 waypoint set")
	ok(not player.has_ability("combat"), "S1 combat locked before the field kit")
	var voss := interactables("Dr. Voss")
	ok(voss.size() == 1, "S1 Dr. Voss present")
	await use_at(voss[0], "S1 Voss")
	await goto(Palette.bl(0, -15, 0), "S1 south corridor")
	await use_at(interactables("field kit")[0], "S1 field kit (armory)")
	ok(player.has_ability("combat") and player.has_ability("guard"), "S1 combat + guard unlocked by the field kit")
	player.teleport(Palette.bl(0, -24, 0) + Vector3(0, 0.3, 0))
	await frames(10)
	await flush()        # the drill's dialogue pauses the game
	await settle("S1 calibration hall entry")
	for i in 5:          # the drill's intercom line + tutorial card come before the drones
		if enemy_count() >= 3:
			break
		await flush()
	ok(enemy_count() == 3, "S1 calibration drill spawned 3 training drones (%d)" % enemy_count())
	await shot("S1 drill")
	var d := get_tree().get_nodes_in_group("enemy")[0] as EnemyAI
	var hp0 := d.hp
	d.global_position = player.global_position + player.aim_forward() * 1.5 + Vector3(0, 1.2, 0)
	player.combat.attack()
	ok(d.hp < hp0, "S1 melee hit damaged a training drone (%.0f -> %.0f)" % [hp0, d.hp])
	await check_blaster(d)
	await check_guard_and_drone_gap(d)
	await goto(Palette.bl(0, -40, 0), "S1 calibration hall south")
	await goto(Palette.bl(-12, -26, 0), "S1 calibration hall NW")
	await kill_all()
	ok(loc().drill_done, "S1 drill complete")
	var consoles := interactables("console")
	ok(consoles.size() == 3, "S1 three consoles")
	for c in consoles:
		await use_at(c, "S1 " + c.prompt)
	await frames(10)
	await flush()
	# ---- Scene 2 (explosion transitions inside the location)
	for i in 400:
		if loc().scene_no == 2:
			break
		await get_tree().process_frame
	await frames(120)
	await flush()
	ok(loc().scene_no == 2, "Scene 2 reached after explosion")
	ok(player.has_ability("shift") and player.has_ability("burst"), "S2 shift + burst unlocked")
	await settle("S2 spawn")
	await shot("S2 spawn")
	player.reality_shift.try_shift()
	await frames(10)
	await flush()
	ok(RealityManager.active == VEYRA, "S2 shifted to Veyra")
	ok(InstabilityManager.value >= 4.9, "S2 shift added instability (%.1f)" % InstabilityManager.value)
	var shards := 0
	for n in get_tree().root.find_children("*", "Pickup", true, false):
		var pk := n as Pickup
		if pk.reality == VEYRA and shards < 3:
			var e0 := player.fracture.energy
			await goto(pk.global_position, "S2 shard %d" % shards)
			await frames(5)
			ok(player.fracture.energy > e0, "S2 shard %d collected (energy %d)" % [shards, int(player.fracture.energy)])
			shards += 1
	await flush()
	var rf := loc()
	await goto(Palette.bl(0, -6.2, 0), "S2 in front of crystal")
	ok(player.fracture.try_burst(), "S2 burst fired")
	await frames(10)
	await flush()
	ok(rf.barrier.broken, "S2 crystal barrier shattered")
	await goto(Palette.bl(0, -14, 0), "S2 corridor (Veyra)")
	await goto(Palette.bl(7, -15, 0), "S2 armory (Veyra)")
	await goto(Palette.bl(0, -21, 0), "S2 hall door (Veyra)")
	await frames(10)
	await flush()
	ok(enemy_count() == 5, "S2 hall encounter spawned 5 enemies (%d)" % enemy_count())
	await check_ground_enemies("S2 hall")
	await shot("S2 hall fight")
	await goto(Palette.bl(10, -30, 0), "S2 hall east (Veyra)")
	player.reality_shift.cooldown_left = 0
	await reality(NOVA)
	await goto(Palette.bl(-10, -30, 0), "S2 hall west (Nova)")
	await kill_all()
	ok(rf.hall_cleared, "S2 hall cleared, lockdown lifted")
	await goto(Palette.bl(0, -48, 0), "S2 loading dock")
	player.teleport(Palette.bl(0, -51, 0) + Vector3(0, 0.3, 0))
	await frames(20)
	await flush()
	# ---- Scene 3
	ok(await wait_loaded(3), "Scene 3 (City Streets) loaded")
	await flush()
	await settle("S3 spawn (promenade, Veyra)")
	await shot("S3 spawn")
	ok(RealityManager.active == VEYRA, "S3 starts in Veyra")
	ok(enemy_count() == 3, "S3 promenade patrol spawned (3 drones)")
	await kill_all()
	await frames(5)
	await flush()
	ok(player.has_ability("echo"), "S3 echo unlocked")
	var cs := CityStreetsPos
	await check_city_edges()
	await check_zion()
	player.teleport(cs.FRACTURE + Vector3(0, 0.8, 14))
	await frames(10)
	await flush()
	# the plaza fight waits for the player to shift back to Nova and take a few steps, then two tutorial cards
	if RealityManager.active != NOVA:
		player.reality_shift.cooldown_left = 0.0
		player.reality_shift.try_shift()
		await frames(10)
		await flush()
	Input.action_press("move_forward")
	await frames(40)
	Input.action_release("move_forward")
	await frames(5)
	await flush()
	await frames(10)
	ok(enemy_count() == 4, "S3 fracture wave spawned 4 (%d)" % enemy_count())
	await check_ground_enemies("S3 fracture")
	await shot("S3 fracture fight")
	await kill_all()
	player.teleport(cs.AVENUE + Vector3(8, 0.8, 0))
	await frames(10)
	await flush()
	ok(enemy_count() == 4, "S3 avenue wave spawned 4 incl. elite (%d)" % enemy_count())
	var has_elite := false
	for e in get_tree().get_nodes_in_group("enemy"):
		has_elite = has_elite or (e as EnemyAI).kind == EnemyAI.Kind.ELITE
	ok(has_elite, "S3 elite present")
	await check_ground_enemies("S3 avenue")
	await kill_all()
	player.teleport(cs.STATION_EAST + Vector3(10, 0.8, 0))
	await frames(10)
	await flush()
	ok(enemy_count() == 5, "S3 station blockade spawned 5 (%d)" % enemy_count())
	await check_ground_enemies("S3 station")
	await kill_all()
	ok(loc().encounters_done == 4, "S3 all four encounters cleared")
	player.teleport(cs.STATION_EAST + Vector3(0, 0.3, 0))
	await frames(10)
	await flush()
	# ---- Scene 4
	ok(await wait_loaded(4), "Scene 4 (Transit Station) loaded")
	ok(InstabilityManager.stabilizers_left == InstabilityManager.STABILIZER_USES and InstabilityManager.value < 10.0,
		"Z new district: meter reset (%.1f), stabilizer uses back to %d" % [InstabilityManager.value, InstabilityManager.stabilizers_left])
	await flush()
	await settle("S4 spawn (concourse)")
	await shot("S4 spawn")
	ok(enemy_count() == 5, "S4 concourse wave (5)")
	await check_ground_enemies("S4 concourse")
	await goto(Palette.bl(30, -10, 0), "S4 concourse middle")
	await kill_all()
	ok(loc().concourse_cleared, "S4 concourse cleared")
	await goto(Palette.bl(16, -7, 0), "S4 station entrance")
	await frames(10)
	await flush()
	await reality(NOVA)
	var conduits := []
	for n in get_tree().get_nodes_in_group("structure"):
		if (n as Structure).mode == Structure.Mode.MACHINERY:
			conduits.append(n)
	ok(conduits.size() == 3, "S4 three conduits")
	var n1 := interactables("Power node 01")[0] as Interactable
	await goto(n1.global_position + Vector3(0, 0, -4.6), "S4 node 01 approach")
	ok(player.chain.try_pulse(), "S4 chain reaction fired")
	await frames(30)
	var all_broken := true
	for c in conduits:
		all_broken = all_broken and (c as Structure).broken
	ok(all_broken, "S4 chain reaction broke all linked conduits")
	await use_at(n1, "S4 node 01")
	await frames(10)
	await flush()
	ok(enemy_count() == 3, "S4 reinforcements after node 01 (%d)" % enemy_count())
	await kill_all()
	var n3 := interactables("Power node 03")[0] as Interactable
	var wall: Structure = null
	for n in get_tree().get_nodes_in_group("structure"):
		if (n as Structure).mode == Structure.Mode.COLLAPSE:
			wall = n
	await goto(wall.global_position + Vector3(0, -1.25, 1.6), "S4 node 03 wall")
	for i in 4:
		wall.manipulate()
	await frames(40)
	ok(wall.broken, "S4 support wall collapsed after 4 manipulations")
	await use_at(n3, "S4 node 03")
	await check_ground_enemies("S4 node 03 wave")
	await kill_all()
	player.reality_shift.cooldown_left = 0
	await reality(VEYRA)
	var n2 := interactables("Power node 02")[0] as Interactable
	await use_at(n2, "S4 node 02 (Veyra)")
	var stab := interactables("stabilizer")[0] as Interactable
	ok(stab.enabled, "S4 stabilizer enabled after 3 nodes")
	await use_at(stab, "S4 control room")
	await frames(200)
	await flush()
	# ---- Scene 5
	ok(loc().scene_no == 5, "Scene 5 reached")
	await frames(10)
	await flush()
	await settle("S5 spawn")
	await shot("S5 spawn")
	ok(enemy_count() == 3, "S5 quiet-storm creatures (3)")
	await check_ground_enemies("S5 storm")
	await kill_all()
	ok(loc().storm_cleared, "S5 storm survived")
	for c in interactables("Inspect"):
		await use_at(c, "S5 " + c.prompt)
	await goto(Palette.bl(-26, 7, 0), "S5 west tunnel")
	var ts := loc()
	await goto(ts.s3(0, -9.5, 0), "S5 sanctuary entrance")
	await frames(10)
	await flush()
	await shot("S5 sanctuary")
	await goto(ts.s3(0, 0, 0), "S5 sanctuary centre")
	var mira := interactables("Mira")[0] as Interactable
	await use_at(mira, "S5 Mira (1)")
	ok(enemy_count() == 5, "S5 sanctuary defence wave (%d)" % enemy_count())
	await check_ground_enemies("S5 defence")
	await kill_all()
	ok(ts.sanctuary_cleared, "S5 sanctuary defended")
	await use_at(mira, "S5 Mira (2)")
	player.teleport(ts.s3(-14.2, -1, 0) + Vector3(0, 0.3, 0))
	await frames(10)
	await flush()
	# ---- Scene 6
	ok(await wait_loaded(6), "Scene 6 (Central Reactor) loaded")
	await flush()
	await settle("S6 R1 spawn")
	await shot("S6 R1 spawn")
	ok(InstabilityManager.rise_per_sec > 0.0, "S6 instability rising")
	ok(enemy_count() == 5, "S6 R1 wave incl. elite (%d)" % enemy_count())
	await kill_all()
	await flush()
	await goto(Palette.bl(10, -3, 0), "S6 R1 east door")
	await goto(Palette.bl(15, -3, 0), "S6 link A entry")
	await frames(10)
	await flush()
	ok(enemy_count() == 4, "S6 link A ambush (%d)" % enemy_count())
	await check_ground_enemies("S6 link A")
	await goto(Palette.bl(20, -3, 0), "S6 link A middle")
	await kill_all()
	await goto(Palette.bl(27, -3, 0), "S6 link A -> R2 seam")
	var R2 := Vector3(48, 0, 3)
	await goto(R2 + Palette.bl(-18.5, 0, 0), "S6 R2 west ledge")
	await shot("S6 R2")
	await kill_all()
	var logi := interactables("log")[0] as Interactable
	await use_at(logi, "S6 Voss log")
	await goto(R2 + Palette.bl(19.4, 0, 0), "S6 R2 east ledge")
	await goto(Palette.bl(70, -3, 0), "S6 link B start")
	await goto(Palette.bl(80, -3, 0), "S6 link B end")
	await frames(90)
	await flush()
	# ---- Scene 7
	ok(loc().scene_no == 7, "Scene 7 reached")
	await settle("S7 spawn")
	await shot("S7 spawn")
	var R3 := Vector3(97.86, 0, 3)
	await goto(R3 + Palette.bl(-8.5, 0, 0), "S7 approach Voss")
	await frames(10)
	await flush()
	var g: EnemyAI = loc().guardian
	await shot("S7 guardian")
	ok(g != null and g.shield, "S7 guardian spawned with shield")
	await check_ground_enemies("S7 guardian")
	ok(InstabilityManager.critical_enabled, "S7 critical instability limit active")
	ok(hud._boss_box.visible, "S7 boss bar visible")
	var nodes := interactables("convergence")
	ok(nodes.size() == 3, "S7 three convergence nodes")
	for i in 3:
		await use_at(nodes[i], "S7 " + nodes[i].prompt)
		if i == 0:
			ok(not g.shield, "S7 node breaks guardian shield")
			g.take_damage(1000, true)
			await frames(5)
			ok(not g.alive, "S7 guardian defeated")
		await kill_all()
	await frames(60)
	await flush()
	# ---- Scene 8
	ok(await wait_loaded(8), "Scene 8 (merged city) loaded")
	await flush()
	ok(RealityManager.merged, "S8 realities merged")
	await settle("S8 spawn")
	await shot("S8 spawn")
	var m8 := interactables("Mira")[0] as Interactable
	await use_at(m8, "S8 Mira")
	await goto(Vector3(-78, 6, 352), "S8 promenade viewpoint")
	await frames(20)
	await flush()
	await frames(60)
	ok(hud._overlay_mode == "credits", "Credits rolled")
	print("TEST SUMMARY: %d failure(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)


class CityStreetsPos:
	const FRACTURE := Vector3(-104, 4.5, 251.42)
	const AVENUE := Vector3(-120, 5.5, 251.42)
	const STATION_EAST := Vector3(-135.5, 6, 251.42)
