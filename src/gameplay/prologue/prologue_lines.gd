extends RefCounted
## Texto do prólogo (roteiro v4.1, cenas P-01 a P-04), exatamente como aprovado.
## kind: "thought" = pensamento da protagonista; "marta" = fala da Marta.

const THOUGHT := "thought"
const MARTA := "marta"

## Fator único de ritmo: multiplica as legendas de pensamento, a caminhada, a porta, a escada,
## o saguão, o sentar e a virada da câmera. As falas da Marta (balão) não o usam.
const PACE_SCALE := 1.75
## Ritmo base das legendas (em segundos, antes de PACE_SCALE). A caminhada deriva destes valores.
const FADE_IN := 1.2
const TEXT_FADE := 0.25
const BASE_HOLD := 0.9
const HOLD_PER_CHAR := 0.035
const ACTION_SECONDS := 0.2

## Cada cena: {id, beats: [{kind, text}]}. A ordem é a do roteiro.
const SCENES: Array[Dictionary] = [
	{"id": "P-01", "beats": [
		{"kind": THOUGHT, "text": "Fazia um bom tempo que eu estava desempregada."},
		{"kind": THOUGHT, "text": "Já tinha mandado currículo pra tudo quanto é lugar, mas nunca recebia uma resposta."},
		{"kind": THOUGHT, "text": "Até que apareceu aquela vaga de recepcionista."},
		{"kind": THOUGHT, "text": "Não exigiam experiência, o salário era bom e fui contratada rápido demais."},
		{"kind": "action", "text": "phone_out"},
		{"kind": THOUGHT, "text": "Eu até tentei pesquisar sobre a empresa, mas não encontrei quase nada."},
		{"kind": THOUGHT, "text": "Nem consegui descobrir direito com o que eles trabalhavam."},
		{"kind": THOUGHT, "text": "O mais estranho era que, a cada um, dois ou três meses, aparecia uma vaga nova pra recepcionista."},
		{"kind": THOUGHT, "text": "Pelo visto, ninguém durava muito tempo lá."},
		{"kind": "action", "text": "phone_away"},
		{"kind": THOUGHT, "text": "Não era muito animador, mas..."},
		{"kind": THOUGHT, "text": "Eu precisava daquele emprego."},
	]},
	{"id": "P-02", "beats": [
		{"kind": THOUGHT, "text": "Bom... pelo menos o lugar parece decente."},
		{"kind": "action", "text": "enter_building"},
		{"kind": THOUGHT, "text": "Ué... cadê todo mundo?"},
		{"kind": THOUGHT, "text": "Disseram pra eu vir direto pra recepção."},
		{"kind": "action", "text": "sit_down"},
		{"kind": THOUGHT, "text": "Bom, acho que é só esperar alguém aparecer."},
	]},
	{"id": "P-03", "beats": [
		{"kind": "action", "text": "marta_appears"},
		{"kind": MARTA, "text": "VOCÊ CHEGOU!"},
		{"kind": THOUGHT, "text": "QUE SUSTO!"},
		{"kind": THOUGHT, "text": "De onde ela saiu?!"},
		{"kind": MARTA, "text": "Ai, desculpa! Não queria te assustar!"},
		{"kind": MARTA, "text": "Você deve ser a nossa nova recepcionista! Seja muito bem-vinda!"},
		{"kind": MARTA, "text": "Eu sou Marta, sua supervisora!"},
		{"kind": MARTA, "text": "Vou te mostrar como tudo funciona por aqui. É um trabalho bem simples, você vai ver!"},
	]},
	{"id": "P-04", "beats": [
		{"kind": "action", "text": "settle_camera"},
		{"kind": MARTA, "text": "Bom, vamos começar?"},
	]},
]


## Todas as falas e pensamentos na ordem (sem ações).
static func spoken_texts() -> Array[String]:
	var result: Array[String] = []
	for scene in SCENES:
		for beat: Dictionary in scene["beats"]:
			if beat["kind"] != "action":
				result.append(beat["text"])
	return result


static func beat_seconds(beat: Dictionary) -> float:
	if beat["kind"] == "action":
		return ACTION_SECONDS
	var base := TEXT_FADE * 2.0 + BASE_HOLD + HOLD_PER_CHAR * String(beat["text"]).length()
	return base * pace(beat["kind"])


static func pace(kind: String) -> float:
	return PACE_SCALE if kind == THOUGHT else 1.0


## Duração das `count` primeiras beats da cena `scene_index` (count < 0 = todas).
static func scene_seconds(scene_index: int, count: int = -1) -> float:
	var beats: Array = SCENES[scene_index]["beats"]
	var total := 0.0
	for i in beats.size() if count < 0 else mini(count, beats.size()):
		total += beat_seconds(beats[i])
	return total


## Segundos desde o início da cena `scene_index` até a ação `action` (a 1x).
static func seconds_until_action(scene_index: int, action: String) -> float:
	var total := 0.0
	for beat: Dictionary in SCENES[scene_index]["beats"]:
		if beat["kind"] == "action" and beat["text"] == action:
			return total
		total += beat_seconds(beat)
	return total
