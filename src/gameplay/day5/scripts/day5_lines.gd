# gdlint: disable=max-line-length
extends RefCounted
## Falas da sala do Subsolo (roteiro v4.1, D5-04 e D5-05), com o texto exato do roteiro.
## Entradas com `pause` são as rubricas entre falas; `cue` identifica a ação encenada.

const DISCUSSION: Array[Dictionary] = [
	{
		"speaker": "MARTA",
		"text":
		"Esses dois já nos deram problemas demais. Desde que o delegado apareceu, as coisas começaram a sair do controle.",
	},
	{"speaker": "TIÃO", "text": "Eu contratei vocês justamente para evitar esse tipo de problema."},
	{
		"speaker": "MARTA",
		"text":
		"Fiz tudo o que o senhor pediu! Não é culpa minha se começaram a procurar pelos desaparecidos.",
	},
	{"speaker": "BORIS", "text": "Posso resolver."},
	{"speaker": "TIÃO", "text": "Ainda não, Boris. Temos compromissos a cumprir."},
	{"speaker": "MARTA", "text": "E as encomendas desta semana?"},
	{"speaker": "TIÃO", "text": "Os compradores estão esperando. E não gostam de esperar."},
	{"speaker": "MARTA", "text": "Algumas dessas pessoas ainda estão vivas..."},
	{"speaker": "TIÃO", "text": "Desde quando isso é um problema para você?"},
	{"pause": 2.0, "cue": &"marta_silence"},
	{
		"speaker": "TIÃO",
		"text":
		"Ninguém paga pelo nome, pela profissão ou pela história dessas pessoas. Pagam pelo que elas têm de valor.",
	},
	{"pause": 1.5, "cue": &"tiao_looks_at_rodolfo"},
	{"speaker": "TIÃO", "text": "Agora terminem o serviço. Amanhã teremos mais trabalho."},
	{
		"speaker": "TIÃO",
		"text": "Vou resolver umas pendências. Espero que tudo esteja resolvido quando eu voltar.",
	},
	{"speaker": "MARTA", "text": "Pode deixar, senhor."},
]

## Nome no balão para cada falante do roteiro (lá em maiúsculas).
const SPEAKER_NAMES: Dictionary = {
	"MARTA": "Marta",
	"TIÃO": "Tião",
	"BORIS": "Boris",
	"GODOFREDO": "Godofredo",
	"GERALDO": "Geraldo",
}

## Pensamento da protagonista ao começar a perseguição (D5-07), em maiúsculas no roteiro.
const CHASE_THOUGHT := "PRECISO CORRER!"
## D5-CENA: grito de Boris quando vê a jogadora perto demais antes do golpe.
const ALERT := "EI VOCÊ!"
## D5-AJUSTES: grito de Boris enquanto a porta do E3 abre, a jogadora entra e a porta fecha.
const NO := "NÃO!"

const RESCUE: Dictionary = {
	"speaker": "GODOFREDO",
	"text": "Você não deveria ter vindo aqui, novata. Eles são loucos! Vão matar todos nós!",
}


static func speaker_name(script_speaker: String) -> String:
	return SPEAKER_NAMES.get(script_speaker, script_speaker.capitalize())
