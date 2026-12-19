class_name DevGate
extends RefCounted
## Gate único das ferramentas de desenvolvimento (CheatMenu, DevConsole, F9, câmera livre, atalhos
## de cena e tutorial de desenvolvimento). Ligado em build de debug (editor, F5/F6, exportação
## debug) ou com "--dev" na linha de comando (`jogo --dev` ou `jogo -- --dev`). No release sem
## "--dev", nenhuma delas reage.

const FLAG := "--dev"

## Só para testes: null segue o build; false simula o release, true simula debug ou "--dev".
static var forced: Variant = null


static func enabled() -> bool:
	if forced != null:
		return bool(forced)
	return evaluate(OS.is_debug_build(), OS.get_cmdline_args() + OS.get_cmdline_user_args())


static func evaluate(debug_build: bool, args: PackedStringArray) -> bool:
	return debug_build or FLAG in args
