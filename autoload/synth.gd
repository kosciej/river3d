extends Node

# ---------------------------------------------------------------------------
# Synth autoload: 100% procedural audio, zero asset files.
#  * one-shot SFX are synthesized into 16-bit WAV buffers at boot and played
#    from small round-robin pools
#  * the engine drone is a live AudioStreamGenerator mixed every frame
# ---------------------------------------------------------------------------

const RATE := 44100

var _pools := {}          # name -> Array[AudioStreamPlayer]
var _pool_idx := {}       # name -> int
var _engine_player: AudioStreamPlayer
var _engine_stream: AudioStreamGenerator
var _engine_phase := 0.0
var _engine_level := 0.0
var _engine_target := 0.0
var _engine_thr := 0.0
var _engine_spd := 0.0
var _whine_phase := 0.0
var _unlocked := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.has_feature("web"):
		# native builds have no autoplay policy — sound on from the start
		_unlocked = true
	_bake_pool("shoot", _gen_shoot(), 3)
	_bake_pool("hit", _gen_hit(), 3)
	_bake_pool("boom_small", _gen_boom(0.42, 90.0), 3)
	_bake_pool("boom_big", _gen_boom(0.85, 55.0), 2)
	_bake_pool("pickup", _gen_pickup(), 2)
	_bake_pool("refuel", _gen_refuel(), 2)
	_bake_pool("zone", _gen_zone(), 2)
	_bake_pool("crash", _gen_crash(), 2)
	_bake_pool("click", _gen_click(), 2)

	# Headless runs (unit tests, --quit-after) have no audio device and
	# shutdown happens without a main-loop iteration for AudioServer to
	# reclaim stopped generator playback, so skip the engine entirely;
	# _engine_player/_engine_stream stay null and the null guards in
	# _process/_exit_tree/unlock_audio handle that.
	if DisplayServer.get_name() != "headless":
		_engine_stream = AudioStreamGenerator.new()
		_engine_stream.mix_rate = RATE
		_engine_stream.buffer_length = 0.12
		_engine_player = AudioStreamPlayer.new()
		_engine_player.stream = _engine_stream
		_engine_player.volume_db = -9.0
		add_child(_engine_player)
		if _unlocked:
			_engine_player.play()
		# else: browsers require a user gesture before audio may run;
		# Main calls unlock_audio() on first input.


func _exit_tree() -> void:
	# Stop and detach every one-shot pool player: a live playback holds the
	# AudioStreamPlaybackWAV (and its AudioStreamWAV) alive at shutdown.
	# Note: as with the engine below, this only releases the player-side
	# reference; whether AudioServer reclaims the playback needs a
	# main-loop iteration after stop(), which _exit_tree cannot provide.
	for pool: Array in _pools.values():
		for p in pool:
			if p != null and is_instance_valid(p):
				p.stop()
				p.stream = null
	# Drop the pool bookkeeping too, in case it is the last holder of a
	# reference (the player nodes themselves are freed right after).
	_pools.clear()
	_pool_idx.clear()
	# release the generator playback so shutdown doesn't report leaked objects
	if _engine_player != null and is_instance_valid(_engine_player):
		_engine_player.stop()
		_engine_player.stream = null
	if _engine_stream != null and is_instance_valid(_engine_stream):
		_engine_stream = null


func sfx(name: String) -> void:
	if not _unlocked:
		return  # no audio device permission yet (browser autoplay policy)
	var g := get_node_or_null("/root/Game")
	if g != null and g.muted:
		return
	if not _pools.has(name):
		return
	var pool: Array = _pools[name]
	var i := int(_pool_idx[name]) % pool.size()
	_pool_idx[name] = i + 1
	var p: AudioStreamPlayer = pool[i]
	p.play()


## Called by Main on the first keypress / click (browser autoplay policy).
func unlock_audio() -> void:
	if _unlocked:
		return
	_unlocked = true
	if _engine_player != null and is_instance_valid(_engine_player):
		_engine_player.play()


## Called every frame from Main.
func engine_update(active: bool, thr_norm: float, spd_norm: float, muted: bool = false) -> void:
	_engine_target = 0.0 if (muted or not active) else 0.16 + 0.12 * thr_norm
	_engine_thr = thr_norm
	_engine_spd = spd_norm


