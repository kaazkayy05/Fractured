class_name HUD
extends CanvasLayer
## HUD: bars (health / fracture energy / instability), reality + cooldowns, objective, prompts, toasts,
## dialogue box, fades, title / lose / credits screens. Runs while the tree is paused (dialogue).

signal dialogue_finished
signal title_dismissed
signal retry_requested(mode: String)     # "checkpoint" or "chapter"
signal quit_to_title

var _cross: Label
var _cross_t := 0.0
var _waypoint: Waypoint
var _wp_pos = null
var _wp_label := ""
var _steps_panel: PanelContainer
var _steps_label: Label
var _hostiles: Label
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_bar: ProgressBar
var _card: Label
var _card_sub: Label
var _tut_panel: PanelContainer
var _tut_title: Label
var _tut_body: Label
var _tut_queue: Array = []
var _tut_cb := Callable()
var _pause_panel: PanelContainer
var _pause_actions: VBoxContainer
var _pause_help: VBoxContainer
var _pause_objective: Label
var _pause_info: Label
var _pause_scroll: ScrollContainer
var _lose_can_respawn := true
var _vignette: ColorRect
var _vig_amount := 0.0
var objective_text := ""
var steps_text := ""

var player: Player
var _root: Control
var _hp: ProgressBar
var _health_label: Label
var _en: ProgressBar
var _energy_label: Label
var _inst: ProgressBar
var _inst_label: Label
var _heat: ProgressBar
var _heat_label: Label
var _heat_fill: StyleBoxFlat
var _reality: Label
var _cooldowns: Label
var _objective: Label
var _scene_title: Label
var _prompt: Label
var _hold: ProgressBar
var _toast: Label
var _toast_t := 0.0
var _controls: Label
var _fade: ColorRect
var _flash: ColorRect
var _dlg_panel: PanelContainer
var _dlg_name: Label
var _dlg_text: Label
var _dlg_hint: Label
var _dlg_lines: Array = []
var _dlg_index := 0
var _dlg_done := Callable()
var _overlay: PanelContainer
var _overlay_text: Label
var _title_menu: CenterContainer
var _title_actions: VBoxContainer
var _title_help: VBoxContainer
var _overlay_mode := ""
var _credits: Label
var _credits_t := 0.0
# Instability System (Zion): distortion overlay, warnings, other-reality flicker
const DISTORT_SHADER := """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	float w = amount * 0.0035;
	uv.x += sin(uv.y * 38.0 + t * 5.0) * w;
	uv.y += cos(uv.x * 27.0 + t * 3.7) * w * 0.6;
	float ca = amount * 0.005 * (0.7 + 0.3 * sin(t * 9.0));
	vec3 col;
	col.r = texture(screen_tex, uv + vec2(ca, 0.0)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - vec2(ca, 0.0)).b;
	float edge = smoothstep(0.3, 0.75, distance(SCREEN_UV, vec2(0.5)));
	col = mix(col, col * vec3(1.15, 0.8, 1.3), edge * amount * 0.7);
	COLOR = vec4(col, 1.0);
}"""
var _distort: ColorRect
var _distort_t := 0.0
var _inst_warn: Label
var _inst_level := 0
var _flicker_in := 6.0
var _flicker_left := 0.0


