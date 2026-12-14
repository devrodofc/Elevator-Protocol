@tool
class_name VisitorData
extends Resource

const NOMES_PADRAO_PATH := "res://src/npcs/resources/visitors/male_names.tres"

@export var id: String = ""
@export var nome: String = ""
## Sorteia um nome diferente a cada visita (para NPCs comuns). Desligado = usa "nome".
@export var nome_aleatorio: bool = false
## Lista de nomes para o sorteio (opcional). Vazio = male_names.tres.
@export var lista_nomes: NameList
@export var cena: PackedScene # Instância com arte/animação em Pixel Art
## Aparências possíveis (sorteia uma por visita). Usado só quando "cena" está vazia.
@export var sprites: Array[Texture2D] = []
@export var tags: Array[String] = [] # "delivery", "vip", "intruder", "send_to_basement", etc.
@export var dialogos: Array[NPCDialogue] = []

## Legacy resource fields keep seeded schedules and authorized names deterministic.
@export_storage var idade_aleatoria: bool = false
@export_storage var idade_min: int = 18
@export_storage var idade_max: int = 65
@export_storage var sexo_aleatorio: bool = false
@export_storage var opcoes_sexo: PackedStringArray = ["Masculino", "Feminino"]
@export_storage var ocupacao_aleatoria: bool = false
@export_storage var opcoes_ocupacao: PackedStringArray = []


func has_tag(tag_name: String) -> bool:
	return tags.has(tag_name)


## textos_usados: falas já sorteadas no dia (chave = texto); evita repetir fala no mesmo dia.
func pick_visit(forced_dialogue: NPCDialogue = null, forced_sprite: Texture2D = null, textos_usados: Dictionary = {}) -> Dictionary:
	var d: NPCDialogue = forced_dialogue
	if d == null and not dialogos.is_empty():
		var livres: Array[NPCDialogue] = []
		for f in dialogos:
			if f and not textos_usados.has(f.texto):
				livres.append(f)
		# Se todas as falas já saíram hoje, volta a sortear entre todas
		d = livres.pick_random() if not livres.is_empty() else dialogos.pick_random()
	if d:
		textos_usados[d.texto] = true
	
	var entry := {
		"visitor": self,
		"dialogue": d,
		"nome": _sortear_nome(),
		"sprite": forced_sprite if forced_sprite else (sprites.pick_random() if not sprites.is_empty() else null),
	}
	_advance_legacy_random_draws()
	return entry


## Keep the RNG position of existing schedules without generating visit metadata.
func _advance_legacy_random_draws() -> void:
	if idade_aleatoria:
		randi_range(mini(idade_min, idade_max), maxi(idade_min, idade_max))
	if sexo_aleatorio and not opcoes_sexo.is_empty():
		randi()
	if ocupacao_aleatoria and not opcoes_ocupacao.is_empty():
		randi()


## Nome desta visita: sorteado se nome_aleatorio estiver ligado, senão o "nome" fixo.
func _sortear_nome() -> String:
	if not nome_aleatorio:
		return nome
	var lista: NameList = lista_nomes if lista_nomes else load(NOMES_PADRAO_PATH)
	return lista.pick()
