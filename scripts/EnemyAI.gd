class_name EnemyAI
extends CharacterBody3D
## EnemyAI.gd — ENEMY STATE. Four enemy types, each reading RealityManager and InstabilityManager:
##   DRONE     Nova security drone. NOVA: armoured (x0.6), keeps range and fires bolts.
##             VEYRA: out of its reality: it can't attack, its armour drops.
##   ELITE     Command drone (amber). NOVA: heavy armour (x0.5), 3-round bursts. VEYRA: passive, no armour.
##   CREATURE  Veyra beast (ground). VEYRA: bark armour (x0.6), fast, telegraphed lunge.
##             NOVA: out of its reality: can't attack, no armour, takes +25% damage.
##   GUARDIAN  Reactor guardian boss (ground, 4 m). Shielded until a convergence node breaks it.
##             NOVA: bolt volleys. VEYRA: telegraphed ground slam.
## So every fight asks "which reality makes my target weak?"  Kills drop energy (and sometimes health).
##
## REALITY-BASED ENEMY BEHAVIOR (Zion), reads RealityManager + InstabilityManager:
##   Enemies attack only in their own reality: drones / elites are Nova enemies, creatures are Veyra enemies
##   (both attack in the merged city; the Reactor Guardian boss fights in both, it is the boss exception).
##   Out of their reality they don't attack: they drift back to their patrol / home and are easy to hit.
##   Nova enemies fire ranged bolts (drone: 8 damage every 2 s) and patrol a fixed loop around their spawn.
##   Veyra creatures chase hard and lunge for 15. Health 50-100 (drone 50, creature 100, elite 100; the boss
##   and the Scene 1 training drones are tutorial / boss exceptions).
##   Detect the player within 10 m; 3 s after a Reality Shift they lose track unless the target is still in range.
##   60+ instability: detect at 15 m, +50% attack range, -25% attack cooldowns, red eyes.
##   Target the nearest of the player and an active echo. Attacks that hit an unstable structure add +5 instability.

signal died(e: EnemyAI)

enum Kind { DRONE, GUARDIAN, CREATURE, ELITE }

const MIN_GAP_FERAL := 1.3        # flying enemies never get closer than this (horizontal) to the player
const MIN_GAP_NOVA := 1.8
const DETECT_RANGE := 10.0
const DETECT_RANGE_HIGH := 15.0
const LOSE_TRACK_TIME := 3.0
const HIGH_RANGE_MULT := 1.5      # 60+ instability: attack range +50%
const HIGH_COOLDOWN_MULT := 0.75  # 60+ instability: cooldowns -25%
const DRONE_DAMAGE := 8.0
const DRONE_COOLDOWN := 2.0
const DRONE_RANGE := 16.0
const CREATURE_DAMAGE := 15.0
const PATROL_RADIUS := 5.0
const PATROL_SPEED := 2.0
enum State { IDLE, CHASE, STUNNED, DEAD }

var kind := Kind.DRONE
var max_hp := 40.0
var hp := 40.0
var radius := 0.45
var state := State.IDLE
var aggro_range := -1.0           # > 0: scripted override (story ambushes, the boss); otherwise 10 m / 15 m
var extra := false                # spawned by high instability (Location.spawn_extra)
var lost_t := 0.0                 # > 0: counting down after a Reality Shift
var _patrol: Array = []
var _patrol_i := 0
var _rm := 1.0                    # attack range multiplier (1.5 at high instability)
var alive := true
var shield := false               # guardian: convergence shield
var home := Vector3.ZERO          # guardian stays near the core
var stun_left := 0.0
var attack_cd := 1.5
var hover := 1.5
var drop_energy := 12.0
var readable_nova_shots := false
var training := false             # Scene 1 calibration drones: weak, low damage
var spawn_pos := Vector3.ZERO
var display_name := "Security Drone"

var rig: ModelRig
var _eye: MeshInstance3D
var _shield_mesh: MeshInstance3D
var _bar: FloatBar
var _tag: Label3D
var _knock := Vector3.ZERO
var _strafe := 1.0
var _strafe_t := 0.0
var _flash := 0.0
var _slam_cancel := false
var _shot_windup := 0.0
var _shot_recovery := 0.0
var _lunge_t := 0.0               # creature: >0 while leaping
var _windup := 0.0                # creature / elite telegraph
var _lunge_dir := Vector3.ZERO
var _lunge_hit := false
var _burst_left := 0
var _burst_t := 0.0
var _side_t := 0.0
var _side_dir := Vector3.ZERO
var _seen_damage := false


