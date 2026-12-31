extends Node3D

# ---------------------------------------------------------------------------
# Main: builds the whole game graph in code, owns the state machine loop,
# routes raw input, and provides the autopilot used for the attract-mode
# backdrop and the headless --smoke test.
# ---------------------------------------------------------------------------

const SmokeMaxSeconds := 100.0

var game: Node

var world: RiverWorld
var entity_root: Node3D
var director: SpawnDirector
var player: PlayerCraft
var hud: HUD
var overlay: OverlayUI

var smoke := false
var _start_z := 0.0
var _traveled := 0.0
var _sim_time := 0.0
var _stat_t := 0.0
var _auto_pulse_t := 1.0
var _wall_t := 0.0
var _isl_side := 0        # latched island-channel side: -1 / 0 / +1
var _isl_hold_t := 0.0    # keeps the latch briefly after the last mound probe


func _ready() -> void:
	# Keep _process/_unhandled_input running while the tree is paused so
	# P/Esc can unpause. Gameplay children are set PAUSABLE below (not
	# INHERIT) so they freeze despite inheriting from an ALWAYS parent.
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = get_node("/root/Game")
	smoke = "--smoke" in OS.get_cmdline_user_args()
	_setup_inputs()
	_build_environment()

	world = RiverWorld.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)

	entity_root = Node3D.new()
	entity_root.name = "Entities"
	entity_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(entity_root)

	director = SpawnDirector.new()
	director.name = "Director"
	director.process_mode = Node.PROCESS_MODE_PAUSABLE
	director.container = entity_root
	director.game = game
	add_child(director)

	player = PlayerCraft.new()
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player.setup(game, entity_root)
	player.player_died.connect(_on_player_died)

	hud = HUD.new()
	add_child(hud)

	overlay = OverlayUI.new()
	add_child(overlay)

	game.popup_requested.connect(hud.popup)
	game.banner_requested.connect(_on_banner)
	game.game_over.connect(_on_game_over)

	world.rebuild_around(Vector3(0.0, Tune.ALTITUDE, 0.0))
	director.player_ref = player
	director.reset(0.0, 1234)

	player.begin_demo()
	overlay.show_menu(int(game.best))

	if smoke:
		PlayerCraft.smoke_debug = true
		print_rich("[b][SMOKE] test run starting[/b]")
		start_run()


func _process(delta: float) -> void:
	_wall_t += delta
	var st := int(game.state)
	if st != Game.State.PAUSED:
		Fx.tick(delta)

	match st:
		Game.State.PLAYING:
			_step_playing(delta)
		Game.State.MENU:
			_step_demo(delta)
		Game.State.GAME_OVER:
			if smoke:
				print_rich("[SMOKE] run ended in GAME OVER at t=%.1fs — score=%d (game-over flow exercised)" % [_sim_time, int(game.score)])
				get_tree().quit(0)

	# engine audio follows flight state whenever we are simulated
	var engine_on: bool = (st == Game.State.PLAYING or st == Game.State.MENU) \
			and player.alive and player.engine_on
	Synth.engine_update(engine_on, player.throttle_norm(), player.speed_norm(), game.muted)

	hud.update(delta, player, game)


func _step_playing(delta: float) -> void:
	_sim_time += delta
	var forced := {}
	if smoke:
		forced = _compute_auto(delta)
	player.step(delta, forced)

	_traveled = maxf(_traveled, _start_z - player.global_position.z)
	game.note_progress(_traveled)
	world.update(player.global_position)
	director.schedule_until(player.global_position.z - Tune.AHEAD_SPAWN)
	director.sweep_behind(player.global_position.z)
	game.tick(delta)

	if smoke:
		_stat_t += delta
		if _stat_t >= 5.0:
			_stat_t = 0.0
			print_rich("[SMOKE] t=%5.1fs  flown=%6.0fm  score=%5d  lives=%d  fuel=%3.0f%%  zone=%d  entities=%d" % [
				_sim_time, _traveled, int(game.score), int(game.lives),
				float(player.fuel), int(game.zone), entity_root.get_child_count()])
		if _sim_time >= SmokeMaxSeconds or _wall_t > 300.0:
			print_rich("[SMOKE] completed %.0fs of simulation (wall %.0fs) — OK" % [_sim_time, _wall_t])
			get_tree().quit(0)


