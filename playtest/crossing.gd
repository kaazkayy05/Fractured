extends Node3D

const FILES: Array[String] = ["res://worlds/nova.glb", "res://worlds/veyra.glb"]
const NAMES: Array[String] = ["NOVA", "VEYRA"]
const TITLES: Array[String] = ["Inspect the station crystal", "Trace the signal east", "Find the source of the signal", "Recover the echo in Veyra", "Return to the fracture in Nova"]
const STORY_BEATS: Array[String] = [
	"A crystal at the station is answering a voice from another reality. Inspect it to trace the signal.",
	"The crystal's signal points east. Stay in Nova and follow it to the east entrance.",
	"The trail leads to an open fracture at the end of the avenue. Inspect the seam to locate the voice.",
	"The echo is on the far side. Shift to Veyra and recover it on the promenade.",
	"You have the echo, but the breach remains open. Return to the fracture in Nova."
]
const STORY_COMPLETIONS: Array[String] = [
	"The crystal repeats a voice from Veyra. Its signal points east.",
	"The signal ends at an open fracture on the avenue.",
	"The voice is an echo trapped in Veyra. Cross over and recover it.",
	"You have the echo. Return to Nova; the fracture is still open.",
	"The echo settles into the crystal. The crossing falls quiet for now."
]
const POINTS: Array[Vector3] = [Vector3(-161.28, 6, 229.42), Vector3(-135.5, 6, 251.42), Vector3(-104, 4.5, 251.42), Vector3(-78, 6, 352), Vector3(-104, 4.5, 251.42)]
const REQUIRED_REALITIES: Array[int] = [0, 0, 0, 1, 0]
const TRAINING_TARGETS: Array[Vector3] = [Vector3(-135.5, 6, 255.5), Vector3(-78, 6, 356)]
const ECHO_REPLAY_SECONDS := 8.0
const ECHO_LIFETIME_SECONDS := 8.0
const ECHO_COOLDOWN_SECONDS := 10.0
const RECALL_HISTORY_SECONDS := 4.0
const RECALL_ECHO_LIFETIME_SECONDS := 4.0
const RECALL_ENERGY_COST := 25.0
const RECALL_COOLDOWN_SECONDS := 12.0

var worlds: Array[Node3D] = []
var bodies: Array[StaticBody3D] = []
var player := CharacterBody3D.new()
var player_collision: CollisionShape3D
var camera := Camera3D.new()
var beacon := MeshInstance3D.new()
var hud := Label.new()
var marker := Label3D.new()
var objective_panel := PanelContainer.new()
var objective_step_label := Label.new()
var objective_title_label := Label.new()
var objective_distance_label := Label.new()
var objective_hint_label := Label.new()
var movement_label := Label.new()
var story_panel := PanelContainer.new()
var story_label := Label.new()
var story_timer: float = 0.0
var timeline: int = 0
var stage: int = 0
var elapsed: float = 0.0
var checkpoints: Array[Vector3] = [Vector3(-157.28, 6.1, 257.42), Vector3(-157.28, 6.1, 257.42)]
var fracture_energy: float = 0.0
var instability: float = 0.0
var shift_cooldown: float = 0.0
var burst_cooldown: float = 0.0
var quiet_time: float = 0.0
var decay_timer: float = 0.0
var shift_in_progress: bool = false
var target_health: Dictionary = {}
var target_reset_timers: Dictionary = {}
var feedback: String = ""
var feedback_timer: float = 0.0
var movement_time := 0.0
var movement_times: Array[float] = []
var movement_positions: Array[Vector3] = []
var echo: Node3D
var echo_reality := 0
var echo_cooldown := 0.0
var echo_remaining := 0.0
var echo_replay_elapsed := 0.0
var echo_path_start := 0.0
var echo_times: Array[float] = []
var echo_positions: Array[Vector3] = []
var echo_segment := 0
var recall_requested := false
var recall_cooldown := 0.0
var recall_anchor: MeshInstance3D
var echo_bar: ProgressBar
var recall_bar: ProgressBar

