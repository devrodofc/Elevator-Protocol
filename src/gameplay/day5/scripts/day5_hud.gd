extends CanvasLayer
## HUD do Dia 5: barra de stamina, prompt de interação, legenda das falas e pensamentos.
## Aparência provisória.

@export var player_path: NodePath

@onready var bar: ProgressBar = $StaminaBar
@onready var prompt: Label = $Prompt
@onready var subtitle: Label = $Subtitle
@onready var thought: Label = $Thought
@onready var _player: Node = get_node(player_path)


func _process(_delta: float) -> void:
	var value: float = _player.stamina.value
	bar.value = value
	bar.visible = _player.running or value < 1.0


func set_prompt_visible(shown: bool) -> void:
	prompt.visible = shown


func set_subtitle(text: String) -> void:
	subtitle.text = text
	subtitle.visible = not text.is_empty()


func set_thought(text: String) -> void:
	thought.text = text
	thought.visible = not text.is_empty()
