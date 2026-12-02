class_name Waypoint
extends Control
## Objective marker: a diamond over the objective with its distance; when the objective is off-screen it
## sits on the screen edge with an arrow pointing toward it.

var active := false
var on_screen := true
var pos := Vector2.ZERO
var arrow := 0.0
var text := ""
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font


func _draw() -> void:
	if not active:
		return
	var c := Color(1.0, 0.82, 0.35)
	var t := Time.get_ticks_msec() / 1000.0
	var r := 11.0 + sin(t * 4.0) * 1.5
	var pts := PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r), pos + Vector2(-r, 0)])
	draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(pos + (p - pos) * 0.72)
	draw_colored_polygon(inner, c)
	if not on_screen:
		var d := Vector2.from_angle(arrow)
		var tip := pos + d * 30.0
		var side := d.orthogonal() * 9.0
		draw_colored_polygon(PackedVector2Array([tip, pos + d * 17.0 + side, pos + d * 17.0 - side]), c)
	var fs := 16
	var tsz := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var tp := pos + Vector2(-tsz.x * 0.5, r + 20.0)
	if not on_screen:
		tp = pos - Vector2.from_angle(arrow) * 34.0 + Vector2(-tsz.x * 0.5, 6.0)
	draw_string_outline(_font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.9))
	draw_string(_font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
