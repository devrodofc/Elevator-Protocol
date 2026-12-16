extends RefCounted
## Stamina do Dia 5 (roteiro v4.1, D5-01). `value` vai de 0 (vazia) a 1 (cheia).

var drain_time: float = 10.0
var recover_time: float = 15.0
var value: float = 1.0
## Esvaziou com o Shift pressionado: só volta a correr depois de soltar e apertar de novo.
## Sem isso, segurar Shift alternaria recuperar/gastar a cada quadro, a ~3,8 m/s para sempre.
var exhausted: bool = false


## Avança `delta` segundos e devolve quantos deles foram de corrida.
## `sprint_held` é o Shift; `moving` indica que há deslocamento pedido.
func step(delta: float, sprint_held: bool, moving: bool) -> float:
	if not sprint_held:
		exhausted = false
	var run_time: float = 0.0
	if sprint_held and moving and not exhausted:
		run_time = minf(delta, value * drain_time)
		value = maxf(value - run_time / drain_time, 0.0)
		if value <= 0.000001:
			value = 0.0
			exhausted = true
	value = minf(value + (delta - run_time) / recover_time, 1.0)
	return run_time
