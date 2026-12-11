extends Resource
## Perfil de uma figura de papel. Os quadros devem terminar na linha dos pés.

## Use walk_front e idle_front. Walk_back e idle_back são opcionais e revestem o verso.
@export var frames: SpriteFrames
@export_range(0.001, 0.1, 0.0001, "suffix:m/px") var pixel_size := 0.0075
