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


static func cycle(tree: SceneTree, requested_size := Vector2i.ZERO) -> bool:
	if _changing:
		return false
	_changing = true
	var applied: bool
	if not is_fullscreen():
		_windowed_size = DisplayServer.window_get_size()
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
		tree.root.mode = Window.MODE_FULLSCREEN
		applied = await wait_for_mode(tree, DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if _windowed_size == Vector2i.ZERO:
			_windowed_size = Vector2i(
				ProjectSettings.get_setting("display/window/size/window_width_override", 640),
				ProjectSettings.get_setting("display/window/size/window_height_override", 360)
			)
		tree.root.mode = Window.MODE_WINDOWED
		applied = await wait_for_mode(tree, DisplayServer.WINDOW_MODE_WINDOWED)
		if applied:
			var size := _windowed_size if requested_size == Vector2i.ZERO else requested_size
			applied = await resize_windowed(tree, size)
	_changing = false
	return applied


static func wait_for_mode(tree: SceneTree, mode: DisplayServer.WindowMode) -> bool:
	for attempt in 21:
		await tree.create_timer(0.05, true).timeout
		if DisplayServer.window_get_mode() == mode:
			return true
	return false


static func usable_rect() -> Rect2i:
	var screen := DisplayServer.window_get_current_screen()
	if DisplayServer.get_name() == "Wayland":
		return Rect2i(Vector2i.ZERO, DisplayServer.screen_get_size(screen))
	return DisplayServer.screen_get_usable_rect(screen)


static func resize_windowed(tree: SceneTree, requested_size: Vector2i) -> bool:
	var usable := usable_rect()
	if usable.size.x <= 0 or usable.size.y <= 0:
		return false
	var size := requested_size.min(usable.size)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
	# Window atualiza também o viewport e a transformação usada pelas áreas de clique.
	tree.root.size = size
	if DisplayServer.get_name() != "Wayland":
		tree.root.position = usable.position + (usable.size - size) / 2
	for attempt in 21:
		await tree.create_timer(0.05, true).timeout
		var difference := (DisplayServer.window_get_size() - size).abs()
		var viewport_difference := (tree.root.size - size).abs()
		var window_matches := maxi(difference.x, difference.y) <= 1
		var viewport_matches := maxi(viewport_difference.x, viewport_difference.y) <= 1
		if window_matches and viewport_matches:
			_windowed_size = tree.root.size
			return true
		if attempt == 2 and DisplayServer.get_name() == "X11":
			# On startup the decorated window can clamp the first resize after fullscreen.
			tree.root.size = size
	return false
