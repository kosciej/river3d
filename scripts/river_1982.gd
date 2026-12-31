class_name River1982
extends RefCounted

# ---------------------------------------------------------------------------
# Faithful port of the river generator from the ORIGINAL River Raid
# (Atari 2600, Carol Shaw, Activision 1982). The entire game fit in 4 KB of
# ROM, so no map was ever stored: a 16-bit LFSR seeded with $A814 walks
# 57,337 states and every state picks the next block of river.
#
# Structure (per Thomas Jentzsch's commented disassembly of the ROM):
#   * 16 blocks per "section"; each block is 32 scanlines (here: 32 metres).
#   * The last block of every section is ALWAYS a bridge.
#   * Difficulty level 1..48 rises per section. Odd levels generate straight
#     sections (constant pattern id 7); even levels get random widths plus
#     the island/change flag machine (PF_State bits 7 & 6).
#   * Pattern id 2..14 shapes the banks (id 0 = widest "change" transition);
#     levels 1-4 cap ids at 2..8 ("valleyWidth": wide minimum valley early).
#   * Exactly one object per block, drawn from the same LFSR:
#       enemy if randomHi > (64 - level) * 2      (~50% early, ~88% late)
#       else fuel if bit 6 of randomLo is clear, else house.
#       Enemy type = EnemyIdTab[randomHi & mask], mask = 7 (level >= 3)
#       else 1:  [ship, heli, ship, heli, plane, ship, heli, heli]
#
# Same seed -> same river, every single run. Change SEED for a new
# permanent map, exactly like Shaw's hard-coded $A814.
# ---------------------------------------------------------------------------

const SEED := 0xA814                  # randomLo = $14, randomHi = $A8 (Shaw's seed)
const BLOCK_M := 32.0                 # 1 block = 32 scanlines -> 32 metres here
const BLOCKS_PER_SECTION := 16
const SECTION_M := BLOCK_M * BLOCKS_PER_SECTION
const MAX_LEVEL := 48
const ENEMY_TAB := ["ship", "heli", "ship", "heli", "plane", "ship", "heli", "heli"]

static var _state := SEED
static var _sections := {}            # section index -> {level, blocks: Array[Dictionary]}
static var _next_section := 0
# Keep only the most recent _KEEP_SECTIONS sections. Older ones are dropped
# from _sections as the frontier advances; block() rebuilds any dropped
# section on demand (see _rebuild_section), so this bounds memory without
# changing any returned value. 200 sections = 3200 blocks of headroom.
const _KEEP_SECTIONS := 200


static func reset() -> void:
	_state = SEED
	_sections = {}
	_next_section = 0


## One draw of the ROM's NextRandom16:
##   LDA randomHi / ASL / ASL / ASL / EOR randomHi / ASL / ROL randomLo / ROL randomHi
static func _step() -> void:
	var hi := (_state >> 8) & 0xFF
	var fb := ((((hi << 3) & 0xFF) ^ hi) >> 7) & 1
	_state = ((_state << 1) | fb) & 0xFFFF


static func block_center_z(idx: int) -> float:
	return -(float(idx) * BLOCK_M + BLOCK_M * 0.5)


static func block_at_z(z: float) -> Dictionary:
	return block(maxi(0, int(floor(-z / BLOCK_M))))


static func block(idx: int) -> Dictionary:
	idx = maxi(0, idx)
	var sec := int(floor(float(idx) / float(BLOCKS_PER_SECTION)))
	_ensure(sec)
	if not _sections.has(sec):
		_rebuild_section(sec)
	return _sections[sec].blocks[idx - sec * BLOCKS_PER_SECTION]


## Regenerate a pruned section by re-simulating from the seed, then restore
## the generation frontier. O(sec) but only for pruned (far-behind) queries;
## the sequence is deterministic, so the rebuilt section is identical.
static func _rebuild_section(sec: int) -> void:
	var saved_state := _state
	var saved_next := _next_section
	var saved_sections := _sections
	_state = SEED
	_next_section = 0
	_sections = {}
	_ensure(sec)
	var rebuilt = _sections[sec]
	_state = saved_state
	_next_section = saved_next
	_sections = saved_sections
	_sections[sec] = rebuilt


static func _ensure(sec: int) -> void:
	while _next_section <= sec:
		_generate_section()


