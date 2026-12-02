class_name BlasterBolt
extends Node3D
## A player blaster bolt. Moves fast, so each frame it sweeps the segment it travelled: enemies are hit by
## distance to that segment, walls by a ray.

var velocity := Vector3.ZERO
var damage := 11.0
var shooter: Player
var _left := 70.0
var _mesh: MeshInstance3D


func launch(from: Vector3, vel: Vector3, max_range: float) -> void:
	global_position = from
	velocity = vel
	_left = max_range
	_mesh = Palette.box(Vector3(0.09, 0.09, 0.7), Palette.CYAN, 6.0)
	add_child(_mesh)
	look_at(from + vel, Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT)


func _physics_process(delta: float) -> void:
	var a := global_position
	var step := velocity * delta
	var b := a + step
	# enemies first (they're what we want to hit)
	var best: EnemyAI = null
	var best_t := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		var en := e as EnemyAI
		if en == null or not en.alive:
			continue
		var c := en.center()
		var closest := Geometry3D.get_closest_point_to_segment(c, a, b)
		if closest.distance_to(c) < en.radius + 0.3:
			var t := a.distance_to(closest)
			if t < best_t:
				best_t = t
				best = en
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	if shooter and is_instance_valid(shooter):
		q.exclude = [shooter.get_rid()]
	var wall := get_world_3d().direct_space_state.intersect_ray(q)
	if wall and a.distance_to(wall.position) < best_t:
		_impact(wall.position, false)
		return
	if best:
		best.take_damage(damage, false, shooter, 0.0)
		best.knockback(velocity.normalized() * 1.5)
		if shooter and is_instance_valid(shooter):
			shooter.fracture.add(2.0)
		_impact(a.lerp(b, best_t / maxf(0.001, step.length())), true)
		return
	global_position = b
	_left -= step.length()
	if _left <= 0.0:
		queue_free()


func _impact(at: Vector3, enemy: bool) -> void:
	FX.sphere(get_parent(), at, 0.45 if enemy else 0.3, Palette.CYAN, 0.12)
	if not enemy:
		Sound.play("sfx_blaster_hit", at, -8.0)
	queue_free()