static func make_drone() -> EnemyAI:
	var e := EnemyAI.new()
	e.kind = Kind.DRONE
	e.max_hp = 50.0
	e.radius = 0.5
	return e


static func make_training() -> EnemyAI:
	var e := make_drone()
	e.training = true
	e.max_hp = 30.0
	e.drop_energy = 8.0
	e.display_name = "Training Drone"
	return e


static func make_elite() -> EnemyAI:
	var e := EnemyAI.new()
	e.kind = Kind.ELITE
	e.max_hp = 100.0
	e.radius = 0.7
	e.hover = 1.8
	e.drop_energy = 30.0
	e.attack_cd = 2.0
	e.display_name = "Command Drone"
	return e


static func make_creature() -> EnemyAI:
	var e := EnemyAI.new()
	e.kind = Kind.CREATURE
	e.max_hp = 100.0
	e.radius = 0.8
	e.hover = 0.0
	e.drop_energy = 15.0
	e.attack_cd = 1.0
	e.display_name = "Veyra Stalker"
	return e


static func make_guardian() -> EnemyAI:
	var e := EnemyAI.new()
	e.kind = Kind.GUARDIAN
	e.max_hp = 420.0
	e.radius = 1.4
	e.hover = 0.0
	e.shield = true
	e.aggro_range = 60.0
	e.attack_cd = 3.0
	e.drop_energy = 0.0
	e.display_name = "Reactor Guardian"
	return e


func is_ground() -> bool:
	return kind == Kind.CREATURE or kind == Kind.GUARDIAN


func center() -> Vector3:
	match kind:
		Kind.CREATURE:
			return global_position + Vector3(0, 0.8, 0)
		Kind.GUARDIAN:
			return global_position + Vector3(0, 2.6, 0)
	return global_position


func _ready() -> void:
	hp = max_hp
	spawn_pos = global_position
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 1
	var cs := CollisionShape3D.new()
	match kind:
		Kind.CREATURE:
			motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
			floor_snap_length = 0.5
			var bx := BoxShape3D.new()
			bx.size = Vector3(0.9, 1.2, 1.6)
			cs.shape = bx
			cs.position = Vector3(0, 0.7, 0)
		Kind.GUARDIAN:
			motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
			var cap := CapsuleShape3D.new()
			cap.radius = 1.1
			cap.height = 4.0
			cs.shape = cap
			cs.position = Vector3(0, 2.0, 0)
		_:
			motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
			var sp := SphereShape3D.new()
			sp.radius = radius
			cs.shape = sp
	add_child(cs)

	rig = ModelRig.create({Kind.DRONE: "drone", Kind.ELITE: "drone", Kind.CREATURE: "creature", Kind.GUARDIAN: "guardian"}[kind])
	add_child(rig)
	if kind == Kind.ELITE:
		rig.scale = Vector3.ONE * 1.45
	if not rig.has_model():
		var fallback := Palette.box(Vector3(0.8, 0.45, 0.8) * (3.0 if kind == Kind.GUARDIAN else 1.0), Palette.CHARCOAL)
		rig.add_child(fallback)
	# mode light: amber = ordered (Nova rules), green = feral (Veyra rules)
	if kind == Kind.DRONE or kind == Kind.ELITE:
		_eye = Palette.box(Vector3(0.22, 0.1, 0.1) * rig.scale.x, Palette.AMBER, 3.0)
		_eye.position = Vector3(0, -0.02, -0.38) * rig.scale.x
		add_child(_eye)
	if kind == Kind.ELITE:
		var crest := Palette.cyl(0.42, 0.06, Palette.AMBER, 2.5, 3)
		crest.position.y = 0.36
		add_child(crest)
	if kind == Kind.GUARDIAN:
		_shield_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 2.6
		sm.height = 5.2
		_shield_mesh.mesh = sm
		var m := Palette.mat(Palette.CYAN, 1.5, 0.22)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shield_mesh.material_override = m
		_shield_mesh.position.y = 2.2
		add_child(_shield_mesh)

	if kind != Kind.GUARDIAN:     # the guardian uses the HUD boss bar
		_bar = FloatBar.new()
		_bar.position.y = {Kind.DRONE: 0.75, Kind.ELITE: 1.15, Kind.CREATURE: 1.75}[kind]
		_bar.visible = false
		add_child(_bar)
		if kind == Kind.ELITE or training:
			_tag = Label3D.new()
			_tag.text = "TRAINING" if training else "ELITE"
			_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_tag.fixed_size = true
			_tag.pixel_size = 0.0007
			_tag.font_size = 32
			_tag.outline_size = 8
			_tag.no_depth_test = true
			_tag.modulate = Palette.CYAN if training else Palette.AMBER
			_tag.position.y = _bar.position.y + 0.25
			add_child(_tag)
	_strafe = 1.0 if randf() > 0.5 else -1.0
	RealityManager.shifted.connect(_on_shift)
	if (kind == Kind.DRONE or kind == Kind.ELITE) and not training:
		# Nova enemies patrol a fixed square loop around their spawn point
		var a0 := randf() * TAU
		for i in 4:
			var a := a0 + i * TAU / 4.0
			_patrol.append(spawn_pos + Vector3(cos(a), 0, sin(a)) * PATROL_RADIUS)


