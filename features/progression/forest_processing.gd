extends RefCounted

const Forest := preload("res://features/progression/forest_forage.gd")
const SECONDS := {"cultivar_bench": 60.0, "mushroom_log": 60.0, "herb_dryer": 30.0, "herb_pot": 15.0}
const INPUTS := {"mushroom_log": ["oyster", "shiitake", "reishi", "wood_ear"], "herb_dryer": Forest.ROOTS, "herb_pot": ["dried_herbs"]}
const LABELS := {"cultivar_bench": "원작물", "mushroom_log": "버섯", "herb_dryer": "약초 뿌리", "herb_pot": "말린 약초"}
enum Stage { EMPTY, START, BUSY, READY }

static func valid(site: Dictionary, catalog: Dictionary) -> bool:
	if not SECONDS.has(site.id):
		return not site.has("forest_input")
	if not site.has("forest_input"):
		return site.next == 0.0
	if site.next <= 0 or not site.forest_input is String:
		return false
	if site.id == "cultivar_bench":
		var seed: Resource = catalog.get(site.forest_input)
		return seed != null and seed.crop != null and not seed.crop.parent_crop.is_empty()
	return site.forest_input in INPUTS[site.id]

static func stage(site: Dictionary, now: float) -> Stage:
	if not site.has("forest_input"):
		return Stage.EMPTY
	if now >= site.next:
		return Stage.READY
	return Stage.START if site.next - now > SECONDS[site.id] * 0.6 else Stage.BUSY

static func output(site: Dictionary) -> String:
	match site.id:
		"herb_dryer": return "dried_herbs"
		"herb_pot": return "tea"
	return site.forest_input
