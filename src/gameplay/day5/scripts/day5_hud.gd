extends CanvasLayer
## HUD do Dia 5: barra de stamina, prompt de interação, falas no balão oficial (day5_speech.gd) e
## pensamentos como legenda (estilo prologue_subtitles). Aparência provisória da barra.

const Speech := preload("res://src/gameplay/day5/scripts/day5_speech.gd")
## D5-AJUSTES: aviso na janela do E3 durante a perseguição.
const ESCAPE_PROMPT := "[E] Entrar no elevador"

@export var player_path: NodePath
## Tempo da dica "Shift · Correr" na tela, no início da perseguição, antes de sumir sozinha.
@export_range(0.5, 10.0, 0.1, "suffix:s") var sprint_hint_time: float = 4.0
@export_range(0.0, 2.0, 0.05, "suffix:s") var sprint_hint_fade: float = 0.5

var _sprint_tween: Tween

@onready var bar: ProgressBar = $StaminaBar
@onready var prompt: Label = $Prompt
@onready var thought: Label = $Thought
@onready var speech: Node = $Speech
@onready var sprint_hint: Control = $SprintHint
@onready var _player: Node = get_node(player_path)
## Texto do prompt na cena ("Aperte E para interagir"), usado fora da janela do E3.
@onready var _default_prompt: String = prompt.text


func _process(_delta: float) -> void:
	var value: float = _player.stamina.value
	bar.value = value
	bar.visible = _player.running or value < 1.0


## `text` vazio usa o prompt padrão da cena.
func set_prompt_visible(shown: bool, text: String = "") -> void:
	prompt.text = text if not text.is_empty() else _default_prompt
	prompt.visible = shown


## Fala de personagem no balão; `who` é o nome no roteiro e `actor`, quem fala (o balão o segue).
## Texto vazio fecha o balão.
func say(who: String, text: String, actor: Node3D = null) -> void:
	speech.say(who, text, actor)


## Dica de correr (estilo da dica "Mover" da recepção): aparece e some sozinha.
func show_sprint_hint() -> void:
	hide_sprint_hint()
	sprint_hint.modulate.a = 1.0
	sprint_hint.show()
	_sprint_tween = create_tween()
	_sprint_tween.tween_interval(sprint_hint_time)
	_sprint_tween.tween_property(sprint_hint, "modulate:a", 0.0, sprint_hint_fade)
	_sprint_tween.tween_callback(sprint_hint.hide)


func hide_sprint_hint() -> void:
	if _sprint_tween:
		_sprint_tween.kill()
		_sprint_tween = null
	sprint_hint.hide()


func set_thought(text: String) -> void:
	thought.text = text
	thought.visible = not text.is_empty()
