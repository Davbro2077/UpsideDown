extends Node

signal settings_changed

const SAVE_PATH: String = "user://settings.cfg"
const RESOLUTION_HEIGHTS: Array[int] = [0, 720, 900, 1080, 1440]
const RESOLUTION_NAMES: Array[String] = ["Нативное", "1280×720", "1600×900", "1920×1080", "2560×1440"]
const FPS_LIMITS: Array[int] = [0, 30, 45, 60, 120, 144, 165]
const FPS_LIMIT_NAMES: Array[String] = ["Без лимита", "30", "45", "60", "120", "144", "165"]
const SHADOW_ATLAS: Array[int] = [0, 1024, 2048, 4096]
const SHADOW_NAMES: Array[String] = ["Выкл", "Низкие (1024)", "Средние (2048)", "Высокие (4096)"]
const GRASS_STEPS: Array[float] = [0.25, 0.55, 0.75, 1.0]
const GRASS_NAMES: Array[String] = ["25%", "55%", "75%", "100%"]
const VIEW_DIST_STEPS: Array[float] = [0.65, 0.85, 1.0]
const VIEW_DIST_NAMES: Array[String] = ["Ближняя", "Средняя", "Дальняя"]
const AA_NAMES: Array[String] = ["Выкл", "FXAA", "MSAA 2×"]
const WINDOW_MODE_NAMES: Array[String] = ["Оконный", "Без рамки", "Полный экран"]
const UPSCALER_NAMES: Array[String] = ["Билинейный", "FSR 1.0", "FSR 2.2"]
const RENDERER_METHODS: Array[String] = ["forward_plus", "mobile", "gl_compatibility"]
const RENDERER_NAMES: Array[String] = ["Forward+ (ПК)", "Mobile (ноутбук)", "Compatibility (старые ПК)"]
const PRESET_NAMES: Array[String] = ["Низкое", "Среднее", "Высокое", "Ноутбук (60 FPS)", "Свои"]
const MAP_NAMES: Array[String] = ["1 • Солнечная сфера (День)", "2 • Лунная сфера (Ночь)"]
const GAME_MODE_NAMES: Array[String] = ["Бой насмерть (Каждый за себя • до 40)", "Командный бой (Синие vs Красные • до 40)"]
const TEAM_PREF_NAMES: Array[String] = ["Автобаланс", "Синие", "Красные"]
const PRESET_LAPTOP: int = 3
const PRESET_CUSTOM: int = 4

# Gameplay / profile
var mouse_sensitivity_scale: float = 1.0
var master_volume: float = 0.85
var music_volume: float = 0.72
var sprint_toggle_mode: bool = false
var selected_map_index: int = 0
var selected_game_mode: int = 0
var selected_team_pref: int = 0
var player_nickname: String = "Боец"
var player_color_index: int = 0
var last_join_ip: String = "127.0.0.1"
var network_port: int = 7777

# Screen
var window_mode: int = 0
var resolution_idx: int = 0
var render_scale: float = 1.0
var upscaler: int = 0
var fps_limit_idx: int = 0
var vsync_enabled: bool = false
var renderer_mode: int = 0

# Graphics
var graphics_preset: int = 2
var shadow_quality: int = 3
var grass_idx: int = 3
var view_distance_idx: int = 2
var aa_mode: int = 1
var ssao_enabled: bool = true
var outline_enabled: bool = true
var rays_enabled: bool = true
var cloud_shadows_enabled: bool = true
# Master switch toggled by F3 in-game (kept for backwards compatibility).
var high_gi_enabled: bool = true

# User-customizable image & player highlight multipliers (1.0 = soft Step 40 baseline).
var user_brightness: float = 1.0
var user_contrast: float = 1.0
var user_saturation: float = 1.0
var user_outline_brightness: float = 1.0
var user_outline_thickness: float = 1.0

var _last_window_sig: String = ""


func _ready() -> void:
	# Disable coalesced mouse/button input accumulation for lowest input latency at 144+ Hz.
	Input.set_use_accumulated_input(false)
	if get_tree() != null and get_tree().root != null:
		get_tree().root.use_occlusion_culling = true
		get_tree().root.size_changed.connect(_on_root_viewport_resized)
	_load_settings()
	apply_audio()
	if DisplayServer.get_name() != "headless":
		apply_display()


