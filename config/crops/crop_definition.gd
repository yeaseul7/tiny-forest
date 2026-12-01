extends Resource

enum Stage { SOWN, GERMINATING, SPROUT, GROWING, MATURE }
const STAGE_NAMES := ["파종", "발아", "새싹", "성장 중", "성숙"]

@export var id: StringName
@export var display_name: String
@export_range(1, 3600) var growth_seconds: int = 60
@export var seasons: PackedStringArray = ["spring"]
@export var required_cells := Vector2i.ONE
@export var requires_fertilizer := false
@export var harvest_tool: StringName = &"bare_hands"
@export var harvests_per_plant := 1
# 한 줄에 파종·발아·새싹·성장·수확 적기 순서로 들어간다.
@export var stages: Texture2D
@export_range(0, 99999) var produce_sell_price: int = 0
@export var produce_icon: Texture2D

func stage_at(elapsed: float) -> int:
	return clampi(floori(elapsed * Stage.MATURE / growth_seconds), Stage.SOWN, Stage.MATURE)