func _ready() -> void:
	for path: String in FILES:
		var city := (load(path) as PackedScene).instantiate() as Node3D
		add_child(city)
		worlds.append(city)
		var body := StaticBody3D.new()
		city.add_child(body)
		var meshes: Array[Node] = city.find_children("WalkGeometry*", "MeshInstance3D", true, false)
		assert(meshes.size() == 1, "Missing city collision mesh")
		var geometry := meshes[0] as MeshInstance3D
		var collider := CollisionShape3D.new()
		collider.shape = geometry.mesh.create_trimesh_shape()
		body.add_child(collider)
		collider.global_transform = geometry.global_transform
		geometry.visible = false
		bodies.append(body)
	_build_environment()
	_build_player()
	_build_training_targets()
	_build_hud()
	add_promenade_link()
	switch_world(0)
	_reset_movement_history()
	update_target()
	_show_story(STORY_BEATS[0], 8.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e5f1ff")
	environment.ambient_light_energy = 0.85
	var ambience := WorldEnvironment.new()
	ambience.environment = environment
	add_child(ambience)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54, -32, 0)
	sun.light_energy = 1.0
	add_child(sun)

func _build_player() -> void:
	add_child(player)
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.4
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.9
	player.add_child(shape)
	player_collision = shape
	player.floor_snap_length = 0.35
	player.position = checkpoints[0]
	player.add_child(camera)
	camera.position.y = 1.68
	camera.far = 3800.0

func _build_training_targets() -> void:
	for index: int in range(TRAINING_TARGETS.size()):
		var reality_id: int = 0 if index == 0 else 1
		var target := StaticBody3D.new()
		target.name = "FracturePracticeTarget_%s" % NAMES[reality_id]
		target.position = TRAINING_TARGETS[index]
		target.add_to_group("fracture_targets")
		target.set_meta("reality_id", reality_id)
		target.set_meta("health", 50.0)
		var mesh := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.55
		cylinder.bottom_radius = 0.7
		cylinder.height = 1.8
		mesh.mesh = cylinder
		mesh.position.y = 0.9
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#00e5ff") if reality_id == 0 else Color("#2e5a3c")
		material.emission_enabled = true
		material.emission = material.albedo_color * 0.2
		mesh.material_override = material
		target.add_child(mesh)
		var collision := CollisionShape3D.new()
		var target_shape := CylinderShape3D.new()
		target_shape.radius = 0.65
		target_shape.height = 1.8
		collision.shape = target_shape
		collision.position.y = 0.9
		target.add_child(collision)
		add_child(target)
		target_health[target.get_instance_id()] = 50.0

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	objective_panel.anchor_left = 0.5
	objective_panel.anchor_right = 0.5
	objective_panel.offset_left = -330
	objective_panel.offset_right = 330
	objective_panel.offset_top = 16
	objective_panel.offset_bottom = 142
	objective_panel.custom_minimum_size = Vector2(660, 126)
	_style_panel(objective_panel, Color("#53dfff"))
	canvas.add_child(objective_panel)
	var objective_stack := VBoxContainer.new()
	objective_stack.add_theme_constant_override("separation", 3)
	objective_panel.add_child(objective_stack)
	objective_step_label.add_theme_font_size_override("font_size", 13)
	objective_step_label.add_theme_color_override("font_color", Color("#9fd9e6"))
	objective_title_label.add_theme_font_size_override("font_size", 21)
	objective_title_label.add_theme_color_override("font_color", Color.WHITE)
	objective_distance_label.add_theme_font_size_override("font_size", 18)
	objective_hint_label.add_theme_font_size_override("font_size", 15)
	objective_stack.add_child(objective_step_label)
	objective_stack.add_child(objective_title_label)
	objective_stack.add_child(objective_distance_label)
	objective_stack.add_child(objective_hint_label)

	story_panel.anchor_left = 0.5
	story_panel.anchor_right = 0.5
	story_panel.anchor_top = 0.30
	story_panel.anchor_bottom = 0.30
	story_panel.offset_left = -285
	story_panel.offset_right = 285
	story_panel.offset_top = -58
	story_panel.offset_bottom = 58
	story_panel.custom_minimum_size = Vector2(570, 116)
	story_panel.visible = false
	_style_panel(story_panel, Color("#f1c76b"))
	canvas.add_child(story_panel)
	story_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	story_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_label.add_theme_font_size_override("font_size", 18)
	story_label.add_theme_color_override("font_color", Color("#fff3d6"))
	story_panel.add_child(story_label)

	var movement_panel := PanelContainer.new()
	movement_panel.anchor_top = 1.0
	movement_panel.anchor_bottom = 1.0
	movement_panel.offset_left = 16
	movement_panel.offset_right = 284
	movement_panel.offset_top = -128
	movement_panel.offset_bottom = -16
	movement_panel.custom_minimum_size = Vector2(268, 112)
	_style_panel(movement_panel, Color("#7395c7"))
	canvas.add_child(movement_panel)
	movement_label.text = "MOVEMENT\nWASD  Move     Mouse  Look\nShift  Sprint     Space  Jump\nR  Return to checkpoint"
	movement_label.add_theme_font_size_override("font_size", 14)
	movement_label.add_theme_color_override("font_color", Color("#e4ecff"))
	movement_panel.add_child(movement_label)

	var status_panel := PanelContainer.new()
	status_panel.anchor_left = 1.0
	status_panel.anchor_right = 1.0
	status_panel.anchor_top = 1.0
	status_panel.anchor_bottom = 1.0
	status_panel.offset_left = -330
	status_panel.offset_right = -16
	status_panel.offset_top = -128
	status_panel.offset_bottom = -16
	status_panel.custom_minimum_size = Vector2(314, 112)
	_style_panel(status_panel, Color("#70cdb0"))
	canvas.add_child(status_panel)
	hud.add_theme_font_size_override("font_size", 14)
	hud.add_theme_color_override("font_color", Color("#e3fff6"))
	status_panel.add_child(hud)
	_build_ability_bars(canvas)
	var orb := SphereMesh.new()
	orb.radius = 0.34
	orb.height = 0.68
	beacon.mesh = orb
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#75fff0")
	beacon.material_override = glow
	add_child(beacon)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.fixed_size = true
	marker.pixel_size = 0.00055
	marker.font_size = 23
	marker.outline_size = 6
	add_child(marker)

