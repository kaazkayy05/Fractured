class_name Player
extends CharacterBody3D
## Player.gd — HEALTH / POSITION. Third-person controller. Abilities are child components:
## RealityShift, FractureEnergy, Combat, DefensiveCounter, ChainReaction, EchoProjection.
## Abilities unlock as the story introduces them (see Main.gd).

signal health_changed(hp: float, max_hp: float)
signal died

const SPEED := 5.0
const SPRINT := 8.0
const JUMP := 5.4
const GRAVITY := 15.0
const MOUSE_SENS := 0.0025

var max_health := 100.0
var health := 100.0
var abilities := {}
var control_enabled := true
var dead := false
var interact_block_until := 0

var pivot: Node3D
var spring: SpringArm3D
var camera: Camera3D
var model: Node3D
var shield_vis: MeshInstance3D
var reality_shift: RealityShift
var fracture: FractureEnergy
var combat: Combat
var blaster: Blaster
var weapon := "baton"           # "baton" | "blaster"
var defense: DefensiveCounter
var chain: ChainReaction
var echo: EchoProjection

var _pitch := -0.3
var _hold_t := 0.0
var _hold_target: Object = null
var _hurt := 0.0
var _since_hurt := 99.0
var _armour_hint := false
var rig: ModelRig
const REGEN_DELAY := 6.0
const REGEN_RATE := 4.0


func _ready() -> void:
	Controls.setup()
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)

	model = Node3D.new()
	add_child(model)
	rig = ModelRig.create("player")
	model.add_child(rig)
	if not rig.has_model():
		var body := Palette.capsule(0.35, 1.7, Palette.SILVER)
		body.position.y = 0.88
		model.add_child(body)
	shield_vis = Palette.cyl(0.6, 0.05, Palette.CYAN, 2.0, 16, 0.4)
	shield_vis.rotation.x = PI / 2
	shield_vis.position = Vector3(0, 1.1, -0.6)
	shield_vis.visible = false
	model.add_child(shield_vis)

	pivot = Node3D.new()
	pivot.position.y = 1.55
	add_child(pivot)
	pivot.top_level = true
	spring = SpringArm3D.new()
	spring.spring_length = 4.2
	spring.margin = 0.2
	spring.collision_mask = 1
	spring.rotation.x = _pitch
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	spring.shape = sph
	pivot.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 72
	camera.h_offset = 0.6           # over-the-shoulder
	camera.current = true
	spring.add_child(camera)
	spring.add_excluded_object(get_rid())

	reality_shift = RealityShift.new()
	fracture = FractureEnergy.new()
	combat = Combat.new()
	blaster = Blaster.new()
	defense = DefensiveCounter.new()
	chain = ChainReaction.new()
	echo = EchoProjection.new()
	for c in [reality_shift, fracture, combat, blaster, defense, chain, echo]:
		add_child(c)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_show_weapon.call_deferred()


func set_weapon(w: String, announce := true) -> void:
	if w == "blaster" and not has_ability("blaster"):
		return
	if w == weapon:
		return
	weapon = w
	_show_weapon()
	if announce:
		Sound.play("sfx_weapon_switch")
	var h := hud()
	if h:
		h.set_weapon(weapon)


func _show_weapon() -> void:
	rig.set_part_visible("Baton", weapon == "baton")
	rig.set_part_visible("Blaster", weapon == "blaster")


func muzzle_position() -> Vector3:
	## tip of the blaster barrel (falls back to chest height in front of the player)
	var tip := rig.part_point("Blaster", Vector3(0, -0.4, 0.03))
	if tip != Vector3.INF:
		return tip
	return global_position + Vector3(0, 1.35, 0) + aim_forward() * 0.7


func hud() -> HUD:
	return get_tree().get_first_node_in_group("hud") as HUD


func toast(text: String, time := 3.0) -> void:
	var h := hud()
	if h:
		h.toast(text, time)


func has_ability(a: String) -> bool:
	return abilities.get(a, false)


func unlock(list: Array) -> void:
	for a in list:
		abilities[a] = true
	var h := hud()
	if h and has_ability("blaster"):
		h.set_weapon(weapon)


