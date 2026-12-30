class_name OverlayUI
extends CanvasLayer

# ---------------------------------------------------------------------------
# Full-screen state overlays: title / attract mode, pause, game over.
# Purely visual — key & mouse routing lives in Main.
# ---------------------------------------------------------------------------

var _dim: ColorRect
var _box: CenterContainer
var _title: Label
var _subtitle: Label
var _prompt: Label
var _help: Label
var _best_line: Label
var _pulse: Tween
var mode := "none"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.03, 0.05, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_box = CenterContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	_box.add_child(v)

	_title = _label(58, Color.WHITE)
	v.add_child(_title)
	_subtitle = _label(22, Color(1, 1, 1, 0.85))
	v.add_child(_subtitle)
	_prompt = _label(26, Tune.COL_ACCENT)
	v.add_child(_prompt)
	_best_line = _label(20, Color(1, 1, 1, 0.8))
	v.add_child(_best_line)
	_help = _label(16, Color(1, 1, 1, 0.6))
	v.add_child(_help)

	hide_all()


func show_menu(best: int) -> void:
	mode = "menu"
	_visible(true)
	_title.text = "RIVER RAID 3D"
	_subtitle.text = "an unofficial fan remake of the Atari classic"
	_prompt.text = "PRESS ENTER OR CLICK TO START"
	_best_line.text = "BEST SCORE  %d" % best
	_help.text = "A/D or ←→ steer      W/S throttle      SPACE shoot\nM mute      P/Esc pause\n\nFly low, shoot bridges, grab fuel drums,\nsteer around the islands. Same river as 1982 — every run.\nHow far can you get?"
	_start_pulse()


func show_paused() -> void:
	mode = "paused"
	_visible(true)
	_title.text = "PAUSED"
	_subtitle.text = ""
	_prompt.text = "PRESS P OR ESC TO RESUME"
	_best_line.text = ""
	_help.text = ""
	_stop_pulse()


func show_game_over(score: int, best: int, is_record: bool) -> void:
	mode = "gameover"
	_visible(true)
	_title.text = "GAME OVER"
	_subtitle.text = "FINAL SCORE  %d" % score
	_prompt.text = "PRESS ENTER OR CLICK TO FLY AGAIN"
	if is_record:
		_best_line.text = "NEW RECORD!"
	else:
		_best_line.text = "BEST  %d" % best
	_help.text = ""
	_start_pulse()


func hide_all() -> void:
	mode = "none"
	_visible(false)
	_stop_pulse()


func _visible(on: bool) -> void:
	_dim.visible = on
	_box.visible = on


func _start_pulse() -> void:
	_stop_pulse()
	_prompt.modulate.a = 1.0
	_pulse = create_tween()
	_pulse.set_loops()
	_pulse.tween_property(_prompt, "modulate:a", 0.35, 0.7).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(_prompt, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE)


func _stop_pulse() -> void:
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
	_pulse = null
	if _prompt != null:
		_prompt.modulate.a = 1.0


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l