extends Control

signal back_requested
signal quit_confirmed

const Preferences = preload("res://src/ui/menus/scripts/menu_urban_preferences.gd")
const ORIGINAL_CREDITS := preload("res://src/ui/menus/scenes/credits.tscn")
const VIDEO_CONFIRM_SECONDS := 15.0

var _prefs := Preferences.new()
var _busy := false
var _video_before: Dictionary
var _vsync_adjusted := false
var _sliders: Array[HSlider] = []
var _fade: Tween

@onready var _settings: PanelContainer = $Settings
@onready var _credits: PanelContainer = $Credits
@onready var _quit: PanelContainer = $Quit
@onready var _preview: PanelContainer = $VideoConfirm
@onready var _tabs: TabContainer = $Settings/Content/Tabs
@onready var _audio_rows: VBoxContainer = $"Settings/Content/Tabs/Áudio/Rows"
@onready var _video_rows: VBoxContainer = $"Settings/Content/Tabs/Vídeo/Rows"
@onready var _mode: OptionButton = _video_rows.get_node("Mode/Value")
@onready var _resolution: OptionButton = _video_rows.get_node("Resolution/Value")
@onready var _vsync: OptionButton = _video_rows.get_node("VSync/Value")
@onready var _fps: OptionButton = _video_rows.get_node("FPS/Value")
@onready var _status: Label = $Settings/Content/Status
@onready var _apply_button: Button = $Settings/Content/Footer/Apply
@onready var _keep_button: Button = $VideoConfirm/Content/Buttons/Keep
@onready var _revert_button: Button = $VideoConfirm/Content/Buttons/Revert
@onready var _timer: Timer = $VideoTimer
@onready var _audio_save_timer: Timer = $AudioSaveTimer
@onready var _countdown: Label = $VideoConfirm/Content/Time


func _ready() -> void:
	set_process(false)
	_tabs.get_tab_bar().focus_mode = Control.FOCUS_ALL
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
	for cap in Preferences.FPS_LIMITS:
		_fps.add_item("Sem limite" if cap == 0 else "%d FPS" % cap, cap)
	for option in [_mode, _resolution, _vsync, _fps]:
		var popup: PopupMenu = option.get_popup()
		popup.window_input.connect(_cancel_popup_input.bind(popup))
		option.item_selected.connect(_video_edited)

	$Settings/Content/Footer/Back.pressed.connect(request_back)
	$Settings/Content/Footer/Defaults.pressed.connect(_load_defaults)
	_apply_button.pressed.connect(_apply_form)
	$Credits/Content/Back.pressed.connect(request_back)
	$Quit/Content/Buttons/No.pressed.connect(request_back)
	$Quit/Content/Buttons/Yes.pressed.connect(quit_confirmed.emit)
	_keep_button.pressed.connect(_keep_video)
	_revert_button.pressed.connect(_revert_video)
	_timer.timeout.connect(_revert_video)
	_audio_save_timer.timeout.connect(_save_audio)
	_load_credits()


func restore_preferences() -> void:
	await _prefs.restore_once(get_tree())


func open_settings() -> void:
	show()
	_reveal(_settings)
	_tabs.current_tab = 0
	_status.text = ""
	_sync_form(Preferences.read_audio(), _prefs.read_video())
	_tabs.get_tab_bar().grab_focus()


func open_credits() -> void:
	show()
	_reveal(_credits)
	$Credits/Content/Back.grab_focus()


func open_quit() -> void:
	show()
	_reveal(_quit)
	$Quit/Content/Buttons/No.grab_focus()


func close_panel() -> void:
	if not _audio_save_timer.is_stopped():
		_save_audio()
	if _fade:
		_fade.kill()
	for panel in [_settings, _credits, _quit, _preview]:
		panel.hide()
	hide()


func request_back() -> void:
	if _busy:
		return
	if _preview.visible:
		_revert_video()
	else:
		back_requested.emit()


func cancel_dropdown() -> bool:
	for option in [_mode, _resolution, _vsync, _fps]:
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


func _load_credits() -> void:
	var state := ORIGINAL_CREDITS.get_state()
	for index in state.get_node_count():
		if state.get_node_type(index) != &"Label":
			continue
		for property in state.get_node_property_count(index):
			if state.get_node_property_name(index, property) != &"text":
				continue
			var text: String = state.get_node_property_value(index, property)
			if state.get_node_name(index) == &"CreditsTitle":
				$Credits/Content/Title.text = text
			else:
				var label := Label.new()
				label.theme_type_variation = &"ModalText"
				label.text = text.strip_edges()
				$Credits/Content/Names.add_child(label)
			break


