class_name Projectile
extends Area3D
## Drone / guardian energy bolt. A guarding player blocks it (DefensiveCounter.block_projectile);
## a perfectly timed guard reflects it back at the shooter.

var velocity := Vector3.ZERO
var damage := 8.0
var shooter: Node = null
var life := 3.5
var reflected := false
var _mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.18
	cs.shape = sp
	add_child(cs)
	_mesh = Palette.box(Vector3(0.18, 0.18, 0.5), Palette.AMBER, 4.0)
	add_child(_mesh)
	body_entered.connect(_on_body)


func _physics_process(delta: float) -> void:
	global_position += velocity * delta
	if velocity.length() > 0.1:
		look_at(global_position + velocity, Vector3.UP)
	life -= delta
	if life <= 0.0:
		queue_free()


func reflect(by: Node3D) -> void:
	## send the bolt back at the enemy that fired it, now hurting enemies instead of the player
	var target := shooter as EnemyAI
	reflected = true
	shooter = by
	damage *= 1.5
	life = 3.0
	collision_mask = 1 | 4
	var speed := maxf(velocity.length(), 14.0) * 1.3
	velocity = ((target.center() if target else global_position - velocity) - global_position).normalized() * speed
	var m := _mesh.material_override as StandardMaterial3D
	m.albedo_color = Palette.CYAN
	m.emission = Palette.CYAN


func _on_body(body: Node) -> void:
	if reflected:
		if body is EnemyAI:
			(body as EnemyAI).take_damage(damage, false, shooter, 0.6)
		elif body is Player:
			return
		queue_free()
		return
	if body is EnemyAI:
		return
	if body is Structure and (body as Structure).is_unstable():
		InstabilityManager.enemy_hit_structure(body)      # Zion: enemy fire on unstable structures +5
	if body is Player:
		var pl := body as Player
		if pl.defense and pl.defense.block_projectile(self):
			return
		pl.take_damage(damage, shooter if is_instance_valid(shooter) else null)
	queue_free()