func _ready() -> void:
	add_to_group("hud")
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var bars := VBoxContainer.new()
	_place(bars, 0, 0, 20, 14, 300, 160)
	_root.add_child(bars)
	_health_label = Label.new()
	_hp = _bar(bars, "HEALTH", Color(0.85, 0.25, 0.25), _health_label)
	_energy_label = Label.new()
	_en = _bar(bars, "FRACTURE ENERGY", Palette.VIOLET, _energy_label)
	_inst_label = Label.new()
	_inst = _bar(bars, "INSTABILITY", Palette.AMBER, _inst_label)
	_heat_label = Label.new()
	_heat = _bar(bars, "BLASTER HEAT", Palette.CYAN, _heat_label)
	_heat_label.visible = false
	_heat.visible = false

	_reality = _label(_root, 30, Palette.CYAN)
	_place(_reality, 1, 0, -340, 14, 320, 40)
	_reality.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cooldowns = _label(_root, 16, Color(0.9, 0.9, 0.9))
	_place(_cooldowns, 1, 0, -340, 58, 320, 120)
	_cooldowns.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_scene_title = _label(_root, 15, Color(0.75, 0.8, 0.85))
	_place(_scene_title, 0.5, 0, -300, 12, 600, 22)
	_scene_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective = _label(_root, 20, Color(1, 1, 1))
	_place(_objective, 0.5, 0, -300, 34, 600, 60)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_cross = _label(_root, 18, Color(1, 1, 1, 0.6))
	_cross.text = "+"
	_cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_cross, 0.5, 0.5, -15, -14, 30, 24)

	_waypoint = Waypoint.new()
	_waypoint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_waypoint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_waypoint)

	_steps_panel = PanelContainer.new()
	_place(_steps_panel, 0, 0, 16, 178, 330, 10)
	_steps_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.05, 0.08, 0.55), Color(0, 0, 0, 0)))
	_steps_label = _label(_steps_panel, 15, Color(0.92, 0.95, 1.0))
	_steps_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_steps_label.custom_minimum_size = Vector2(298, 0)
	_steps_panel.visible = false
	_root.add_child(_steps_panel)

	_hostiles = _label(_root, 18, Color(1, 0.55, 0.45))
	_place(_hostiles, 0.5, 0, -200, 96, 400, 26)
	_hostiles.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_boss_box = VBoxContainer.new()
	_place(_boss_box, 0.5, 0, -300, 122, 600, 46)
	_boss_name = _label(_boss_box, 16, Palette.AMBER)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_bar = ProgressBar.new()
	_boss_bar.show_percentage = false
	_boss_bar.custom_minimum_size = Vector2(600, 16)
	_boss_bar.max_value = 1.0
	var bf := StyleBoxFlat.new()
	bf.bg_color = Palette.AMBER
	_boss_bar.add_theme_stylebox_override("fill", bf)
	var bb := StyleBoxFlat.new()
	bb.bg_color = Color(0, 0, 0, 0.6)
	_boss_bar.add_theme_stylebox_override("background", bb)
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = false
	_root.add_child(_boss_box)

	_card = _label(_root, 46, Color(1, 1, 1))
	_place(_card, 0.5, 0.5, -500, -150, 1000, 60)
	_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_sub = _label(_root, 22, Palette.CYAN)
	_place(_card_sub, 0.5, 0.5, -500, -88, 1000, 34)
	_card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.modulate.a = 0.0
	_card_sub.modulate.a = 0.0

	# Instability distortion (Zion): its own canvas layer UNDER the HUD, so it warps the world but never the text
	var dl := CanvasLayer.new()
	dl.layer = 5
	add_child(dl)
	_distort = ColorRect.new()
	_distort.set_anchors_preset(Control.PRESET_FULL_RECT)
	_distort.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ds := Shader.new()
	ds.code = DISTORT_SHADER
	var dm := ShaderMaterial.new()
	dm.shader = ds
	_distort.material = dm
	_distort.visible = false
	dl.add_child(_distort)
	_inst_warn = _label(_root, 24, Palette.AMBER)
	_place(_inst_warn, 0.5, 0, -400, 172, 800, 34)
	_inst_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inst_warn.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_inst_warn.add_theme_constant_override("outline_size", 6)
	InstabilityManager.threshold_changed.connect(_on_instability_level)

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := Shader.new()
	vs.code = "shader_type canvas_item; uniform float amount = 0.0; void fragment(){ vec2 d = UV - vec2(0.5); float v = smoothstep(0.32, 0.75, length(d)); COLOR = vec4(0.75, 0.05, 0.03, v * amount); }"
	var vm := ShaderMaterial.new()
	vm.shader = vs
	_vignette.material = vm
	_root.add_child(_vignette)

	_prompt = _label(_root, 20, Palette.CYAN)
	_place(_prompt, 0.5, 1, -450, -235, 900, 30)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold = ProgressBar.new()
	_hold.show_percentage = false
	_place(_hold, 0.5, 1, -120, -200, 240, 10)
	_hold.max_value = 1.0
	_hold.visible = false
	_root.add_child(_hold)

	_toast = _label(_root, 22, Color(1, 0.95, 0.85))
	_place(_toast, 0.5, 0.5, -450, 60, 900, 60)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var controls_panel := PanelContainer.new()
	_place(controls_panel, 0, 1, 16, -112, 500, 96)
	controls_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.05, 0.08, 0.78), Color(0.45, 0.58, 0.72, 0.75)))
	_root.add_child(controls_panel)
	_controls = _label(controls_panel, 13, Color(0.9, 0.93, 0.97))
	_controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_controls.custom_minimum_size = Vector2(468, 58)

	_dlg_panel = PanelContainer.new()
	_place(_dlg_panel, 0.5, 1, -460, -180, 920, 160)
	_dlg_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.07, 0.1, 0.9), Palette.CYAN))
	var v := VBoxContainer.new()
	_dlg_panel.add_child(v)
	_dlg_name = _label(v, 22, Palette.CYAN)
	_dlg_text = _label(v, 20, Color(1, 1, 1))
	_dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_text.custom_minimum_size = Vector2(880, 70)
	_dlg_hint = _label(v, 14, Color(0.7, 0.7, 0.7))
	_dlg_hint.text = "[E / Space / Enter / Click] continue"
	_dlg_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dlg_panel.visible = false
	_root.add_child(_dlg_panel)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_root.add_child(_flash)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0, 0, 0, 0)
	_root.add_child(_fade)

	_overlay = PanelContainer.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.03, 0.05, 0.94), Color(0, 0, 0, 0)))
	_overlay_text = _label(_overlay, 22, Color(1, 1, 1))
	_overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.visible = false
	_root.add_child(_overlay)
	_title_menu = CenterContainer.new()
	_title_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_menu.hide()
	_overlay.add_child(_title_menu)
	var title_card := _menu_card(_title_menu)
	_title_actions = _menu_page(title_card, 420)
	_label(_title_actions, 52, Color.WHITE).text = "Fractured"
	var hook := _label(_title_actions, 18, Color(0.9, 0.93, 0.97))
	hook.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hook.text = "Two realities. One city. One experiment that broke them apart."
	_menu_button(_title_actions, "Play", func():
		hide_overlay()
		title_dismissed.emit(), true)
	_menu_button(_title_actions, "How to Play & Credits", func():
		_show_menu_page(_title_actions, _title_help))
	_title_help = _menu_page(title_card, 670)
	_label(_title_help, 30, Color.WHITE).text = "How to Play & Credits"
	var title_info := _label(_title_help, 18, Color(0.9, 0.93, 0.97))
	title_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_info.text = "Follow the objective and diamond waypoint. Your chapter checklist is on the left, and new abilities are explained as you unlock them.\n\nFight with [LMB], guard with [RMB], and shift realities with [Q] from Chapter 2. Switch between your baton [1] and Rift Blaster [2] once you have the field kit.\n\n[Esc] opens the pause menu. [M] mutes sound. [F9] skips to the next chapter for testing.\n\nCredits\nResearch Facility — Hali\nCity Streets — Kayla\nTransit Station — Megan\nCentral Reactor — Zion"
	_menu_button(_title_help, "Back", func(): _show_menu_page(_title_help, _title_actions))
	_title_help.hide()
	_credits = _label(_root, 24, Color(1, 1, 1))
	_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_credits, 0.5, 0, -450, 800, 900, 900)
	_credits.visible = false

	# tutorial card (pauses the game like dialogue)
	_tut_panel = PanelContainer.new()
	_place(_tut_panel, 0.5, 0.5, -330, -170, 660, 300)
	_tut_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.09, 0.95), Palette.AMBER))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 10)
	_tut_panel.add_child(tv)
	var tk := _label(tv, 14, Palette.AMBER)
	tk.text = "NEW ABILITY / TIP"
	_tut_title = _label(tv, 30, Color(1, 1, 1))
	_tut_body = _label(tv, 19, Color(0.9, 0.93, 0.97))
	_tut_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_body.custom_minimum_size = Vector2(620, 150)
	var th := _label(tv, 14, Color(0.7, 0.7, 0.7))
	th.text = "[E / Space / Enter / Click] got it"
	th.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tut_panel.visible = false
	_root.add_child(_tut_panel)

	# pause menu
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.03, 0.05, 0.55), Color.TRANSPARENT))
	var pc := CenterContainer.new()
	_pause_panel.add_child(pc)
	var pause_card := _menu_card(pc)
	_pause_actions = _menu_page(pause_card, 380)
	_label(_pause_actions, 36, Color.WHITE).text = "Paused"
	_pause_objective = _label(_pause_actions, 17, Color(0.9, 0.93, 0.97))
	_pause_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_button(_pause_actions, "Resume", toggle_pause, true)
	_menu_button(_pause_actions, "Respawn at checkpoint", func():
		toggle_pause()
		retry_requested.emit("checkpoint"))
	_menu_button(_pause_actions, "Restart chapter", func():
		toggle_pause()
		retry_requested.emit("chapter"))
	_menu_button(_pause_actions, "Controls & Tips", func():
		_pause_scroll.scroll_vertical = 0
		_show_menu_page(_pause_actions, _pause_help))
	_menu_button(_pause_actions, "Quit to title", func():
		toggle_pause()
		quit_to_title.emit())
	_pause_help = _menu_page(pause_card, 680)
	_label(_pause_help, 30, Color.WHITE).text = "Controls & Tips"
	_pause_scroll = ScrollContainer.new()
	_pause_scroll.custom_minimum_size.y = 360
	_pause_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pause_help.add_child(_pause_scroll)
	_pause_info = _label(_pause_scroll, 17, Color(0.9, 0.93, 0.97))
	_pause_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_button(_pause_help, "Back", func(): _show_menu_page(_pause_help, _pause_actions))
	_pause_help.hide()
	_pause_panel.visible = false
	_root.add_child(_pause_panel)