func _style_panel(panel: PanelContainer, accent: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.045, 0.075, 0.92)
	style.border_color = accent
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16.0
	style.content_margin_top = 10.0
	style.content_margin_right = 16.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)

func _build_ability_bars(canvas: CanvasLayer) -> void:
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 4)
	canvas.add_child(rows)
	rows.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	rows.offset_left = -254.0
	rows.offset_top = -60.0
	rows.offset_right = -16.0
	rows.offset_bottom = -16.0
	echo_bar = _add_ability_bar(rows, "C Â· Echo Projection", Color("#DCE6EE"))
	recall_bar = _add_ability_bar(rows, "V Â· Rift Recall", Color("#00E5FF"))

func _add_ability_bar(rows: VBoxContainer, caption: String, color: Color) -> ProgressBar:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	rows.add_child(row)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(100, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.step = 0.0
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#23323A")
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)

	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_constant_override("outline_size", 4)
	row.add_child(label)
	return bar

func switch_world(index: int) -> void:
	timeline = index
	for i: int in range(worlds.size()):
		worlds[i].visible = i == index
		bodies[i].collision_layer = 1 if i == index else 0
		bodies[i].collision_mask = 1 if i == index else 0
	for item: Node in get_tree().get_nodes_in_group("fracture_targets"):
		var target := item as CollisionObject3D
		var active: bool = int(target.get_meta("reality_id")) == index
		target.visible = active
		target.collision_layer = 1 if active else 0
		target.collision_mask = 1 if active else 0

func reality_shift() -> void:
	if shift_cooldown > 0.0 or shift_in_progress:
		_show_message("Reality Shift recharging: %.1fs" % shift_cooldown)
		return
	shift_in_progress = true
	var old_reality: int = timeline
	var target_reality: int = 1 - timeline
	var high_instability: bool = instability >= 60.0
	switch_world(target_reality)
	await get_tree().physics_frame
	var safe_spot: Vector3 = _find_safe_position(player.position)
	if safe_spot == Vector3.INF:
		switch_world(old_reality)
		shift_in_progress = false
		_show_message("No safe position found in %s." % NAMES[target_reality])
		return
	player.position = safe_spot
	_reset_movement_history()
	shift_in_progress = false
	shift_cooldown = 3.0
	_add_instability(5.0)
	if high_instability:
		fracture_energy = minf(100.0, fracture_energy + 10.0)
	_show_message("Shifted to %s.%s" % [NAMES[timeline], " +10 Fracture Energy at high instability." if high_instability else ""])