func set_yaw(yaw: float) -> void:
	pivot.rotation.y = yaw
	model.rotation.y = yaw


func teleport(pos: Vector3, yaw := NAN) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	pivot.global_position = pos + Vector3(0, 1.55, 0)
	if not is_nan(yaw):
		set_yaw(yaw)
	reset_physics_interpolation()


func aim_forward() -> Vector3:
	var f := -pivot.global_transform.basis.z
	f.y = 0
	return f.normalized()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		pivot.rotation.y -= event.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, -1.2, 0.6)
		spring.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and control_enabled and has_ability("blaster") \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		set_weapon("blaster" if weapon == "baton" else "baton")


func _physics_process(delta: float) -> void:
	pivot.global_position = global_position + Vector3(0, 1.55, 0)
	model.visible = spring.get_hit_length() > 1.1      # don't fill the screen with the back of your head
	_hurt = maxf(0.0, _hurt - delta)
	if dead:
		return
	_since_hurt += delta
	if _since_hurt > REGEN_DELAY and health < max_health:
		heal(REGEN_RATE * delta)
	# abilities work even if the browser refused pointer lock (mouse look then just needs a click)
	var can_act := control_enabled
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if control_enabled else Vector2.ZERO
	var fwd := aim_forward()
	var right := fwd.cross(Vector3.UP)
	var dir := (right * input.x - fwd * input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var speed := SPRINT if Input.is_action_pressed("sprint") else SPEED
	if defense.guarding:
		speed *= 0.4
	if combat.is_attacking():
		speed *= 0.5
	var target_v := dir * speed
	var accel := 40.0 if is_on_floor() else 12.0
	velocity.x = move_toward(velocity.x, target_v.x, accel * delta)
	velocity.z = move_toward(velocity.z, target_v.z, accel * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif control_enabled and Input.is_action_just_pressed("jump") and _ledge == Vector3.INF:
		velocity.y = JUMP
		Sound.play("sfx_jump", null, -6.0)
	# ledge climb: Space next to a ledge up to ~4 m high pulls you up onto it
	_ledge = _find_ledge(dir) if control_enabled and not _climbing else Vector3.INF
	if _ledge != Vector3.INF and Input.is_action_just_pressed("jump"):
		Sound.play("sfx_climb")
		_climb(_ledge)
		return
	if _climbing:
		return
	var fall_speed := -velocity.y
	var was_air := not is_on_floor()
	move_and_slide()
	_footsteps(delta, was_air, fall_speed)

	var aiming := weapon == "blaster" and (blaster.since_shot < 1.0 or (control_enabled and Input.is_action_pressed("attack")))
	rig.aim(aiming)
	if combat.is_attacking():
		pass                                # Combat.face() already turned us toward the target
	elif aiming:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-fwd.x, -fwd.z), 0.5)
	elif defense.guarding:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-fwd.x, -fwd.z), 0.4)
	elif dir.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 0.2)
	rig.walk(Vector2(velocity.x, velocity.z).length() / SPEED if is_on_floor() else 0.2)
	rig.guard(defense.guarding)

	if not can_act:
		defense.set_guard(false)
		shield_vis.visible = false
		return
	if has_ability("shift") and Input.is_action_just_pressed("reality_shift"):
		reality_shift.try_shift()
	if has_ability("burst") and Input.is_action_just_pressed("fracture_burst"):
		fracture.try_burst()
	if has_ability("blaster"):
		if Input.is_action_just_pressed("weapon_baton"):
			set_weapon("baton")
		elif Input.is_action_just_pressed("weapon_blaster"):
			set_weapon("blaster")
		elif Input.is_action_just_pressed("switch_weapon"):
			set_weapon("blaster" if weapon == "baton" else "baton")
	if weapon == "blaster" and has_ability("blaster"):
		# hold to auto-fire; a quick tap (press + release inside one frame) still fires one shot
		if Input.is_action_pressed("attack") or Input.is_action_just_pressed("attack"):
			blaster.fire()
	elif has_ability("combat") and Input.is_action_just_pressed("attack"):
		combat.attack()
	defense.set_guard(has_ability("guard") and Input.is_action_pressed("guard"))
	shield_vis.visible = defense.guarding
	if has_ability("chain") and Input.is_action_just_pressed("chain_reaction"):
		chain.try_pulse()
	if has_ability("echo") and Input.is_action_just_pressed("echo"):
		echo.project()
	if has_ability("echo") and Input.is_action_just_pressed("recall"):
		echo.recall()
	_interaction(delta)