func _on_root_viewport_resized() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_apply_render(DisplayServer.window_get_size())


func get_resolution_height() -> int:
	return RESOLUTION_HEIGHTS[clampi(resolution_idx, 0, RESOLUTION_HEIGHTS.size() - 1)]


func get_grass_density() -> float:
	return GRASS_STEPS[clampi(grass_idx, 0, GRASS_STEPS.size() - 1)]


func get_view_distance_scale() -> float:
	return VIEW_DIST_STEPS[clampi(view_distance_idx, 0, VIEW_DIST_STEPS.size() - 1)]


func get_summary_label() -> String:
	var preset_lbl: String = PRESET_NAMES[clampi(graphics_preset, 0, PRESET_CUSTOM)]
	var vp: Viewport = get_tree().root if get_tree() != null else null
	if vp != null and (vp.scaling_3d_scale < 0.99 or get_resolution_height() > 0):
		var out_h: int = int(vp.size.y)
		if DisplayServer.get_name() != "headless":
			out_h = maxi(out_h, DisplayServer.window_get_size().y)
		var eff_h: int = int(roundf(float(maxi(out_h, 1)) * vp.scaling_3d_scale))
		return "%s • %dp" % [preset_lbl, eff_h]
	return preset_lbl


func get_current_renderer_method() -> String:
	return str(RenderingServer.get_current_rendering_method())


func get_current_renderer_mode() -> int:
	var cur: String = get_current_renderer_method()
	var idx: int = RENDERER_METHODS.find(cur)
	return idx if idx >= 0 else 0


func is_forward_plus_active() -> bool:
	return get_current_renderer_method() == "forward_plus"


func is_renderer_restart_needed() -> bool:
	return clampi(renderer_mode, 0, RENDERER_METHODS.size() - 1) != get_current_renderer_mode()


func write_renderer_override() -> void:
	var method: String = RENDERER_METHODS[clampi(renderer_mode, 0, RENDERER_METHODS.size() - 1)]
	var cfg_path: String = OS.get_executable_path().get_base_dir().path_join("override.cfg")
	if OS.has_feature("editor"):
		return
	var cf: ConfigFile = ConfigFile.new()
	cf.load(cfg_path)
	cf.set_value("rendering", "renderer/rendering_method", method)
	cf.save(cfg_path)


func restart_with_selected_renderer() -> void:
	save_settings()
	write_renderer_override()
	if OS.has_feature("editor"):
		return
	var method: String = RENDERER_METHODS[clampi(renderer_mode, 0, RENDERER_METHODS.size() - 1)]
	var args: PackedStringArray = PackedStringArray(["--rendering-method", method])
	OS.create_process(OS.get_executable_path(), args)
	if get_tree() != null:
		get_tree().quit()


func is_low_power_preset() -> bool:
	return graphics_preset == PRESET_LAPTOP or graphics_preset == 0


func apply_preset(preset: int) -> void:
	graphics_preset = clampi(preset, 0, PRESET_CUSTOM)
	match graphics_preset:
		0:
			shadow_quality = 0
			grass_idx = 0
			view_distance_idx = 0
			aa_mode = 0
			ssao_enabled = false
			outline_enabled = false
			rays_enabled = false
			cloud_shadows_enabled = false
			high_gi_enabled = false
		1:
			shadow_quality = 2
			grass_idx = 1
			view_distance_idx = 1
			aa_mode = 1
			ssao_enabled = true
			outline_enabled = false
			rays_enabled = false
			cloud_shadows_enabled = false
			high_gi_enabled = false
		2:
			shadow_quality = 3
			grass_idx = 3
			view_distance_idx = 2
			aa_mode = 1
			ssao_enabled = true
			outline_enabled = true
			rays_enabled = true
			cloud_shadows_enabled = true
			high_gi_enabled = true
		PRESET_LAPTOP:
			# Tuned for integrated laptop GPUs (narrow DDR4/LPDDR bandwidth + thermal throttling protection).
			if DisplayServer.get_name() != "headless":
				var screen_h: int = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()).y
				if screen_h > 720:
					resolution_idx = 1
			render_scale = 0.75
			upscaler = 1
			fps_limit_idx = 3 # 60 FPS cap
			vsync_enabled = false
			shadow_quality = 0
			grass_idx = 0
			view_distance_idx = 0
			aa_mode = 0
			ssao_enabled = false
			outline_enabled = false
			rays_enabled = false
			cloud_shadows_enabled = false
			high_gi_enabled = false
	notify_changed()


