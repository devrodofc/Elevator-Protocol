extends Control

signal back_requested
signal quit_confirmed

const Preferences = preload("res://src/ui/menus/scripts/menu_urban_preferences.gd")
const DisplayMode = preload("res://src/ui/menus/scripts/display_mode.gd")
const Tooltips = preload("res://src/ui/menus/scripts/menu_urban_tooltips.gd")
# URL decodificada do QR original em assets/qr_code.jpeg.
const TEAM_LINKTREE_URL := "https://linktr.ee/qr/2d601ba3-480c-4c47-8676-f6c12ce91fe6"

var _prefs := Preferences.new()
var _busy := false
var _video_edited_since_sync := false
var _sliders: Array[HSlider] = []
var _dropdowns: Array[OptionButton] = []
var _fade: Tween

@onready var _settings: PanelContainer = $Settings
@onready var _credits: PanelContainer = $Credits
@onready var _team_links: PanelContainer = $TeamLinks
@onready var _quit: PanelContainer = $Quit
@onready var _tabs: TabContainer = $Settings/Content/Tabs
@onready var _keyboard_pages: VBoxContainer = $"Settings/Content/Tabs/Teclado/Pages"
@onready var _audio_rows: VBoxContainer = $"Settings/Content/Tabs/Áudio/Rows"
@onready var _video_rows: VBoxContainer = $"Settings/Content/Tabs/Vídeo/Rows"
@onready var _mode: OptionButton = _video_rows.get_node("Mode/Value")
@onready var _resolution: OptionButton = _video_rows.get_node("Resolution/Value")
@onready var _vsync: OptionButton = _video_rows.get_node("VSync/Value")
@onready var _language: OptionButton = _video_rows.get_node("Language/Value")
@onready var _graphics_rows: VBoxContainer = $"Settings/Content/Tabs/Gráficos/Rows"
@onready var _effect_rows: VBoxContainer = $"Settings/Content/Tabs/Gráficos/EffectRows"
@onready var _quality: OptionButton = _graphics_rows.get_node("Quality/Value")
@onready var _graphics_options: Dictionary[String, OptionButton] = {
	"shadows": _graphics_rows.get_node("Shadows/Value"),
	"antialiasing": _graphics_rows.get_node("Antialiasing/Value"),
	"scale": _graphics_rows.get_node("Scale/Value"),
}
@onready var _status: Label = $Settings/Content/Status
@onready var _apply_button: Button = $Settings/Content/Footer/Apply
@onready var _audio_save_timer: Timer = $AudioSaveTimer