func _target() -> Node3D:
	## the nearest of the player and any active (visible) echo
	var best := get_tree().get_first_node_in_group("player") as Node3D
	var best_d := best.global_position.distance_to(global_position) if best else INF
	for n in get_tree().get_nodes_in_group("echo"):
		var echo := n as Node3D
		if echo and echo.is_visible_in_tree():
			var d := echo.global_position.distance_to(global_position)
			if d < best_d:
				best = echo
				best_d = d
	return best


func home_reality() -> int:
	## which reality this enemy belongs to (-1 = both: the boss)
	match kind:
		Kind.DRONE, Kind.ELITE:
			return RealityManager.Reality.NOVA
		Kind.CREATURE:
			return RealityManager.Reality.VEYRA
	return -1


func in_own_reality() -> bool:
	var h := home_reality()
	return h < 0 or RealityManager.merged or RealityManager.active == h


func detect_range() -> float:
	if aggro_range > 0.0:
		return aggro_range                  # scripted ambush / boss arena
	return DETECT_RANGE_HIGH if InstabilityManager.is_high() else DETECT_RANGE


func _on_shift(_r: int) -> void:
	if alive and state == State.CHASE:
		lost_t = LOSE_TRACK_TIME


func _lose_track() -> void:
	state = State.IDLE
	_windup = 0.0
	_lunge_t = 0.0
	_burst_left = 0
	_shot_windup = 0.0
	if _bar:
		_bar.visible = false


func _idle_move(delta: float) -> void:
	## Nova flyers patrol their fixed loop; anything else drifts back to where it spawned.
	var goal := spawn_pos
	if not _patrol.is_empty():
		goal = _patrol[_patrol_i]
		var dd := goal - global_position
		if Vector2(dd.x, dd.z).length() < 0.7:
			_patrol_i = (_patrol_i + 1) % _patrol.size()
	var d := goal - global_position
	var hv := Vector3(d.x, 0, d.z)
	var mv := hv.limit_length(1.0) * PATROL_SPEED if hv.length() > 0.8 else Vector3.ZERO
	if is_ground():
		var vy := velocity.y - 20.0 * get_physics_process_delta_time()
		if is_on_floor() and vy < -1.0:
			vy = -1.0
		velocity = mv + _knock
		velocity.y = vy
	else:
		velocity = mv + _knock
		velocity.y = (goal.y - global_position.y) * 2.0
	move_and_slide()
	if rig:
		rig.walk(clampf(mv.length() / 5.0, 0.0, 1.0))
	if mv.length() > 0.3:
		var b := Basis.looking_at(mv.normalized(), Vector3.UP)
		global_basis = global_basis.slerp(b, clampf(delta * 4.0, 0.0, 1.0)).orthonormalized()


func _feral() -> bool:
	return RealityManager.active == RealityManager.Reality.VEYRA and not RealityManager.merged


