extends RefCounted
## Preferências do protótipo. O arquivo guarda apenas valores confirmados.

enum Quality { LOW, MEDIUM, HIGH, CUSTOM }
enum Antialiasing { ORIGINAL, OFF, FXAA, MSAA_2X, MSAA_4X }

const DisplayMode = preload("res://src/ui/menus/scripts/display_mode.gd")
const PATH := "user://menu_preferences.cfg"
const BACKUP := PATH + ".bak"
const VERSION := 1
const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
## Versão da escala dos sliders Geral e SFX. Sem a chave, o valor salvo é da escala antiga.
const AUDIO_GAIN_VERSION := 2
## Limite fixo, sem controle no menu: 0 (sem limite), o padrão da Godot que o projeto não altera.
## Um "video/fps" salvo por versões anteriores não é aplicado.
const MAX_FPS := 0
const GRAPHICS_OPTIONS := {
	"shadows": {Quality.LOW: "Baixa", Quality.MEDIUM: "Média", Quality.HIGH: "Alta"},
	"antialiasing": {
		Antialiasing.ORIGINAL: "Original da cena",
		Antialiasing.OFF: "Desativado",
		Antialiasing.FXAA: "FXAA",
		Antialiasing.MSAA_2X: "MSAA 2x",
		Antialiasing.MSAA_4X: "MSAA 4x",
	},
	"scale": {50: "50%", 75: "75%", 85: "85%", 100: "100%"},
}
const GRAPHICS_PRESETS := {
	Quality.LOW: {"shadows": Quality.LOW, "antialiasing": Antialiasing.OFF, "scale": 75},
	Quality.MEDIUM: {"shadows": Quality.MEDIUM, "antialiasing": Antialiasing.FXAA, "scale": 85},
	Quality.HIGH: {"shadows": Quality.HIGH, "antialiasing": Antialiasing.ORIGINAL, "scale": 100},
}
const ROOM_VIEWPORTS := &"campaign_graphics_viewports"
const SHADOW_SETTINGS := "rendering/lights_and_shadows/"
const VISUAL_EFFECTS := ["grain", "dithering", "vignette", "grading"]
const EFFECTS_TARGETS := &"visual_effects_targets"
const WINDOW_SIZES: Array[Vector2i] = [
	Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]

static var windowed_size := Vector2i.ZERO
static var _restored := false
static var _graphics: Dictionary = {}
static var _effects: Dictionary = {}
var newer_file := false


func restore_once(tree: SceneTree) -> void:
	if _restored:
		return
	_restored = true
	await restore(tree)


func _load_config() -> ConfigFile:
	newer_file = false
	var config := ConfigFile.new()
	var result := config.load(PATH)
	if result == OK and config.has_section_key("meta", "version"):
		var version: Variant = config.get_value("meta", "version")
		newer_file = version is int and int(version) > VERSION
	if newer_file:
		return ConfigFile.new()
	if result != OK or config.get_value("meta", "version", 0) != VERSION:
		config.clear()
		if config.load(BACKUP) != OK or config.get_value("meta", "version", 0) != VERSION:
			config.clear()
	_migrate_audio(config)
	return config


static func _migrate_audio(config: ConfigFile) -> void:
	if not config.has_section("audio") or config.has_section_key("audio", "gain_version"):
		return
	for bus: StringName in Audio.GAIN_BUSES:
		if not config.has_section_key("audio", bus):
			continue
		var stored: Variant = config.get_value("audio", bus)
		if (stored is float or stored is int) and is_finite(float(stored)):
			config.set_value("audio", bus, clampf(float(stored), 0.0, 100.0) / Audio.MAX_GAIN)
	config.set_value("audio", "gain_version", AUDIO_GAIN_VERSION)


func restore(tree: SceneTree) -> void:
	Engine.max_fps = MAX_FPS
	var config := _load_config()
	if _graphics.is_empty():
		_read_graphics_config(config)
	if _effects.is_empty():
		_effects = _read_effects_config(config)
	apply_graphics(tree, _graphics)
	if config.has_section("audio"):
		var audio := defaults_audio()
		for bus in BUSES:
			var stored: Variant = config.get_value("audio", bus, audio[bus])
			if (stored is float or stored is int) and is_finite(float(stored)):
				audio[bus] = clampf(float(stored), 0.0, 100.0)
		apply_audio(audio)
	if not config.has_section("video"):
		return

	var video := defaults_video()
	var fullscreen: Variant = config.get_value("video", "fullscreen", video.fullscreen)
	var size: Variant = config.get_value("video", "size", video.size)
	var vsync: Variant = config.get_value("video", "vsync", video.vsync)
	if fullscreen is bool:
		video.fullscreen = fullscreen
	if size is Vector2i and size.x >= 640 and size.y >= 360:
		video.size = fit_size(size)
	if vsync is int and vsync in [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED]:
		video.vsync = vsync
	var previous := read_video()
	if not await apply_video(tree, video):
		await apply_video(tree, previous, true)


