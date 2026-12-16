extends CanvasLayer
## HUD do Dia 5: barra de stamina e prompt de interação. Aparência provisória.

@export var player_path: NodePath

@onready var bar: ProgressBar = $StaminaBar
@onready var prompt: Label = $Prompt
@onready var _player: Node = get_node(player_path)


func _process(_delta: float) -> void:
	var value: float = _player.stamina.value
	bar.value = value
	bar.visible = _player.running or value < 1.0


func set_prompt_visible(shown: bool) -> void:
	prompt.visible = shown