func armoured() -> bool:
	## true when the current reality protects this enemy (shown as a silver stripe on its bar)
	match kind:
		Kind.DRONE:
			return not _feral() and not training
		Kind.ELITE:
			return not _feral()
		Kind.CREATURE:
			return _feral()
	return false


func _physics_process(delta: float) -> void:
	if not alive:
		return
	_flash = maxf(0.0, _flash - delta)
	_shot_recovery = maxf(0.0, _shot_recovery - delta)
	if _feral():
		_shot_windup = 0.0
		_shot_recovery = 0.0
	_update_look()
	var target := _target()
	if target == null:
		return
	var aim := target.global_position + Vector3(0, 1.0, 0)
	var to := aim - center()
	var dist := to.length()
	var flat := Vector3(to.x, 0, to.z)
	var high := InstabilityManager.is_high()
	var aggression := 1.2 if high else 1.0
	_rm = HIGH_RANGE_MULT if high else 1.0
	attack_cd -= delta / (HIGH_COOLDOWN_MULT if high else 1.0)
	_knock = _knock.move_toward(Vector3.ZERO, 20.0 * delta)
	if is_ground() and global_position.y < spawn_pos.y - 10.0:
		global_position = spawn_pos          # fell out of the level
		velocity = Vector3.ZERO

	if stun_left > 0.0:
		stun_left -= delta
		_windup = 0.0
		_lunge_t = 0.0
		velocity = _knock
		if is_ground():
			velocity.y = -9.0
		else:
			rotate_y(delta * 8.0)
		move_and_slide()
		if rig:
			rig.walk(0.0)
		return
	# 3 s after a Reality Shift: lose track unless the target is still in sight in this enemy's reality
	if state == State.CHASE and lost_t > 0.0:
		lost_t -= delta
		if lost_t <= 0.0 and (dist > detect_range() or not in_own_reality()):
			_lose_track()
	if state == State.IDLE:
		if dist < detect_range() and in_own_reality():
			_alert()
		else:
			_idle_move(delta)
			return
	if not in_own_reality():
		_windup = 0.0
		_lunge_t = 0.0
		_burst_left = 0
		_idle_move(delta)                  # out of its reality: no attacks, drift back home
		return

	var desired := Vector3.ZERO
	match kind:
		Kind.DRONE:
			desired = _drone_ai(delta, target, aim, dist, flat, aggression)
		Kind.ELITE:
			desired = _elite_ai(delta, target, aim, dist, flat, aggression)
		Kind.CREATURE:
			desired = _creature_ai(delta, target, dist, flat, aggression)
		Kind.GUARDIAN:
			desired = _guardian_ai(delta, target, aim, flat, aggression)

	if is_ground():
		var vy := velocity.y - 20.0 * delta
		if is_on_floor() and vy < -1.0:
			vy = -1.0
		velocity = desired + _knock
		velocity.y = vy
		move_and_slide()
		# simple unstick: if pushing into a wall, sidestep for a moment
		if is_on_wall() and desired.length() > 1.0 and _side_t <= 0.0:
			_side_t = 0.8
			_side_dir = desired.normalized().cross(Vector3.UP) * (1.0 if randf() > 0.5 else -1.0)
	else:
		if _lunge_t <= 0.0:
			desired = _keep_clear(desired, flat)
		var hover_y := target.global_position.y + hover
		velocity = desired + _knock
		velocity.y = (hover_y - global_position.y) * 2.5
		move_and_slide()
	_side_t = maxf(0.0, _side_t - delta)
	if rig:
		rig.walk(clampf(Vector3(velocity.x, 0, velocity.z).length() / 5.0, 0.0, 1.3))
	if flat.length() > 0.1 and _lunge_t <= 0.0:
		var look := flat if _windup <= 0.0 or kind != Kind.CREATURE else _lunge_dir
		var b := Basis.looking_at(look.normalized(), Vector3.UP)
		global_basis = global_basis.slerp(b, clampf(delta * 8.0, 0.0, 1.0)).orthonormalized()