func _find_safe_position(origin: Vector3) -> Vector3:
	var offsets: Array[Vector3] = [Vector3.ZERO]
	for ring: int in range(1, 9):
		for direction: int in range(16):
			var angle: float = TAU * float(direction) / 16.0
			offsets.append(Vector3(cos(angle), 0.0, sin(angle)) * float(ring) * 0.75)
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.38
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	for offset: Vector3 in offsets:
		var horizontal_candidate: Vector3 = origin + offset
		var ray := PhysicsRayQueryParameters3D.create(
			horizontal_candidate + Vector3.UP * 8.0,
			horizontal_candidate + Vector3.DOWN * 8.0
		)
		ray.collision_mask = 1
		ray.exclude = [player.get_rid()]
		var floor_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
		if floor_hit.is_empty() or (floor_hit["normal"] as Vector3).y < 0.65:
			continue
		var candidate: Vector3 = horizontal_candidate
		candidate.y = (floor_hit["position"] as Vector3).y
		query.transform = Transform3D(Basis(), candidate + Vector3(0, 0.91, 0))
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return candidate
	return Vector3.INF

func fracture_attack() -> void:
	var from: Vector3 = camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_transform.basis.z * 18.0)
	query.exclude = [player.get_rid()]
	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return
	var target: Object = result.get("collider")
	if _damage_target(target, 20.0):
		fracture_energy = minf(100.0, fracture_energy + 5.0)
		_show_message("Successful hit: +5 Fracture Energy (%d / 100)." % int(fracture_energy))

func fracture_burst() -> void:
	if burst_cooldown > 0.0 or fracture_energy < 40.0:
		_show_message("Fracture Burst requires 40 energy and a ready cooldown.")
		return
	fracture_energy -= 40.0
	burst_cooldown = 5.0
	_add_instability(15.0)
	var affected: int = 0
	for group_name: StringName in [&"fracture_targets", &"enemies", &"unstable_structures"]:
		for candidate: Node in get_tree().get_nodes_in_group(group_name):
			if not candidate is Node3D:
				continue
			var target := candidate as Node3D
			if target.has_meta("reality_id") and int(target.get_meta("reality_id")) != timeline:
				continue
			if target.global_position.distance_to(player.global_position) > 4.0:
				continue
			if _damage_target(candidate, 25.0):
				affected += 1
				if candidate.has_method("interrupt_attack"):
					candidate.call("interrupt_attack")
	_show_message("Fracture Burst hit %d target(s) in 4 m. Instability +15." % affected)

func _damage_target(target: Object, amount: float) -> bool:
	if target == null:
		return false
	if target is Node and target.is_in_group("fracture_targets"):
		var practice_target := target as Node3D
		var id: int = practice_target.get_instance_id()
		var current_health: float = float(target_health.get(id, 0.0))
		if current_health <= 0.0:
			return false
		var remaining: float = maxf(0.0, current_health - amount)
		target_health[id] = remaining
		if remaining <= 0.0:
			target_reset_timers[id] = 2.0
		_set_target_color(practice_target, Color("#a020f0") if amount >= 25.0 else Color("#e67e22"))
		return true
	if target.has_method("take_damage"):
		target.call("take_damage", amount)
		return true
	if target.has_method("apply_damage"):
		target.call("apply_damage", amount)
		return true
	return false

func _set_target_color(target: Node3D, color: Color) -> void:
	var visual := target.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if visual == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color * 0.25
	visual.material_override = material

func _add_instability(amount: float) -> void:
	instability = clampf(instability + amount, 0.0, 100.0)
	quiet_time = 0.0
	decay_timer = 0.0

func update_target() -> void:
	if stage < POINTS.size():
		beacon.show()
		marker.show()
		beacon.position = POINTS[stage] + Vector3.UP * 1.6
		marker.position = beacon.position + Vector3.UP * 1.4
	else:
		marker.hide()
		beacon.hide()

func _try_interact() -> void:
	if stage >= POINTS.size():
		_show_message("The crossing is complete. Press Enter to replay.")
		return
	if timeline != REQUIRED_REALITIES[stage]:
		_show_message("Shift to %s (Q or Shift+Q), then interact with the marker." % NAMES[REQUIRED_REALITIES[stage]])
		return
	if player.position.distance_to(POINTS[stage]) >= 6.0:
		_show_message("Follow the blue marker to the objective before pressing E.")
		return
	var completed_stage: int = stage
	checkpoints[timeline] = player.position + Vector3.UP * 0.2
	stage += 1
	update_target()
	var story_text: String = STORY_COMPLETIONS[completed_stage]
	if stage < POINTS.size():
		story_text += "\n\nNEXT: " + STORY_BEATS[stage]
	_show_story(story_text, 8.0)

