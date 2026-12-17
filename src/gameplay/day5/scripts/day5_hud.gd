extends CanvasLayer
## HUD do Dia 5: barra de stamina, prompt de interação, falas no balão oficial (day5_speech.gd) e
## pensamentos como legenda (estilo prologue_subtitles). Aparência provisória da barra.

const Speech := preload("res://src/gameplay/day5/scripts/day5_speech.gd")

@export var player_path: NodePath

@onready var bar: ProgressBar = $StaminaBar
@onready var prompt: Label = $Prompt
@onready var thought: Label = $Thought
@onready var speech: Node = $Speech
@onready var _player: Node = get_node(player_path)


func _process(_delta: float) -> void:
	var value: float = _player.stamina.value
	bar.value = value
	bar.visible = _player.running or value < 1.0


func set_prompt_visible(shown: bool) -> void:
	prompt.visible = shown


## Fala de personagem no balão; `who` é o nome no roteiro. Texto vazio fecha o balão.
func say(who: String, text: String) -> void:
	speech.say(who, text)


func set_thought(text: String) -> void:
	thought.text = text
	thought.visible = not text.is_empty()
