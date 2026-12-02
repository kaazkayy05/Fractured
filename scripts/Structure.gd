class_name Structure
extends StaticBody3D
## Structure.gd — OBJECT STATE (Megan). Stability 0..100; [E] Structural Manipulation within 3 m costs 25.
## At 0 it collapses (opens a path), transforms (moves into a new pose, e.g. a bridge) or, for machinery,
## shuts down linked hazards. Reads RealityManager: it only exists in its reality, and is weaker in Veyra.

signal collapsed(s: Structure)

enum Mode { COLLAPSE, TRANSFORM, MACHINERY }

const MANIPULATE_RANGE := 3.0
const MANIPULATE_DAMAGE := 25.0

var stability := 100.0
var max_stability := 100.0
var reality := -1
var mode := Mode.COLLAPSE
var burst_only := false
var label := "Unstable structure"
var linked: Array = []
var cross_reality := false
var chain_on_collapse := false
var transform_to := Transform3D()
var broken := false
var _breaking := false
var _propagating := false
var size := Vector3.ONE
var base_color := Palette.SILVER
var mesh: MeshInstance3D
var shape: CollisionShape3D
var _mat: StandardMaterial3D


static func create(p_size: Vector3, color: Color, p_mode := Mode.COLLAPSE, p_stability := 100.0) -> Structure:
	var s := Structure.new()
	s.size = p_size
	s.base_color = color
	s.mode = p_mode
	s.stability = p_stability
	s.max_stability = 100.0
	return s


func _ready() -> void:
	add_to_group("structure")
	mesh = Palette.box(size, base_color, 0.0)
	_mat = mesh.material_override
	add_child(mesh)
	shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	add_child(shape)
	if burst_only:
		_mat.albedo_color = Palette.VIOLET.darkened(0.3)
		_mat.emission_enabled = true
		_mat.emission = Palette.VIOLET
		_mat.emission_energy_multiplier = 1.2
	RealityManager.reality_changed.connect(_sync)
	_sync(0)
	_refresh()


func is_present() -> bool:
	return not broken and RealityManager.present(reality)


func _sync(_r: int) -> void:
	var here := RealityManager.present(reality)
	visible = here and not (broken and mode == Mode.COLLAPSE)
	shape.set_deferred("disabled", not here or (broken and mode == Mode.COLLAPSE))


func prompt() -> String:
	if burst_only:
		return "%s: too dense to move. Needs a Fracture burst [F]" % label
	return "[E] Manipulate %s (stability %d)" % [label, int(stability)]


func can_receive_damage(allow_cross_reality := false) -> bool:
	if broken or _breaking:
		return false
	if RealityManager.present(reality):
		return true
	return allow_cross_reality and cross_reality


func manipulate() -> void:
	if burst_only:
		return
	var was_breaking := broken or _breaking
	if not apply_damage(MANIPULATE_DAMAGE):
		return
	if chain_on_collapse and not was_breaking and (broken or _breaking) and not _propagating:
		_propagating = true
		var reactions := propagate_chain([self], MANIPULATE_DAMAGE, 6.0, 10.0, false)
		_propagating = false
		if reactions > 0:
			Sound.play("sfx_chain")
			if get_parent():
				FX.ring(get_parent(), global_position + Vector3(0, 0.15, 0), 6.0, Palette.CYAN, 0.5)


func apply_damage(amount: float, from_burst := false, delay := 0.0, allow_cross_reality := false) -> bool:
	if not can_receive_damage(allow_cross_reality):
		return false
	if burst_only and not from_burst:
		return false
	if RealityManager.active == RealityManager.Reality.VEYRA and not RealityManager.merged:
		amount *= 1.25
	if burst_only:
		amount = stability          # fracture crystals shatter from a single burst
	stability = maxf(0.0, stability - amount)
	if stability <= 0.0:
		_breaking = true
	_react(delay)
	return true