## O áudio é salvo automaticamente. Vídeo, gráficos e efeitos exigem Aplicar.
func save(
	confirmed_video: Dictionary = {}, confirmed_graphics: Dictionary = {},
	confirmed_effects: Dictionary = {}
) -> Error:
	var config := _load_config()
	if newer_file:
		return ERR_UNAVAILABLE
	config.set_value("meta", "version", VERSION)
	config.set_value("audio", "gain_version", AUDIO_GAIN_VERSION)
	if config.has_section_key("video", "fps"):
		config.erase_section_key("video", "fps")
	var audio := read_audio()
	for bus in BUSES:
		config.set_value("audio", bus, audio[bus])
	if not confirmed_video.is_empty():
		for key in ["fullscreen", "size", "vsync"]:
			config.set_value("video", key, confirmed_video[key])
	if not confirmed_graphics.is_empty():
		for key in confirmed_graphics:
			config.set_value("graphics", key, confirmed_graphics[key])
	for key in confirmed_effects:
		config.set_value("effects", key, confirmed_effects[key])

	var temp := PATH + ".tmp"
	var result := config.save(temp)
	if result != OK:
		return result
	var previous := ConfigFile.new()
	if previous.load(PATH) == OK:
		var version: Variant = previous.get_value("meta", "version", 0)
		if version is int and int(version) > VERSION:
			return ERR_UNAVAILABLE
		if version == VERSION:
			result = DirAccess.copy_absolute(PATH, BACKUP)
			if result != OK:
				return result
	return DirAccess.rename_absolute(temp, PATH)


static func defaults_effects() -> Dictionary:
	var effects := {}
	for effect in VISUAL_EFFECTS:
		effects[effect + "_enabled"] = true
		effects[effect + "_percent"] = 100
	return effects


static func _read_effects_config(config: ConfigFile) -> Dictionary:
	var effects := defaults_effects()
	for effect in VISUAL_EFFECTS:
		var enabled_key: String = effect + "_enabled"
		var percent_key: String = effect + "_percent"
		var enabled: Variant = config.get_value("effects", enabled_key, effects[enabled_key])
		var percent: Variant = config.get_value("effects", percent_key, effects[percent_key])
		if enabled is bool:
			effects[enabled_key] = enabled
		if percent is int and percent >= 0 and percent <= 100:
			effects[percent_key] = percent
	return effects


func read_effects() -> Dictionary:
	if _effects.is_empty():
		_effects = _read_effects_config(_load_config())
	return _effects.duplicate()


func attach_effects(target: Node) -> void:
	target.add_to_group(EFFECTS_TARGETS)
	target.apply_visual_effects(read_effects())


static func apply_effects(tree: SceneTree, effects: Dictionary) -> void:
	_effects = effects.duplicate()
	tree.call_group(EFFECTS_TARGETS, &"apply_visual_effects", _effects)


static func effect_strength(effects: Dictionary, effect: String) -> float:
	return float(effects[effect + "_percent"]) / 100.0 if effects[effect + "_enabled"] else 0.0


static func defaults_graphics() -> Dictionary:
	return GRAPHICS_PRESETS[Quality.HIGH].duplicate()


static func graphics_preset(graphics: Dictionary) -> int:
	if not graphics.get("custom", false):
		for quality in GRAPHICS_PRESETS:
			var preset: Dictionary = GRAPHICS_PRESETS[quality]
			if (
				preset.shadows == graphics.shadows
				and preset.antialiasing == graphics.antialiasing
				and preset.scale == graphics.scale
			):
				return quality
	return Quality.CUSTOM


func read_graphics() -> Dictionary:
	if _graphics.is_empty():
		_read_graphics_config(_load_config())
	return _graphics.duplicate()


static func _read_graphics_config(config: ConfigFile) -> void:
	_graphics = defaults_graphics()
	for key in GRAPHICS_OPTIONS:
		var value: Variant = config.get_value("graphics", key, _graphics[key])
		if value is int and GRAPHICS_OPTIONS[key].has(value):
			_graphics[key] = value
	var custom: Variant = config.get_value("graphics", "custom", false)
	_graphics.custom = custom is bool and custom


func attach_campaign_view(view: SubViewport) -> void:
	view.add_to_group(ROOM_VIEWPORTS)
	apply_graphics(view.get_tree(), read_graphics())


static func apply_graphics(tree: SceneTree, graphics: Dictionary) -> void:
	_graphics = graphics.duplicate()
	var atlas: int = ProjectSettings.get_setting_with_override(
		SHADOW_SETTINGS + "directional_shadow/size"
	)
	var use_16_bits: bool = ProjectSettings.get_setting_with_override(
		SHADOW_SETTINGS + "directional_shadow/16_bits"
	)
	var shift := Quality.HIGH - int(graphics.shadows)
	RenderingServer.directional_shadow_atlas_set_size(atlas >> shift, use_16_bits)
	var root_atlas: int = ProjectSettings.get_setting_with_override(
		SHADOW_SETTINGS + "positional_shadow/atlas_size"
	)
	_apply_graphics_to_view(tree.root, graphics, Viewport.MSAA_DISABLED, root_atlas >> shift)
	for view in tree.get_nodes_in_group(ROOM_VIEWPORTS):
		# RoomViewport usava MSAA 2x e o atlas padrão de SubViewport, de 2048.
		_apply_graphics_to_view(view, graphics, Viewport.MSAA_2X, 2048 >> shift)


