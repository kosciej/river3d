class_name EntityFactory
extends RefCounted

# Builds entities by kind string. Kept in one place so the spawn director and
# any future tooling share a single source of truth.


static func build(kind: String) -> EntityBase:
	match kind:
		"boat":
			return Boat.new()
		"heli":
			return Heli.new()
		"plane":
			return JetEnemy.new()
		"barge":
			return Barge.new()
		"bridge":
			return Bridge.new()
		"depot":
			return Depot.new()
		"fuel":
			return FuelPickup.new()
	push_error("Unknown entity kind: %s" % kind)
	return Boat.new()