func _show_message(text: String, duration: float = 2.5) -> void:
	feedback = text
	feedback_timer = duration

func _show_story(text: String, duration: float = 8.0) -> void:
	story_label.text = text
	story_timer = duration
	story_panel.show()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * 0.002)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.002, -1.48, 1.48)
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if event.button_index == MOUSE_BUTTON_LEFT:
			fracture_attack()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_Q:
				reality_shift()
				if shift_in_progress:
					if recall_requested:
						recall_requested = false
						_show_message("Rift Recall is unavailable during Reality Shift.")
					_show_recall_shift_block()
			KEY_F: fracture_burst()
			KEY_C: _try_spawn_echo()
			KEY_V:
				if shift_in_progress:
					_show_message("Rift Recall is unavailable during Reality Shift.")
					_show_recall_shift_block()
				else:
					recall_requested = true
			KEY_R:
				player.position = checkpoints[timeline]
				player.velocity = Vector3.ZERO
				_reset_movement_history()
			KEY_SPACE:
				if player.is_on_floor(): player.velocity.y = 6.0
			KEY_E:
				_try_interact()
			KEY_ENTER:
				if stage == POINTS.size(): get_tree().reload_current_scene()

func _physics_process(dt: float) -> void:
	if worlds.size() != 2:
		return
	movement_time += dt
	echo_cooldown = maxf(0.0, echo_cooldown - dt)
	recall_cooldown = maxf(0.0, recall_cooldown - dt)
	shift_cooldown = maxf(0.0, shift_cooldown - dt)
	burst_cooldown = maxf(0.0, burst_cooldown - dt)
	feedback_timer = maxf(0.0, feedback_timer - dt)
	story_timer = maxf(0.0, story_timer - dt)
	if story_timer <= 0.0:
		story_panel.hide()
	quiet_time += dt
	if quiet_time >= 10.0 and instability > 0.0:
		decay_timer += dt
		if decay_timer >= 3.0:
			instability = maxf(0.0, instability - 1.0)
			decay_timer = 0.0
	if stage < POINTS.size(): elapsed += dt
	for candidate: Node in get_tree().get_nodes_in_group("fracture_targets"):
		var target := candidate as Node3D
		var id: int = target.get_instance_id()
		if target_reset_timers.has(id):
			target_reset_timers[id] = float(target_reset_timers[id]) - dt
			if float(target_reset_timers[id]) <= 0.0:
				target_health[id] = 50.0
				target_reset_timers.erase(id)
				var color: Color = Color("#00e5ff") if int(target.get_meta("reality_id")) == 0 else Color("#2e5a3c")
				_set_target_color(target, color)
	var local_move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): local_move.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): local_move.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): local_move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): local_move.x += 1.0
	var direction: Vector3 = player.transform.basis * local_move.normalized()
	var speed: float = 7.5 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.7
	player.velocity.x = direction.x * speed
	player.velocity.z = direction.z * speed
	player.velocity.y -= 18.0 * dt
	player.move_and_slide()
	if player.position.y < -10.0:
		player.position = checkpoints[timeline]
		player.velocity = Vector3.ZERO
		_reset_movement_history()
	else:
		_record_movement()
	_update_echo(dt)
	_update_recall()
	_update_hud()

func _reset_movement_history() -> void:
	movement_times.clear()
	movement_positions.clear()
	_record_movement()

func _record_movement() -> void:
	movement_times.append(movement_time)
	movement_positions.append(player.position)
	var cutoff := movement_time - ECHO_REPLAY_SECONDS
	# Keep the sample at or just before the cutoff for interpolation.
	while movement_times.size() > 1 and movement_times[1] <= cutoff:
		movement_times.pop_front()
		movement_positions.pop_front()

func _try_spawn_echo() -> void:
	if echo_cooldown > 0.0:
		_show_message("Your echo isnâ€™t ready yet.")
		return
	if is_instance_valid(echo):
		_show_message("An echo is already active")
		return
	if not _has_history(ECHO_REPLAY_SECONDS):
		_show_message("Echo Projection needs 8 seconds of movement history.")
		return
	var start_time := movement_time - ECHO_REPLAY_SECONDS

	echo_times = movement_times.duplicate()
	echo_positions = movement_positions.duplicate()
	echo_path_start = start_time
	echo_segment = 0
	echo_replay_elapsed = 0.0
	echo_remaining = ECHO_LIFETIME_SECONDS
	echo_reality = timeline

	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#DCE6EE")
	var visual := MeshInstance3D.new()
	visual.mesh = capsule
	visual.material_override = material
	visual.position.y = 0.9

	echo = Node3D.new()
	echo.position = _echo_position_at(start_time)
	echo.add_child(visual)
	recall_anchor = _make_recall_anchor()
	echo.add_child(recall_anchor)
	add_child(echo)
	echo_cooldown = ECHO_COOLDOWN_SECONDS