func mark_custom() -> void:
	graphics_preset = PRESET_CUSTOM


func notify_changed() -> void:
	apply_display()
	save_settings()
	settings_changed.emit()


func notify_visual_changed() -> void:
	save_settings()
	settings_changed.emit()


func reset_image_defaults() -> void:
	user_brightness = 1.0
	user_contrast = 1.0
	user_saturation = 1.0
	user_outline_brightness = 1.0
	user_outline_thickness = 1.0
	notify_visual_changed()


func apply_color_adjustments_to_env(env: Environment, is_night: bool) -> void:
	if env == null:
		return
	env.adjustment_enabled = true
	var base_exp: float = 0.81 if is_night else 0.80
	var base_brt: float = 0.88
	var base_con: float = 0.91 if is_night else 0.90
	var base_sat: float = 0.93
	var b_clamped: float = clampf(user_brightness, 0.65, 1.40)
	env.tonemap_exposure = clampf(base_exp * pow(b_clamped, 0.55), 0.35, 1.65)
	env.adjustment_brightness = clampf(base_brt * b_clamped, 0.40, 1.60)
	env.adjustment_contrast = clampf(base_con * clampf(user_contrast, 0.70, 1.35), 0.45, 1.55)
	env.adjustment_saturation = clampf(base_sat * clampf(user_saturation, 0.55, 1.35), 0.25, 1.60)


func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = FPS_LIMITS[clampi(fps_limit_idx, 0, FPS_LIMITS.size() - 1)]
	var out_size: Vector2i = _apply_window()
	_apply_render(out_size)


func _apply_window() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1280, 720)
	var screen_idx: int = DisplayServer.window_get_current_screen()
	var screen_size: Vector2i = DisplayServer.screen_get_size(screen_idx)
	var target_h: int = get_resolution_height()
	var win_size: Vector2i = DisplayServer.window_get_size()
	var sig: String = "%d|%d" % [window_mode, resolution_idx]

	if _last_window_sig == "" and OS.get_cmdline_args().has("--resolution"):
		_last_window_sig = sig
		return win_size

	var changed: bool = sig != _last_window_sig
	_last_window_sig = sig

	match window_mode:
		0:
			if changed:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				if target_h > 0:
					var w: int = int(round(float(target_h) * 16.0 / 9.0))
					var usable: Vector2i = DisplayServer.screen_get_usable_rect(screen_idx).size
					win_size = Vector2i(mini(w, usable.x), mini(target_h, usable.y))
					DisplayServer.window_set_size(win_size)
					var origin: Vector2i = DisplayServer.screen_get_usable_rect(screen_idx).position
					DisplayServer.window_set_position(origin + (usable - win_size) / 2)
			return win_size
		1:
			if changed:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
				DisplayServer.window_set_position(DisplayServer.screen_get_position(screen_idx))
				DisplayServer.window_set_size(screen_size)
			return screen_size
		_:
			if changed:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			return screen_size


func _apply_render(out_size: Vector2i) -> void:
	var vp: Viewport = get_tree().root if get_tree() != null else null
	if vp == null:
		return
	var actual_h: int = maxi(out_size.y, int(vp.size.y))
	var target_h: int = get_resolution_height()
	# Fixed 3D resolution cap for >1080p displays (fullscreen, borderless, or maximized windowed).
	var cap_scale: float = clampf(float(target_h) / float(actual_h), 0.25, 1.0) if (target_h > 0 and actual_h > target_h) else 1.0
	var s: float = clampf(clampf(render_scale, 0.5, 1.0) * cap_scale, 0.25, 1.0)
	vp.scaling_3d_scale = s

	if s >= 0.999:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	else:
		match upscaler:
			1:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			2:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			_:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

	# FSR 2.2 includes temporal AA and conflicts with MSAA/FXAA.
	if vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	else:
		vp.msaa_3d = Viewport.MSAA_2X if aa_mode == 2 else Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa_mode == 1 else Viewport.SCREEN_SPACE_AA_DISABLED

	var sq: int = clampi(shadow_quality, 0, SHADOW_ATLAS.size() - 1)
	vp.positional_shadow_atlas_size = SHADOW_ATLAS[sq]
	if is_low_power_preset():
		vp.mesh_lod_threshold = 4.0
		vp.texture_mipmap_bias = 0.35
	elif graphics_preset == 1:
		vp.mesh_lod_threshold = 2.0
		vp.texture_mipmap_bias = 0.0
	else:
		vp.mesh_lod_threshold = 1.0
		vp.texture_mipmap_bias = -0.25 if (vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2) else 0.0
	match sq:
		0, 1:
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		2:
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		_:
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	var use_half_ssao: bool = (graphics_preset <= 1)
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_LOW if use_half_ssao else RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		use_half_ssao,
		0.5,
		1,
		30.0,
		50.0
	)


