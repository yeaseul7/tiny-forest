extends Resource

enum Stage { SOWN, GERMINATING, SPROUT, GROWING, MATURE }
const STAGE_NAMES := ["파종", "발아", "새싹", "성장 중", "성숙"]

@export var id: StringName
@export var display_name: String
@export_range(1, 3600) var growth_seconds: int = 60
@export_range(1, 86400) var shelf_life_seconds: int = 900
@export var seasons: PackedStringArray = ["spring"]
@export var required_cells := Vector2i.ONE
@export var requires_fertilizer := false
@export_range(0.1, 60.0, 0.1) var harvest_seconds := 3.0
@export var harvest_tools := PackedStringArray(["bare_hands"])
@export var hand_harvest_animation: StringName = &"hands"
@export var harvests_per_plant := 1
# 한 줄에 파종·발아·새싹·성장·수확 적기 순서로 들어간다.
@export var stages: Texture2D
@export_range(0, 99999) var produce_sell_price: int = 0
@export var produce_icon: Texture2D

@export_group("희귀 수확물")
@export var rare_id: StringName
@export var rare_display_name: String
@export var rare_art: Texture2D

func stage_at(elapsed: float) -> int:
	return clampi(floori(elapsed * Stage.MATURE / growth_seconds), Stage.SOWN, Stage.MATURE)
