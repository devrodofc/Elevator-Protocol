extends RefCounted
## Preferências do protótipo. O arquivo guarda apenas valores confirmados.

const DisplayMode = preload("res://src/ui/menus/scripts/display_mode.gd")
const PATH := "user://menu_preferences.cfg"
const BACKUP := PATH + ".bak"
const VERSION := 1
const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
const FPS_LIMITS: Array[int] = [0, 30, 45, 60, 90, 120, 144, 165, 240]
const WINDOW_SIZES: Array[Vector2i] = [
	Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]

static var windowed_size := Vector2i.ZERO
static var _restored := false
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
	return config


func restore(tree: SceneTree) -> void:
	var config := _load_config()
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
	var fps: Variant = config.get_value("video", "fps", video.fps)
	if fullscreen is bool:
		video.fullscreen = fullscreen
	if size is Vector2i and size.x >= 640 and size.y >= 360:
		video.size = fit_size(size)
	if vsync is int and vsync in [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED]:
		video.vsync = vsync
	if fps is int and FPS_LIMITS.has(fps):
		video.fps = fps
	var previous := read_video()
	if not await apply_video(tree, video):
		await apply_video(tree, previous, true)


## Sem um vídeo confirmado, escreve apenas áudio e mantém a seção de vídeo anterior.
func save(confirmed_video: Dictionary = {}) -> Error:
	var config := _load_config()
	if newer_file:
		return ERR_UNAVAILABLE
	config.set_value("meta", "version", VERSION)
	var audio := read_audio()
	for bus in BUSES:
		config.set_value("audio", bus, audio[bus])
	if not confirmed_video.is_empty():
		for key in ["fullscreen", "size", "vsync", "fps"]:
			config.set_value("video", key, confirmed_video[key])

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
		"fps": Engine.max_fps,
		"position": DisplayServer.window_get_position(),
	}


func apply_video(tree: SceneTree, video: Dictionary, restore_position := false) -> bool:
	var requested := fit_size(video.size)
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = video.fps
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
	Engine.max_fps = video.fps
	windowed_size = requested if video.fullscreen else DisplayServer.window_get_size()
	if restore_position and not video.fullscreen and DisplayServer.get_name() != "Wayland":
		var screen := DisplayMode.usable_rect()
		var max_position := (screen.end - requested).max(screen.position)
		tree.root.position = video.position.clamp(screen.position, max_position)
	return Engine.max_fps == int(video.fps)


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
		"fps": ProjectSettings.get_setting("application/run/max_fps", 0),
	}


static func defaults_audio() -> Dictionary:
	return Audio.DEFAULT_BUS_PERCENT.duplicate()


static func read_audio() -> Dictionary:
	var audio := defaults_audio()
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			var volume := AudioServer.get_bus_volume_linear(index) * 100.0
			audio[bus] = 0.0 if AudioServer.is_bus_mute(index) else clampf(volume, 0.0, 100.0)
	return audio


static func apply_audio(audio: Dictionary) -> void:
	for bus in BUSES:
		apply_bus_volume(bus, audio[bus])


static func apply_bus_volume(bus: StringName, percent: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, percent <= 0.0)
	if percent > 0.0:
		AudioServer.set_bus_volume_linear(index, percent / 100.0)