func _keep_clear(desired: Vector3, flat: Vector3) -> Vector3:
	## Flying enemies keep a horizontal gap from the player so they never sit on the player's head
	## (they hover at head height and ignore the player's collision), and they spread out from each other.
	var gap := flat.length()
	var min_gap := MIN_GAP_FERAL if _feral() else MIN_GAP_NOVA
	if kind == Kind.ELITE:
		min_gap += 0.4
	if gap < min_gap:
		var away := -flat / gap if gap > 0.05 else Vector3(cos(_strafe * 1.3 + spawn_pos.x), 0, sin(_strafe * 1.3 + spawn_pos.z))
		var push := (min_gap - gap) / min_gap
		# drop the inward part of the move and push outward, harder the closer it is
		var inward := -away
		desired -= inward * maxf(0.0, desired.dot(inward))
		desired += away * (3.0 + 9.0 * push)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == self or (e as EnemyAI).is_ground():
			continue
		var d := global_position - (e as EnemyAI).global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.4 and l > 0.01:
			desired += d / l * (1.4 - l) * 4.0
	return desired


func _alert() -> void:
	if state == State.CHASE:
		return
	state = State.CHASE
	Sound.play("sfx_creature_growl" if kind == Kind.CREATURE else "sfx_alert", center(), -6.0, 0.1, 250)
	if _bar:
		_bar.visible = true
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self and (e as EnemyAI).state == State.IDLE and (e as EnemyAI).global_position.distance_to(global_position) < 12.0:
			(e as EnemyAI)._alert()


func _drone_ai(delta: float, target: Node3D, aim: Vector3, dist: float, flat: Vector3, aggression: float) -> Vector3:
	var desired := Vector3.ZERO
	# (only runs in Nova / the merged city: out of its reality a drone doesn't attack, see _physics_process)
	if readable_nova_shots:
		if _shot_windup > 0.0:
			_shot_windup = maxf(0.0, _shot_windup - delta)
			if _shot_windup == 0.0:
				_fire(aim, DRONE_DAMAGE, 13.0)
				attack_cd = DRONE_COOLDOWN
				_shot_recovery = 1.25
			return Vector3.ZERO
		if _shot_recovery > 0.0:
			return Vector3.ZERO

	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.5, 3.0)
		_strafe = -_strafe
	var side := flat.normalized().cross(Vector3.UP) * _strafe
	if dist > 8.5:
		desired = flat.normalized() * 4.0 * aggression
	elif dist < (2.0 if readable_nova_shots else 5.0):
		desired = -flat.normalized() * 3.0
	desired += side * 2.2

	if attack_cd <= 0.0 and dist < DRONE_RANGE * _rm:
		if readable_nova_shots:
			_shot_windup = 0.35
			return Vector3.ZERO
		_fire(aim, 4.0 if training else DRONE_DAMAGE, 11.0 if training else 13.0)
		attack_cd = 2.6 if training else DRONE_COOLDOWN
	return desired


func _elite_ai(delta: float, target: Node3D, aim: Vector3, dist: float, flat: Vector3, aggression: float) -> Vector3:
	## Nova command drone: keeps range and fires 3-round bursts (only in Nova / the merged city)
	var desired := Vector3.ZERO
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(2.0, 3.5)
		_strafe = -_strafe
	var side := flat.normalized().cross(Vector3.UP) * _strafe
	if dist > 10.0:
		desired = flat.normalized() * 3.5 * aggression
	elif dist < 6.0:
		desired = -flat.normalized() * 2.5
	desired += side * 1.8
	if _burst_left > 0:
		_burst_t -= delta
		if _burst_t <= 0.0:
			_burst_left -= 1
			_burst_t = 0.16
			_fire(aim, 9.0, 16.0)
	elif attack_cd <= 0.0 and dist < 18.0 * _rm:
		_burst_left = 3
		_burst_t = 0.0
		attack_cd = 2.4
	return desired


