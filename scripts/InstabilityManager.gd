extends Node
## InstabilityManager.gd — INSTABILITY SYSTEM (Zion) (autoload).
## Each district (chapter) has a 0..100 meter that starts at 0 (Location.set_scene calls new_district()).
## Increases: Reality Shift +5, Fracture Burst +15, each extra chain reaction +10, structure collapse +20,
## an enemy hit on an unstable structure +5, plus the reactor's scripted rise in Scenes 6-7.
## After 10 s without an increase it drops 1 every 3 s. Stabilizers ([X], 2 s hold) remove 30, 3 uses per district.
## Thresholds:  30+ visual distortions (HUD)   60+ stronger enemies (EnemyAI) and extra spawns (Location)
##              90+ dangerous overlap: both realities' hazards are live and the player takes 2 damage/s.
## In a critical event (critical_enabled) reaching 100 starts a 30 s countdown; get below 100 in time or lose.
## Reads RealityManager (each player shift adds instability; the reactor destabilises faster in Veyra).

signal changed(value: float)
signal critical                        # the critical countdown ran out (Main shows the lose screen)
signal threshold_changed(level: int)   # 0, 30, 60 or 90
signal stabilizers_changed(left: int)

const MAX := 100.0
const SHIFT_COST := 5.0
const COLLAPSE_COST := 20.0
const ENEMY_STRUCTURE_HIT := 5.0
const CALM_DELAY := 10.0
const DECAY_PER_SEC := 1.0 / 3.0
const DISTORT := 30.0
const HIGH := 60.0
const OVERLAP := 90.0
const OVERLAP_DPS := 2.0
const STABILIZER_USES := 3
const STABILIZER_AMOUNT := 30.0
const CRITICAL_GRACE := 30.0

var value := 0.0
var rise_per_sec := 0.0          # > 0 while the reactor is unstable (Scenes 6-7)
var critical_enabled := false    # only the final encounter can be lost to instability
var level := 0
var stabilizers_left := STABILIZER_USES
var countdown := -1.0            # seconds left in a critical countdown, -1 = none
var _was_critical := false
var _since_rise := 0.0
var _overlap_t := 0.0


func _ready() -> void:
	RealityManager.shifted.connect(func(_r): add(SHIFT_COST))


func reset() -> void:
	rise_per_sec = 0.0
	critical_enabled = false
	new_district()


func new_district() -> void:
	## a new chapter: fresh meter, stabilizer uses restored (scripted rise / critical flags are left to the level)
	value = 0.0
	_was_critical = false
	_since_rise = 0.0
	countdown = -1.0
	stabilizers_left = STABILIZER_USES
	stabilizers_changed.emit(stabilizers_left)
	changed.emit(value)
	_check_level()


func ratio() -> float:
	return value / MAX


func is_high() -> bool:
	return value >= HIGH


func is_overlap() -> bool:
	return value >= OVERLAP


func level_for(v: float) -> int:
	if v >= OVERLAP:
		return 90
	if v >= HIGH:
		return 60
	if v >= DISTORT:
		return 30
	return 0


func add(amount: float) -> void:
	if amount > 0.0:
		_since_rise = 0.0
	value = clampf(value + amount, 0.0, MAX)
	changed.emit(value)
	_check_level()
	if critical_enabled and value >= MAX and countdown < 0.0 and not _was_critical:
		countdown = CRITICAL_GRACE


func structure_collapsed() -> void:
	add(COLLAPSE_COST)


func enemy_hit_structure(s: Node) -> void:
	## an enemy attack hit an unstable structure: +5, at most once per structure per second
	var now := Time.get_ticks_msec()
	if now - int(s.get_meta("inst_hit", -10000)) < 1000:
		return
	s.set_meta("inst_hit", now)
	add(ENEMY_STRUCTURE_HIT)


func can_stabilize() -> bool:
	return stabilizers_left > 0


func stabilize() -> bool:
	if stabilizers_left <= 0:
		return false
	stabilizers_left -= 1
	stabilizers_changed.emit(stabilizers_left)
	value = maxf(0.0, value - STABILIZER_AMOUNT)
	changed.emit(value)
	_check_level()
	return true


func _check_level() -> void:
	var l := level_for(value)
	if l != level:
		level = l
		threshold_changed.emit(level)


func _process(delta: float) -> void:
	if rise_per_sec > 0.0:
		var veyra_mult := 1.25 if RealityManager.active == RealityManager.Reality.VEYRA else 1.0
		add(rise_per_sec * veyra_mult * delta)
	else:
		_since_rise += delta
		if _since_rise >= CALM_DELAY and value > 0.0:
			value = maxf(0.0, value - DECAY_PER_SEC * delta)
			changed.emit(value)
			_check_level()
	# critical event: 30 s to get back under 100
	if countdown >= 0.0:
		if not critical_enabled or value < MAX:
			countdown = -1.0
		else:
			countdown -= delta
			if countdown <= 0.0:
				countdown = -1.0
				_was_critical = true
				critical.emit()
	# 90+: the overlap hurts
	if is_overlap():
		var p := get_tree().get_first_node_in_group("player") as Player
		if p and not p.dead:
			_overlap_t += delta
			if _overlap_t >= 1.0:        # 2 damage once a second (= 2/s) so the hurt flash isn't constant
				_overlap_t -= 1.0
				p.take_damage(OVERLAP_DPS, null, true)
	else:
		_overlap_t = 0.0