var _step_dist := 0.0
var _step_i := 0


func _footsteps(_delta: float, was_air: bool, fall_speed: float) -> void:
	if not is_on_floor():
		return
	if was_air and fall_speed > 4.0:
		Sound.play("sfx_land", null, -4.0 + minf(6.0, (fall_speed - 4.0) * 0.8))
		_step_dist = 0.0
		return
	var v := Vector2(velocity.x, velocity.z).length()
	if v < 0.5:
		_step_dist = 1.2
		return
	_step_dist += v * get_physics_process_delta_time()
	if _step_dist >= (2.6 if v > SPEED + 0.5 else 1.9):
		_step_dist = 0.0
		_step_i = (_step_i + 1) % 3
		Sound.play("sfx_step_%d" % _step_i, null, -9.0, 0.1, 0)


func _interaction(delta: float) -> void:
	var h := hud()
	var best: Object = null
	var best_d := INF
	var p := global_position + Vector3(0, 0.9, 0)
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it and it.can_use():
			var d := it.global_position.distance_to(global_position)
			if d < it.radius and d < best_d:
				best = it
				best_d = d
	if best == null and has_ability("structure"):
		for n in get_tree().get_nodes_in_group("structure"):
			var st := n as Structure
			if st and st.is_present():
				var d := st.distance_to_point(p)
				if d < Structure.MANIPULATE_RANGE and d < best_d:
					best = st
					best_d = d
	if best != _hold_target:
		_hold_t = 0.0
		_hold_target = best
	if h:
		if best is Interactable:
			var it := best as Interactable
			h.set_prompt(("[Hold %s] " if it.hold_time > 0.0 else "[%s] ") % it.key_label + it.prompt, _hold_t / it.hold_time if it.hold_time > 0.0 else -1.0)
		elif best is Structure:
			h.set_prompt((best as Structure).prompt())
		elif can_climb():
			h.set_prompt("[Space] Climb up")
		else:
			h.set_prompt("")
	if best == null or Time.get_ticks_msec() < interact_block_until:
		return
	if best is Interactable and (best as Interactable).hold_time > 0.0:
		var it := best as Interactable
		if Input.is_action_pressed(it.action):
			_hold_t += delta
			if _hold_t >= it.hold_time:
				_hold_t = 0.0
				it.use()
		else:
			_hold_t = 0.0
	elif best is Interactable:
		if Input.is_action_just_pressed((best as Interactable).action):
			(best as Interactable).use()
	elif best is Structure and Input.is_action_just_pressed("interact"):
		(best as Structure).manipulate()


var _ledge := Vector3.INF
var _climbing := false