func apply_audio() -> void:
	var bus_idx: int = 0
	if AudioServer.bus_count > bus_idx:
		var muted: bool = master_volume <= 0.001
		AudioServer.set_bus_mute(bus_idx, muted)
		if not muted:
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(master_volume, 0.0001)))
	var music_bus: int = AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		var m_muted: bool = music_volume <= 0.001
		AudioServer.set_bus_mute(music_bus, m_muted)
		if not m_muted:
			AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(music_volume, 0.0001)))


func save_settings() -> void:
	var cf: ConfigFile = ConfigFile.new()
	cf.set_value("game", "mouse_sensitivity_scale", mouse_sensitivity_scale)
	cf.set_value("game", "master_volume", master_volume)
	cf.set_value("game", "music_volume", music_volume)
	cf.set_value("game", "sprint_toggle_mode", sprint_toggle_mode)
	cf.set_value("game", "selected_map_index", selected_map_index)
	cf.set_value("game", "selected_game_mode", selected_game_mode)
	cf.set_value("game", "selected_team_pref", selected_team_pref)
	cf.set_value("profile", "player_nickname", player_nickname)
	cf.set_value("profile", "player_color_index", player_color_index)
	cf.set_value("profile", "last_join_ip", last_join_ip)
	cf.set_value("profile", "network_port", network_port)
	cf.set_value("screen", "window_mode", window_mode)
	cf.set_value("screen", "resolution_idx", resolution_idx)
	cf.set_value("screen", "render_scale", render_scale)
	cf.set_value("screen", "upscaler", upscaler)
	cf.set_value("screen", "fps_limit_idx", fps_limit_idx)
	cf.set_value("screen", "vsync_enabled", vsync_enabled)
	cf.set_value("screen", "renderer_mode", renderer_mode)
	cf.set_value("graphics", "preset", graphics_preset)
	cf.set_value("graphics", "shadow_quality", shadow_quality)
	cf.set_value("graphics", "grass_idx", grass_idx)
	cf.set_value("graphics", "view_distance_idx", view_distance_idx)
	cf.set_value("graphics", "aa_mode", aa_mode)
	cf.set_value("graphics", "ssao", ssao_enabled)
	cf.set_value("graphics", "outline", outline_enabled)
	cf.set_value("graphics", "rays", rays_enabled)
	cf.set_value("graphics", "cloud_shadows", cloud_shadows_enabled)
	cf.set_value("graphics", "high_gi_enabled", high_gi_enabled)
	cf.set_value("image", "brightness", user_brightness)
	cf.set_value("image", "contrast", user_contrast)
	cf.set_value("image", "saturation", user_saturation)
	cf.set_value("image", "outline_brightness", user_outline_brightness)
	cf.set_value("image", "outline_thickness", user_outline_thickness)
	cf.save(SAVE_PATH)


