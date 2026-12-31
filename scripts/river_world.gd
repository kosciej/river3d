class_name RiverWorld
extends Node3D

# ---------------------------------------------------------------------------
# Streams terrain chunks ahead of the player and recycles them behind, keeps
# the animated water plane glued under the aircraft, and feeds the water
# shader a 1-D lookup of the 1982 river's per-slice half-width (the channel
# shape lives on the CPU — River1982/RiverShape — so the GPU just samples it).
# ---------------------------------------------------------------------------

const HW_TEX_N := 256          # width samples across the streamed window
const HW_ZSPAN := 2560.0       # metres covered by the texture (±1280 around jet)
const HW_REFRESH_DZ := 10.0    # refresh the width texture after this much Z travel
const HW_REFRESH_INTERVAL_MS := 100  # ... or at most this often (10 Hz)

var _chunks := {}          # chunk_index -> TerrainChunk
var _next_z_far := 0.0     # Z of the next chunk to build (counts down)
var _chunk_counter := 0
var _water_mi: MeshInstance3D
var _water_mat: ShaderMaterial
var _cloud_mi: MeshInstance3D
var _ring_root: Node3D
var _hw_img: Image
var _hw_tex: ImageTexture
var _hw_last_zmin := 1.0e18  # zmin of the last width refresh (sentinel: force first)
var _hw_last_msec := -1000000


func _ready() -> void:
	_water_mi = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	# large enough to always cover the streamed view distance
	pm.size = Vector2(2400.0, 2400.0)
	_water_mi.mesh = pm
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://scripts/water.gdshader")
	_hw_img = Image.create(HW_TEX_N, 1, false, Image.FORMAT_R8)
	_hw_tex = ImageTexture.create_from_image(_hw_img)
	_water_mat.set_shader_parameter("u_hw", _hw_tex)
	_water_mat.set_shader_parameter("u_zspan", HW_ZSPAN)
	_water_mi.material_override = _water_mat
	add_child(_water_mi)
	_water_mi.global_position = Vector3.ZERO
	# High cloud sheet, kept above the valley and centred on the player.
	_cloud_mi = MeshInstance3D.new()
	var cm := PlaneMesh.new()
	cm.size = Vector2(3200.0, 3200.0)
	_cloud_mi.mesh = cm
	var cloud_mat := ShaderMaterial.new()
	cloud_mat.shader = load("res://scripts/clouds.gdshader")
	_cloud_mi.material_override = cloud_mat
	add_child(_cloud_mi)
	# Distant mountain ring: 16 fogged silhouettes on a 1050 m circle that
	# follows the player, so the valley never ends in empty sky.
	_ring_root = Node3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 130.0
	cone.height = 190.0
	cone.radial_segments = 7
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("5f6a6e")
	ring_mat.roughness = 1.0
	for i in 16:
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = ring_mat
		var ang := TAU * float(i) / 16.0
		mi.position = Vector3(cos(ang) * 1050.0, 55.0, sin(ang) * 1050.0)
		var s := 0.7 + 0.6 * float((i * 7) % 5) / 4.0
		mi.scale = Vector3(s, 1.0 + 0.4 * float((i * 3) % 4) / 3.0, s)
		_ring_root.add_child(mi)
	add_child(_ring_root)


## Call every frame with the player position.
## Builds at most one new chunk per call: VIEW_DIST (950 m) is ~6 chunks
## ahead, so the remaining chunks are filled in over subsequent frames long
## before the player reaches them (chunk 160 m, speed <= 95 m/s).
func update(player_pos: Vector3) -> void:
	if _next_z_far > player_pos.z - Tune.VIEW_DIST:
		_next_z_far -= Tune.CHUNK_LEN
		var idx := _chunk_counter
		_chunk_counter += 1
		var chunk := TerrainChunk.build(idx, _next_z_far)
		add_child(chunk)
		_chunks[idx] = chunk
	var cutoff := player_pos.z + Tune.BEHIND_RECYCLE
	for idx in _chunks.keys():
		var ch: TerrainChunk = _chunks[idx]
		if ch.z_far + Tune.CHUNK_LEN > cutoff:
			ch.queue_free()
			_chunks.erase(idx)
	_water_mi.global_position = Vector3(player_pos.x, 0.0, player_pos.z)
	if _cloud_mi != null:
		_cloud_mi.global_position = Vector3(player_pos.x, 175.0, player_pos.z)
	if _ring_root != null:
		_ring_root.global_position = Vector3(player_pos.x, 0.0, player_pos.z)
	_refresh_widths(player_pos.z)


## Sample the analytic river into the width lookup texture for the shader.
## Throttled: only rebuilds the 256-sample texture when the window has moved
## at least HW_REFRESH_DZ since the last refresh, or HW_REFRESH_INTERVAL_MS
## has elapsed — whichever comes first. Skipped frames leave the previous
## texture/parameter values untouched.
func _refresh_widths(pz: float) -> void:
	var zmin := pz - HW_ZSPAN * 0.5
	var now := Time.get_ticks_msec()
	if absf(zmin - _hw_last_zmin) < HW_REFRESH_DZ and now - _hw_last_msec < HW_REFRESH_INTERVAL_MS:
		return
	_hw_last_zmin = zmin
	_hw_last_msec = now
	var step := HW_ZSPAN / float(HW_TEX_N - 1)
	for i in HW_TEX_N:
		var v := RiverShape.half_width(zmin + float(i) * step)
		_hw_img.set_pixel(i, 0, Color(clampf(v / 64.0, 0.0, 1.0), 0.0, 0.0, 1.0))
	_hw_tex.update(_hw_img)
	_water_mat.set_shader_parameter("u_zmin", zmin)


## Wipe everything and restart streaming around a position (new run).
func rebuild_around(pos: Vector3) -> void:
	for idx in _chunks.keys():
		_chunks[idx].queue_free()
	_chunks.clear()
	_chunk_counter = 0
	_next_z_far = pos.z + Tune.CHUNK_LEN * 2.0
	_hw_last_zmin = 1.0e18  # force a width refresh for the new window
	_hw_last_msec = -1000000
	update(pos)  # builds only the first chunk; update() fills in the rest


func set_run_offset(off: float) -> void:
	RiverShape.run_offset = off  # decoration seeds only; the channel is fixed