class_name ModelRig
extends Node3D
## Wraps one of the jointed character / enemy glbs from art/scripts/build_characters.py and animates it
## procedurally by rotating parts at their joints (no skinning). The glbs face +Z, so the model is turned 180°
## to face Godot's -Z forward.
##   walk(amount)            0 = idle, 1 = full stride (legs + arms swing)
##   swing(step)             melee strike with the right arm (combo step 0..2)
##   guard(on)               raise both forearms
##   slam()                  guardian: both arms overhead -> smash
##   snap()                  creature: jaw bite
##   flash(color, time)      damage / hit flash on every mesh

const PATHS := {
	"player": "res://export/Fractured_C1_Player.glb",
	"voss": "res://export/Fractured_C2_Voss.glb",
	"mira": "res://export/Fractured_C3_Mira.glb",
	"drone": "res://export/Fractured_E1_Drone.glb",
	"creature": "res://export/Fractured_E2_Creature.glb",
	"guardian": "res://export/Fractured_E3_Guardian.glb",
}

var kind := ""
var parts := {}
var rest := {}
var _phase := 0.0
var _walk := 0.0
var _swing_t := 0.0
var _swing_step := 0
var _guard := 0.0
var _guard_target := 0.0
var _aim := 0.0
var _aim_target := 0.0
var _recoil_t := 0.0
var _slam_t := 0.0
var _snap_t := 0.0
var _flash_mat: StandardMaterial3D
var _flash_t := 0.0
var _flash_len := 0.15
var _meshes: Array = []
var _t := 0.0


static func create(p_kind: String) -> ModelRig:
	var r := ModelRig.new()
	r.kind = p_kind
	return r


func _ready() -> void:
	var path: String = PATHS.get(kind, "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.rotation.y = PI
	add_child(inst)
	var re := RegEx.create_from_string("[._]\\d{3}$")       # Blender dedupe suffixes (Hips.001 -> Hips_001)
	for n in inst.find_children("*", "Node3D", true, false):
		var key := re.sub(String(n.name), "")
		if not parts.has(key):
			parts[key] = n
			rest[key] = (n as Node3D).rotation
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(m)
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1, 1, 1, 0)
	_phase = randf() * TAU


func has_model() -> bool:
	return not parts.is_empty()


func walk(amount: float) -> void:
	_walk = clampf(amount, 0.0, 1.5)


func swing(step := 0) -> void:
	_swing_t = 0.28
	_swing_step = step


func guard(on: bool) -> void:
	_guard_target = 1.0 if on else 0.0


func aim(on: bool) -> void:
	_aim_target = 1.0 if on else 0.0


func recoil() -> void:
	_recoil_t = 0.09


func set_part_visible(part: String, on: bool) -> void:
	var n: Node3D = parts.get(part)
	if n:
		n.visible = on


func part_point(part: String, local: Vector3) -> Vector3:
	## a point in a part's local frame, in world space (Vector3.INF if the part doesn't exist)
	var n: Node3D = parts.get(part)
	if n == null or not n.is_inside_tree():
		return Vector3.INF
	return n.global_transform * local


func slam() -> void:
	_slam_t = 1.3


func snap() -> void:
	_snap_t = 0.35


func flash(c := Color(1, 1, 1), time := 0.15) -> void:
	if _flash_mat == null:
		return
	_flash_len = time
	_flash_t = time
	_flash_mat.albedo_color = Color(c.r, c.g, c.b, 0.75)
	for m in _meshes:
		(m as MeshInstance3D).material_overlay = _flash_mat


func _rot(part: String, x := 0.0, y := 0.0, z := 0.0) -> void:
	var n: Node3D = parts.get(part)
	if n:
		var r: Vector3 = rest[part]
		n.rotation = r + Vector3(x, y, z)


func _process(delta: float) -> void:
	if parts.is_empty():
		return
	_t += delta
	_phase += delta * (2.0 + 7.0 * _walk)
	_swing_t = maxf(0.0, _swing_t - delta)
	_slam_t = maxf(0.0, _slam_t - delta)
	_snap_t = maxf(0.0, _snap_t - delta)
	_guard = move_toward(_guard, _guard_target, delta * 8.0)
	_aim = move_toward(_aim, _aim_target, delta * 9.0)
	_recoil_t = maxf(0.0, _recoil_t - delta)
	if _flash_t > 0.0:
		_flash_t -= delta
		_flash_mat.albedo_color.a = 0.75 * clampf(_flash_t / _flash_len, 0.0, 1.0)
		if _flash_t <= 0.0:
			for m in _meshes:
				(m as MeshInstance3D).material_overlay = null
	match kind:
		"player", "voss", "mira":
			_humanoid()
		"drone":
			_drone()
		"creature":
			_creature()
		"guardian":
			_guardian()


