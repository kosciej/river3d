class_name SpawnDirector
extends Node3D

# ---------------------------------------------------------------------------
# Spawns exactly what the 1982 cartridge would have put in each block: one
# object per 32 m block (ship / helicopter / plane / fuel tank / house)
# drawn from the $A814 LFSR, and a bridge closing every 16-block section.
# No weighted randomness here — the river's contents are the ROM's.
#
# Port notes:
#   * "house" blocks spawn nothing (bank scenery in the original)
#   * ships/helis patrol and bounce off the banks; planes fly straight across
#     at double speed and wrap at the screen edge — exactly the ROM's rules
#   * a short grace stretch keeps a fresh run / respawn fair
#   * everything behind the player is swept away
# ---------------------------------------------------------------------------

const GRACE_M := 240.0   # clean-air corridor at run start / respawn


var container: Node3D
var player_ref: Node3D = null
var game: Node = null

var _rng := RandomNumberGenerator.new()
var _next_block := 0
var run_seed := 0


func reset(player_z: float, seed_value: int) -> void:
	for c in container.get_children():
		var e := c as EntityBase
		if e != null:
			e.dead = true
		c.queue_free()
	River1982.reset()          # rewind to $A814 — the same river every run
	run_seed = seed_value
	_rng.seed = seed_value     # only decorates entity patrol phases now
	# first block whose centre lies at least GRACE_M ahead of the player
	_next_block = int(ceil((GRACE_M - player_z - River1982.BLOCK_M * 0.5) / River1982.BLOCK_M))


func schedule_until(target_z: float) -> void:
	var guard := 0
	while guard < 96 and River1982.block_center_z(_next_block) >= target_z:
		_place_block(_next_block)
		_next_block += 1
		guard += 1


func sweep_behind(player_z: float) -> void:
	var cutoff := player_z + Tune.BEHIND_RECYCLE
	for c in container.get_children():
		if c.global_position.z > cutoff:
			var e := c as EntityBase
			if e != null:
				e.dead = true
			container.remove_child(c)
			c.queue_free()


## Remove everything between two Z bounds (used to clear a respawn area).
func clear_range(z_from: float, z_to: float) -> void:
	for c in container.get_children():
		var z: float = c.global_position.z
		if z >= z_from and z <= z_to:
			var e := c as EntityBase
			if e != null:
				e.dead = true
			container.remove_child(c)
			c.queue_free()


## Nearest full-channel blocker ahead of the player (for the autopilot).
func nearest_blocker_ahead(player_z: float, max_dist: float) -> EntityBase:
	var best: EntityBase = null
	var best_z := -1e18
	for c in container.get_children():
		var e := c as EntityBase
		if e == null or e.dead:
			continue
		if not (e.kind == "bridge" or e.kind == "barge"):
			continue
		var z := e.global_position.z
		if z < player_z and z > player_z - max_dist and z > best_z:
			best_z = z
			best = e
	return best


func _place_block(idx: int) -> void:
	var b: Dictionary = River1982.block(idx)
	var z := River1982.block_center_z(idx)
	var kind := ""
	if bool(b.bridge):
		kind = "bridge"
	else:
		match String(b.obj):
			"ship":
				kind = "boat"
			"heli":
				kind = "heli"
			"plane":
				kind = "plane"
			"fuel":
				kind = "fuel"
			_:
				pass               # house = bank scenery, not spawned
	if kind == "":
		return
	var e := EntityFactory.build(kind)
	e.setup(player_ref, _rng, z)
	e.enemy_level = int(b.level)   # ROM movement gate: 1 idle / 2 planes / 3+ all
	e.spawn_dir = int(b.obj_dir)   # initial travel side from the ROM draw
	if kind != "bridge":
		# lateral placement straight from the ROM draw (obj_frac -1..1),
		# pushed clear of islands exactly like the original's placement rules
		var hw := RiverShape.half_width(z)
		var ih := RiverShape.island_hw(z)
		var x := float(b.obj_frac) * (hw - 5.0)
		if ih > 0.0 and absf(x) < ih + 3.5:
			x = (ih + 3.5) * (1.0 if x >= 0.0 else -1.0)
		e.spawn_x = clampf(x, -(hw - 4.0), hw - 4.0)
	container.add_child(e)
	e.died.connect(_on_entity_died)


func _on_entity_died(e: EntityBase) -> void:
	if game == null:
		return
	match e.kind:
		"fuel":
			if player_ref != null and player_ref.has_method("add_fuel"):
				player_ref.add_fuel(Tune.FUEL_PICKUP_AMOUNT)
			Synth.sfx("pickup")
			Fx.splash(get_parent() if get_parent() else self, e.global_position, 0.6)
		"depot":
			if player_ref != null and player_ref.has_method("add_fuel"):
				player_ref.add_fuel(Tune.FUEL_MAX)
			Synth.sfx("refuel")
		_:
			pass
	game.add_points(e.points, e.global_position)