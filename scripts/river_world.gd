class_name RiverWorld
extends Node3D

# ---------------------------------------------------------------------------
# Streams terrain chunks ahead of the player and recycles them behind, and
# keeps the animated water plane glued under the aircraft.
# ---------------------------------------------------------------------------

var _chunks := {}          # chunk_index -> TerrainChunk
var _next_z_far := 0.0     # Z of the next chunk to build (counts down)
var _chunk_counter := 0
var _water_mi: MeshInstance3D
var _water_mat: ShaderMaterial


func _ready() -> void:
	_water_mi = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	# large enough to always cover the streamed view distance
	pm.size = Vector2(2400.0, 2400.0)
	_water_mi.mesh = pm
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://scripts/water.gdshader")
	_water_mi.material_override = _water_mat
	_water_mi.position = Vector3(0.0, 0.0, 0.0)
	add_child(_water_mi)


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


## Wipe everything and restart streaming around a position (new run).
func rebuild_around(pos: Vector3) -> void:
	for idx in _chunks.keys():
		_chunks[idx].queue_free()
	_chunks.clear()
	_chunk_counter = 0
	_next_z_far = pos.z + Tune.CHUNK_LEN * 2.0
	update(pos)


func set_run_offset(off: float) -> void:
	RiverShape.run_offset = off
	if _water_mat != null:
		_water_mat.set_shader_parameter("u_off", off)