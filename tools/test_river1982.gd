extends SceneTree

# Headless verification of the 1982 generator port:
#   Godot --headless --path . --script res://tools/test_river1982.gd

const R := preload("res://scripts/river_1982.gd")

var _fails := 0


func _init() -> void:
	_test_lfsr()
	_test_structure()
	_test_determinism()
	print("RESULT: %s" % ("ALL PASS" if _fails == 0 else "%d FAILURE(S)" % _fails))
	quit(0 if _fails == 0 else 1)


func _fail(msg: String) -> void:
	_fails += 1
	print("FAIL: %s" % msg)


func _test_lfsr() -> void:
	var s := 0xA814
	var seen := {}
	var steps := 0
	var cyclic := false
	while steps < 70000:
		var hi := (s >> 8) & 0xFF
		var fb := ((((hi << 3) & 0xFF) ^ hi) >> 7) & 1
		s = ((s << 1) | fb) & 0xFFFF
		steps += 1
		if s == 0xA814:
			cyclic = true
			break
		if seen.has(s):
			break
		seen[s] = true
	if not cyclic or steps != 57337:
		_fail("LFSR period %d cyclic=%s (expected 57337 true)" % [steps, cyclic])
	else:
		print("LFSR: period %d from $A814, all states distinct — OK" % steps)


func _test_structure() -> void:
	R.reset()
	var counts := {}
	for i in 16 * 8:
		var b: Dictionary = R.block(i)
		var lvl := clampi(i / 16 + 1, 1, 48)
		if int(b.level) != lvl:
			_fail("block %d: level wrong" % i)
		if (i % 16) == 15:
			if not bool(b.bridge) or int(b.pattern) != 12:
				_fail("block %d: section end is not a bridge" % i)
		elif bool(b.bridge):
			_fail("block %d: stray bridge mid-section" % i)
		if lvl % 2 == 1 and not bool(b.bridge) and int(b.pattern) != 7:
			_fail("block %d: odd level not straight" % i)
		var o := String(b.obj)
		if o != "ship" and o != "heli" and o != "plane" and o != "fuel" and o != "house":
			_fail("block %d: illegal object %s" % [i, o])
		counts[o] = int(counts.get(o, 0)) + 1
	print("structure: bridges every 16 blocks, odd levels straight — OK; objects over 8 sections: %s" % counts)


func _test_determinism() -> void:
	var sig1 := _signature(96)
	R.reset()
	var sig2 := _signature(96)
	if sig1 != sig2:
		_fail("generator not deterministic across reset()")
	else:
		print("determinism: same seed -> identical river — OK")


func _signature(n: int) -> String:
	var parts := PackedStringArray()
	for i in n:
		var b: Dictionary = R.block(i)
		parts.append("%s|%s|%s|%s" % [b.pattern, b.island, b.obj, b.obj_frac])
	return "|".join(parts)