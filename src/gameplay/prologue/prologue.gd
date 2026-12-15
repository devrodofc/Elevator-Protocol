extends Node
## Prólogo em primeira pessoa (roteiro v4.1, P-01 a P-04): linha do tempo automática.
## E1 (esqueleto): fade de preto, câmera, legendas e fim. Arte e cenário vêm depois.
## Quem integra (menu/tutorial) conecta `prologue_finished`; este script não troca cena.

## Emitido uma vez, ao terminar ou ao pular (Esc), com a tela já preta.
signal prologue_finished

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Subtitles = preload("res://src/gameplay/prologue/prologue_subtitles.gd")

## Pose de jogo do tutorial (reception_3d.gd: CAMERA_POSITION e CAMERA_PITCH_DEG;
## fov da base reception.tscn).
## Conferida por prologue_test.gd contra o código do tutorial.
const FINAL_CAMERA_POSITION := Vector3(0.0, 1.62, 2.4)
const FINAL_CAMERA_PITCH_DEG := -14.0
const FINAL_CAMERA_FOV := 70.0

const FADE_IN := 1.2
const FADE_OUT := 0.6
const TEXT_FADE := 0.25
const BASE_HOLD := 0.9
const HOLD_PER_CHAR := 0.035

## Multiplicador de tempo (testes usam valores altos). 1 = ritmo normal.
@export_range(0.1, 100.0, 0.1) var time_scale: float = 1.0
@export var auto_start: bool = true

var camera: Camera3D
var finished: bool = false

var _black: ColorRect
var _subtitles: Subtitles
var _skipping: bool = false
var _generation: int = 0


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Overlay"
	layer.layer = 5
	add_child(layer)
	_subtitles = Subtitles.new()
	_subtitles.name = "Subtitles"
	layer.add_child(_subtitles)
	_black = ColorRect.new()
	_black.name = "Black"
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_black)
	layer.move_child(_black, 0)  # a legenda fica acima do preto

	camera = Camera3D.new()
	camera.name = "PrologueCamera"
	camera.fov = FINAL_CAMERA_FOV
	camera.current = true
	add_child(camera)
	camera.position = FINAL_CAMERA_POSITION
	camera.rotation.x = deg_to_rad(FINAL_CAMERA_PITCH_DEG)
	if auto_start:
		play()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		skip()
		get_viewport().set_input_as_handled()


func play() -> void:
	_generation += 1
	var generation := _generation
	finished = false
	_skipping = false
	_black.color.a = 1.0
	_subtitles.clear()
	await _wait(0.3)  # tela preta com o som da cidade (áudio entra na E5)
	if not _alive(generation):
		return
	await _fade_black(0.0, FADE_IN)
	for scene in Lines.SCENES:
		for beat: Dictionary in scene["beats"]:
			if not _alive(generation):
				return
			if beat["kind"] == "action":
				await _perform(beat["text"])
			else:
				await _say(beat["text"])
	if not _alive(generation):
		return
	await _fade_black(1.0, FADE_OUT)
	_finish(generation)


## Esc: apaga a legenda, escurece suavemente e encerra com o mesmo sinal.
func skip() -> void:
	if finished or _skipping:
		return
	_skipping = true
	_generation += 1
	var generation := _generation
	_subtitles.clear()
	await _fade_black(1.0, FADE_OUT)
	_finish(generation)


## Ações da cena (E2-E4 preenchem): por ora, só marcam o ritmo.
func _perform(_action: String) -> void:
	await _wait(0.2)


func _say(text: String) -> void:
	await _subtitles.show_text(text, TEXT_FADE / time_scale)
	await _wait(BASE_HOLD + HOLD_PER_CHAR * text.length())
	await _subtitles.hide_text(TEXT_FADE / time_scale)


func _fade_black(target: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_black, "color:a", target, duration / time_scale)
	await tween.finished


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds / time_scale).timeout


func _alive(generation: int) -> bool:
	return generation == _generation and is_inside_tree()


func _finish(generation: int) -> void:
	if generation != _generation or finished:
		return
	finished = true
	prologue_finished.emit()
