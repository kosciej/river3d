extends Node

# ---------------------------------------------------------------------------
# Game autoload: run state, score/best/lives/zone/combo, persistence.
# Single writer for game progression; everything else reads or reacts.
# ---------------------------------------------------------------------------

signal score_changed(score, best)
signal lives_changed(lives)
signal zone_changed(zone)
signal state_changed(state)
signal game_over(score, best, is_record)
signal popup_requested(world_pos, text, color)
signal banner_requested(title, sub, dur)

enum State { MENU, PLAYING, PAUSED, GAME_OVER }

const SAVE_PATH := "user://river3d.cfg"

var state := State.MENU
var score := 0
var best := 0
var lives := 3
var zone := 1
var combo := 1
var muted := false

var _combo_t := 0.0
var _is_record := false


func _ready() -> void:
	_load()


func reset_run() -> void:
	score = 0
	lives = 3
	zone = 1
	combo = 1
	_combo_t = 0.0
	_is_record = false
	_set_state(State.PLAYING)
	score_changed.emit(score, best)
	lives_changed.emit(lives)
	zone_changed.emit(zone)


func set_state(s: int) -> void:
	_set_state(s)


func toggle_pause() -> void:
	if state == State.PLAYING:
		_set_state(State.PAUSED)
	elif state == State.PAUSED:
		_set_state(State.PLAYING)


func add_points(base_pts: float, world_pos: Vector3, raises_combo := true) -> void:
	if state != State.PLAYING:
		return
	var pts := int(round(base_pts * float(combo)))
	score += pts
	_combo_t = Tune.COMBO_WINDOW
	if raises_combo:
		combo = mini(combo + 1, Tune.COMBO_MAX)
	popup_requested.emit(world_pos, "+%d" % pts, Tune.COL_ACCENT)
	score_changed.emit(score, best)


## Called by Main with total metres flown this run.
func note_progress(travelled_m: float) -> void:
	var z := 1 + int(travelled_m / Tune.ZONE_LEN)
	if z != zone:
		zone = z
		zone_changed.emit(zone)
		banner_requested.emit("SECTOR %d" % zone,
				"Speed up — more hostiles ahead", 2.4)
		Synth.sfx("zone")


## Returns true if the player has lives left, false when the run ends.
func register_player_death() -> bool:
	lives -= 1
	lives_changed.emit(lives)
	if lives <= 0:
		_is_record = score > best
		if score > best:
			best = score
			_save()
		_set_state(State.GAME_OVER)
		game_over.emit(score, best, _is_record)
		return false
	return true


func tick(dt: float) -> void:
	if combo > 1:
		_combo_t -= dt
		if _combo_t <= 0.0:
			combo = 1


func toggle_mute() -> void:
	muted = not muted
	_save()


func _set_state(s: int) -> void:
	if state == s:
		return
	state = s
	state_changed.emit(s)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "best", best)
	cfg.set_value("meta", "muted", muted)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	best = int(cfg.get_value("meta", "best", 0))
	muted = bool(cfg.get_value("meta", "muted", false))
