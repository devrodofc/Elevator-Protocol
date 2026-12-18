extends Node3D
## D5-CENA item 7: pontos para "pedaços de NPC" no Subsolo. Cada Marker3D filho é um ponto no chão
## (local ao Subsolo, +Z = frente). Se existir em `directory` um arquivo com o nome do marcador em
## minúsculas (ex.: parte_01.tscn ou parte_01.png), ele é colocado ali: cena (.tscn/.scn,
## instanciada com a origem no chão) ou imagem (.png/.webp, sprite PAPER parado, base no chão).
## Sem arquivo, o ponto fica vazio, sem erro. Metadados opcionais no marcador: "pixel_size" (float)
## e "flat" (true: a imagem deitada no chão, como uma mancha).
## D5-CENA-2: com o metadado "piece" (head, arm ou leg), o marcador usa a arte de `pieces_directory`
## recortada ao conteúdo (PIECES), em escala própria. Sem billboard nem colisão: rotação fixa do
## marcador. Deitada: -90° em X a 0,02 m do chão ("lift" soma desnível na pilha). Em pé: base no
## chão (mais "lift"), plano voltado para +Z do marcador (o interior da sala).

const EXTENSIONS: Array[String] = ["tscn", "scn", "png", "webp"]
## Recorte (px) do conteúdo opaco de cada imagem 256 × 256 e tamanho do pixel (m): cabeça ~0,4 m
## de largura com a poça, braço ~0,68 m e perna ~0,97 m.
const PIECES: Dictionary = {
	"head": {"region": Rect2(48, 120, 160, 120), "pixel_size": 0.0025},
	"arm": {"region": Rect2(72, 192, 152, 40), "pixel_size": 0.0045},
	"leg": {"region": Rect2(56, 200, 176, 48), "pixel_size": 0.0055},
}
const FLAT_HEIGHT := 0.02
## D5-AJUSTES: cabeças soltas no chão (corredor e sala) a 200%; a pilha ao fundo ("Pilha_*") e as
## demais peças ficam na escala de PIECES. Em pé, a base continua no chão (altura pela escala).
const HEAD_FLOOR_SCALE := 2.0
## Prefixo (minúsculo) dos marcadores da pilha ao fundo da sala ("Pilha_01" etc.).
const PILE_PREFIX := "pilha"

@export_dir var directory: String = "res://src/gameplay/day5/props/body_parts"
@export_dir var pieces_directory: String = "res://src/gameplay/day5/assets/props/body_parts"
@export_range(0.001, 0.05, 0.0005) var pixel_size: float = 0.0075

## Marcador → nó colocado (só os pontos com arquivo).
var placed: Dictionary = {}


func _ready() -> void:
	for marker in slots():
		var path := file_for(marker)
		if path.is_empty():
			continue
		var node := _make(path, marker)
		if node:
			node.name = "Peca"
			marker.add_child(node)
			placed[marker] = node


func slots() -> Array[Marker3D]:
	var markers: Array[Marker3D] = []
	for child in get_children():
		if child is Marker3D:
			markers.append(child)
	return markers


## O primeiro arquivo existente para o marcador, ou "" (ResourceLoader.exists não acusa erro).
func file_for(marker: Marker3D) -> String:
	if marker.has_meta("piece"):
		var piece_path := "%s/%s.png" % [pieces_directory, marker.get_meta("piece")]
		return piece_path if ResourceLoader.exists(piece_path) else ""
	for extension in EXTENSIONS:
		var path := "%s/%s.%s" % [directory, String(marker.name).to_lower(), extension]
		if ResourceLoader.exists(path):
			return path
	return ""


## Escala da peça do marcador: HEAD_FLOOR_SCALE para cabeça solta no chão, 1 para o resto.
static func piece_scale(marker: Marker3D) -> float:
	var piece: String = marker.get_meta("piece", "")
	var in_pile: bool = String(marker.name).to_lower().begins_with(PILE_PREFIX)
	return HEAD_FLOOR_SCALE if piece == "head" and not in_pile else 1.0


func _make(path: String, marker: Marker3D) -> Node3D:
	var resource := load(path)
	if resource is PackedScene:
		return (resource as PackedScene).instantiate() as Node3D
	var texture := resource as Texture2D
	if texture == null:
		push_warning("Dia 5: peça sem cena nem imagem válida: " + path)
		return null
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.pixel_size = marker.get_meta("pixel_size", pixel_size)
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if marker.has_meta("piece"):
		var spec: Dictionary = PIECES[marker.get_meta("piece")]
		var region: Rect2 = spec["region"]
		sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sprite.region_enabled = true
		sprite.region_rect = region
		sprite.pixel_size = spec["pixel_size"] * piece_scale(marker)
		var lift: float = marker.get_meta("lift", 0.0)
		if marker.get_meta("flat", false):
			sprite.rotation.x = -PI * 0.5
			sprite.position.y = FLAT_HEIGHT + lift
		else:
			sprite.position.y = region.size.y * sprite.pixel_size * 0.5 + lift
		return sprite
	var half: float = texture.get_height() * sprite.pixel_size * 0.5
	if marker.get_meta("flat", false):
		sprite.rotation.x = -PI * 0.5
		sprite.position.y = 0.006
	else:
		sprite.position.y = half
	return sprite
