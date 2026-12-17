extends Control

signal back_requested

const DisplayMode = preload("res://src/ui/menus/scripts/display_mode.gd")

@onready var master_slider: HSlider = $MasterVolume
@onready var music_slider: HSlider = $MusicVolume
@onready var sfx_slider: HSlider = $SFXVolume

@onready var fullscreen_button: LinkButton = $Fullscreen
@onready var back_button: LinkButton = $Back
@onready var language_option: OptionButton = $Language


func _ready() -> void:
	master_slider.value_changed.connect(
		func(value): _set_volume("Master", value)
	)

	music_slider.value_changed.connect(
		func(value): _set_volume("Music", value)
	)

	sfx_slider.value_changed.connect(
		func(value): _set_volume("SFX", value)
	)

	fullscreen_button.pressed.connect(_toggle_fullscreen)
	back_button.pressed.connect(_go_back)
	Locale.bind_selector(language_option)
	

	refresh()


func refresh() -> void:
	_update_fullscreen_text()
	_load_slider(master_slider, "Master")
	_load_slider(music_slider, "Music")
	_load_slider(sfx_slider, "SFX")


func _load_slider(slider: HSlider, bus_name: String) -> void:
	slider.set_value_no_signal(Audio.bus_percent(bus_name))


func _set_volume(bus_name: String, value: float) -> void:
	Audio.set_bus_percent(bus_name, value)


func _toggle_fullscreen() -> void:
	await DisplayMode.cycle(get_tree())
	_update_fullscreen_text()


func _process(_delta: float) -> void:
	_update_fullscreen_text()


func _update_fullscreen_text() -> void:
	fullscreen_button.text = DisplayMode.current_text()


func _go_back() -> void:
	back_requested.emit()
