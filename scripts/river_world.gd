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

var _chunks := {}          # chunk_index -> TerrainChunk
var _next_z_far := 0.0     # Z of the next chunk to build (counts down)
var _chunk_counter := 0
var _water_mi: MeshInstance3D
var _water_mat: ShaderMaterial
var _hw_img: Image
var _hw_tex: ImageTexture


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


## Call every physics frame with the player position.
func update(player_pos: Vector3) -> void:
	while _next_z_far > player_pos.z - Tune.VIEW_DIST:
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
	_refresh_widths(player_pos.z)


## Sample the analytic river into the width lookup texture for the shader.
func _refresh_widths(pz: float) -> void:
	var zmin := pz - HW_ZSPAN * 0.5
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
	update(pos)


func set_run_offset(off: float) -> void:
	RiverShape.run_offset = off  # decoration seeds only; the channel is fixed