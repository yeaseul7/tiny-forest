extends Resource

enum Stage { SOWN, GERMINATING, SPROUT, GROWING, MATURE }
const STAGE_NAMES := ["파종", "발아", "새싹", "성장 중", "성숙"]

@export var id: StringName
@export var display_name: String
@export_range(1, 3600) var growth_seconds: int = 60
@export var parent_crop := ""
@export var winter_growth_multiplier := 1.0
@export var seasons: PackedStringArray = ["spring"]
@export var required_cells := Vector2i.ONE
@export var requires_fertilizer := false
@export_range(0.1, 60.0, 0.1) var harvest_seconds := 3.0
@export_range(1, 3600) var regrowth_seconds := 35
@export_enum("맨손", "호미", "괭이") var min_harvest_grade := 0
@export_range(1, 10) var planting_level := 1
@export var harvests_per_plant := 1
# 한 줄에 파종·발아·새싹·성장·수확 적기 순서로 들어간다.
@export var stages: Texture2D
@export_range(0, 99999) var produce_sell_price: int = 0
@export var produce_icon: Texture2D
@export var rare_icon: Texture2D

@export_group("희귀 수확물")
@export var rare_id: StringName
@export var rare_display_name: String
@export var rare_art: Texture2D
@export var show_rare_art_on_regrowth := false

# 첫 다섯 프레임 뒤에 수확 회차마다 빈 줄기·재성장·성숙이 이어진다.
func stem_frame(completed: int) -> int:
	return 5 + (completed - 1) * 3

func harvest_requirement() -> String:
	return [tr("맨손"), tr("호미 또는 괭이"), tr("괭이")][min_harvest_grade]

func stage_at(elapsed: float, duration := -1.0) -> int:
	var cycle_duration := float(growth_seconds) if duration <= 0.0 else duration
	return clampi(floori(elapsed * Stage.MATURE / cycle_duration), Stage.SOWN, Stage.MATURE)
