class_name TerrainChunk
extends Node3D

# ---------------------------------------------------------------------------
# One strip of valley terrain, built as a single flat-shaded mesh from the
# analytic RiverShape functions, with trees/rocks baked into the same mesh.
# Chunks are pure functions of (index, z_far, run seed) so recycling is free.
# ---------------------------------------------------------------------------

const DZ := 8.0                     # row spacing along Z
const ROWS := int(Tune.CHUNK_LEN / DZ) + 1   # 21 rows incl. both ends

var z_far := 0.0                    # most-negative Z of this chunk
var chunk_index := 0

static var _cols := PackedFloat32Array()
static var _terrain_mat: StandardMaterial3D


static func build(chunk_index_: int, z_far_: float) -> TerrainChunk:
	var c := TerrainChunk.new()
	c.chunk_index = chunk_index_
	c.z_far = z_far_
	c.position = Vector3(0.0, 0.0, z_far_)
	c._generate()
	return c


func _generate() -> void:
	var cols := _columns()
	var nc := cols.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# -- terrain faces --------------------------------------------------------
	for r in range(ROWS - 1):
		var za_local := float(r) * DZ
		var zb_local := za_local + DZ
		var za_world := z_far + za_local
		var zb_world := z_far + zb_local
		for ci in range(nc - 1):
			var xa := cols[ci]
			var xb := cols[ci + 1]
			var h00 := RiverShape.terrain_height(xa, za_world)
			var h10 := RiverShape.terrain_height(xb, za_world)
			var h11 := RiverShape.terrain_height(xb, zb_world)
			var h01 := RiverShape.terrain_height(xa, zb_world)
			var p00 := Vector3(xa, h00, za_local)
			var p10 := Vector3(xb, h10, za_local)
			var p11 := Vector3(xb, h11, zb_local)
			var p01 := Vector3(xa, h01, zb_local)
			_emit_tri(st, p00, p10, p11, _face_color((xa + xb) * 0.5, za_world, (h00 + h10 + h11) / 3.0, ci * 2 + r))
			_emit_tri(st, p00, p11, p01, _face_color((xa + xb) * 0.5, zb_world, (h00 + h11 + h01) / 3.0, ci * 2 + r + 1))

	# -- baked props (trees & boulders) --------------------------------------
	var planted := 0
	var stride := 2
	for r in range(1, ROWS - 1, stride):
		var zw := z_far + float(r) * DZ
		for ci in range(1, nc - 1, stride):
			var x := cols[ci]
			var d := absf(x - RiverShape.center_x(zw))
			var hw := RiverShape.half_width(zw)
			var tdist := d - hw
			if tdist < 8.0 or tdist > 70.0 or planted >= 26:
				continue
			var h := RiverShape.terrain_height(x, zw)
			if h < 1.0 or h > 14.0:
				continue
			var pr := RandomNumberGenerator.new()
			pr.seed = _cell_seed(int(x), int(zw), chunk_index)
			var density := RiverShape.smooth_noise2(x * 0.05 + 7.0, zw * 0.05)
			if density > 0.52 and pr.randf() < 0.55:
				planted += 1
				var th := rand_from(pr, 4.5, 8.0)
				var tr := rand_from(pr, 1.3, 2.3)
				var tcol := Tune.COL_TREE.lerp(Tune.COL_TREE_LIGHT, pr.randf())
				_add_cone(st, Vector3(x, h - 0.3, zw - z_far), tr, th, 7, tcol)
				if pr.randf() < 0.3:
					_add_cone(st, Vector3(x, h + th * 0.45, zw - z_far), tr * 0.62, th * 0.6, 7, tcol.lightened(0.08))
			elif h > 9.0 and pr.randf() < 0.3:
				planted += 1
				_add_cone(st, Vector3(x, h - 0.2, zw - z_far), rand_from(pr, 1.4, 2.8),
						rand_from(pr, 0.9, 1.8), 6, Tune.COL_ROCK.darkened(0.1))

	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material()
	add_child(mi)


# -- helpers ------------------------------------------------------------------