func _step_demo(delta: float) -> void:
	_sim_time += delta
	var forced := _compute_auto(delta)
	forced["strafe"] = clampf(forced["strafe"] + sin(_sim_time * 0.37) * 0.12, -1.0, 1.0)
	player.step(delta, forced)
	world.update(player.global_position)
	director.schedule_until(player.global_position.z - Tune.AHEAD_SPAWN)
	director.sweep_behind(player.global_position.z)


func _on_player_died(cause: String) -> void:
	if int(game.state) == Game.State.MENU:
		player.respawn()
		return
	var has_lives: bool = game.register_player_death()
	if has_lives:
		hud.show_banner("PLANE DOWN", _cause_msg(cause), 2.2)
		# the cartridge restarted the section on death; we restart the block
		# schedule with a fresh grace corridor around the respawn point
		director.reset(player.global_position.z, director.run_seed)
		player.respawn()


func _cause_msg(cause: String) -> String:
	match cause:
		"terrain":
			return "You clipped the riverbank."
		"enemy":
			return "Shot down by a hostile."
		"obstacle":
			return "You smashed into an obstacle."
		"fuel":
			return "Out of fuel — she went in drinkin'."
	return "Plane lost."


func _on_game_over(score: int, best: int, record: bool) -> void:
	var go_score := score
	var go_best := best
	var go_record := record
	var t := get_tree().create_timer(1.1)
	t.timeout.connect(func() -> void:
		if int(game.state) == Game.State.GAME_OVER:
			overlay.show_game_over(go_score, go_best, go_record))


func _on_banner(title: String, sub: String, dur: float) -> void:
	hud.show_banner(title, sub, dur)


func start_run() -> void:
	game.reset_run()
	Fx.clear_all()
	RiverShape.run_offset = randf() * 6000.0
	world.set_run_offset(RiverShape.run_offset)
	world.rebuild_around(Vector3(0.0, Tune.ALTITUDE, 0.0))
	player.place_at_start(0.0)
	director.player_ref = player
	director.reset(0.0, randi())
	_start_z = 0.0
	_traveled = 0.0
	_sim_time = 0.0
	_isl_side = 0
	_isl_hold_t = 0.0
	get_tree().paused = false
	overlay.hide_all()
	hud.show_banner("GOOD LUCK", "Shoot bridges — grab the fuel drums — steer around the islands", 2.8)
	Synth.sfx("click")


func _unhandled_input(event: InputEvent) -> void:
	Synth.unlock_audio()
	var st := int(game.state)
	if event is InputEventKey and not event.echo and event.pressed:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if st == Game.State.MENU or st == Game.State.GAME_OVER:
					start_run()
			KEY_ESCAPE, KEY_P:
				if st == Game.State.PLAYING or st == Game.State.PAUSED:
					game.toggle_pause()
					_sync_pause()
			KEY_M:
				game.toggle_mute()
				Synth.sfx("click")
			KEY_R:
				if st == Game.State.GAME_OVER:
					start_run()
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if st == Game.State.MENU or st == Game.State.GAME_OVER:
			start_run()


func _sync_pause() -> void:
	get_tree().paused = int(game.state) == Game.State.PAUSED
	if get_tree().paused:
		overlay.show_paused()
	else:
		overlay.hide_all()


# ============================================================================
# Autopilot — steers like a decent human: aims mid-channel, pre-fire at
# bridges, swerve around boats/helis.
# ============================================================================

