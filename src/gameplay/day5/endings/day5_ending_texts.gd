# gdlint: disable=max-line-length
extends RefCounted
## Textos dos finais, exatamente como no roteiro v4.1 (D5-FR, D5-FB, D5-FI).
## day5_endings_test.gd confere cada um contra o documento.

const GERALDO := "GERALDO"
const GODOFREDO := "GODOFREDO"

const BAD_TITLE := "Game Over"
const BAD_MESSAGE := """Você nunca mais foi vista.

Algumas semanas depois, uma nova vaga de recepcionista foi anunciada."""
## O roteiro pede a ação de tentar novamente, sem fixar o rótulo.
const RETRY_LABEL := "Tentar novamente"

const GOOD_POLICE: Array[String] = [
	"Parados aí! Vocês estão presos por atividade suspeita!",
	"Viemos procurar nosso chefe delegado.",
]
const GOOD_EPILOGUE: Array[String] = [
	"Parabéns, garota, você me salvou. Ainda bem que aqueles policiais apareceram para te salvar. Não sei o que aconteceria se aquele brutamontes te pegasse.",
	"Expliquei para os policiais que você me salvou. Meus parabéns, você é uma heroína.",
]
const GOOD_MESSAGE := """Marta e Boris foram presos, e Rodolfo foi resgatado com vida. As investigações revelaram uma organização criminosa que operava havia anos naquele edifício.

Entretanto, o principal responsável nunca foi encontrado."""

const INTERMEDIATE_LINE := "Vamos fugir daqui antes que ele nos alcance!"
const INTERMEDIATE_MESSAGE := """Quando a polícia chegou, Marta e Boris já haviam fugido. Rodolfo foi resgatado, e a história rapidamente se espalhou pela cidade.

Até hoje, o paradeiro dos três permanece desconhecido."""