func _echo_position_at(sample_time: float) -> Vector3:
	while echo_segment + 1 < echo_times.size() - 1 and echo_times[echo_segment + 1] <= sample_time:
		echo_segment += 1
	var next := echo_segment + 1
	var weight := inverse_lerp(echo_times[echo_segment], echo_times[next], sample_time)
	return echo_positions[echo_segment].lerp(echo_positions[next], weight)

func _update_echo(dt: float) -> void:
	if not is_instance_valid(echo):
		return
	echo_remaining = maxf(0.0, echo_remaining - dt)
	if echo_remaining <= 0.0:
		echo.queue_free()
		echo = null
		recall_anchor = null
		return
	echo.visible = echo_reality == timeline
	echo_replay_elapsed = minf(echo_replay_elapsed + dt, ECHO_REPLAY_SECONDS)
	echo.position = _echo_position_at(echo_path_start + echo_replay_elapsed)

func _has_history(seconds: float) -> bool:
	return movement_times.size() >= 2 and movement_times[0] <= movement_time - seconds

func _history_progress(seconds: float) -> float:
	if _has_history(seconds):
		return 1.0
	if movement_times.is_empty():
		return 0.0
	return clampf((movement_time - movement_times[0]) / seconds, 0.0, 0.98)

func _recall_destination_is_clear(destination: Vector3) -> bool:
	var destination_transform := player.transform
	destination_transform.origin = destination
	var collision_transform := global_transform * destination_transform * player_collision.transform
	# Allow ordinary floor contact without shrinking the capsule.
	collision_transform.origin += Vector3.UP * 0.001

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player_collision.shape
	query.transform = collision_transform
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _show_recall_shift_block() -> void:
	if is_instance_valid(recall_anchor):
		recall_anchor.hide()
	_update_ability_bars(is_instance_valid(echo), true)

func _update_recall() -> void:
	var has_echo := is_instance_valid(echo)
	var destination := Vector3.INF
	var blocker := ""
	if shift_in_progress:
		blocker = "Rift Recall is unavailable during Reality Shift."
	elif fracture_energy < RECALL_ENERGY_COST:
		blocker = "Rift Recall needs 25 Fracture Energy."
	elif has_echo and echo_reality != timeline:
		blocker = "Your echo is in the other reality."
	else:
		destination = echo.position if has_echo else _recall_history_position()
		if destination != Vector3.INF and not _recall_destination_is_clear(destination):
			blocker = "Rift Recall destination is blocked."

	if recall_requested:
		recall_requested = false
		if recall_cooldown > 0.0:
			_show_message("Rift Recall recharging: %.1fs" % recall_cooldown)
		elif not blocker.is_empty():
			_show_message(blocker)
		elif destination == Vector3.INF:
			_show_message("Rift Recall needs 4 seconds of movement history.")
		else:
			player.position = destination
			player.velocity = Vector3.ZERO
			_reset_movement_history()
			fracture_energy -= RECALL_ENERGY_COST
			recall_cooldown = RECALL_COOLDOWN_SECONDS
			if has_echo:
				echo_remaining = RECALL_ECHO_LIFETIME_SECONDS
			if fracture_energy < RECALL_ENERGY_COST:
				blocker = "Rift Recall needs 25 Fracture Energy."

	if has_echo:
		recall_anchor.visible = recall_cooldown <= 0.0 and blocker.is_empty()
	_update_ability_bars(has_echo, not blocker.is_empty())

func _recall_history_position() -> Vector3:
	if not _has_history(RECALL_HISTORY_SECONDS):
		return Vector3.INF
	var sample_time := movement_time - RECALL_HISTORY_SECONDS
	for index in range(1, movement_times.size()):
		if movement_times[index] >= sample_time:
			var weight := inverse_lerp(movement_times[index - 1], movement_times[index], sample_time)
			return movement_positions[index - 1].lerp(movement_positions[index], weight)
	return Vector3.INF

