extends RefCounted

# Estado compartilhado apenas durante a sessão, como o fullscreen anterior.
static var _windowed_size := Vector2i.ZERO
static var _changing := false


static func current_text() -> String:
	return "TELA CHEIA" if is_fullscreen() else "JANELA"


static func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or \
		mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


static func cycle(tree: SceneTree, requested_size := Vector2i.ZERO) -> void:
	if _changing:
		return
	_changing = true
	if not is_fullscreen():
		_windowed_size = DisplayServer.window_get_size()
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if _windowed_size == Vector2i.ZERO:
			_windowed_size = Vector2i(
				ProjectSettings.get_setting("display/window/size/window_width_override", 640),
				ProjectSettings.get_setting("display/window/size/window_height_override", 360)
			)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		# Permite ao gerenciador de janelas sair do fullscreen antes de redimensionar.
		# O timer também avança com o jogo pausado (process_always = true).
		await tree.create_timer(0.1, true).timeout
		var size := _windowed_size if requested_size == Vector2i.ZERO else requested_size
		await resize_windowed(tree, size)
	_changing = false


static func resize_windowed(tree: SceneTree, requested_size: Vector2i) -> void:
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var size := requested_size.min(usable.size)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
	DisplayServer.window_set_size(size)
	await tree.process_frame
	if DisplayServer.get_name() != "Wayland":
		DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
