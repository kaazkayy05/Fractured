class_name Blaster
extends Node
## Blaster.gd — the Rift Blaster sidearm. [2] (or mouse wheel / Tab) switches from the baton; hold [LMB] to fire
## at the crosshair. Every shot builds HEAT; stop firing and it vents. Max heat = overheat: the blaster locks
## until it has fully cooled. Bolts do less damage than a full baton combo, and only half-charge Fracture
## Energy, so melee is still worth it up close (and armour rules are the same as for the baton).

const DAMAGE := 11.0
const FIRE_DELAY := 0.17
const HEAT_PER_SHOT := 11.0
const COOL_RATE := 40.0
const COOL_DELAY := 0.35
const RANGE := 70.0
const BOLT_SPEED := 75.0
const ASSIST := 0.085           # aim assist cone (radians) around the crosshair

var heat := 0.0
var overheated := false
var since_shot := 99.0
var _cd := 0.0
var _warned := false
var player: Player


func _ready() -> void:
	player = get_parent() as Player


func _process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	since_shot += delta
	if overheated:
		heat = maxf(0.0, heat - COOL_RATE * 0.75 * delta)
		if heat <= 0.0:
			overheated = false
			Sound.play("sfx_blaster_ready")
	elif since_shot > COOL_DELAY:
		heat = maxf(0.0, heat - COOL_RATE * delta)


func heat_ratio() -> float:
	return heat / 100.0


func can_fire() -> bool:
	return _cd <= 0.0 and not overheated and not player.defense.guarding


func fire() -> bool:
	if not can_fire():
		return false
	_cd = FIRE_DELAY
	since_shot = 0.0
	var muzzle := player.muzzle_position()
	var target := aim_point()
	var dir := (target - muzzle).normalized()
	player.face(Vector3(dir.x, 0, dir.z))
	var bolt := BlasterBolt.new()
	bolt.shooter = player
	bolt.damage = DAMAGE
	player.get_parent().add_child(bolt)
	bolt.launch(muzzle, dir * BOLT_SPEED, RANGE)
	FX.sphere(player.get_parent(), muzzle, 0.22, Palette.CYAN, 0.06)
	Sound.play("sfx_blaster_shot", null, -4.0, 0.08, 0)
	player.rig.recoil()
	heat += HEAT_PER_SHOT
	if heat >= 100.0:
		heat = 100.0
		overheated = true
		Sound.play("sfx_blaster_overheat")
		if not _warned:
			_warned = true
			player.toast("OVERHEATED! The blaster vents until it's cool. Use the baton [1] meanwhile, or tap-fire to avoid it.", 4.0)
	return true


func aim_point() -> Vector3:
	## where the crosshair points: the nearest enemy inside a small cone, else whatever the camera ray hits
	var cam := player.camera
	var vp := player.get_viewport()
	var centre := vp.get_visible_rect().size * 0.5
	var from := cam.project_ray_origin(centre)
	var ray := cam.project_ray_normal(centre)
	var best: EnemyAI = null
	var best_a := ASSIST
	for e in player.get_tree().get_nodes_in_group("enemy"):
		var en := e as EnemyAI
		if en == null or not en.alive:
			continue
		var to := en.center() - from
		if to.length() > RANGE:
			continue
		var a := ray.angle_to(to)
		if a < best_a:
			best_a = a
			best = en
	if best:
		return best.center()
	var q := PhysicsRayQueryParameters3D.create(from, from + ray * RANGE, 1)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		var p: Vector3 = hit.position
		# don't aim at something between the camera and the player
		if p.distance_to(from) > cam.global_position.distance_to(player.global_position) + 0.5:
			return p
	return from + ray * RANGE