func _creature_ai(delta: float, target: Node3D, dist: float, flat: Vector3, aggression: float) -> Vector3:
	var dir := flat.normalized()
	if _side_t > 0.0:
		dir = (dir * 0.3 + _side_dir).normalized()
	# Veyra hunter (only in Veyra / the merged city): chase hard, telegraphed lunge for 15
	if _lunge_t > 0.0:
		_lunge_t -= delta
		_hit_structures(center() + _lunge_dir * 0.8, 1.2)
		if not _lunge_hit and dist < 1.9 * _rm:
			_lunge_hit = true
			_melee(target, CREATURE_DAMAGE)
		return _lunge_dir * 11.0
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			_lunge_t = 0.38
			_lunge_hit = false
			velocity.y = 4.0
			rig.snap()
			Sound.play("sfx_creature_bite", center())
		return Vector3.ZERO
	if dist < 5.0 * _rm and attack_cd <= 0.0:
		_windup = 0.45
		_lunge_dir = flat.normalized()
		attack_cd = 2.2
		Sound.play("sfx_creature_growl", center(), -2.0, 0.12, 150)
		rig.flash(Palette.AMBER, 0.45)
		return Vector3.ZERO
	return dir * 6.5 * aggression if dist > 1.7 else Vector3.ZERO


func _guardian_ai(_delta: float, target: Node3D, aim: Vector3, flat: Vector3, aggression: float) -> Vector3:
	var off := global_position - home
	off.y = 0
	var desired := flat.normalized() * 1.8 * aggression
	if flat.length() < 3.0:
		desired = Vector3.ZERO
	if off.length() > 10.0:
		desired = -off.normalized() * 3.0
	if attack_cd <= 0.0:
		if _feral():
			_slam(target.global_position)
			attack_cd = 3.2
		else:
			for i in 5:
				var spread := (float(i) - 2.0) * 1.2
				_fire(aim + flat.normalized().cross(Vector3.UP) * spread, 10.0, 11.0)
			attack_cd = 3.6
	return desired


func _update_look() -> void:
	if _eye:
		# amber = in its reality, dim green = out of its reality (passive), red = enraged by 60+ instability
		var c: Color = Palette.FOREST.lightened(0.25) if not in_own_reality() else Palette.AMBER
		if in_own_reality() and InstabilityManager.is_high():
			c = Color(1.0, 0.18, 0.12)
		if training:
			c = Palette.CYAN
		if _flash > 0.0:
			c = Color.WHITE
		(_eye.material_override as StandardMaterial3D).albedo_color = c
		(_eye.material_override as StandardMaterial3D).emission = c
		if readable_nova_shots:
			var winding_up := _shot_windup > 0.0
			_eye.scale = Vector3.ONE * (1.5 if winding_up else 1.0)
			(_eye.material_override as StandardMaterial3D).emission_energy_multiplier = 8.0 if winding_up else 3.0
	if _shield_mesh:
		_shield_mesh.visible = shield
	if _bar:
		_bar.armour = armoured()
		_bar._last = -1.0 if _bar.armour != _bar.get_meta("arm", false) else _bar._last
		_bar.set_meta("arm", _bar.armour)
		_bar.set_value(hp / max_hp)


func _hit_structures(at: Vector3, r: float) -> void:
	## an enemy attack landing on an unstable (damaged) structure adds +5 instability (rate-limited per structure)
	for n in get_tree().get_nodes_in_group("structure"):
		var st := n as Structure
		if st and st.is_present() and st.is_unstable() and st.distance_to_point(at) < r:
			InstabilityManager.enemy_hit_structure(st)


func _melee(target: Node3D, dmg: float) -> void:
	if target is Player:
		(target as Player).take_damage(dmg, self)
	FX.sphere(get_parent(), center().lerp(target.global_position + Vector3(0, 1, 0), 0.6), 0.6, Palette.FOREST, 0.15)


func _fire(at: Vector3, dmg: float, speed: float) -> void:
	var p := Projectile.new()
	p.damage = dmg
	p.shooter = self
	get_parent().add_child(p)
	var from := center()
	p.global_position = from + (at - from).normalized() * (radius + 0.3)
	p.velocity = (at - p.global_position).normalized() * speed
	Sound.play("sfx_enemy_shot", from, -3.0, 0.1, 20)


func _slam(at: Vector3) -> void:
	var ring := Palette.cyl(3.0, 0.05, Palette.AMBER, 2.5, 24, 0.5)
	get_parent().add_child(ring)
	ring.global_position = at + Vector3(0, 0.05, 0)
	_slam_cancel = false
	if rig:
		rig.slam()
	await get_tree().create_timer(1.0, false).timeout
	if not is_instance_valid(ring):
		return
	ring.queue_free()
	if not alive or _slam_cancel:
		return
	Sound.play("sfx_slam", at, 2.0)
	FX.sphere(get_parent(), at, 3.0, Palette.AMBER, 0.3)
	_hit_structures(at, 3.0)
	var p := get_tree().get_first_node_in_group("player") as Player
	if p and p.global_position.distance_to(at) < 3.0:
		p.take_damage(25.0, self)


