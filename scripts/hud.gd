class_name HUD
extends CanvasLayer

# ---------------------------------------------------------------------------
# Heads-up display drawn entirely in code: score/best/combo (top-left),
# lives + mute hint (top-right), fuel gauge (bottom-left), speed (bottom-
# right), centre banners and projected score popups.
# ---------------------------------------------------------------------------

var _score_label: Label
var _best_label: Label
var _combo_label: Label
var _speed_label: Label
var _mute_label: Label
var _lives: LifeIcons
var _fuel_bar: FuelBar
var _fuel_text: Label
var _banner_box: Control
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween
var _popups := 0
# Last rendered values; update() only touches a control when its value
# actually changed (or on the first call, when nothing is cached yet).
var _hud_primed := false
var _last_score := -1
var _last_best := -1
var _last_combo_visible := false
var _last_combo_text := ""
var _last_speed_text := ""
var _last_muted := false
var _last_lives := -1
var _last_fuel_pct := -1.0
var _last_fuel_text := ""

const ACCENT := Color("ffb347")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_score_label = _make_label(34, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_score_label.offset_left = 24.0
	_score_label.offset_top = 16.0
	_score_label.offset_right = 420.0
	_score_label.offset_bottom = 60.0
	root.add_child(_score_label)

	_best_label = _make_label(17, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_LEFT)
	_best_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_best_label.offset_left = 25.0
	_best_label.offset_top = 56.0
	_best_label.offset_right = 420.0
	_best_label.offset_bottom = 80.0
	root.add_child(_best_label)

	_combo_label = _make_label(22, ACCENT, HORIZONTAL_ALIGNMENT_LEFT)
	_combo_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_combo_label.offset_left = 25.0
	_combo_label.offset_top = 82.0
	_combo_label.offset_right = 420.0
	_combo_label.offset_bottom = 108.0
	_combo_label.visible = false
	root.add_child(_combo_label)

	_speed_label = _make_label(19, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	_speed_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed_label.offset_left = -260.0
	_speed_label.offset_top = -44.0
	_speed_label.offset_right = -24.0
	_speed_label.offset_bottom = -16.0
	root.add_child(_speed_label)

	_mute_label = _make_label(15, Color(1, 0.6, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
	_mute_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_mute_label.offset_left = -260.0
	_mute_label.offset_top = 52.0
	_mute_label.offset_right = -24.0
	_mute_label.offset_bottom = 74.0
	_mute_label.text = "SOUND OFF  [M]"
	_mute_label.visible = false
	root.add_child(_mute_label)

	_lives = LifeIcons.new()
	_lives.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_lives.offset_left = -150.0
	_lives.offset_top = 18.0
	_lives.offset_right = -24.0
	_lives.offset_bottom = 46.0
	root.add_child(_lives)

	_fuel_bar = FuelBar.new()
	_fuel_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_fuel_bar.offset_left = 24.0
	_fuel_bar.offset_top = -40.0
	_fuel_bar.offset_right = 264.0
	_fuel_bar.offset_bottom = -22.0
	root.add_child(_fuel_bar)

	_fuel_text = _make_label(15, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_fuel_text.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_fuel_text.offset_left = 26.0
	_fuel_text.offset_top = -62.0
	_fuel_text.offset_right = 300.0
	_fuel_text.offset_bottom = -42.0
	root.add_child(_fuel_text)

	_banner_box = Control.new()
	_banner_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -400.0
	_banner_box.offset_top = 120.0
	_banner_box.offset_right = 400.0
	_banner_box.offset_bottom = 230.0
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_banner_box)

	_banner_title = _make_label(46, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_banner_title.offset_top = 0.0
	_banner_title.offset_bottom = 56.0
	_banner_title.offset_left = 0.0
	_banner_title.offset_right = 800.0
	_banner_box.add_child(_banner_title)

	_banner_sub = _make_label(20, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	_banner_sub.offset_top = 60.0
	_banner_sub.offset_bottom = 92.0
	_banner_sub.offset_left = 0.0
	_banner_sub.offset_right = 800.0
	_banner_box.add_child(_banner_sub)

	_banner_box.modulate.a = 0.0


func update(_delta: float, player: PlayerCraft, game: Node) -> void:
	var force := not _hud_primed
	_hud_primed = true
	var score := int(game.score)
	if force or score != _last_score:
		_last_score = score
		_score_label.text = "SCORE  %d" % score
	var best := int(game.best)
	if force or best != _last_best:
		_last_best = best
		_best_label.text = "BEST  %d" % best
	var combo_visible: bool = game.combo > 1
	if force or combo_visible != _last_combo_visible:
		_last_combo_visible = combo_visible
		_combo_label.visible = combo_visible
	if combo_visible:
		var combo_text := "CHAIN  x%d" % int(game.combo)
		if force or combo_text != _last_combo_text:
			_last_combo_text = combo_text
			_combo_label.text = combo_text
	var speed_text := "%d m/s   THRUST %d%%" % [
			int(player.speed_now), int(round(player.throttle_norm() * 100.0))]
	if force or speed_text != _last_speed_text:
		_last_speed_text = speed_text
		_speed_label.text = speed_text
	var muted := bool(game.muted)
	if force or muted != _last_muted:
		_last_muted = muted
		_mute_label.visible = muted
	var lives := int(game.lives)
	if force or lives != _last_lives:
		_last_lives = lives
		_lives.lives = lives
		_lives.queue_redraw()
	var pct := clampf(player.fuel / Tune.FUEL_MAX, 0.0, 1.0)
	if force or pct != _last_fuel_pct:
		_last_fuel_pct = pct
		_fuel_bar.pct = pct
		_fuel_bar.queue_redraw()
	var fuel_text := "FUEL  %d%%" % int(round(pct * 100.0))
	if not player.engine_on and player.alive:
		fuel_text = "OUT OF FUEL — GLIDING!"
	if force or fuel_text != _last_fuel_text:
		_last_fuel_text = fuel_text
		_fuel_text.text = fuel_text


func show_banner(title: String, sub := "", dur := 2.2) -> void:
	_banner_title.text = title
	_banner_sub.text = sub
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_box.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(dur)
	_banner_tween.tween_property(_banner_box, "modulate:a", 0.0, 0.5)


func popup(world_pos: Vector3, text: String, color := ACCENT) -> void:
	if _popups >= 14:
		return
	var cam3d := get_viewport().get_camera_3d()
	if cam3d == null:
		return
	var sp: Vector2 = cam3d.unproject_position(world_pos)
	var lbl := _make_label(20, color, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.offset_left = sp.x - 60.0
	lbl.offset_top = sp.y - 14.0
	lbl.offset_right = sp.x + 60.0
	lbl.offset_bottom = sp.y + 12.0
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lbl)
	_popups += 1
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 46.0, 0.9)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.9).set_delay(0.25)
	tw.chain().tween_callback(func() -> void:
		_popups -= 1
		lbl.queue_free())


func _make_label(size: int, color: Color, align: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ============================================================================
# Inner widgets
# ============================================================================

class LifeIcons extends Control:
	var lives := 3

	func _draw() -> void:
		for i in lives:
			var x := size.x - 26.0 - float(i) * 26.0
			var pts := PackedVector2Array([
				Vector2(x, 4.0),
				Vector2(x + 18.0, 12.0),
				Vector2(x, 20.0),
				Vector2(x + 5.0, 12.0),
			])
			draw_polygon(pts, PackedColorArray([Tune.COL_ACCENT.lerp(Color.WHITE, 0.25)]))


class FuelBar extends Control:
	var pct := 1.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.1, 0.85), true)
		var fill_col: Color
		if pct > 0.55:
			fill_col = Color("6fce62")
		elif pct > 0.28:
			fill_col = Color("e8c545")
		else:
			fill_col = Color("e05545")
		var w := (size.x - 6.0) * clampf(pct, 0.0, 1.0)
		if w > 1.0:
			draw_rect(Rect2(Vector2(3.0, 3.0), Vector2(w, size.y - 6.0)), fill_col, true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.5), false, 2.0)