func _menu_card(parent: CenterContainer) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.07, 0.1, 0.96), Palette.CYAN))
	parent.add_child(card)
	return card


func _menu_page(card: PanelContainer, width: float) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.custom_minimum_size.x = width
	page.add_theme_constant_override("separation", 10)
	card.add_child(page)
	return page


func _menu_button(page: VBoxContainer, caption: String, action: Callable, primary := false) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 52 if primary else 42
	button.add_theme_font_size_override("font_size", 23 if primary else 18)
	var fill := Color("#005466") if primary else Color("#15232F")
	var border := Palette.CYAN if primary else Color("#425766")
	button.add_theme_stylebox_override("normal", _panel_style(fill, border))
	button.add_theme_stylebox_override("hover", _panel_style(fill.lightened(0.15), border))
	button.add_theme_stylebox_override("pressed", _panel_style(fill.darkened(0.15), border))
	button.add_theme_stylebox_override("focus", _panel_style(Color.TRANSPARENT, Color.WHITE))
	button.pressed.connect(action)
	page.add_child(button)


func _show_menu_page(previous: VBoxContainer, page: VBoxContainer) -> void:
	previous.hide()
	page.show()
	for child in page.get_children():
		if child is Button:
			child.grab_focus()
			break


func _bar(parent: Control, title: String, c: Color, lab: Label = null) -> ProgressBar:
	var l := lab if lab else Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", c.lightened(0.3))
	parent.add_child(l)
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(300, 14)
	b.max_value = 100
	var fill := StyleBoxFlat.new()
	fill.bg_color = c
	b.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	b.add_theme_stylebox_override("background", bg)
	parent.add_child(b)
	return b


