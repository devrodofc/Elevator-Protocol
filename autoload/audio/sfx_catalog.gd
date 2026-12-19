extends RefCounted
## Catálogo dos efeitos sonoros da Sprint 45 (todos CC0; autoria em sounds/sfx/LICENSES.csv).
## Mapa de gatilhos e medições: docs/audio/sprint45_mapa.md.
##
## Cada id -> {
##   "files": caminhos relativos a DIR (mais de um = variações sorteadas sem repetir a anterior),
##   "clips": [[início, duração], ...] em segundos (recortes no próprio arquivo; sorteados),
##   "db": volume do efeito em dB (0 = arquivo; equilibra os arquivos entre si),
##   "loop": true só onde o loop é pretendido (OGG; o loop é ligado no recurso carregado),
## }
## Sem "clips", toca o arquivo inteiro. Os originais de sounds/sfx nunca são editados; o único
## tratado (sirene, ganho) está em sounds/sfx/tratados/ (docs/audio/sprint45_tratamentos.md).

const DIR := "res://sounds/sfx/"

const SFX := {
	# --- 45.1 Recepção e telefone -------------------------------------------------------------
	&"A01": {"files": ["reception/a01_key_press.wav"], "db": -4.0},
	&"A02": {"files": ["reception/a02_confirm.wav"], "db": -4.0},
	&"A03": {"files": ["reception/a03_reject.wav"], "clips": [[0.25, 0.35]], "db": -2.0},
	&"A04_PEGAR": {"files": ["reception/a04_paper.wav"], "clips": [[3.15, 1.1]], "db": -2.0},
	&"A04_DEVOLVER": {
		"files": ["reception/a04_clipboard.wav"], "clips": [[5.15, 0.95]], "db": -12.0,
	},
	&"A05_ABRIR": {"files": ["reception/a05_rulebook.wav"], "clips": [[0.0, 1.75]], "db": -9.0},
	&"A05_FECHAR": {"files": ["reception/a05_rulebook.wav"], "clips": [[2.5, 1.95]], "db": -9.0},
	&"A06": {"files": ["reception/a06_phone_pickup.wav"], "db": -2.0},
	&"A07": {"files": ["reception/a07_phone_disconnect.wav"], "db": -4.0},
	&"A08": {"files": ["reception/a08_stamp.wav"], "db": -9.0},
	&"D06_VIDRO_ABRIR": {
		"files": ["basement/d06_glass_door.wav"], "clips": [[0.0, 0.75]], "db": -16.0,
	},
	&"D06_VIDRO_FECHAR": {
		"files": ["basement/d06_glass_door.wav"], "clips": [[3.2, 0.7]], "db": -16.0,
	},
	# --- 45.2 Elevadores ----------------------------------------------------------------------
	&"B01": {"files": ["elevators/b01_elevator_open.wav"], "db": 2.0},
	&"B02": {"files": ["elevators/b02_elevator_close.wav"], "clips": [[9.9, 4.4]], "db": -8.0},
	&"B03": {"files": ["elevators/b03_elevator_motor.ogg"], "db": 4.0, "loop": true},
	&"B04": {"files": ["elevators/b04_basement_descent.ogg"], "clips": [[54.0, 16.0]], "db": -8.0},
	&"B05": {"files": ["elevators/b05_floor_beep.wav"], "db": -16.0},
	&"B06": {"files": ["elevators/b06_elevator_stop.wav"], "db": -12.0},
	# --- 45.3 Terror e ambiência --------------------------------------------------------------
	&"C01_HUM": {"files": ["horror/c01_fluorescent_hum.ogg"], "db": -14.0, "loop": true},
	&"C01_FLICKER": {
		"files": ["horror/c01_flicker.wav"],
		"clips": [[5.1, 0.2], [6.53, 0.2], [12.52, 0.28], [16.07, 0.16], [17.2, 0.5]],
		"db": -10.0,
	},
	&"C02": {"files": ["horror/c02_blackout.wav"], "db": -6.0},
	&"C03": {
		"files": ["horror/c03_knock_01.wav", "horror/c03_knock_02.wav", "horror/c03_knock_03.wav"],
		"db": -8.0,
	},
	&"C04": {
		"files": ["horror/c04_distant_metal.wav"],
		"clips": [[8.0, 3.0], [11.0, 3.0], [14.0, 3.0], [26.0, 3.5]],
		"db": -12.0,
	},
	&"C05": {"files": ["horror/c05_heartbeat.ogg"], "clips": [[0.0, 0.62]], "db": -4.0},
	&"C06": {"files": ["horror/c06_crt_static.ogg"], "db": -18.0, "loop": true},
	&"C07": {"files": ["horror/c07_marta_laugh.wav"], "db": -2.0},
	# --- 45.4 Dia 5, Subsolo e perseguição ----------------------------------------------------
	&"D01": {"files": ["basement/d01_running_concrete.ogg"], "db": -8.0, "loop": true},
	&"D02": {"files": ["basement/d02_walking_concrete.ogg"], "db": 0.0, "loop": true},
	&"D03": {"files": ["basement/d03_breathing.wav"], "clips": [[6.0, 5.5]], "db": -4.0},
	&"D04": {"files": ["basement/d04_male_grunt.wav"], "db": 0.0},
	&"D05_ABRIR": {"files": ["basement/d05_service_door.wav"], "clips": [[0.0, 3.4]], "db": -10.0},
	&"D05_FECHAR": {"files": ["basement/d05_service_door.wav"], "clips": [[6.84, 4.5]], "db": -10.0},
	&"D07": {"files": ["basement/d07_shovel_hit.wav"], "clips": [[0.0, 1.75]], "db": -2.0},
	&"D08": {"files": ["basement/d08_shovel_whoosh.wav"], "db": -6.0},
	&"D09": {"files": ["basement/d09_body_fall.wav"], "db": -4.0},
	&"D11": {"files": ["basement/d11_game_over.wav"], "db": 14.0},
	&"D12_CORRENTE": {"files": ["basement/d12_chain.wav"], "db": 2.0},
	&"D12_CADEIRA": {"files": ["basement/d12_chair_creak.wav"], "clips": [[0.0, 1.15]], "db": -4.0},
	&"D13": {"files": ["basement/d13_water_drip.ogg"], "db": -8.0},
	&"D14_SIRENE": {"files": ["tratados/d14_police_siren_ganho.ogg"], "db": -14.0},
	&"D15": {"files": ["basement/d15_police_steps.wav"], "clips": [[0.0, 7.6]], "db": -6.0},
	# --- 45.5 Prólogo -------------------------------------------------------------------------
	&"E01": {"files": ["prologue/e01_sidewalk_steps.ogg"], "db": -10.0, "loop": true},
	&"E02": {"files": ["prologue/e02_lobby_steps.ogg"], "db": -6.0, "loop": true},
	&"E04": {"files": ["prologue/e04_chair_sit.wav"], "clips": [[0.4, 2.4]], "db": -4.0},
	# --- 45.6 Menu e diálogos -----------------------------------------------------------------
	&"F01": {"files": ["menu/f01_hover.wav"], "db": -16.0},
	&"F02": {"files": ["menu/f02_select.wav"], "db": -10.0},
	&"F03": {"files": ["menu/f03_cancel.ogg"], "db": -18.0},
	&"F04_ABRIR": {"files": ["menu/f04_pause_open.wav"], "clips": [[0.0, 1.6]], "db": -14.0},
	&"F04_FECHAR": {"files": ["menu/f04_pause_close.wav"], "db": -18.0},
	&"F05": {"files": ["menu/f05_day_transition.wav"], "db": -14.0},
	&"G01": {"files": ["dialogue/g01_dialogue_blip.wav"], "db": -18.0},
}

## G01: pitch_scale por falante (sugestão do pedido, NÃO homologada). Falantes fora da lista: 1,0.
const BLIP_PITCH := {
	"Marta": 1.20, "Boris": 0.75, "Tião": 0.90, "Rodolfo": 1.05, "Geraldo": 0.95,
	"Protagonista": 1.35,
}
