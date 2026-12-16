extends SceneTree
## Run with --headless --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_stamina_test.gd

const Stamina := preload("res://src/gameplay/day5/scripts/day5_stamina.gd")

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	for fps: int in [20, 30, 60, 75, 120, 144, 240]:
		_at_fps(fps)
	_irregular()
	_rules()
	print("DAY5_STAMINA_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _advance(s: Stamina, fps: int, seconds: int, sprint: bool) -> float:
	var run_time: float = 0.0
	for frame in fps * seconds:
		run_time += s.step(1.0 / fps, sprint, true)
	return run_time


func _at_fps(fps: int) -> void:
	var tag := " @%d fps" % fps
	var s := Stamina.new()
	_advance(s, fps, 5, true)
	_check(absf(s.value - 0.5) < 0.0001, "5 s de corrida deixam metade" + tag)
	_advance(s, fps, 4, true)
	_check(s.value > 0.0 and not s.exhausted, "Ainda corre aos 9 s" + tag)
	var tail := _advance(s, fps, 2, true)
	_check(absf(tail - 1.0) < 0.0001, "Dos 9 aos 11 s só 1 s é de corrida" + tag)
	_check(s.exhausted, "Esgotada após 10 s" + tag)

	s = Stamina.new()
	s.value = 0.0
	_advance(s, fps, 3, false)
	_check(absf(s.value - 0.2) < 0.0001, "3 s de recuperação dão 20%" + tag)
	_advance(s, fps, 11, false)
	_check(s.value < 1.0, "Ainda não está cheia aos 14 s" + tag)
	_advance(s, fps, 1, false)
	_check(absf(s.value - 1.0) < 0.0001, "Cheia aos 15 s" + tag)
	_advance(s, fps, 3, false)
	_check(s.value <= 1.0, "Não passa de cheia" + tag)


func _irregular() -> void:
	var s := Stamina.new()
	var deltas: Array[float] = [0.004, 0.05, 0.0167, 0.1, 0.0293]
	var elapsed: float = 0.0
	var run_time: float = 0.0
	var index: int = 0
	while elapsed < 12.0:
		var delta: float = deltas[index % deltas.size()]
		run_time += s.step(delta, true, true)
		elapsed += delta
		index += 1
	_check(absf(run_time - 10.0) < 0.0001, "Delta irregular corre 10 s no total")


func _rules() -> void:
	var s := Stamina.new()
	s.step(5.0, true, false)
	_check(s.value == 1.0, "Shift parada não gasta")

	s.value = 0.01
	var run_time := s.step(0.5, true, true)
	_check(absf(run_time - 0.1) < 0.000001, "Gasta só o disponível dentro do quadro")

	s.value = 0.0
	s.exhausted = true
	_check(s.step(3.0, true, true) == 0.0, "Esgotada com Shift preso não corre")
	_check(absf(s.value - 0.2) < 0.000001, "Esgotada recupera andando com Shift preso")
	_check(s.step(1.0, true, true) == 0.0, "Continua sem correr até soltar o Shift")

	s.value = 0.0
	s.step(0.15, false, true)
	_check(not s.exhausted, "Soltar o Shift libera")
	_check(s.step(0.05, true, true) > 0.0, "Corre com qualquer quantidade positiva")