func _sync_form(audio: Dictionary, video: Dictionary) -> void:
	for index in Preferences.BUSES.size():
		var slider := _sliders[index]
		slider.set_value_no_signal(audio[Preferences.BUSES[index]])
		_update_percent(slider.value, slider.get_node("../Percent"))
	_mode.select(1 if video.fullscreen else 0)
	_vsync.select(0 if video.vsync == DisplayServer.VSYNC_DISABLED else 1)
	_fps.select(clampi(_fps.get_item_index(video.fps), 0, _fps.item_count - 1))
	_resolution.clear()
	var preferred := Preferences.fit_size(video.size)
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
	if _save_audio():
		_status.text = "Áudio restaurado. Use Aplicar para confirmar o vídeo."


func _update_resolution_state(index: int) -> void:
	_resolution.disabled = index == 1
	_resolution.focus_mode = FOCUS_NONE if _resolution.disabled else FOCUS_ALL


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
	_status.text = "Use Aplicar para testar o vídeo."


func _apply_form() -> void:
	if _busy:
		return
	_busy = true
	_video_before = _prefs.read_video()
	var picked_size: Vector2i = _resolution.get_selected_metadata()
	var video := {
		"fullscreen": _mode.selected == 1,
		"size": picked_size,
		"vsync": _vsync.get_selected_id(),
		"fps": _fps.get_selected_id(),
	}
	var preview_needed: bool = (
		video.fullscreen != _video_before.fullscreen
		or (not video.fullscreen and video.size != _video_before.size)
	)
	if preview_needed:
		_keep_button.disabled = true
		_revert_button.disabled = true
		_countdown.text = "Aplicando modo de vídeo…"
		_settings.hide()
		_reveal(_preview)
	if not await _prefs.apply_video(get_tree(), video):
		var restored := await _prefs.apply_video(get_tree(), _video_before, true)
		_finish_preview()
		_sync_form(Preferences.read_audio(), _prefs.read_video())
		_status.text = "Vídeo recusado. Modo anterior restaurado." if restored else (
			"Vídeo recusado. A tela mostra os valores atuais."
		)
		_busy = false
		return
	_busy = false
	var current_vsync := DisplayServer.window_get_vsync_mode()
	_vsync_adjusted = current_vsync != int(video.vsync)
	_vsync.select(0 if current_vsync == DisplayServer.VSYNC_DISABLED else 1)
	if preview_needed:
		_keep_button.disabled = false
		_revert_button.disabled = false
		_revert_button.grab_focus()
		_timer.start(VIDEO_CONFIRM_SECONDS)
		set_process(true)
		_process(0.0)
	else:
		_commit_form()


func _process(_delta: float) -> void:
	_countdown.text = "Reversão automática em %d s." % ceili(_timer.time_left)
	if _vsync_adjusted:
		_countdown.text += "\nVSync mantido pelo sistema de janelas."


func _keep_video() -> void:
	if _busy or not _preview.visible:
		return
	_finish_preview()
	_commit_form()


func _revert_video() -> void:
	if _busy or not _preview.visible:
		return
	_busy = true
	_timer.stop()
	set_process(false)
	_keep_button.disabled = true
	_revert_button.disabled = true
	_countdown.text = "Restaurando o modo anterior…"
	var restored := await _prefs.apply_video(get_tree(), _video_before, true)
	_busy = false
	_finish_preview()
	_sync_form(Preferences.read_audio(), _prefs.read_video())
	_status.text = "Modo de vídeo anterior restaurado." if restored else (
		"A tela mostra o modo que o sistema de janelas conseguiu aplicar."
	)


func _finish_preview() -> void:
	_timer.stop()
	set_process(false)
	_preview.hide()
	_reveal(_settings)
	_apply_button.grab_focus()


func _commit_form() -> void:
	_audio_save_timer.stop()
	var result := _prefs.save(_prefs.read_video())
	_status.text = "Preferências salvas." if result == OK else (
		"Preferências aplicadas nesta sessão. Falha ao salvar."
	)
	if result == OK and _vsync_adjusted:
		_status.text = "Vídeo salvo. VSync mantido pelo sistema."
	_sync_form(Preferences.read_audio(), _prefs.read_video())
