extends Node3D
## D5-CENA item 7: pontos para "pedaços de NPC" no Subsolo. Cada Marker3D filho é um ponto no chão
## (local ao Subsolo, +Z = frente). Se existir em `directory` um arquivo com o nome do marcador em
## minúsculas (ex.: parte_01.tscn ou parte_01.png), ele é colocado ali: cena (.tscn/.scn,
## instanciada com a origem no chão) ou imagem (.png/.webp, sprite PAPER parado, base no chão).
## Sem arquivo, o ponto fica vazio, sem erro. Metadados opcionais no marcador: "pixel_size" (float)
## e "flat" (true: a imagem deitada no chão, como uma mancha).

const EXTENSIONS: Array[String] = ["tscn", "scn", "png", "webp"]

@export_dir var directory: String = "res://src/gameplay/day5/props/body_parts"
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
	for extension in EXTENSIONS:
		var path := "%s/%s.%s" % [directory, String(marker.name).to_lower(), extension]
		if ResourceLoader.exists(path):
			return path
	return ""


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
	var half: float = texture.get_height() * sprite.pixel_size * 0.5
	if marker.get_meta("flat", false):
		sprite.rotation.x = -PI * 0.5
		sprite.position.y = 0.006
	else:
		sprite.position.y = half
	return sprite