static func _apply_graphics_to_view(
	view: Viewport, graphics: Dictionary, original_msaa: Viewport.MSAA, atlas_size: int
) -> void:
	view.positional_shadow_atlas_size = atlas_size
	view.scaling_3d_scale = float(graphics.scale) / 100.0
	var msaa := Viewport.MSAA_DISABLED
	match graphics.antialiasing:
		Antialiasing.ORIGINAL:
			msaa = original_msaa
		Antialiasing.MSAA_2X:
			msaa = Viewport.MSAA_2X
		Antialiasing.MSAA_4X:
			msaa = Viewport.MSAA_4X
	view.msaa_3d = msaa
	view.screen_space_aa = (
		Viewport.SCREEN_SPACE_AA_FXAA if graphics.antialiasing == Antialiasing.FXAA
		else Viewport.SCREEN_SPACE_AA_DISABLED
	)


func read_video() -> Dictionary:
	var fullscreen := DisplayMode.is_fullscreen()
	var size := windowed_size
	if not fullscreen:
		var actual := DisplayServer.window_get_size()
		if actual.x >= 640 and actual.y >= 360:
			size = actual
	if size == Vector2i.ZERO:
		size = defaults_video().size
	return {
		"fullscreen": fullscreen,
		"size": size,
		"vsync": DisplayServer.window_get_vsync_mode(),
		"position": DisplayServer.window_get_position(),
	}


func apply_video(tree: SceneTree, video: Dictionary, restore_position := false) -> bool:
	var requested := fit_size(video.size)
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = MAX_FPS
		windowed_size = requested
		return true
	var applied := true
	if DisplayMode.is_fullscreen() != video.fullscreen:
		applied = await DisplayMode.cycle(tree, requested)
	elif not video.fullscreen and DisplayServer.window_get_size() != requested:
		tree.root.mode = Window.MODE_WINDOWED
		applied = await DisplayMode.wait_for_mode(tree, DisplayServer.WINDOW_MODE_WINDOWED)
		if applied:
			applied = await DisplayMode.resize_windowed(tree, requested)
	if not applied:
		return false
	if DisplayServer.window_get_vsync_mode() != int(video.vsync):
		DisplayServer.window_set_vsync_mode(video.vsync)
		# O renderer pode negociar outro modo ao recriar a swapchain.
		await tree.create_timer(0.15, true).timeout
	Engine.max_fps = MAX_FPS
	windowed_size = requested if video.fullscreen else DisplayServer.window_get_size()
	if restore_position and not video.fullscreen and DisplayServer.get_name() != "Wayland":
		var screen := DisplayMode.usable_rect()
		var max_position := (screen.end - requested).max(screen.position)
		tree.root.position = video.position.clamp(screen.position, max_position)
	return true


static func available_sizes(current: Vector2i) -> Array[Vector2i]:
	var available := usable_size()
	var result: Array[Vector2i] = []
	for size in WINDOW_SIZES:
		if size.x <= available.x and size.y <= available.y:
			result.append(size)
	current = fit_size(current)
	if not result.has(current):
		result.append(current)
	return result


static func fit_size(size: Vector2i) -> Vector2i:
	size = size.max(Vector2i(640, 360))
	var usable := usable_size()
	var scale := minf(1.0, minf(float(usable.x) / size.x, float(usable.y) / size.y))
	return Vector2i(Vector2(size) * scale).max(Vector2i(640, 360))


static func usable_size() -> Vector2i:
	var size := DisplayMode.usable_rect().size
	return size if size.x >= 640 and size.y >= 360 else Vector2i(1920, 1080)


static func defaults_video() -> Dictionary:
	var mode: int = ProjectSettings.get_setting("display/window/size/mode", 0)
	return {
		"fullscreen": mode in [
			DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
		],
		"size": fit_size(Vector2i(
			ProjectSettings.get_setting("display/window/size/window_width_override", 1280),
			ProjectSettings.get_setting("display/window/size/window_height_override", 720)
		)),
		"vsync": ProjectSettings.get_setting("display/window/vsync/vsync_mode", 1),
	}


static func defaults_audio() -> Dictionary:
	return Audio.DEFAULT_BUS_PERCENT.duplicate()


static func read_audio() -> Dictionary:
	var audio := defaults_audio()
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) >= 0:
			audio[bus] = Audio.bus_percent(bus)
	return audio


static func apply_audio(audio: Dictionary) -> void:
	for bus in BUSES:
		apply_bus_volume(bus, audio[bus])


static func apply_bus_volume(bus: StringName, percent: float) -> void:
	Audio.set_bus_percent(bus, percent)