func knockback(v: Vector3) -> void:
	if kind == Kind.DRONE or kind == Kind.CREATURE:
		_knock = v
	elif kind == Kind.ELITE:
		_knock = v * 0.4


func interrupt_attack() -> void:
	## Fracture Burst interrupts: resets the attack wind-up and cancels a pending slam / lunge.
	attack_cd = maxf(attack_cd, 1.5)
	_shot_windup = 0.0
	_slam_cancel = true
	_windup = 0.0
	_burst_left = 0


func stun(t: float) -> void:
	stun_left = maxf(stun_left, t)
	_shot_windup = 0.0


func take_damage(amount: float, piercing := false, _source: Node = null, p_stun := 0.0) -> void:
	if not alive:
		return
	if shield:
		var p := get_tree().get_first_node_in_group("player") as Player
		if p:
			p.toast("The guardian is shielded. Activate a convergence node to break it.")
		FX.sphere(get_parent(), center(), 2.6, Palette.CYAN, 0.15)
		FX.number(get_parent(), center() + Vector3(0, 1.0, 0), 0, Palette.CYAN)
		Sound.play("sfx_hit_armoured", center(), -2.0)
		return
	var weak := false
	if not piercing and stun_left <= 0.0 and armoured():
		amount *= 0.5 if kind == Kind.ELITE else 0.6
	elif kind == Kind.CREATURE and not _feral():
		amount *= 1.25
		weak = true
	elif (kind == Kind.DRONE or kind == Kind.ELITE) and _feral():
		weak = true
	hp -= amount
	_flash = 0.12
	if rig:
		rig.flash(Color.WHITE, 0.12)
	var col := Color(1, 0.9, 0.4) if weak else (Color(0.75, 0.8, 0.85) if armoured() and not piercing else Color(1, 1, 1))
	FX.number(get_parent(), center() + Vector3(0, 0.6, 0), amount, col, piercing)
	Sound.play("sfx_hit_armoured" if armoured() and not piercing else "sfx_hit", center(), -1.0, 0.1, 25)
	_alert()
	if p_stun > 0.0:
		stun(p_stun)
	var pl := get_tree().get_first_node_in_group("player") as Player
	if pl:
		pl.on_hit_enemy(self, armoured() and not piercing)
	if not _seen_damage and pl and armoured() and not piercing:
		_seen_damage = true
	if hp <= 0.0:
		_die()


func reset_to_spawn() -> void:
	## player respawned at a checkpoint: surviving enemies regroup at full health
	if not alive:
		return
	hp = max_hp
	global_position = spawn_pos
	velocity = Vector3.ZERO
	state = State.IDLE
	stun_left = 0.0
	_windup = 0.0
	_shot_windup = 0.0
	_shot_recovery = 0.0
	_lunge_t = 0.0
	if _bar:
		_bar.visible = false


func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("enemy")
	var drop_at := global_position - Vector3(0, hover * 0.6, 0)
	if drop_energy > 0.0:
		var pk := Pickup.make_energy(drop_energy)
		get_parent().add_child(pk)
		pk.global_position = drop_at
	var pl := get_tree().get_first_node_in_group("player") as Player
	if kind != Kind.GUARDIAN and pl and (randf() < 0.3 or pl.health < 40.0 or kind == Kind.ELITE):
		var hk := Pickup.make_health(25.0)
		get_parent().add_child(hk)
		hk.global_position = drop_at + Vector3(0.8, 0, 0.4)
	died.emit(self)
	Sound.play("sfx_creature_death" if kind == Kind.CREATURE else ("sfx_explosion" if kind == Kind.GUARDIAN else "sfx_drone_death"),
		center(), 0.0, 0.1, 0)
	FX.sphere(get_parent(), center(), radius * 3.0, Palette.AMBER, 0.35)
	if _bar:
		_bar.visible = false
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.3)
	tw.tween_callback(queue_free)