static func propagate_chain(seeds: Array, damage: float, max_link_dist: float, instability_per_extra: float, include_seeds := true) -> int:
	## Traverse connected structures via BFS within max_link_dist per hop without duplicate hits or cycles.
	var visited := {}
	var queue: Array = []
	for s in seeds:
		var st := s as Structure
		if is_instance_valid(st):
			queue.append({"node": st, "cross": false, "skip": not include_seeds})
	var reactions := 0
	while not queue.is_empty():
		var entry: Dictionary = queue.pop_front()
		var st := entry["node"] as Structure
		var allow_cross: bool = entry["cross"]
		var skip_damage: bool = entry["skip"]
		if not is_instance_valid(st) or visited.has(st) or st.burst_only:
			continue
		if not skip_damage:
			if not st.can_receive_damage(allow_cross):
				continue
			var delay_step := reactions if include_seeds else (reactions + 1)
			if st.apply_damage(damage, false, 0.12 * delay_step, allow_cross):
				reactions += 1
		visited[st] = true
		for l in st.linked:
			var neighbor := l as Structure
			if is_instance_valid(neighbor) and not visited.has(neighbor) and not neighbor.burst_only:
				if st.global_position.distance_to(neighbor.global_position) <= max_link_dist:
					queue.append({"node": neighbor, "cross": st.cross_reality and neighbor.cross_reality, "skip": false})
	var extra := (reactions - 1) if include_seeds else reactions
	if extra > 0 and instability_per_extra > 0.0:
		InstabilityManager.add(instability_per_extra * extra)
	return reactions


func _react(delay: float) -> void:
	## Visual + state reaction, optionally delayed so chain reactions ripple outward.
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		if not is_instance_valid(self):
			return
	_refresh()
	_shake()
	if not (stability <= 0.0 and not broken):
		Sound.play("sfx_structure", global_position, -2.0)
	if stability <= 0.0 and not broken:
		_break()


func _refresh() -> void:
	if burst_only or broken:
		return
	var t := 1.0 - stability / max_stability
	_mat.albedo_color = base_color.lerp(Palette.AMBER, t * 0.8)
	_mat.emission_enabled = t > 0.0
	_mat.emission = Palette.AMBER
	_mat.emission_energy_multiplier = t * 1.5


func _shake() -> void:
	var tw := create_tween()
	var p := mesh.position
	tw.tween_property(mesh, "position", p + Vector3(0.06, 0, 0.04), 0.04)
	tw.tween_property(mesh, "position", p - Vector3(0.05, 0, 0.03), 0.04)
	tw.tween_property(mesh, "position", p, 0.04)


func _break() -> void:
	if broken:
		return
	broken = true
	Sound.play("sfx_crystal_break" if burst_only else ("sfx_collapse" if mode == Mode.COLLAPSE else "sfx_gate_open"), global_position)
	match mode:
		Mode.COLLAPSE:
			shape.set_deferred("disabled", true)
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(mesh, "scale", Vector3(1.1, 0.05, 1.1), 0.5)
			tw.tween_property(mesh, "position", Vector3(0, -size.y * 0.48, 0), 0.5)
			tw.chain().tween_callback(func(): visible = false)
		Mode.TRANSFORM:
			var tw := create_tween()
			tw.tween_property(self, "transform", transform_to, 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			_mat.albedo_color = base_color
			_mat.emission_enabled = false
		Mode.MACHINERY:
			_mat.albedo_color = Palette.CHARCOAL
			_mat.emission_enabled = false
	FX.sphere(get_parent(), global_position, maxf(size.x, size.y) * 0.8, Palette.AMBER, 0.3)
	InstabilityManager.structure_collapsed()     # Zion: structural destruction +20 instability
	collapsed.emit(self)


func is_unstable() -> bool:
	## damaged but still standing: enemy attacks that hit it raise instability (Zion)
	return not broken and not _breaking and stability < max_stability


func distance_to_point(p: Vector3) -> float:
	var local := to_local(p)
	var h := size * 0.5
	var c := Vector3(clampf(local.x, -h.x, h.x), clampf(local.y, -h.y, h.y), clampf(local.z, -h.z, h.z))
	return (local - c).length()
