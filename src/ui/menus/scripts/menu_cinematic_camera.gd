extends Camera3D
## Órbita horizontal de raio constante. Os parâmetros de posição são locais ao nó pai.

## Ativa a órbita. Se desativado em execução, preserva o enquadramento atual.
@export var movement_enabled: bool = true
## Variação máxima em graus para cada lado do ângulo inicial.
@export_range(0.0, 89.0, 0.1) var horizontal_amplitude_degrees: float = 15.0
## Tempo em segundos para passar pelos dois extremos e voltar ao ponto de partida.
@export_range(1.0, 180.0, 0.1, "or_greater") var cycle_seconds: float = 60.0
## Altura acima do ponto de interesse.
@export var orbit_height: float = 7.0
## Distância horizontal ao ponto de interesse.
@export_range(0.1, 300.0, 0.1, "or_greater") var orbit_distance: float = 64.0
## Centro da órbita no espaço do nó pai.
@export var point_of_interest: Vector3 = Vector3.ZERO
## Ajuste do alvo visual nos eixos da órbita, aplicado sem deslocar o seu centro.
@export var framing_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
## Azimute de partida e centro da faixa de movimento. Zero aponta a câmera a partir de +Z.
@export_range(-180.0, 180.0, 0.1) var initial_angle_degrees: float = 0.0

var _phase: float = 0.0


func _ready() -> void:
	if movement_enabled:
		_apply_orbit()


func _process(delta: float) -> void:
	if not movement_enabled:
		return

	_phase = fposmod(_phase + TAU * delta / maxf(cycle_seconds, 0.001), TAU)
	_apply_orbit()


func _apply_orbit() -> void:
	var angle := deg_to_rad(initial_angle_degrees + horizontal_amplitude_degrees * sin(_phase))
	var offset := Vector3(0.0, orbit_height, orbit_distance).rotated(Vector3.UP, angle)
	var target := point_of_interest + framing_offset.rotated(Vector3.UP, angle)
	transform = Transform3D(Basis.IDENTITY, point_of_interest + offset).looking_at(target)