func _make_recall_anchor() -> MeshInstance3D:
	var anchor := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.18
	sphere.height = 0.36
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#00E5FF")
	anchor.mesh = sphere
	anchor.material_override = material
	anchor.position.y = 2.1
	anchor.hide()
	return anchor

func _update_ability_bars(has_echo: bool, recall_blocked: bool) -> void:
	var echo_progress := minf(
		1.0 - echo_cooldown / ECHO_COOLDOWN_SECONDS,
		_history_progress(ECHO_REPLAY_SECONDS)
	)
	if has_echo:
		echo_progress = minf(echo_progress, 0.90)
	elif echo_cooldown > 0.0:
		echo_progress = minf(echo_progress, 0.98)
	echo_bar.value = echo_progress * 100.0

	var recall_progress := 1.0 - recall_cooldown / RECALL_COOLDOWN_SECONDS
	if not has_echo:
		recall_progress = minf(recall_progress, _history_progress(RECALL_HISTORY_SECONDS))
	if recall_blocked:
		recall_progress = minf(recall_progress, 0.90)
	elif recall_cooldown > 0.0:
		recall_progress = minf(recall_progress, 0.98)
	recall_bar.value = recall_progress * 100.0
	recall_bar.modulate.a = 0.55 if recall_blocked else 1.0

func _update_hud() -> void:
	var shift_text: String = "ready" if shift_cooldown <= 0.0 else "%.1fs" % shift_cooldown
	var burst_text: String = "ready" if burst_cooldown <= 0.0 else "%.1fs" % burst_cooldown
	if stage < POINTS.size():
		var distance: float = player.position.distance_to(POINTS[stage])
		var required_reality: int = REQUIRED_REALITIES[stage]
		var meters: int = roundi(distance)
		objective_step_label.text = "OBJECTIVE %d / %d     %s" % [stage + 1, POINTS.size(), NAMES[timeline]]
		objective_title_label.text = TITLES[stage]
		marker.text = "%d m  |  %s" % [meters, NAMES[required_reality]]
		marker.modulate = Color("#ffd166") if timeline != required_reality else Color("#61d9ff")
		if timeline != required_reality:
			objective_distance_label.text = "SHIFT TO %s  |  %d m TO MARKER" % [NAMES[required_reality], meters]
			objective_distance_label.add_theme_color_override("font_color", Color("#ffd166"))
			objective_hint_label.text = "Press Q or Shift+Q to enter the marked reality."
		elif distance < 6.0:
			objective_distance_label.text = "OBJECTIVE REACHED  |  PRESS E"
			objective_distance_label.add_theme_color_override("font_color", Color("#82e6a8"))
			objective_hint_label.text = "Interact with the marker to continue."
		else:
			objective_distance_label.text = "%d m TO MARKER  |  %s" % [meters, NAMES[required_reality]]
			objective_distance_label.add_theme_color_override("font_color", Color("#61d9ff"))
			objective_hint_label.text = "Follow the blue marker."
		objective_panel.show()
		var mechanics_text: String = "Q / Shift+Q  Reality (%s)\nLMB  Attack fractures (+5 energy)\nF  Burst (%s, costs 40 energy, 4 m)" % [shift_text, burst_text]
		hud.text = "FRACTURE ENERGY  %d / 100\nINSTABILITY  %d / 100\n%s%s" % [int(fracture_energy), int(instability), mechanics_text, "\n" + feedback if feedback_timer > 0.0 else ""]
	else:
		objective_panel.hide()
		hud.text = "CROSSING COMPLETE  %d:%02d\nEcho recovered. The crossing falls quiet for now.\nPress Enter to replay." % [int(elapsed) / 60, int(elapsed) % 60]

func add_promenade_link() -> void:
	# Join the avenue at y=4.5 to the raised waterfront paving at y=6.
	var link := StaticBody3D.new()
	add_child(link)
	link.position = Vector3(-91.1, 5.1, 352)
	link.rotation.z = atan2(1.5, 8.0)
	var plank := BoxMesh.new()
	plank.size = Vector3(8.5, 0.3, 4.0)
	var surface := MeshInstance3D.new()
	surface.mesh = plank
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#94a9ad")
	surface.material_override = material
	link.add_child(surface)
	var shape := BoxShape3D.new()
	shape.size = plank.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	link.add_child(collider)
