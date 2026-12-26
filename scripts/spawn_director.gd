class_name SpawnDirector
extends Node3D

# ---------------------------------------------------------------------------
# Decides what appears in the river and when. Pure function of distance
# travelled + zone tier, with rules that keep the run fair:
#   * full-channel blockers (bridges, barges) stay MIN_BLOCKER_GAP apart
#   * fuel pickups appear more often when the tank runs low
#   * everything behind the player is swept away
# ---------------------------------------------------------------------------

var container: Node3D
var player_ref: Node3D = null
var game: Node = null

var _rng := RandomNumberGenerator.new()
var _next_z := 0.0
var _last_blocker_z := 1e12
var _run_seed := 0


func reset(player_z: float, seed_value: int) -> void:
	for c in container.get_children():
		var e := c as EntityBase
		if e != null:
			e.dead = true
		c.queue_free()
	_run_seed = seed_value
	_rng.seed = seed_value
	_last_blocker_z = 1e12
	# grace stretch: nothing spawns closer than this, so a fresh run (or
	# respawn) always gets a few seconds of clean air
	_next_z = player_z - 430.0


func schedule_until(target_z: float) -> void:
	var guard := 0
	while _next_z > target_z and guard < 64:
		guard += 1
		_place_one()
		_next_z -= _gap()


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


func _zone_tier() -> float:
	if game != null and "zone" in game:
		return clampf(float(game.zone - 1) / 8.0, 0.0, 1.0)
	return 0.0


func _gap() -> float:
	var tier := _zone_tier()
	var lo := lerpf(120.0, 58.0, tier)
	var hi := lerpf(260.0, 115.0, tier)
	return _rng.randf_range(lo, hi)


func _place_one() -> void:
	var tier := _zone_tier()
	var w := {
		"boat": 5.0,
		"heli": 2.2 + 1.8 * tier,
		"barge": 0.5 + 1.0 * tier,
		"bridge": 2.2,
		"depot": 2.4,
		"fuel": 3.0 + (_fuel_low_bonus()),
	}
	var kind := _weighted_pick(w)
	var z := _next_z

	# blockers must not stack up
	if kind == "bridge" or kind == "barge":
		if absf(z - _last_blocker_z) < Tune.MIN_BLOCKER_GAP:
			kind = "depot" if _rng.randf() < 0.5 else "boat"

	var e := EntityFactory.build(kind)
	e.setup(player_ref, _rng, z)
	container.add_child(e)
	e.died.connect(_on_entity_died)
	if kind == "bridge" or kind == "barge":
		_last_blocker_z = z


func _fuel_low_bonus() -> float:
	if player_ref != null and "fuel" in player_ref:
		if float(player_ref.fuel) < Tune.FUEL_MAX * 0.35:
			return 3.0
	return 0.0


func _weighted_pick(w: Dictionary) -> String:
	var total := 0.0
	for k in w:
		total += float(w[k])
	var roll := _rng.randf() * total
	for k in w:
		roll -= float(w[k])
		if roll <= 0.0:
			return String(k)
	return "boat"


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