func _ready() -> void:
	set_process(false)
	_tabs.get_tab_bar().focus_mode = Control.FOCUS_ALL
	_keyboard_pages.get_node("Pager/Previous").pressed.connect(_show_keyboard_page.bind(false))
	_keyboard_pages.get_node("Pager/Next").pressed.connect(_show_keyboard_page.bind(true))
	for bus in Preferences.BUSES:
		var slider: HSlider = _audio_rows.get_node("%s/Slider" % bus)
		var percent: Label = _audio_rows.get_node("%s/Percent" % bus)
		slider.value_changed.connect(_audio_changed.bind(bus, percent))
		slider.drag_ended.connect(_audio_drag_ended)
		_sliders.append(slider)
	_mode.add_item("Janela")
	_mode.add_item("Tela cheia")
	_mode.item_selected.connect(_update_resolution_state)
	_vsync.add_item("Desativado", DisplayServer.VSYNC_DISABLED)
	_vsync.add_item("Ativado", DisplayServer.VSYNC_ENABLED)
	for option in [_mode, _resolution, _vsync]:
		_dropdowns.append(option)
		option.item_selected.connect(_video_edited)
	# O idioma vale na hora e é gravado pelo Locale, sem depender de Aplicar.
	Locale.bind_selector(_language)
	_dropdowns.append(_language)
	for quality in Preferences.GRAPHICS_PRESETS:
		_quality.add_item(Preferences.GRAPHICS_OPTIONS.shadows[quality], quality)
	_quality.add_item("Personalizada", Preferences.Quality.CUSTOM)
	_quality.item_selected.connect(_quality_selected)
	_dropdowns.append(_quality)
	for key in _graphics_options:
		var option := _graphics_options[key]
		for value in Preferences.GRAPHICS_OPTIONS[key]:
			option.add_item(Preferences.GRAPHICS_OPTIONS[key][value], value)
		option.item_selected.connect(_graphics_edited)
		_dropdowns.append(option)
	for effect in Preferences.VISUAL_EFFECTS:
		var row: Node = _effect_rows.get_node(effect.capitalize())
		var toggle: Button = row.get_node("Enabled")
		var slider: HSlider = row.get_node("Intensity")
		toggle.toggled.connect(_effect_toggled.bind(toggle))
		slider.value_changed.connect(_effect_intensity_edited.bind(row.get_node("Percent")))
	for option in _dropdowns:
		var popup: PopupMenu = option.get_popup()
		popup.window_input.connect(_cancel_popup_input.bind(popup))

	$Settings/Content/Footer/Back.pressed.connect(request_back)
	_graphics_rows.get_node("Navigation/ShowEffects").pressed.connect(_show_effects_page.bind(true))
	_effect_rows.get_node("Navigation/ShowQuality").pressed.connect(_show_effects_page.bind(false))
	$Settings/Content/Footer/Defaults.pressed.connect(_load_defaults)
	_apply_button.pressed.connect(_apply_form)
	$Credits/Content/Footer/Back.pressed.connect(request_back)
	$Credits/Content/Footer/TeamLinks.pressed.connect(_open_team_links)
	$TeamLinks/Content/Footer/Back.pressed.connect(request_back)
	$TeamLinks/Content/Footer/Open.pressed.connect(_open_linktree)
	$Quit/Content/Buttons/No.pressed.connect(request_back)
	$Quit/Content/Buttons/Yes.pressed.connect(quit_confirmed.emit)
	_audio_save_timer.timeout.connect(_save_audio)
	var tooltips := Tooltips.new()
	tooltips.name = "Tooltips"
	add_child(tooltips)
	tooltips.attach(_settings)


func restore_preferences() -> void:
	await _prefs.restore_once(get_tree())


func open_settings() -> void:
	show()
	_reveal(_settings)
	_tabs.current_tab = 0
	_show_keyboard_page(false)
	_show_effects_page(false, false)
	_status.text = ""
	_sync_form(Preferences.read_audio(), _prefs.read_video())
	_sync_graphics(_prefs.read_graphics())
	_sync_effects(_prefs.read_effects())
	_tabs.get_tab_bar().grab_focus()


func _show_keyboard_page(second: bool) -> void:
	var previous: Button = _keyboard_pages.get_node("Pager/Previous")
	var next: Button = _keyboard_pages.get_node("Pager/Next")
	var had_focus := previous.has_focus() or next.has_focus()
	_keyboard_pages.get_node("First").visible = not second
	_keyboard_pages.get_node("Second").visible = second
	_keyboard_pages.get_node("Pager/Number").text = "2/2" if second else "1/2"
	previous.disabled = not second
	next.disabled = second
	if had_focus:
		(previous if second else next).grab_focus()


func open_credits() -> void:
	show()
	_reveal(_credits)
	$Credits/Content/Footer/Back.grab_focus()


func _open_team_links() -> void:
	if _fade:
		_fade.kill()
	_credits.hide()
	$TeamLinks/Content/Error.hide()
	_team_links.show()
	$TeamLinks/Content/Footer/Open.grab_focus()


func _open_linktree() -> void:
	$TeamLinks/Content/Error.visible = OS.shell_open(TEAM_LINKTREE_URL) != OK


func open_quit() -> void:
	show()
	_reveal(_quit)
	$Quit/Content/Buttons/No.grab_focus()


func close_panel() -> void:
	if not _audio_save_timer.is_stopped():
		_save_audio()
	if _fade:
		_fade.kill()
	for panel in [_settings, _credits, _team_links, _quit]:
		panel.hide()
	hide()


