class_name RiverShape
extends RefCounted

# ---------------------------------------------------------------------------
# The river geometry now comes from the ORIGINAL 1982 algorithm (River1982):
# the $A814 LFSR walks 16-block sections; each block's pattern id sets the
# channel half-width, island flags raise a central mound, and the last block
# of every section is a bridge. Same seed -> same river every run, exactly
# like the cartridge. Terrain generation, collision, spawning and AI all
# sample these same pure functions, so everything always agrees.
# Forward direction is -Z; larger Z means "behind" the player.
# ---------------------------------------------------------------------------

static var run_offset := 0.0  # kept for decoration seeds only; the channel is fixed
# block index -> Vector2i(first, last) of its island run. Deterministic
# (fixed seed, reset() regenerates the identical river), so entries never
# need invalidation; a miss simply rescans. Bounded by _prune_island_runs.
static var _island_runs := {}


## The Atari playfield was mirrored, so the original river never wandered:
## it is centred on x = 0. Width and islands carry the shape.
static func center_x(_z: float) -> float:
	return 0.0


## Channel half-width: per-block width from the 1982 generator, held constant
## through the block and ramped into the next one across its last stretch
## (the ROM's bank patterns ramp within a block too).
static func half_width(z: float) -> float:
	var f := -z / River1982.BLOCK_M
	var i := maxi(0, int(floor(f)))
	var t := f - float(i)
	var w0 := River1982.half_width_for(int(River1982.block(i).pattern))
	var w1 := River1982.half_width_for(int(River1982.block(i + 1).pattern))
	return lerpf(w0, w1, smoothstep(0.7, 1.0, t))


## Half-width of the island mound at z (0 where there is no island).
## Consecutive island blocks form one continuous mound, tapered only at the
## true ends of the island run.
static func island_hw(z: float) -> float:
	var f := -z / River1982.BLOCK_M
	var i := maxi(0, int(floor(f)))
	if not bool(River1982.block(i).island):
		return 0.0
	var a := i
	var b := i
	if _island_runs.has(i):
		var run: Vector2i = _island_runs[i]
		a = run.x
		b = run.y
	else:
		while a > 0 and bool(River1982.block(a - 1).island):
			a -= 1
		while bool(River1982.block(b + 1).island):
			b += 1
		_island_runs[i] = Vector2i(a, b)
		_prune_island_runs(i)
	var taper := smoothstep(0.0, 0.25, f - float(a)) * smoothstep(0.0, 0.25, float(b) + 1.0 - f)
	# the mound is sized by the room available: narrow channels stay island-free
	# so both side passages remain flyable
	var ih := clampf((half_width(z) - 13.0) * 0.55, 0.0, 4.5) * taper
	return ih if ih > 0.8 else 0.0


## Drop cached runs far behind the current block once the cache grows large.
## A dropped entry is recomputed on next use, so this only affects speed.
static func _prune_island_runs(i: int) -> void:
	if _island_runs.size() <= 8192:
		return
	var cutoff := i - 3200  # 200 sections, matching River1982's keep window
	for key in _island_runs.keys():
		if int(key) < cutoff:
			_island_runs.erase(key)


## Height of the solid ground/waterbed at (x, z). Water level is y = 0.
## Anything above ~0.5 is land: touching it crashes the plane.
static func terrain_height(x: float, z: float) -> float:
	var d := absf(x - center_x(z))
	var hw := half_width(z)
	if d < hw:
		var ih := island_hw(z)
		if ih > 0.0 and d < ih:
			# island mound: rises out of the river, fatal to touch
			var t := clampf(1.0 - d / ih, 0.0, 1.0)
			return -1.2 + 4.4 * smoothstep(0.0, 0.4, t)
		# river bed, gently rippled, always below the waterline
		return -2.6 + 0.35 * sin(x * 0.7 + z * 0.35)
	var t := d - hw  # distance past the bank edge
	if t < 6.0:
		# sandy shore ramping up out of the water
		return lerpf(-2.6, 0.8, t / 6.0)
	# land rising into hills, then into mountains further out
	var hill_a := smooth_noise2(x * 0.02, z * 0.02) * 4.0
	var hill_b := smooth_noise2(x * 0.007, z * 0.007) * 9.0
	var relief := (hill_a + hill_b) * smoothstep(6.0, 26.0, t)
	var mountain := smoothstep(34.0, 135.0, t) * (26.0 + 36.0 * smooth_noise2(x * 0.004 + 9.0, z * 0.004))
	return 0.8 + relief + mountain


# -- value noise -------------------------------------------------------------

static func _hash2(ix: int, iz: int) -> float:
	var n: int = ix * 374761393 + iz * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / float(0x7fffffff)


static func smooth_noise2(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1, iz)
	var c := _hash2(ix, iz + 1)
	var d := _hash2(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)  # 0..1