static func _generate_section() -> void:
	var s := _next_section
	var level := clampi(s + 1, 1, MAX_LEVEL)
	var valley := level <= 4                  # valleyWidth = 6: wide minimum valley early on
	var pf := 0                               # PF_State: ISLAND = $80, CHANGE = $40
	var blocks: Array = []
	for b in BLOCKS_PER_SECTION:
		_step()                               # NextRandom16 — one draw per block
		var hi := (_state >> 8) & 0xFF
		var lo := _state & 0xFF
		var is_bridge := b == BLOCKS_PER_SECTION - 1
		var pattern := 0
		if is_bridge:
			pf = 0
			pattern = 12                      # ROM: last block of a section is the bridge
		elif level % 2 == 1:
			pattern = 7                       # straight section
		elif b == BLOCKS_PER_SECTION - 2:
			# second-to-last block: finish any island before the section ends
			if pf == 0xC0:
				pf = 0x80
				pattern = 0
			else:
				pf = 0
				pattern = _pick_id(lo, pf, valley)
		else:
			var t := ((pf << 1) ^ pf) & 0xFF
			if (t & 0x80) != 0:
				# flags differ (states 01 / 10): 01 -> 11, 10 -> 00
				pf = 0xC0 if (pf & 0x40) != 0 else 0
				pattern = _pick_id(lo, pf, valley)
			elif (lo & 0x30) != 0:
				pattern = _pick_id(lo, pf, valley)      # 75%: hold state
			else:
				# 25%: 11 -> 10 (island ends) or 00 -> 01 (change begins)
				pf = 0x80 if (pf & 0x80) != 0 else 0x40
				pattern = 0                              # transition block = widest water
		var island := (pf & 0x80) != 0 and not is_bridge
		blocks.append({
			"pattern": pattern,
			"island": island,
			"bridge": is_bridge,
			"level": level,
			"obj": _pick_object(b, level, hi, lo),
			"obj_frac": _obj_frac(lo),
			"obj_dir": -1 if (lo & 0x80) != 0 else 1,
		})
	_sections[s] = {"level": level, "blocks": blocks}
	_next_section += 1
	# Prune the section that just fell out of the keep window (if any).
	# Single O(1) erase per generated section; block() rebuilds it on demand.
	if _next_section > _KEEP_SECTIONS:
		_sections.erase(_next_section - _KEEP_SECTIONS - 1)


static func _pick_id(lo: int, pf: int, valley: bool) -> int:
	var id := lo & 0x0F
	if id < 2:
		id += 2                               # minimum id = 2
	var max_id := 13 if (pf & 0x80) != 0 else 14
	if valley:
		max_id = 8                            # levels 1-4: no skinny valleys
	return mini(id, max_id)


static func _pick_object(b: int, level: int, hi: int, lo: int) -> String:
	if b == 0:
		return "house"                        # no enemies in the first block of a section
	if hi > (64 - level) * 2:
		var mask := 7 if level >= 3 else 1
		return ENEMY_TAB[hi & mask]
	if (lo & 0x40) == 0:
		return "fuel"                         # BIT randomLo / BVC -> fuel tank
	return "house"                            # bank scenery (not spawned in this 3D port)


static func _obj_frac(lo: int) -> float:
	# lateral placement, -1..1 of the half channel (ROM uses ShapePosTab;
	# same spirit: the low bits decide, bit 7 flips the patrol direction)
	return float((lo & 0x3F) - 32) / 32.0 * 0.8


## Pattern id -> channel half-width in metres (3D adaptation of the ROM's
## playfield silhouettes: id picks a bank shape per block).
##   0            widest "change" transition
##   1..6, 8      open water pinching down (valley levels cap ids at 8, so
##                the first levels never see anything narrower than 18 m)
##   7            straight-section standard width
##   9..14        island family — wide, the channel must split in two
##   12           bridge pattern (last block of a section), but _pick_id()
##                can also return 12 mid-section, where the narrow 24.0
##                width below applies — bridge implies 12, not vice versa
static func half_width_for(pattern: int) -> float:
	match pattern:
		0:
			return 44.0
		12:
			return 24.0
		_:
			if pattern >= 9:
				return clampf(30.0 + float(pattern - 9) * 2.0, 30.0, 40.0)
			if pattern == 7:
				return 30.0
			return clampf(38.0 - float(pattern - 1) * 3.0, 18.0, 38.0)