extends Resource

@export var background_tint: Color = Color.WHITE
@export var tree_tint: Color = Color.WHITE
@export var building_material: ShaderMaterial

# 원본의 픽셀 수 / 논리 픽셀 수. 논리 타일은 항상 32, 실제 칸 크기는 Grid 설정.
@export_range(0.25, 8.0) var terrain_density: float = 1.0
@export_range(0.25, 8.0) var structure_density: float = 1.0
@export_range(0.25, 8.0) var shopkeeper_density: float = 1.0
## 우디 원본 48×88px을 논리 24×44px로 표시한다.
@export_range(0.25, 8.0) var woody_density: float = 2.0
@export_range(0.25, 8.0) var crop_density: float = 1.0
@export var terrain: Texture2D
@export var tilled: Texture2D
@export var wet_tilled: Texture2D
@export var planted: Texture2D
@export var wet_planted: Texture2D
@export var fertilizer: Texture2D
@export var ripe_glint: SpriteFrames
@export var sprinkler_head: Texture2D
@export var sprinkler_spray: SpriteFrames
@export var untilled: Texture2D
@export var oak_leaf: Texture2D
@export var cherry_leaf: Texture2D
@export var ground_vine: Texture2D
@export var seasonal_textures: Dictionary[String, Dictionary]
@export var bed_rim: Texture2D
@export var footpath: Texture2D
@export var meadow_details: Texture2D
@export var snowman: Texture2D
@export var christmas_trees: Texture2D
@export var cherry_trees: Texture2D
@export var spring_flowers: Texture2D
@export var trees: Texture2D
@export var fence: Texture2D
@export var seed_shop: Texture2D
@export var starter_tent: Texture2D
@export var cabin_lumber: Texture2D
@export var cabin_stones: Texture2D
@export var cabin_walls: Texture2D
@export var starter_cabins: Array[Texture2D]
@export var village_hall_parts: Dictionary[StringName, Texture2D]
@export var couple_house: Texture2D
@export var grandmother_house: Texture2D
@export var grandmother_dog: Texture2D
@export var couple_frames: SpriteFrames
@export var woody_house: Texture2D
@export var woody: Texture2D
@export var headman_house: Texture2D
@export var headman_flag: Texture2D
@export var headman_bench: Texture2D
@export var workbench_views: SpriteFrames
@export var shopkeeper: Texture2D

func density(texture: Texture2D) -> float:
	if texture == grandmother_house:
		return 2.0
	if texture == grandmother_dog:
		return 4.0
	if texture == woody:
		return woody_density
	if texture == shopkeeper:
		return shopkeeper_density
	if village_hall_parts.values().has(texture):
		return structure_density
	if texture == starter_tent or starter_cabins.has(texture) or texture == fence or texture == trees or texture == cherry_trees or texture == christmas_trees or texture == snowman or texture == seed_shop or texture == couple_house or texture == woody_house or texture == headman_house or texture == headman_flag or texture == headman_bench:
		return structure_density
	if texture == planted or texture == wet_planted:
		return crop_density
	return terrain_density

func starter_home_texture(roof_index: int) -> Texture2D:
	if starter_tent != null:
		return starter_tent
	return starter_cabins[roof_index] if roof_index >= 0 and roof_index < starter_cabins.size() else null

func source_region(texture: Texture2D, logical_region: Rect2) -> Rect2:
	var factor := density(texture)
	return Rect2(logical_region.position * factor, logical_region.size * factor)

func for_season(season: String) -> Resource:
	if not seasonal_textures.has(season):
		return self
	var variant := duplicate()
	for field: String in seasonal_textures[season]:
		variant.set(field, seasonal_textures[season][field])
	return variant

# 나무 종류는 계절과 관계없이 농장 기준 좌표로 고정한다.
func tree_texture(cell: Vector2i) -> Texture2D:
	if cherry_trees != null and posmod(cell.x * 17 + cell.y * 31, 5) == 1:
		return cherry_trees
	return trees