static func _place(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	## anchor (ax, ay) in 0..1 of the screen, box offset (x, y) from that anchor, size w x h
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _label(parent: Node, size: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2 if border.a > 0 else 0)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(16)
	return s


# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	_toast_t -= delta
	_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	if _credits.visible:
		_credits_t += delta
		var y := get_viewport().get_visible_rect().size.y - _credits_t * 60.0
		_credits.offset_top = y
		_credits.offset_bottom = y + 900
	if player == null or not is_instance_valid(player):
		return
	_cross_t = maxf(0.0, _cross_t - delta)
	if _cross_t <= 0.0:
		_cross.text = "+"
		_cross.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	var low := clampf((35.0 - player.health) / 35.0, 0.0, 1.0) * (0.55 + 0.25 * sin(Time.get_ticks_msec() / 180.0))
	_vig_amount = maxf(low, _vig_amount - delta * 2.0)
	(_vignette.material as ShaderMaterial).set_shader_parameter("amount", _vig_amount)
	_update_waypoint()
	var n := 0
	var boss: EnemyAI = null
	for e in get_tree().get_nodes_in_group("enemy"):
		var en := e as EnemyAI
		if en and en.alive and en.state == EnemyAI.State.CHASE:
			n += 1
		if en and en.alive and en.kind == EnemyAI.Kind.GUARDIAN:
			boss = en
	_hostiles.text = ("HOSTILES ENGAGED: %d" % n) if n > 0 else ""
	_boss_box.visible = boss != null
	if boss:
		_boss_name.text = "%s  %d / %d HP" % [boss.display_name.to_upper(), roundi(boss.hp), roundi(boss.max_hp)] + ("   [SHIELDED: activate a convergence node]" if boss.shield else "   [SHIELD DOWN: attack!]")
		_boss_bar.value = boss.hp / boss.max_hp
	_hp.value = player.health
	_health_label.text = "HEALTH %d / %d" % [roundi(player.health), roundi(player.max_health)]
	_en.value = player.fracture.energy
	_energy_label.text = "FRACTURE ENERGY %d / %d" % [roundi(player.fracture.energy), roundi(FractureEnergy.MAX)]
	_inst.value = InstabilityManager.value
	_inst_label.text = "INSTABILITY %d/%d · X %d/%d" % [
		roundi(InstabilityManager.value), roundi(InstabilityManager.MAX),
		InstabilityManager.stabilizers_left, InstabilityManager.STABILIZER_USES
	] + (" · CRITICAL" if InstabilityManager.critical_enabled else "")
	_instability_fx(delta)
	var has_blaster := player.has_ability("blaster")
	_heat.visible = has_blaster
	_heat_label.visible = has_blaster
	if has_blaster:
		var b := player.blaster
		_heat.value = b.heat
		if _heat_fill == null:
			_heat_fill = _heat.get_theme_stylebox("fill") as StyleBoxFlat
		var hot := b.overheated or b.heat > 75.0
		_heat_fill.bg_color = Palette.AMBER if hot else Palette.CYAN
		_heat_label.text = "BLASTER HEAT %d / 100" % roundi(b.heat) + ("  ·  VENTING" if b.overheated else "")
		_heat_label.add_theme_color_override("font_color", (Palette.AMBER if hot else Palette.CYAN).lightened(0.3))
	_reality.text = RealityManager.reality_name()
	_reality.add_theme_color_override("font_color", Palette.VIOLET.lightened(0.3) if RealityManager.merged else (Palette.CYAN if RealityManager.is_nova() else Palette.FOREST.lightened(0.45)))
	var cd: Array[String] = []
	if has_blaster:
		cd.append("WEAPON: " + ("[ BLASTER ]  baton [1]" if player.weapon == "blaster" else "[ BATON ]  blaster [2]"))
	if player.has_ability("shift"):
		cd.append("Shift [Q] " + ("ready" if player.reality_shift.cooldown_left <= 0 else "%.1fs" % player.reality_shift.cooldown_left) + (" (locked)" if player.reality_shift.locked else ""))
	if player.has_ability("burst"):
		var burst_status := "ready" if player.fracture.cooldown_left <= 0 else "%.1fs" % player.fracture.cooldown_left
		if player.fracture.cooldown_left <= 0 and player.fracture.energy < FractureEnergy.BURST_COST:
			burst_status = "need %d" % int(FractureEnergy.BURST_COST - player.fracture.energy)
		cd.append("Burst [F] %d/40 · %s" % [roundi(player.fracture.energy), burst_status])
	if player.has_ability("echo"):
		cd.append("Recall [V] " + ("ready" if player.echo.recall_cooldown <= 0 else "%.1fs" % player.echo.recall_cooldown))
	if player.has_ability("chain"):
		cd.append("Chain [G] " + ("ready" if player.chain.cooldown_left <= 0 else "%.1fs" % player.chain.cooldown_left))
	if player.has_ability("echo"):
		cd.append("Echo [C] " + ("active %.0fs" % player.echo.time_left if player.echo.echo else ("ready" if player.echo.cooldown_left <= 0 else "%.1fs" % player.echo.cooldown_left)))
	if player.defense.counter_ready > 0:
		cd.append("COUNTER READY")
	_cooldowns.text = "\n".join(cd)
	var c: Array[String] = ["MOVE  WASD · Mouse look · Shift sprint · Space jump · Esc pause"]
	var actions: Array[String] = ["E interact / manipulate" if player.has_ability("structure") else "E interact"]
	if player.has_ability("combat"):
		actions.append("LMB attack" if player.weapon != "blaster" else "LMB fire")
		actions.append("RMB guard")
	_controls.text = "\n".join(c + ["ACTIONS  " + " · ".join(actions)])


func _on_instability_level(level: int) -> void:
	var rising := level > _inst_level
	_inst_level = level
	if not rising:
		return
	match level:
		30:
			toast("Instability 30: reality is starting to distort.", 3.0)
		60:
			toast("Instability 60: enemies see farther, hit harder and more are coming through. Find a stabilizer [X].", 4.0)
			flash(Palette.AMBER, 0.3)
		90:
			toast("Instability 90: DANGEROUS OVERLAP. Both realities are hurting you!", 4.0)
			flash(Palette.VIOLET, 0.5)


func _instability_fx(delta: float) -> void:
	## 30+: screen warp + flickers of the other reality, stronger at 60 and 90. Warnings for overlap / critical.
	var v := InstabilityManager.value
	var amount := 0.0
	if v >= InstabilityManager.DISTORT:
		amount = 0.25 + 0.75 * clampf((v - InstabilityManager.DISTORT) / (InstabilityManager.MAX - InstabilityManager.DISTORT), 0.0, 1.0)
	_distort_t += delta
	_distort.visible = amount > 0.0 and not get_tree().paused
	if _distort.visible:
		var m := _distort.material as ShaderMaterial
		m.set_shader_parameter("amount", amount)
		m.set_shader_parameter("t", _distort_t)
	# brief glimpses of the other reality (more often the higher it gets)
	if _flicker_left > 0.0:
		_flicker_left -= delta
		if _flicker_left <= 0.0:
			RealityManager.show_ghost(false)
	elif amount > 0.0 and not get_tree().paused:
		_flicker_in -= delta
		if _flicker_in <= 0.0:
			_flicker_left = 0.07 if v < InstabilityManager.OVERLAP else 0.16
			_flicker_in = randf_range(5.0, 9.0) * (1.0 - 0.75 * clampf((v - 30.0) / 60.0, 0.0, 1.0))
			RealityManager.show_ghost(true)
	if InstabilityManager.countdown >= 0.0:
		_inst_warn.text = "CRITICAL INSTABILITY: %d s to lower it below 100!" % ceili(InstabilityManager.countdown)
		_inst_warn.modulate.a = 0.85 + 0.15 * sin(_distort_t * 8.0)
	elif InstabilityManager.is_overlap():
		_inst_warn.text = "OVERLAP: lower instability! (-2 health per second)"
		_inst_warn.modulate.a = 0.85 + 0.15 * sin(_distort_t * 5.0)
	else:
		_inst_warn.text = ""


# ---------------------------------------------------------------- api

func set_objective(text: String) -> void:
	if text != objective_text and text != "" and objective_text != "":
		Sound.play("sfx_objective", null, -6.0, 0.0, 300)
	_objective.text = text
	objective_text = text


func set_weapon(_w: String) -> void:
	## the weapon line in the cooldown list reads player.weapon every frame; this just pings the crosshair
	_cross_t = 0.15
	_cross.text = "o" if _w == "blaster" else "+"


func set_steps(title: String, items: Array) -> void:
	## items: [[text, done], ...] — the chapter checklist on the left
	if items.is_empty():
		_steps_panel.visible = false
		steps_text = ""
		return
	var lines: Array[String] = [title.to_upper()]
	var current_marked := false
	for it in items:
		var done: bool = it[1]
		var prefix := "[x] " if done else ("> " if not current_marked else "[ ] ")
		if not done:
			current_marked = true
		lines.append(prefix + str(it[0]))
	steps_text = "\n".join(lines)
	_steps_label.text = steps_text
	_steps_panel.visible = true
	_steps_panel.reset_size()


func set_waypoint(pos, label := "") -> void:
	## pos: Vector3 or null
	_wp_pos = pos
	_wp_label = label


func _update_waypoint() -> void:
	var cam := player.camera
	if _wp_pos == null or cam == null or _overlay.visible:
		_waypoint.active = false
		_waypoint.queue_redraw()
		return
	var p: Vector3 = _wp_pos
	var vp := get_viewport().get_visible_rect().size
	var dist := player.global_position.distance_to(p)
	var behind := cam.is_position_behind(p + Vector3(0, 1.2, 0))
	var sp := cam.unproject_position(p + Vector3(0, 1.2, 0))
	var margin := 48.0
	var on := not behind and sp.x > margin and sp.x < vp.x - margin and sp.y > margin and sp.y < vp.y - margin
	if behind:
		sp = vp - sp          # mirror so the arrow points the right way
	var centre := vp * 0.5
	if not on:
		var d := (sp - centre)
		if d.length() < 1.0:
			d = Vector2(0, 1)
		var k := minf((vp.x * 0.5 - margin) / maxf(absf(d.x), 0.001), (vp.y * 0.5 - margin) / maxf(absf(d.y), 0.001))
		sp = centre + d * k
		_waypoint.arrow = d.angle()
	_waypoint.active = true
	_waypoint.on_screen = on
	_waypoint.pos = sp
	_waypoint.text = ("%s  %dm" % [_wp_label, int(dist)]) if _wp_label != "" else "%dm" % int(dist)
	_waypoint.queue_redraw()


func chapter_card(title: String, sub: String) -> void:
	_card.text = title
	_card_sub.text = sub
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.6)
	tw.tween_property(_card_sub, "modulate:a", 1.0, 0.6)
	tw.chain().tween_interval(2.6)
	tw.chain().set_parallel(true)
	tw.tween_property(_card, "modulate:a", 0.0, 0.8)
	tw.tween_property(_card_sub, "modulate:a", 0.0, 0.8)