func _humanoid() -> void:
	var s := sin(_phase)
	var a := 0.6 * _walk
	var breathe := sin(_t * 1.6) * 0.03
	_rot("LegU_L", s * a)
	_rot("LegU_R", -s * a)
	_rot("LegL_L", maxf(0.0, -s) * a * 1.2)
	_rot("LegL_R", maxf(0.0, s) * a * 1.2)
	var arm_l := -s * a * 0.8 + breathe
	var arm_r := s * a * 0.8 - breathe
	var fore_l := -0.15 - _guard * 1.4
	var fore_r := -0.15 - _guard * 1.4
	if kind == "voss":
		fore_l = -0.9                              # holds the tablet up
	if _swing_t > 0.0:
		var k := 1.0 - _swing_t / 0.28              # 0 -> 1 over the strike
		var wind := sin(k * PI)
		match _swing_step:
			0:
				arm_r = -1.6 * wind
				_rot("Torso", 0, 0.5 * wind, 0)
			1:
				arm_r = -1.2 * wind
				_rot("Torso", 0, -0.6 * wind, 0)
			_:
				arm_r = -2.6 * wind
				_rot("Torso", 0.25 * wind, 0, 0)
		fore_r = -0.3
	elif _guard > 0.0:
		arm_l = -0.9 * _guard
		arm_r = -0.9 * _guard
		_rot("Torso", 0, 0, 0)
	else:
		_rot("Torso", 0, sin(_phase) * 0.06 * _walk, 0)
	if _aim > 0.0 and _swing_t <= 0.0:
		# blaster raised to shoulder height, a kick on every shot
		var kick := (_recoil_t / 0.09) * 0.25
		arm_r = lerpf(arm_r, -1.5 - kick, _aim)
		fore_r = lerpf(fore_r, 0.05 + kick * 0.5, _aim)
	_rot("ArmU_L", arm_l, 0, -0.08 - _guard * 0.3)
	_rot("ArmU_R", arm_r, 0, 0.08 + _guard * 0.3)
	_rot("ArmL_L", fore_l)
	_rot("ArmL_R", fore_r)
	_rot("Head", 0, sin(_t * 0.7) * 0.08 * (1.0 - _walk), 0)
	position.y = absf(sin(_phase)) * 0.04 * _walk


func _drone() -> void:
	var tilt := _walk * 0.25
	_rot("Body", tilt, 0, sin(_t * 1.3) * 0.05)
	for i in 3:
		_rot("Thruster_%d" % (i + 1), sin(_t * 6.0 + i * 2.0) * 0.15)
	_rot("Emitter", 0, _t * 3.0, 0)
	_rot("Optic", 0, sin(_t * 0.8) * 0.4, 0)
	position.y = sin(_t * 2.2) * 0.08


func _creature() -> void:
	var s := sin(_phase)
	var a := 0.55 * _walk
	_rot("LegF_L", s * a)
	_rot("LegB_R", s * a)
	_rot("LegF_R", -s * a)
	_rot("LegB_L", -s * a)
	_rot("PawF_L", maxf(0.0, -s) * a)
	_rot("PawF_R", maxf(0.0, s) * a)
	_rot("PawB_L", maxf(0.0, s) * a)
	_rot("PawB_R", maxf(0.0, -s) * a)
	var bite := sin((1.0 - _snap_t / 0.35) * PI) if _snap_t > 0.0 else 0.0
	_rot("Jaw", -0.6 * bite - 0.05 - sin(_t * 2.0) * 0.04)
	_rot("Head", 0.3 * bite - 0.1 * _walk, 0, 0)
	for i in 3:
		_rot("Tail_%d" % (i + 1), 0.1, sin(_phase * 0.5 + i * 0.7) * 0.25, 0)
	position.y = absf(s) * 0.05 * _walk


func _guardian() -> void:
	var s := sin(_phase * 0.6)
	var a := 0.35 * _walk
	_rot("LegU_L", s * a)
	_rot("LegU_R", -s * a)
	_rot("LegL_L", maxf(0.0, -s) * a)
	_rot("LegL_R", maxf(0.0, s) * a)
	var arm := -s * a * 0.6
	if _slam_t > 0.0:
		var k := 1.0 - _slam_t / 1.3
		arm = -2.8 * (k / 0.75) if k < 0.75 else lerpf(-2.8, 0.4, (k - 0.75) / 0.25)
		_rot("ArmU_L", arm)
		_rot("ArmU_R", arm)
	else:
		_rot("ArmU_L", arm)
		_rot("ArmU_R", -arm)
	_rot("Core", 0, 0, _t * 1.5)
	_rot("Head", 0, sin(_t * 0.5) * 0.2, 0)
