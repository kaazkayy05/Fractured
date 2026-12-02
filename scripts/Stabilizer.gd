class_name Stabilizer
extends Interactable
## Stabilizer.gd — INSTABILITY SYSTEM (Zion). Hold [X] for 2 s within 3 m to remove 30 instability.
## Each district allows 3 uses in total, shared by all of its stabilizers (InstabilityManager.stabilizers_left).
## Moving out of range or taking a hit cancels the hold (Player._interaction / take_damage).

static var _taught := false

var base := Vector3.ZERO           # placed position; re-snapped to the floor of whichever reality is active
var _pylon: MeshInstance3D
var _ring: MeshInstance3D


func _init() -> void:
	action = "stabilize"
	key_label = "X"
	hold_time = 2.0
	radius = 3.0
	one_shot = false
	marker_height = 2.6
	prompt = "Stabilize"


func _ready() -> void:
	super()
	add_to_group("stabilizer")
	_pylon = Palette.cyl(0.28, 1.8, Palette.SILVER, 0.0, 10)
	_pylon.position.y = 0.9
	add_child(_pylon)
	var core := Palette.cyl(0.16, 0.5, Palette.CYAN, 3.0, 10)
	core.position.y = 1.55
	add_child(core)
	_ring = Palette.cyl(1.4, 0.04, Palette.CYAN, 2.0, 24, 0.35)
	_ring.position.y = 0.05
	add_child(_ring)
	RealityManager.reality_changed.connect(func(_r): _snap())
	_snap()


func _snap() -> void:
	## the two realities have different floors (decks vs. streets): stand on whichever is here now
	await get_tree().physics_frame
	await get_tree().physics_frame
	var loc := get_parent() as Location
	if loc == null or not is_instance_valid(self):
		return
	var g := loc.ground(base + Vector3(0, 0.5, 0), 3.0, 8.0)
	global_position = g


func can_use() -> bool:
	return super() and InstabilityManager.can_stabilize() and InstabilityManager.value >= 1.0


func _process(delta: float) -> void:
	super(delta)
	var left := InstabilityManager.stabilizers_left
	prompt = "Stabilize: -30 instability (%d / %d uses left here)" % [left, InstabilityManager.STABILIZER_USES]
	var live := left > 0
	_ring.visible = live
	_marker.visible = show_marker and live and InstabilityManager.value >= 1.0
	_ring.rotation.y += delta * 0.8
	if not _taught and live:
		var p := get_tree().get_first_node_in_group("player") as Player
		var h := get_tree().get_first_node_in_group("hud") as HUD
		if p and h and p.control_enabled and p.global_position.distance_to(global_position) < radius + 3.0:
			_taught = true
			h.tutorial("Stabilizers [X]", "Every district has an INSTABILITY meter (amber bar, top left). Shifting, bursts, chain reactions, collapsing structures and enemy fire on damaged structures raise it.\n\n30+: reality starts to distort.  60+: enemies detect you from farther, hit harder and faster, and more of them come through.  90+: both realities overlap and hurt you.\n\nHold [X] for 2 seconds next to a stabilizer to remove 30 instability. Only 3 uses per district: save them.")


func use() -> void:
	if not can_use():
		return
	if InstabilityManager.stabilize():
		Sound.play("sfx_checkpoint")
		FX.ring(get_parent(), global_position + Vector3(0, 0.2, 0), 4.0, Palette.CYAN, 0.6)
		var p := get_tree().get_first_node_in_group("player") as Player
		if p:
			p.toast("Instability -30. Stabilizer uses left here: %d / %d" % [InstabilityManager.stabilizers_left, InstabilityManager.STABILIZER_USES], 2.5)
		used.emit(self)