func tutorial(title: String, body: String, cb := Callable()) -> void:
	## Pausing card that explains a mechanic. Queued if dialogue / another card is up.
	_tut_queue.append([title, body, cb])
	if not _tut_panel.visible and not _dlg_panel.visible:
		_next_tutorial()


func _next_tutorial() -> void:
	if _tut_queue.is_empty():
		return
	var t: Array = _tut_queue.pop_front()
	_tut_title.text = t[0]
	_tut_body.text = t[1]
	_tut_cb = t[2]
	_tut_panel.visible = true
	Sound.play("sfx_ui_open")
	get_tree().paused = true


func _close_tutorial() -> void:
	_tut_panel.visible = false
	Sound.play("sfx_ui_close")
	get_tree().paused = _dlg_panel.visible
	if player:
		player.interact_block_until = Time.get_ticks_msec() + 250
	var cb := _tut_cb
	_tut_cb = Callable()
	if cb.is_valid():
		cb.call()
	if not _tut_queue.is_empty():
		_next_tutorial()


func in_tutorial() -> bool:
	return _tut_panel.visible


func hitmarker(armoured: bool) -> void:
	_cross.text = "x"
	_cross.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85) if armoured else Color(1, 0.85, 0.3))
	_cross_t = 0.12


func hurt(amount: float) -> void:
	_vig_amount = maxf(_vig_amount, clampf(0.35 + amount / 30.0, 0.0, 1.0))