func _load_settings() -> void:
	var cf: ConfigFile = ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		# First launch: on displays above Full HD or integrated laptop GPUs, apply fast balanced defaults.
		if DisplayServer.get_name() != "headless":
			var screen_h: int = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()).y
			if screen_h > 1080:
				resolution_idx = 3
				upscaler = 1
			if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
				graphics_preset = PRESET_LAPTOP
				resolution_idx = 1
				render_scale = 0.75
				upscaler = 1
				fps_limit_idx = 3 # 60 FPS cap
				vsync_enabled = false
				shadow_quality = 0
				grass_idx = 0
				view_distance_idx = 0
				aa_mode = 0
				ssao_enabled = false
				outline_enabled = false
				rays_enabled = false
				cloud_shadows_enabled = false
				high_gi_enabled = false
		return
	mouse_sensitivity_scale = float(cf.get_value("game", "mouse_sensitivity_scale", mouse_sensitivity_scale))
	master_volume = float(cf.get_value("game", "master_volume", master_volume))
	music_volume = clampf(float(cf.get_value("game", "music_volume", music_volume)), 0.0, 1.0)
	sprint_toggle_mode = bool(cf.get_value("game", "sprint_toggle_mode", sprint_toggle_mode))
	selected_map_index = clampi(int(cf.get_value("game", "selected_map_index", selected_map_index)), 0, MAP_NAMES.size() - 1)
	selected_game_mode = clampi(int(cf.get_value("game", "selected_game_mode", selected_game_mode)), 0, GAME_MODE_NAMES.size() - 1)
	selected_team_pref = clampi(int(cf.get_value("game", "selected_team_pref", selected_team_pref)), 0, TEAM_PREF_NAMES.size() - 1)
	player_nickname = str(cf.get_value("profile", "player_nickname", player_nickname))
	player_color_index = int(cf.get_value("profile", "player_color_index", player_color_index))
	last_join_ip = str(cf.get_value("profile", "last_join_ip", last_join_ip))
	network_port = clampi(int(cf.get_value("profile", "network_port", network_port)), 1024, 65535)
	window_mode = clampi(int(cf.get_value("screen", "window_mode", window_mode)), 0, 2)
	resolution_idx = clampi(int(cf.get_value("screen", "resolution_idx", resolution_idx)), 0, RESOLUTION_HEIGHTS.size() - 1)
	render_scale = clampf(float(cf.get_value("screen", "render_scale", render_scale)), 0.5, 1.0)
	upscaler = clampi(int(cf.get_value("screen", "upscaler", upscaler)), 0, 2)
	fps_limit_idx = clampi(int(cf.get_value("screen", "fps_limit_idx", fps_limit_idx)), 0, FPS_LIMITS.size() - 1)
	vsync_enabled = bool(cf.get_value("screen", "vsync_enabled", vsync_enabled))
	renderer_mode = clampi(int(cf.get_value("screen", "renderer_mode", get_current_renderer_mode())), 0, RENDERER_METHODS.size() - 1)
	graphics_preset = clampi(int(cf.get_value("graphics", "preset", graphics_preset)), 0, PRESET_CUSTOM)
	shadow_quality = clampi(int(cf.get_value("graphics", "shadow_quality", shadow_quality)), 0, 3)
	grass_idx = clampi(int(cf.get_value("graphics", "grass_idx", grass_idx)), 0, GRASS_STEPS.size() - 1)
	view_distance_idx = clampi(int(cf.get_value("graphics", "view_distance_idx", view_distance_idx)), 0, VIEW_DIST_STEPS.size() - 1)
	aa_mode = clampi(int(cf.get_value("graphics", "aa_mode", aa_mode)), 0, 2)
	ssao_enabled = bool(cf.get_value("graphics", "ssao", ssao_enabled))
	outline_enabled = bool(cf.get_value("graphics", "outline", outline_enabled))
	rays_enabled = bool(cf.get_value("graphics", "rays", rays_enabled))
	cloud_shadows_enabled = bool(cf.get_value("graphics", "cloud_shadows", cloud_shadows_enabled))
	high_gi_enabled = bool(cf.get_value("graphics", "high_gi_enabled", high_gi_enabled))
	user_brightness = clampf(float(cf.get_value("image", "brightness", user_brightness)), 0.65, 1.40)
	user_contrast = clampf(float(cf.get_value("image", "contrast", user_contrast)), 0.70, 1.35)
	user_saturation = clampf(float(cf.get_value("image", "saturation", user_saturation)), 0.55, 1.35)
	user_outline_brightness = clampf(float(cf.get_value("image", "outline_brightness", user_outline_brightness)), 0.25, 1.60)
	user_outline_thickness = clampf(float(cf.get_value("image", "outline_thickness", user_outline_thickness)), 0.40, 1.80)