func _process(delta: float) -> void:
	if _engine_player == null or _engine_stream == null or not _unlocked:
		return
	_engine_level = lerpf(_engine_level, _engine_target, 1.0 - exp(-6.0 * delta))
	var pb := _engine_player.get_stream_playback()
	if pb == null:
		return
	var guard := 0
	while pb.get_frames_available() > 0 and guard < 2048:
		guard += 1
		var freq := 62.0 + 120.0 * _engine_thr + 55.0 * _engine_spd
		_engine_phase = fmod(_engine_phase + freq / float(RATE), 1.0)
		var ph := _engine_phase
		var saw := ph * 2.0 - 1.0
		var sub := sin(ph * TAU) * 0.6
		_whine_phase = fmod(_whine_phase + (900.0 + 700.0 * _engine_thr) / float(RATE), 1.0)
		var whine := sin(_whine_phase * TAU) * 0.06 * (0.3 + _engine_thr)
		var noise := (randf() * 2.0 - 1.0) * 0.05
		var s := (saw * 0.5 + sub + whine + noise) * _engine_level
		pb.push_frame(Vector2(s, s))


# ============================================================================
# SFX synthesis helpers
# ============================================================================

func _bake_pool(name: String, samples: PackedFloat32Array, count: int) -> void:
	var wav := _to_wav(samples)
	var arr: Array = []
	for i in count:
		var p := AudioStreamPlayer.new()
		p.stream = wav
		p.volume_db = -7.0
		add_child(p)
		arr.append(p)
	_pools[name] = arr
	_pool_idx[name] = 0


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func _n(seconds: float) -> int:
	return int(RATE * seconds)


func _gen_shoot() -> PackedFloat32Array:
	var n := _n(0.11)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var k := 1.0 - t
		ph = fmod(ph + lerpf(950.0, 240.0, t) / float(RATE), 1.0)
		var buzz := (ph * 2.0 - 1.0) * 0.55
		var crack := (randf() * 2.0 - 1.0) * 0.5 * k * k * k
		out[i] = (buzz + crack) * k * k * 0.6
	return out


func _gen_hit() -> PackedFloat32Array:
	var n := _n(0.05)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / float(n)
		var x := randf() * 2.0 - 1.0
		out[i] = (x - prev) * (1.0 - t) * 0.7
		prev = x
	return out


func _gen_boom(dur: float, thump_hz: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var x := randf() * 2.0 - 1.0
		lp += (x - lp) * 0.11
		ph = fmod(ph + thump_hz / float(RATE), 1.0)
		var thump := sin(ph * TAU) * (1.0 - t) * 0.8
		out[i] = (lp * 2.2 * (1.0 - t) + thump) * 0.8
	return out


func _gen_pickup() -> PackedFloat32Array:
	var n := _n(0.22)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var f := 620.0 if t < 0.5 else 930.0
		var env := sin(minf(t * 2.0, 1.0) * PI) if t < 0.5 else sin((t - 0.5) * 2.0 * PI)
		out[i] = sin(TAU * f * float(i) / float(RATE)) * env * 0.45
	return out


func _gen_refuel() -> PackedFloat32Array:
	var n := _n(0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [392.0, 523.0, 659.0]
	for i in n:
		var t := float(i) / float(n)
		var idx := clampi(int(t * 3.0), 0, notes.size() - 1)
		var seg_t := fmod(t * 3.0, 1.0)
		var env := exp(-seg_t * 3.0)
		out[i] = sin(TAU * notes[idx] * float(i) / float(RATE)) * env * 0.4
	return out


func _gen_zone() -> PackedFloat32Array:
	var n := _n(0.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [523.0, 659.0, 784.0]
	for i in n:
		var t := float(i) / float(RATE)
		var s := 0.0
		for j in notes.size():
			var onset := 0.12 * float(j)
			if t >= onset:
				s += sin(TAU * notes[j] * (t - onset)) * exp(-(t - onset) * 3.2) * 0.3
		out[i] = s
	return out


func _gen_crash() -> PackedFloat32Array:
	var n := _n(1.0)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var x := randf() * 2.0 - 1.0
		lp += (x - lp) * 0.06
		ph = fmod(ph + lerpf(300.0, 55.0, t) / float(RATE), 1.0)
		var glide := (ph * 2.0 - 1.0) * 0.35 * (1.0 - t)
		out[i] = (lp * 2.6 * (1.0 - t) + glide) * 0.85
	return out


func _gen_click() -> PackedFloat32Array:
	var n := _n(0.045)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var sq := 1.0 if fmod(float(i) * 1200.0 / float(RATE), 1.0) < 0.5 else -1.0
		out[i] = sq * (1.0 - t) * 0.35
	return out