func toggle_pause() -> void:
	Sound.play("sfx_ui_close" if _pause_panel.visible else "sfx_ui_open")
	if _pause_panel.visible:
		_pause_panel.visible = false
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_pause_objective.text = objective_text
		_pause_objective.visible = not objective_text.is_empty()
		_pause_info.text = "CURRENT OBJECTIVE\n%s\n\n%s\n\nCONTROLS\n%s\n\nTIPS\n· Drones are armoured in Nova; creatures are armoured in Veyra. Grey damage numbers = armoured. Shift [Q] to make them weak (gold numbers).\n· Guard [RMB] just before a hit lands for a Perfect Counter; your next strike deals 2.5x damage.\n· The blaster [2] hits at range but overheats if you hold the trigger too long; the baton [1] charges Fracture Energy faster.\n· Health regenerates after a few seconds out of combat. Cyan cubes heal; violet crystals give Fracture Energy.\n· Follow the diamond waypoint marker to your objective." % [objective_text, steps_text, _controls.text]
		_pause_panel.visible = true
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_menu_page(_pause_help, _pause_actions)


func set_scene_title(text: String) -> void:
	_scene_title.text = text


func set_prompt(text: String, hold := -1.0) -> void:
	_prompt.text = text
	_hold.visible = hold >= 0.0 and text != ""
	if hold >= 0.0:
		_hold.value = hold


