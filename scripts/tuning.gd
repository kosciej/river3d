class_name Tune
extends RefCounted

# ---------------------------------------------------------------------------
# Central tuning knobs for the whole game. Tweak freely.
# ---------------------------------------------------------------------------

# Physics / collision layers (bit values). Assigned to Area3D nodes.
const L_PLAYER := 1
const L_OBSTACLE := 2   # solid stuff you crash into AND can shoot (bridges, barges, depots)
const L_ENEMY := 4      # shootable movers (boats, helicopters)
const L_PICKUP := 8     # collectibles (fuel tanks)
const L_BULLET := 16

# Flight
const BASE_SPEED := 42.0        # m/s forward speed at zone 1
const SPEED_PER_ZONE := 4.5     # extra m/s per zone
const MAX_SPEED := 95.0
const THROTTLE_MIN := -0.35     # throttle range as multiplier around base speed
const THROTTLE_MAX := 0.55
const STRAFE_MAX := 26.0        # max lateral speed m/s
const STRAFE_ACCEL := 80.0      # lateral acceleration m/s^2
const ALTITUDE := 7.0           # cruise height above the waterline (y = ALTITUDE)
const BANK_MARGIN := 2.0        # visual margin kept between hull and shore when passing close

# Fuel
const FUEL_MAX := 100.0
const FUEL_BURN_PER_M := 0.075  # retuned for the 1982 drum density (~1 per 4-16
                               # blocks): catching most drums sustains you, missing
                               # them dooms the run — the original's fuel tension
const FUEL_THROTTLE_SCALE := 0.55  # extra burn factor at full throttle
const FUEL_PICKUP_AMOUNT := 35.0

# World streaming
const CHUNK_LEN := 160.0        # length of one terrain chunk in metres
const AHEAD_SPAWN := 650.0      # features spawn this far ahead of the player
const VIEW_DIST := 950.0        # terrain chunks kept this far ahead
const BEHIND_RECYCLE := 220.0   # chunks/enemies freed this far behind

# Zones
const ZONE_LEN := 2000.0        # metres per zone

# Combat
const FIRE_COOLDOWN := 0.16
const BULLET_SPEED := 230.0
const BULLET_RANGE := 450.0
const BULLET_LIFE_MARGIN := 60.0
const COMBO_WINDOW := 3.0       # seconds to keep the kill chain alive
const COMBO_MAX := 5
const RESPAWN_INVULN := 2.2

# Scoring
const PTS_BOAT := 100.0
const PTS_HELI := 150.0
const PTS_PLANE := 200.0        # ROM: the plane is the premium target (fast, one-way)
const PTS_BARGE := 200.0
const PTS_BRIDGE := 500.0
const PTS_DEPOT := 800.0
const PTS_PICKUP := 50.0

# Enemy movement — the 1982 ROM's behaviour, scaled to metres:
# ships & helis patrol at constant speed and REVERSE AT THE BANKS (hardware
# playfield collision in the ROM); planes fly straight at double speed and
# wrap around at the screen edge instead of turning.
const ENEMY_PATROL_SPEED := 11.0
const ENEMY_PLANE_SPEED := 22.0
const ENEMY_BANK_MARGIN := 4.5    # keep hulls/rotors off the shore ramp
const ENEMY_TURN_RATE := 5.0      # rad/s — how fast a mover yaws into its new heading

# Spawn director
const MIN_BLOCKER_GAP := 135.0  # min distance between two full-channel blockers
const PICKUP_BLOCKER_CLEAR := 45.0

# Palette (stylized low-poly look)
const COL_WATER_DEEP := Color("0d3a4a")
const COL_WATER_SHALLOW := Color("176a7a")
const COL_SAND := Color("c9b26a")
const COL_GRASS := Color("4e7a3a")
const COL_GRASS_DARK := Color("3c6330")
const COL_ROCK := Color("7a7466")
const COL_MOUNTAIN := Color("5f6a6e")
const COL_TREE := Color("2e5327")
const COL_TREE_LIGHT := Color("3f6f33")
const COL_ACCENT := Color("ffb347")