func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.y < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	n = n.normalized()
	# Slope-aware shading: steep faces read as exposed rock regardless of
	# height, gentle faces keep their biome colour. This is what separates
	# a bank from a mountain when the sun rakes across it.
	var steep = clampf((0.88 - n.y) * 1.6, 0.0, 0.7)
	col = col.lerp(Tune.COL_ROCK, steep)
	col *= 1.0 - steep * 0.35
	_push_v(st, a, n, col)
	_push_v(st, b, n, col)
	_push_v(st, c, n, col)


func _push_v(st: SurfaceTool, p: Vector3, n: Vector3, col: Color) -> void:
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(p)


func _add_cone(st: SurfaceTool, center: Vector3, radius: float, height: float,
		seg: int, col: Color) -> void:
	var apex := center + Vector3(0.0, height, 0.0)
	var prev := center + Vector3(cos(0.0) * radius, 0.0, sin(0.0) * radius)
	for i in range(1, seg + 1):
		var ang := TAU * float(i) / float(seg)
		var cur := center + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		var mid_radial := ((prev + cur) * 0.5 - center)
		mid_radial.y = 0.0
		var n := (cur - prev).cross(apex - prev)
		if n.dot(mid_radial) < 0.0:
			var tmp := cur
			cur = prev
			prev = tmp
			n = -n
		_push_v(st, prev, n.normalized(), col)
		_push_v(st, cur, n.normalized(), col)
		_push_v(st, apex, n.normalized(), col)
		prev = cur


func _face_color(x: float, z: float, h: float, salt: int) -> Color:
	var tdist := absf(x - RiverShape.center_x(z)) - RiverShape.half_width(z)
	var col: Color
	if h < -0.4:
		col = Tune.COL_WATER_DEEP.lerp(Tune.COL_WATER_SHALLOW, clampf((h + 2.6) / 2.2, 0.0, 1.0))
	else:
		if tdist < 6.0:
			col = Tune.COL_SAND
		else:
			var g := RiverShape.smooth_noise2(x * 0.045 + 3.1, z * 0.045)
			var g2 := RiverShape.smooth_noise2(x * 0.13 + 11.7, z * 0.13)
			col = Tune.COL_GRASS.lerp(Tune.COL_GRASS_DARK, g)
			# Dry grass patches at fine scale, so the valley floor is
			# mottled like real terrain instead of a flat wash.
			col = col.lerp(Color("8a8a4a"), clampf((g2 - 0.62) * 2.2, 0.0, 0.45))
			if h > 12.0:
				col = col.lerp(Tune.COL_ROCK, clampf((h - 12.0) / 10.0, 0.0, 1.0))
			if tdist > 30.0:
				col = col.lerp(Tune.COL_MOUNTAIN, clampf((tdist - 30.0) / 50.0, 0.0, 1.0))
	var j := 0.92 + 0.16 * RiverShape._hash2(int(x) * 3 + salt, int(z))
	return col * j


static func _columns() -> PackedFloat32Array:
	if _cols.size() > 0:
		return _cols
	var arr := PackedFloat32Array()
	arr.append(0.0)
	var inner := [4.5, 9.0, 13.5, 18.0, 23.0, 28.0, 34.0, 40.0, 47.0, 55.0, 64.0]
	var outer := [78.0, 96.0, 116.0, 140.0, 170.0, 205.0, 245.0]
	for v in inner:
		arr.append(v)
		arr.append(-v)
	for v in outer:
		arr.append(v)
		arr.append(-v)
	arr.sort()
	_cols = arr
	return _cols


static func _material() -> StandardMaterial3D:
	if _terrain_mat == null:
		_terrain_mat = StandardMaterial3D.new()
		_terrain_mat.vertex_color_use_as_albedo = true
		_terrain_mat.roughness = 0.95
		_terrain_mat.metallic = 0.0
		_terrain_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		_terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _terrain_mat


static func _cell_seed(x: int, z: int, chunk_idx: int) -> int:
	return (x * 73856093) ^ (z * 19349663) ^ (chunk_idx * 83492791) ^ int(RiverShape.run_offset * 13.0)


static func rand_from(rng: RandomNumberGenerator, a: float, b: float) -> float:
	return a + rng.randf() * (b - a)