func _compute_auto(delta: float) -> Dictionary:
	var z := player.global_position.z
	var x := player.global_position.x
	var target_x := RiverShape.center_x(z - 80.0)
	var fire := false

	# baseline: keep the guns warm
	_auto_pulse_t -= delta
	if _auto_pulse_t <= 0.0:
		_auto_pulse_t = randf_range(0.9, 1.6)
		fire = true

	# 1) aim at the closest boat ahead — line up, then fire, like a human
	var aim_z := -1e18
	for c in entity_root.get_children():
		var e := c as EntityBase
		if e == null or e.dead:
			continue
		if e.kind == "fuel":
			# detour for fuel drums when the tank is getting low
			var fzd := z - e.global_position.z
			if fzd > 5.0 and fzd < 240.0 and float(player.fuel) < Tune.FUEL_MAX * 0.85:
				target_x = lerpf(target_x, e.global_position.x, 0.85)
			continue
		if e.kind != "boat" and e.kind != "heli" and e.kind != "plane":
			continue
		var ez := z - e.global_position.z
		if ez > 8.0 and ez < 330.0 and e.global_position.z > aim_z:
			aim_z = e.global_position.z
			var ecz := RiverShape.center_x(e.global_position.z)
			var ehw := RiverShape.half_width(e.global_position.z)
			var lim := ehw - 4.0
			target_x = clampf(e.global_position.x, ecz - ehw - lim, ecz + ehw + lim)
			if absf(target_x - x) < 4.0 or absf(e.global_position.x - x) < 8.0:
				fire = true

	# 2) blockers override everything: shoot bridges
	var bl := director.nearest_blocker_ahead(z, 280.0)
	if bl != null and not bl.dead:
		fire = true

	# 3) islands & banks: whenever ANY probe sees a mound — from just behind
	#    the nose to ~125 m ahead — commit to ONE side channel and hold it
	#    (latched) until the river is clear again; never cut across a mound,
	#    whatever the guns want to aim at. Probe gaps stay under one island
	#    block (32 m), so a mound can never slip between two samples.
	var scx := RiverShape.center_x(z)
	var deep_sih := 0.0
	var tight_shw := 1e9
	for probe in [0.0, 16.0, 32.0, 48.0, 64.0, 80.0, 96.0, 112.0, 128.0]:
		scx = RiverShape.center_x(z - probe)
		var sih := RiverShape.island_hw(z - probe)
		var shw := RiverShape.half_width(z - probe) - 3.5
		if sih > deep_sih:
			deep_sih = sih
		if shw < tight_shw:
			tight_shw = shw
	if deep_sih > 0.0:
		_isl_hold_t = 0.4
		if _isl_side == 0 or absf(x - scx) < deep_sih + 5.0:
			_isl_side = 1.0 if x >= scx else -1.0
	else:
		_isl_hold_t -= delta
		if _isl_hold_t <= 0.0:
			_isl_side = 0
	if _isl_side != 0:
		var chan_w := maxf(tight_shw, deep_sih + 3.0)
		target_x = scx + _isl_side * clampf(deep_sih + (chan_w - deep_sih) * 0.5, deep_sih + 3.0, chan_w)
	else:
		target_x = clampf(target_x, scx - tight_shw, scx + tight_shw)

	var strafe := clampf((target_x - x) * 0.22, -1.0, 1.0)
	return {"active": true, "strafe": strafe, "thr": -0.1, "fire": fire}


# ============================================================================
# Boot helpers
# ============================================================================

func _setup_inputs() -> void:
	_register("move_left", [KEY_A, KEY_LEFT])
	_register("move_right", [KEY_D, KEY_RIGHT])
	_register("throttle_up", [KEY_W, KEY_UP])
	_register("throttle_down", [KEY_S, KEY_DOWN])
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire", 0.5)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_SPACE
		InputMap.action_add_event("fire", ev)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("fire", mb)


func _register(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.5)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = int(k)
		InputMap.action_add_event(action, ev)