func request_back() -> void:
	if _busy:
		return
	if _team_links.visible:
		_team_links.hide()
		_credits.modulate.a = 1.0
		_credits.show()
		$Credits/Content/Footer/TeamLinks.grab_focus()
		return
	back_requested.emit()


func cancel_dropdown() -> bool:
	for option in _dropdowns:
		var popup: PopupMenu = option.get_popup()
		if popup.visible:
			popup.hide()
			return true
	return false


func _cancel_popup_input(event: InputEvent, popup: PopupMenu) -> void:
	if event.is_action_pressed("ui_cancel"):
		popup.set_input_as_handled()
		popup.hide()


func _reveal(panel: Control) -> void:
	if _fade:
		_fade.kill()
	panel.modulate.a = 0.0
	panel.show()
	_fade = create_tween()
	_fade.tween_property(panel, "modulate:a", 1.0, 0.12)


func _sync_form(audio: Dictionary, video: Dictionary) -> void:
	_video_edited_since_sync = false
	for index in Preferences.BUSES.size():
		var slider := _sliders[index]
		slider.set_value_no_signal(audio[Preferences.BUSES[index]])
		_update_percent(slider.value, slider.get_node("../Percent"))
	_mode.select(1 if video.fullscreen else 0)
	_vsync.select(0 if video.vsync == DisplayServer.VSYNC_DISABLED else 1)
	_resolution.clear()
	var preferred := Preferences.fit_size(video.size)
	if not video.fullscreen and DisplayMode.is_fullscreen():
		preferred = Preferences.fit_size(Vector2i(1600, 900))
	for size in Preferences.available_sizes(preferred):
		_resolution.add_item("%d × %d" % [size.x, size.y])
		var item := _resolution.item_count - 1
		_resolution.set_item_metadata(item, size)
		if size == preferred:
			_resolution.select(item)
	_update_resolution_state(_mode.selected)


func _load_defaults() -> void:
	Preferences.apply_audio(Preferences.defaults_audio())
	_sync_form(Preferences.read_audio(), Preferences.defaults_video())
	_video_edited_since_sync = true
	_sync_graphics(Preferences.defaults_graphics())
	_sync_effects(Preferences.defaults_effects())
	if _save_audio():
		_status.text = "Áudio restaurado. Use Aplicar para confirmar as demais opções."


func _show_effects_page(show_effects: bool, move_focus := true) -> void:
	_graphics_rows.visible = not show_effects
	_effect_rows.visible = show_effects
	if move_focus:
		var button: Control = _effect_rows.get_node("Grain/Enabled") if show_effects else (
			_graphics_rows.get_node("Navigation/ShowEffects")
		)
		button.grab_focus()


func _sync_effects(effects: Dictionary) -> void:
	for effect in Preferences.VISUAL_EFFECTS:
		var row: Node = _effect_rows.get_node(effect.capitalize())
		var toggle: Button = row.get_node("Enabled")
		var slider: HSlider = row.get_node("Intensity")
		var enabled: bool = effects[effect + "_enabled"]
		toggle.set_pressed_no_signal(enabled)
		toggle.text = "Ligado" if enabled else "Desligado"
		slider.set_value_no_signal(effects[effect + "_percent"])
		_update_percent(slider.value, row.get_node("Percent"))


func _read_effects_form() -> Dictionary:
	var effects := {}
	for effect in Preferences.VISUAL_EFFECTS:
		var row: Node = _effect_rows.get_node(effect.capitalize())
		var toggle: Button = row.get_node("Enabled")
		var slider: HSlider = row.get_node("Intensity")
		effects[effect + "_enabled"] = toggle.button_pressed
		effects[effect + "_percent"] = roundi(slider.value)
	return effects


func _effect_toggled(enabled: bool, toggle: Button) -> void:
	toggle.text = "Ligado" if enabled else "Desligado"
	_status.text = "Use Aplicar para confirmar os efeitos."


func _effect_intensity_edited(value: float, label: Label) -> void:
	_update_percent(value, label)
	_status.text = "Use Aplicar para confirmar os efeitos."