func _find_ledge(move_dir: Vector3) -> Vector3:
	## A walkable ledge 1.1-4.3 m above the feet, right in front of a wall the player faces / walks into.
	var fwd := move_dir if move_dir.length() > 0.1 else -model.global_basis.z
	fwd.y = 0
	if fwd.length() < 0.1:
		return Vector3.INF
	fwd = fwd.normalized()
	var space := get_world_3d().direct_space_state
	var base := global_position
	# up against a wall at chest height, or right next to the lip of a thin raised deck (no wall below it)
	var q := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.0, 0), base + Vector3(0, 1.0, 0) + fwd * 0.9, 1)
	q.exclude = [get_rid()]
	var wall := space.intersect_ray(q)
	var wall_pos: Vector3 = wall.position if wall else base + Vector3(0, 1.0, 0) + fwd * 0.35
	var shape := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	shape.shape = cap
	shape.collision_mask = 1
	shape.exclude = [get_rid()]
	# try a few spots past the edge (the first can land on a thin railing - skip those)
	for reach in [0.45, 0.9, 1.35]:
		var probe: Vector3 = wall_pos + fwd * float(reach)
		var top := _down_hit(space, probe, base.y)
		if top.is_empty():
			continue
		var tp: Vector3 = top.position
		var h := tp.y - base.y
		if h < 1.1 or h > 4.3:
			continue
		var beyond := _down_hit(space, probe + fwd * 0.5, base.y)
		if beyond.is_empty() or absf((beyond.position as Vector3).y - tp.y) > 0.25:
			continue
		# nothing over our head up to the climb height (else we're under a deck, not at its edge)
		var up := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.0, 0), Vector3(base.x, tp.y + 1.8, base.z), 1)
		up.exclude = [get_rid()]
		if not space.intersect_ray(up).is_empty():
			continue
		shape.transform = Transform3D(Basis(), tp + Vector3(0, 0.95, 0))
		if space.intersect_shape(shape, 1).is_empty():
			return tp
	return Vector3.INF


func _down_hit(space: PhysicsDirectSpaceState3D, p: Vector3, base_y: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, base_y + 4.6, p.z), Vector3(p.x, base_y + 0.9, p.z), 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return {}
	return hit


func can_climb() -> bool:
	return _ledge != Vector3.INF


func _climb(to: Vector3) -> void:
	_climbing = true
	velocity = Vector3.ZERO
	var dir := Vector3(to.x - global_position.x, 0, to.z - global_position.z)
	face(dir)
	var mid := Vector3(global_position.x, to.y + 0.3, global_position.z)
	var tw := create_tween()
	tw.tween_property(self, "global_position", mid, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position", to + Vector3(0, 0.05, 0), 0.18)
	await tw.finished
	_climbing = false
	_ledge = Vector3.INF


func on_reality_shifted() -> void:
	FX.sphere(get_parent(), global_position + Vector3(0, 1, 0), 2.5, Palette.VIOLET, 0.3)
	var h := hud()
	if h:
		h.flash(Palette.VIOLET, 0.25)


func take_damage(amount: float, source: Node = null, unblockable := false) -> void:
	if dead or amount <= 0.0:
		return
	if not unblockable:
		amount = defense.filter_damage(amount, source)
	if amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if _hold_target is Stabilizer:
		_hold_t = 0.0                     # a hit interrupts a stabilizer activation
	_hurt = 0.25
	_since_hurt = 0.0
	rig.flash(Color(1, 0.2, 0.15), 0.2)
	Sound.play("sfx_hurt", null, -2.0, 0.08, 120)
	var h := hud()
	if h:
		h.hurt(amount)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		dead = true
		Sound.play("sfx_death")
		died.emit()


func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	health_changed.emit(health, max_health)


func revive() -> void:
	dead = false
	health = max_health
	health_changed.emit(health, max_health)


func face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		model.rotation.y = atan2(-dir.x, -dir.z)


func hitstop(t: float) -> void:
	## brief freeze on a landed hit, for weight
	if Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.08
	await get_tree().create_timer(t, true, false, true).timeout
	Engine.time_scale = 1.0


func on_hit_enemy(enemy: EnemyAI, was_armoured: bool) -> void:
	var h := hud()
	if h:
		h.hitmarker(was_armoured)
	if was_armoured and not _armour_hint and has_ability("shift") and not RealityManager.merged:
		_armour_hint = true
		var tip := "Shift to Veyra [Q] to strip its armour." if enemy.kind != EnemyAI.Kind.CREATURE else "Veyra creatures are armoured in Veyra. Shift to Nova [Q] to weaken them."
		toast("ARMOURED! Grey numbers mean reduced damage. " + tip, 4.5)


func swing_fx(step: int, counter: bool) -> void:
	rig.swing(step)
	var c := Palette.VIOLET if counter else Palette.CYAN
	var pos := global_position + Vector3(0, 1.0, 0) + aim_forward() * 1.2
	FX.sphere(get_parent(), pos, 0.9 if step < 2 else 1.4, c, 0.15)