func _build_environment() -> void:
	var env := Environment.new()
	_put(env, "background_mode", Environment.BG_SKY)
	# Sky material: PhysicalSkyMaterial scatters nicely on desktop
	# (Forward+), but the web export runs on the Compatibility renderer,
	# where it falls back to a flat grey — so web uses the procedural
	# gradient sky, which Compatibility renders correctly.
	var sky := Sky.new()
	if Quality.is_web():
		var psm := ProceduralSkyMaterial.new()
		_put(psm, "sky_top_color", Color("2f6fbd"))
		_put(psm, "sky_horizon_color", Color("bcd8e6"))
		_put(psm, "sky_curve", 0.08)
		_put(psm, "sky_energy_multiplier", 1.0)
		_put(psm, "ground_bottom_color", Color("3a5a40"))
		_put(psm, "ground_horizon_color", Color("8fb0a0"))
		_put(psm, "ground_curve", 0.08)
		_put(psm, "sun_angle_max", 40.0)
		sky.sky_material = psm
	else:
		var sm := PhysicalSkyMaterial.new()
		_put(sm, "rayleigh_coefficient", 2.0)
		_put(sm, "turbidity", 3.0)
		_put(sm, "sun_disk_scale", 0.15)
		sky.sky_material = sm
	env.sky = sky
	# Fixed-colour ambient: AMBIENT_SOURCE_SKY washes the whole scene
	# out in the Compatibility (web) renderer, whose sky radiance is
	# uncontrolled — banks rendered near-white. Colour ambient is stable
	# on both renderers; reflections still come from the sky.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_put(env, "ambient_light_color", Color("bcd2ee"))
	_put(env, "ambient_light_energy", 0.35)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_put(env, "reflected_light_energy", 0.4)
	# Photographic tone mapping + a touch of saturation/contrast.
	_put(env, "tonemap_mode", Environment.TONE_MAPPER_ACES)
	_put(env, "tonemap_exposure", 0.85)
	_put(env, "tonemap_white", 4.0)
	_put(env, "adjustment_enabled", true)
	_put(env, "adjustment_brightness", 1.0)
	_put(env, "adjustment_contrast", 1.08)
	_put(env, "adjustment_saturation", 1.12)
	# Bloom for engine exhaust / muzzle flashes, ambient occlusion for
	# banks and hulls, and depth fog that fades the 950 m stream window.
	_put(env, "glow_enabled", true)
	_put(env, "glow_intensity", 0.6)
	_put(env, "glow_strength", 0.9)
	_put(env, "glow_blend_mode", Environment.GLOW_BLEND_MODE_ADDITIVE)
	_put(env, "glow_hdr_threshold", 1.0)
	_put(env, "glow_hdr_scale", 1.0)
	_put(env, "glow_bloom_threshold", 0.85)
	_put(env, "glow_bloom_intensity", 0.35)
	_put(env, "ssao_enabled", true)
	_put(env, "ssao_radius", 3.0)
	_put(env, "ssao_blur_passes", 3)
	_put(env, "ssao_detail", 0.4)
	_put(env, "fog_enabled", true)
	_put(env, "fog_mode", Environment.FOG_MODE_EXPONENTIAL)
	_put(env, "fog_light_color", Color("bcd8e6"))
	_put(env, "fog_light_energy", 1.0)
	# Keep fog light: at 0.0012 the whole 950 m stream window was
	# ~70% fog colour, and fog_sky_affect=1 washed out the sky itself.
	_put(env, "fog_density", 0.00045)
	_put(env, "fog_sun_scatter", 0.3)
	_put(env, "fog_sky_affect", 0.25)
	_put(env, "fog_height", 0.0)
	_put(env, "fog_height_density", 0.0002)
	_put(env, "fog_aerial_perspective", 0.1)
	_put(env, "fog_depth_begin", 250.0)
	_put(env, "fog_depth_end", 1300.0)
	# Global illumination: SDFGI gives banks sky bounce and contact
	# darkening; SSIL adds soft self-shadowing on hulls. The web export
	# keeps the cheaper SSAO path (Quality ladder).
	if Quality.use_gi():
		_put(env, "sdfgi_enabled", true)
		_put(env, "sdfgi_use_occlusion", true)
		_put(env, "sdfgi_read_sky_light", true)
		_put(env, "sdfgi_cascades", 2)
		_put(env, "sdfgi_max_distance", 260.0)
		_put(env, "sdfgi_energy", 1.0)
		_put(env, "ssil_enabled", true)
		_put(env, "ssil_radius", 2.5)
		_put(env, "ssil_intensity", 0.6)
		_put(env, "volumetric_fog_enabled", true)
		_put(env, "volumetric_fog_density", 0.004)
		_put(env, "volumetric_fog_albedo", Color("bcd8e6"))
		_put(env, "volumetric_fog_emission_energy", 0.1)
		_put(env, "volumetric_fog_sky_affect", 0.5)
		_put(env, "volumetric_fog_gi_inject", false)
		_put(env, "volumetric_fog_anisotropy", 0.3)

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54.0, 30.0, -10.0)
	sun.light_color = Color("fff1d6")
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	_put(sun, "directional_shadow_mode", DirectionalLight3D.SHADOW_ORTHOGONAL)
	_put(sun, "directional_shadow_max_distance", Quality.shadow_distance())
	_put(sun, "directional_shadow_blend_splits", 2)
	_put(sun, "shadow_bias", 0.05)
	_put(sun, "shadow_normal_bias", 1.5)
	_put(sun, "shadow_opacity", 0.6)
	add_child(sun)


func _put(obj: Object, prop: String, value: Variant) -> void:
	if prop in obj:
		obj.set(prop, value)