func _sync_graphics(graphics: Dictionary) -> void:
	for key in _graphics_options:
		var option := _graphics_options[key]
		option.select(option.get_item_index(graphics[key]))
	_quality.select(_quality.get_item_index(Preferences.graphics_preset(graphics)))


func _read_graphics_form() -> Dictionary:
	var graphics := {"custom": _quality.get_selected_id() == Preferences.Quality.CUSTOM}
	for key in _graphics_options:
		graphics[key] = _graphics_options[key].get_selected_id()
	return graphics


func _quality_selected(_index: int) -> void:
	var quality := _quality.get_selected_id()
	if quality != Preferences.Quality.CUSTOM:
		_sync_graphics(Preferences.GRAPHICS_PRESETS[quality])
	_status.text = "Use Aplicar para confirmar os gráficos."


func _graphics_edited(_index: int) -> void:
	if Preferences.graphics_preset(_read_graphics_form()) != _quality.get_selected_id():
		_quality.select(_quality.get_item_index(Preferences.Quality.CUSTOM))
	_status.text = "Use Aplicar para confirmar os gráficos."


func _update_resolution_state(index: int) -> void:
	_resolution.disabled = index == 1
	_resolution.focus_mode = FOCUS_NONE if _resolution.disabled else FOCUS_ALL
	if index == 0 and DisplayMode.is_fullscreen():
		_select_resolution(Preferences.fit_size(Vector2i(1600, 900)))


func _select_resolution(preferred: Vector2i) -> void:
	for item in _resolution.item_count:
		if _resolution.get_item_metadata(item) == preferred:
			_resolution.select(item)
			return


func _update_percent(value: float, label: Label) -> void:
	label.text = "%d%%" % roundi(value)


func _audio_changed(value: float, bus: StringName, label: Label) -> void:
	Preferences.apply_bus_volume(bus, value)
	_update_percent(value, label)
	_audio_save_timer.start()


func _audio_drag_ended(changed: bool) -> void:
	if changed and not _audio_save_timer.is_stopped():
		_save_audio()


func _save_audio() -> bool:
	_audio_save_timer.stop()
	if _prefs.save() == OK:
		return true
	_status.text = "Áudio aplicado nesta sessão. Falha ao salvar."
	return false


func _video_edited(_index: int) -> void:
	_video_edited_since_sync = true
	_status.text = "Use Aplicar para testar o vídeo."


func _apply_form() -> void:
	if _busy:
		return
	_busy = true
	var graphics := _read_graphics_form()
	var effects := _read_effects_form()
	var current := _prefs.read_video()
	var picked_size: Vector2i = _resolution.get_selected_metadata()
	var requested := {
		"fullscreen": _mode.selected == 1,
		"size": picked_size,
		"vsync": _vsync.get_selected_id(),
	}
	var video_changed := false
	if _video_edited_since_sync:
		for key in ["fullscreen", "size", "vsync"]:
			if requested[key] != current[key]:
				current[key] = requested[key]
				video_changed = true
	if video_changed and not await _prefs.apply_video(get_tree(), current):
		_status.text = "Vídeo recusado. A tela mostra os valores atuais."
		_busy = false
		return
	_busy = false
	var current_vsync := DisplayServer.window_get_vsync_mode()
	_vsync.select(0 if current_vsync == DisplayServer.VSYNC_DISABLED else 1)
	Preferences.apply_graphics(get_tree(), graphics)
	Preferences.apply_effects(get_tree(), effects)
	_commit_form(graphics, effects)


func _commit_form(graphics: Dictionary, effects: Dictionary) -> void:
	_audio_save_timer.stop()
	var result := _prefs.save(_prefs.read_video(), graphics, effects)
	_status.text = "Preferências salvas." if result == OK else (
		"Preferências aplicadas nesta sessão. Falha ao salvar."
	)
	_sync_form(Preferences.read_audio(), _prefs.read_video())
	_sync_graphics(_prefs.read_graphics())
	_sync_effects(_prefs.read_effects())
