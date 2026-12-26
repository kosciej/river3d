class_name RiverShape
extends RefCounted

# ---------------------------------------------------------------------------
# The river is a pure deterministic function of world Z (plus a per-run phase
# offset). Terrain generation, collision, spawning and AI all sample these
# same functions, so everything always agrees — no seams, no desyncs.
# Forward direction is -Z; larger Z means "behind" the player.
# ---------------------------------------------------------------------------

static var run_offset := 0.0  # set once per run for variety; 0 on boot


static func _zz(z: float) -> float:
	return z + run_offset


static func center_x(z: float) -> float:
	var t := _zz(z)
	return 34.0 * sin(t * 0.0042) \
		+ 20.0 * sin(t * 0.0011 + 1.7) \
		+ 9.0 * sin(t * 0.0105 + 0.6)


static func half_width(z: float) -> float:
	var t := _zz(z)
	var w := 26.0 + 9.0 * sin(t * 0.0031 + 2.1) + 5.0 * sin(t * 0.0087 + 0.4)
	return clampf(w, 11.0, 45.0)


## Height of the solid ground/waterbed at (x, z). Water level is y = 0.
## Anything above ~0.5 is land: touching it crashes the plane.
static func terrain_height(x: float, z: float) -> float:
	var d := absf(x - center_x(z))
	var hw := half_width(z)
	if d < hw:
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