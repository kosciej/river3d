class_name EntityBase
extends Node3D

# ---------------------------------------------------------------------------
# Common behaviour for everything floating on (or flying over) the river:
# sensor area, hit points, death announcement, primitive-mesh helpers.
# Subclasses override _configure() / _build_visual() / _step() / make_shape().
# ---------------------------------------------------------------------------

signal died(entity)          # emitted once when destroyed or collected

var kind := "base"
var points := 0.0
var hp := 1
var dead := false
var radius := 3.0
var fx_scale := 1.0
var spawn_z := 0.0           # world Z where the spawner wants this entity
var spawn_x := NAN           # world X from the 1982 block draw (NAN = self-place)
var spawn_dir := 1           # initial travel direction from the ROM draw (±1)
var enemy_level := 1         # 1982 section level: 1 = movers idle, 2 = planes only, 3+ = all

var player: Node3D = null
var rng: RandomNumberGenerator = null
var area: Area3D = null

var _t := 0.0


## Called by the spawner right after construction, BEFORE add_child().
func setup(pl: Node3D, rg: RandomNumberGenerator, z: float) -> void:
	player = pl
	rng = rg
	spawn_z = z


## ROM movement gate: at level 1 nothing moves, at level 2 only planes fly,
## from level 3 the whole river patrols (Jentzsch disassembly, .loopEnemies).
func _movers_run() -> bool:
	if enemy_level >= 3:
		return true
	if enemy_level == 2:
		return kind == "plane"
	return false


## Yaws the node so its nose (-Z) points along `dir` (+1 = starboard/+X),
## the 3D equivalent of the ROM's REFP1 sprite flip on DIRECTION_FLAG.
## Returns the signed turn rate so hulls can bank into the swing.
func _face_heading(dir: float, delta: float) -> float:
	var target := -PI * 0.5 * (1.0 if dir >= 0.0 else -1.0)
	var diff := wrapf(target - rotation.y, -PI, PI)
	var turn := clampf(diff * Tune.ENEMY_TURN_RATE, -Tune.ENEMY_TURN_RATE, Tune.ENEMY_TURN_RATE)
	rotation.y += turn * delta
	return turn


func _ready() -> void:
	_configure()
	_build_area()
	_build_visual()


func _configure() -> void:
	pass


func _build_visual() -> void:
	pass


func _build_area() -> void:
	area = Area3D.new()
	add_child(area)
	var cs := CollisionShape3D.new()
	cs.shape = make_shape()
	cs.position = shape_offset()
	area.add_child(cs)
	area.collision_layer = layer_bits()
	area.collision_mask = Tune.L_BULLET | Tune.L_PLAYER
	area.area_entered.connect(_on_area_entered)


## Shifts the collision shape upward so water-level entities can actually be
## hit by (or hit) a jet cruising at Tune.ALTITUDE.
func shape_offset() -> Vector3:
	return Vector3.ZERO


func layer_bits() -> int:
	return Tune.L_ENEMY


func make_shape() -> Shape3D:
	var s := SphereShape3D.new()
	s.radius = radius
	return s


func _on_area_entered(_other: Area3D) -> void:
	pass


func _physics_process(delta: float) -> void:
	if dead:
		return
	_t += delta
	_step(delta)


func _step(_delta: float) -> void:
	pass


func take_hit() -> void:
	if dead:
		return
	hp -= 1
	if PlayerCraft.smoke_debug:
		print("[DBG] take_hit %s hp=%d at z=%.0f dx_from_player=%+.1f" % [
			kind, hp, spawn_z, global_position.x - (player.global_position.x if player != null else 0.0)])
	if hp <= 0:
		die()
	else:
		Synth.sfx("hit")
		Fx.flash(get_parent(), global_position, Color(1.0, 0.9, 0.6), 0.12)


func die() -> void:
	if dead:
		return
	dead = true
	Fx.explosion(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), fx_scale)
	var sfx := _death_sfx()
	if sfx != "":
		Synth.sfx(sfx)
	died.emit(self)
	queue_free.call_deferred()


func _death_sfx() -> String:
	return "boom_small"


# -- mesh helpers -------------------------------------------------------------

static var _panel_normal_tex: ImageTexture

# Procedural panel-line normal map (64x64, tiled): shallow grooves on a
# 16 px grid, so painted-metal hulls catch light with panel breaks
# instead of reading as featureless boxes. Generated once at boot.
static func _panel_normal_texture() -> ImageTexture:
	if _panel_normal_tex != null:
		return _panel_normal_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			# Base normal = up; grooves darken one channel and tilt the
			# others, giving a shallow bevel along panel seams.
			var gx := 0.0
			var gy := 0.0
			if x % 16 == 0:
				gx = 0.35
			if y % 16 == 0:
				gy = 0.35
			var nz := sqrt(maxf(1.0 - gx * gx - gy * gy, 0.0))
			img.set_pixel(x, y, Color(0.5 + gx * 0.5, 0.5 + gy * 0.5, nz, 1.0))
	_panel_normal_tex = ImageTexture.create_from_image(img)
	return _panel_normal_tex


static func _mat(color: Color, unshaded := false, metallic := 0.0, roughness := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if metallic > 0.1 and not unshaded:
		m.normal_texture = _panel_normal_texture()
		m.normal_scale = 0.35
		m.uv1_scale = Vector3(2.0, 2.0, 2.0)
	if unshaded and "shading_mode" in m:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## Fuselage: a rounded nose-to-tail body generated as an ArrayMesh from a
## radius profile (no LatheMesh in this build), axis rotated to -Z.
static func _fuselage_mesh() -> ArrayMesh:
	var profile := [Vector2(0.02, 0.0), Vector2(0.42, 0.8), Vector2(0.68, 1.6),
			Vector2(0.72, 3.0), Vector2(0.55, 4.2), Vector2(0.34, 4.8)]
	var sides := 14
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for pi in profile.size():
		var r: float = profile[pi].x
		var y: float = profile[pi].y
		for s in sides:
			var a := TAU * float(s) / float(sides)
			verts.append(Vector3(cos(a) * r, y, sin(a) * r))
			normals.append(Vector3(cos(a), 0.15, sin(a)).normalized())
	for pi in profile.size() - 1:
		for s in sides:
			var a := pi * sides + s
			var b := pi * sides + (s + 1) % sides
			var c := (pi + 1) * sides + s
			var d := (pi + 1) * sides + (s + 1) % sides
			indices.append_array([a, c, b, b, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _lathe(parent: Node3D, pos: Vector3, color: Color,
		metallic := 0.55, roughness := 0.4) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _fuselage_mesh()
	mi.material_override = _mat(color, false, metallic, roughness)
	mi.rotation_degrees.x = -90.0  # profile +Y -> nose at -Z
	mi.scale = Vector3(1.3, 0.95, 1.0)
	mi.position = pos
	parent.add_child(mi)
	return mi


## Turn an existing canopy mesh into real glass: translucent, near-mirror
## specular, no panel normal (glass is smooth).
func _make_glass(mi: MeshInstance3D) -> void:
	var m := mi.material_override as StandardMaterial3D
	if m == null:
		return
	m.albedo_color.a = 0.55
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic = 0.1
	m.specular = 1.0
	m.normal_texture = null


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color,
		metallic := 0.0, roughness := 0.9) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color, false, metallic, roughness)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, height: float, pos: Vector3, color: Color,
		metallic := 0.0, roughness := 0.9) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = height
	mi.mesh = cm
	mi.material_override = _mat(color, false, metallic, roughness)
	mi.position = pos
	parent.add_child(mi)
	return mi