func toast(text: String, time := 3.0) -> void:
	if text != _toast.text or _toast_t <= 0.0:
		Sound.play("sfx_checkpoint" if text.begins_with("Checkpoint") else "sfx_toast", null, -4.0, 0.0, 200)
	_toast.text = text
	_toast_t = time


func flash(c: Color, time := 0.3) -> void:
	_flash.color = Color(c.r, c.g, c.b, 0.6)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, time)


func fade_out(time := 0.5) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, time)
	await tw.finished


func fade_in(time := 0.5) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, time)
	await tw.finished


func in_dialogue() -> bool:
	return _dlg_panel.visible


func say(lines: Array, on_done := Callable()) -> void:
	## lines: [[speaker, text], ...]
	if lines.is_empty():
		if on_done.is_valid():
			on_done.call()
		return
	_dlg_lines = lines
	_dlg_index = 0
	_dlg_done = on_done
	_dlg_panel.visible = true
	_show_line()
	get_tree().paused = true


func _show_line() -> void:
	var l: Array = _dlg_lines[_dlg_index]
	_dlg_name.text = l[0]
	var col := Palette.CYAN
	match l[0]:
		"Dr. Voss":
			col = Palette.SILVER
		"Mira":
			col = Palette.FOREST.lightened(0.45)
		"You":
			col = Palette.CYAN
		_:
			col = Palette.AMBER
	_dlg_name.add_theme_color_override("font_color", col)
	_dlg_text.text = l[1]
	Sound.play("sfx_dialogue", null, -2.0, 0.05, 0)


func _advance() -> void:
	_dlg_index += 1
	if _dlg_index >= _dlg_lines.size():
		_dlg_panel.visible = false
		get_tree().paused = false
		if player:
			player.interact_block_until = Time.get_ticks_msec() + 250
		var cb := _dlg_done
		_dlg_done = Callable()
		dialogue_finished.emit()
		if cb.is_valid():
			cb.call()
		if not _dlg_panel.visible and not _tut_panel.visible and not _tut_queue.is_empty():
			_next_tutorial()
	else:
		_show_line()


func show_title() -> void:
	_overlay_mode = "title"
	_overlay.visible = true
	_overlay_text.hide()
	_title_menu.show()
	_show_menu_page(_title_help, _title_actions)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func show_lose(reason: String, can_respawn := true) -> void:
	_overlay_mode = "lose"
	_lose_can_respawn = can_respawn
	_overlay.visible = true
	_tut_panel.visible = false
	_tut_queue.clear()
	_dlg_panel.visible = false
	Sound.play("sfx_lose")
	if can_respawn:
		_overlay_text.text = "YOU WERE DEFEATED\n\n%s\n\n[R] or [Enter] respawn at the last checkpoint\n[Backspace] restart the whole chapter" % reason
	else:
		_overlay_text.text = "REALITY COLLAPSED\n\n%s\n\n[R] or [Enter] restart the chapter" % reason
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func show_credits() -> void:
	_overlay_mode = "credits"
	Sound.play("sfx_win")
	_overlay.visible = true
	_overlay_text.text = ""
	_credits.visible = true
	_credits_t = 0.0
	_credits.text = "F R A C T U R E D\n\nNova and Veyra, together again.\n\n\nResearch Facility — Hali\nReality Shift · Fracture Energy\n\n" \
		+ "City Streets — Kayla\nCombat · Defensive Counter · Echo Projection · Rift Recall\n\nTransit Station — Megan\nStructural Manipulation · Chain Reactions\n\n" \
		+ "Central Reactor — Zion\nEnemy AI · Instability · Convergence\n\n\nThanks for playing.\n\n[Enter] return to title"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func hide_overlay() -> void:
	_overlay.visible = false
	_title_menu.hide()
	_overlay_text.show()
	_credits.visible = false
	_overlay_mode = ""
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("mute"):
		toast("Sound off. [M] to turn it back on." if Sound.toggle_mute() else "Sound on.", 1.5)
		return
	if _overlay_mode == "title":
		if _title_help.visible and event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			_show_menu_page(_title_help, _title_actions)
		return
	if _overlay_mode == "lose":
		if event.is_action_pressed("retry") or event.is_action_pressed("advance"):
			get_viewport().set_input_as_handled()
			hide_overlay()
			retry_requested.emit("checkpoint" if _lose_can_respawn else "chapter")
		elif event is InputEventKey and event.pressed and event.keycode == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			hide_overlay()
			retry_requested.emit("chapter")
		return
	if _pause_panel.visible:
		if event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			toggle_pause()
		elif _pause_help.visible and event is InputEventKey and event.pressed:
			if event.keycode == KEY_PAGEUP or event.keycode == KEY_PAGEDOWN:
				get_viewport().set_input_as_handled()
				_pause_scroll.scroll_vertical += -240 if event.keycode == KEY_PAGEUP else 240
		return
	if _tut_panel.visible:
		var go := event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("advance")
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			go = true
		if go:
			get_viewport().set_input_as_handled()
			_close_tutorial()
		return
	if event.is_action_pressed("pause") and not _dlg_panel.visible:
		get_viewport().set_input_as_handled()
		toggle_pause()
		return
	if _overlay_mode == "credits":
		if event.is_action_pressed("advance"):
			get_viewport().set_input_as_handled()
			hide_overlay()
			get_tree().reload_current_scene()
		return
	if _dlg_panel.visible:
		var adv := event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("advance")
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			adv = true
		if adv:
			get_viewport().set_input_as_handled()
			_advance()
