extends RefCounted

signal walnut_shaken(cell: Vector2i)
signal fruit_picked(tool: String, distance: int)
signal converted(cell: Vector2i, source: String, product: String)

const Care := preload("res://features/progression/forest_care.gd")
const Life := preload("res://config/progression/life_catalog.gd")
const Preserves := preload("res://features/progression/preserves.gd")
const Processing := preload("res://features/progression/forest_processing.gd")
const Forest := preload("res://features/progression/forest_forage.gd")
const Autumn := preload("res://features/progression/autumn_forage.gd")
const Night := preload("res://features/progression/night_forage.gd")
const Orchard := preload("res://features/progression/orchard.gd")
const FULL := "인벤토리 공간이 부족해요."
const KILN_SECONDS := 60.0
const KILN_WOOD := 2
const KILN_YIELD := 3
const BLOCKED := "시설과 겹칩니다."
const NOTHING := Vector2i(-1, -1)
const HIVE_RADIUS := 3
const PREMIUM_PERCENT := 30
const CAPACITY := {"nursery": 1, "hotbed": 1, "greenhouse": 4, "expanded_greenhouse": 12, "stall": 3}
const WALKABLE := ["frost_cover", "gate", "path_stone", "autumn_leaf_pile"]
const GROUND := ["path_stone", "flowerbed", "autumn_leaf_pile"]
const SEATS := ["chair", "log_bench", "platform", "treehouse", "pavilion"]
const DAILY := {"sap_tap": "sap", "berry_bush": "wild_raspberry", "flower_patch": "meadow_flower", "hive": "honey"}
enum Harvest { READY, WAIT, WINTER, NO_FLOWERS }
var sites: Dictionary[Vector2i, Dictionary] = {}
var picked := {}
var shaken := {}
var _wild_check := -1
var day := -1
var _processed_day := -1
var wet_day := -2
var market_day := -1
var gathering_until := 0.0
var long_log := NOTHING

func update_orchard(grid: RefCounted, inv: RefCounted, standing: Vector2i) -> void:
	if _wild_check != day and inv.progression.level("foraging") >= 6:
		_wild_check = day
		Orchard.grow_wild(grid, sites, standing, day)
		Orchard.refresh_bushes(grid, sites, standing, day)

func seat(cell: Vector2i) -> bool:
	return sites.has(cell) and sites[cell].id in SEATS

func covered(cell: Vector2i) -> bool:
	var site: Dictionary = sites.get(cell, {})
	return site.get("id") == "frost_cover" and not site.get("folded", false)

func blocks(cell: Vector2i) -> bool:
	return sites.has(cell) and sites[cell].id not in WALKABLE

func logs(tree: Resource, inv: RefCounted, cell: Vector2i) -> Dictionary:
	var result := {tree.product.id: tree.yield_quantity}
	var grade: int = inv.axe_grade(inv.selected_id())
	if tree.size_class >= 2 and grade >= 2:
		if long_log == cell and grade >= 3:
			return {"timber": 1}
		result.hardwood = 1
	return result

func refresh_day(grid: RefCounted, today: int, inv: RefCounted = null) -> void:
	if inv != null and _processed_day != today:
		_processed_day = today
		Preserves.finish(sites, today, inv)
	if day != today:
		if grid.season_id == "winter":
			for site in sites.values():
				if site.get("wrapped", false):
					Orchard.insulate(site, today, grid.season_id)
		picked.clear()
		shaken.clear()
		day = today
	if grid.raining:
		wet_day = today

# 기존 Space 채집은 그대로 둔다. 같은 날 같은 자리에서는 추가 채집을 한 번만 허용한다.
func wild_at(grid: RefCounted, cell: Vector2i, rank: int, include_inactive := false) -> String:
	var taken := picked.has(cell)
	if rank < 2 or sites.has(cell) or (taken and not include_inactive):
		return ""
	if rank >= 8:
		var find := Autumn.find(grid, cell, day)
		if not find.is_empty():
			return "" if taken else find
	if rank >= 9:
		var plant := Forest.habitat(grid, cell, day)
		if not plant.is_empty() and (include_inactive or Forest.mature(plant, cell, day)):
			return plant
	if taken:
		return ""
	var roll := posmod(hash(Vector3i(cell.x, cell.y, day)), 100)
	if grid.forage.has(cell):
		match grid.forage[cell].id:
			"wild_raspberry": return "berry_bush" if rank >= 5 else ""
			"vine": return "herb"
			"twig", "pebble": return "meadow_flower" if roll < 65 else "herb"
	if rank >= 3 and (grid.stumps.has(cell) or grid.tree_feet.has(cell)):
		if rank >= 4 and grid.tree_feet.has(cell) and roll >= 89:
			return "honey"
		if roll < (65 if day - wet_day <= 1 else 20):
			return "oyster" if roll % 2 == 0 else "shiitake"
	return ""

func target(grid: RefCounted, inv: RefCounted, cell: Vector2i, clock: RefCounted = null, weather: Resource = null) -> String:
	var held: String = inv.selected_id()
	if sites.has(cell):
		var site := sites[cell]
		if site.id == "greenhouse" and held == "expanded_greenhouse":
			return held
		if held == "straw_wrap" and Orchard.can_wrap(site, day):
			return held
		if Orchard.TREES.has(site.id):
			if Orchard.stage(site, day, grid.season_id) != "ripe":
				return ""
			return Orchard.TREES[site.id].fruit
		return site.id
	if grid.chests.has(cell) and held == "chest_upgrade":
		return held
	if grid.campfires.has(cell) and held in ["sap", "charcoal"]:
		return held
	if grid.tree_feet.has(cell) and inv.axe_grade(held) >= 3 and grid.tree_at(cell).size_class >= 2:
		return "wood" if long_log == cell else "timber"
	if Life.ITEMS.get(held, {}).get("kind") == "field":
		return held
	var rank: int = inv.progression.level("foraging")
	if rank >= 7 and clock != null and not picked.has(cell):
		var night := Night.habitat(grid, cell, day)
		if night in Night.COLLECT and Night.active(night, clock, weather):
			return night
	return wild_at(grid, cell, rank)

func interact(grid: RefCounted, player: Node, clock: RefCounted, recover: bool) -> String:
	var inv: RefCounted = player.inventory
	var standing: Vector2i = player.occupied_cell()
	var cell: Vector2i = standing + player.facing
	refresh_day(grid, clock.elapsed_days, inv)
	var facing: Dictionary = sites.get(cell, {})
	if recover and facing.get("wrapped", false):
		if not inv.add_item("straw_wrap"):
			return tr(FULL)
		facing.erase("wrapped")
		return _received(inv, {"straw_wrap": 1})
	if recover and Orchard.cultivated(sites.get(cell, {}).get("id", "")):
		return _recover(inv, cell)
	if not recover:
		var targets := Orchard.targets(sites, day, grid.season_id, standing, player.facing, inv.selected_id())
		if not targets.is_empty():
			return _pick(player, targets, inv.selected_id())
	var id := target(grid, inv, cell, clock, player.stamina.weather)
	if id.is_empty():
		return ""
	if sites.has(cell):
		if not recover and id == "straw_wrap" and Orchard.can_wrap(facing, day):
			if not inv.remove_item(id, 1):
				return tr("재료 부족")
			facing.wrapped = true
			Orchard.insulate(facing, day, grid.season_id)
			return tr(inv.catalog[id].description)
		if not recover and id == "expanded_greenhouse" and facing.id == "greenhouse":
			if not inv.remove_item(id, 1):
				return tr("재료 부족")
			facing.id = id
			inv.progression.record_action("place", id)
			return tr(inv.catalog[id].description)
		if Orchard.TREES.has(sites[cell].id):
			if recover:
				return ""
			return _pick(player, [cell], "")
		if recover:
			if facing.id == "mushroom_log" and Processing.stage(facing, clock.played_seconds) == Processing.Stage.READY:
				return tr("완성품을 먼저 받아 주세요.")
			return _recover(inv, cell)
		if seat(cell):
			if player.can_sit_on_bench():
				player.sit_on_bench()
			return tr(inv.catalog[id].description)
		return _use(grid, inv, cell, clock)
	if recover:
		return ""
	if id == "chest_upgrade":
		if grid.chests[cell].expand(inv):
			return tr("상자 확장")
		return tr("이미 확장한 상자예요.")
	if id == "charcoal":
		return grid.add_fuel(cell, inv, id)
	if id == "sap":
		if grid.raining or grid.campfires[cell] <= 0:
			return tr("먼저 모닥불을 피워 주세요.")
		return _convert(inv, id, "syrup")
	if id in ["wood", "timber"]:
		long_log = cell if id == "timber" else NOTHING
		return tr("벌목 선택 · %s") % tr(inv.catalog[id].display_name)
	if id == inv.selected_id() and Life.ITEMS.get(id, {}).get("kind") == "field":
		if not player.stamina.can_afford(1):
			return tr("기력이 부족해요.")
		var result := place(grid, inv, standing, cell, id)
		if result.is_empty():
			player.stamina.spend(1)
			return tr(inv.catalog[id].description)
		return result
	if id in Forest.ROOTS and inv.selected_id() != Forest.SPADE:
		return tr("뿌리 채집용 삽을 들어 주세요.")
	if id == Autumn.LEAF and inv.selected_id() != Autumn.RAKE:
		return tr("낙엽을 모으려면 갈퀴를 들어 주세요.")
	var cost: float = player.stamina.work_cost("gather", null, 1)
	if not player.stamina.can_afford(cost):
		return tr("기력이 부족해요.")
	if id == "walnut" and not shaken.has(cell):
		shaken[cell] = true
		walnut_shaken.emit(cell)
		return tr("E · 호두 줍기")
	var outputs := {id: 1}
	if id == "honey":
		outputs.wax = 1
	if id == "meadow_flower" and inv.progression.level("foraging") >= 5:
		outputs.flower_patch = 1
	if not inv.exchange({}, outputs):
		return tr(FULL)
	picked[cell] = true
	shaken.erase(cell)
	if id == Autumn.LEAF:
		fruit_picked.emit(Autumn.RAKE, 1)
	elif id in Forest.ROOTS:
		fruit_picked.emit(Forest.SPADE, 1)
	player.stamina.spend(cost)
	inv.progression.record_action("gather", id)
	return _received(inv, outputs)

func hive_reaches(cell: Vector2i) -> bool:
	if not Orchard.cultivated(sites.get(cell, {}).get("id", "")):
		return false
	for y in range(-HIVE_RADIUS, HIVE_RADIUS + 1):
		for x in range(-HIVE_RADIUS, HIVE_RADIUS + 1):
			if x*x + y*y <= HIVE_RADIUS * HIVE_RADIUS and sites.get(cell + Vector2i(x, y), {}).get("id") == "hive":
				return true
	return false

# 같은 결실은 가방이 가득 차거나 저장을 다시 읽어도 품질을 다시 뽑지 않는다.
func fruit_output(cell: Vector2i, world_seed: int) -> String:
	var site := sites[cell]
	var fruit: String = Orchard.TREES[site.id].fruit
	if hive_reaches(cell):
		var roll := posmod(hash([world_seed, cell, site.id, site.planted, site.last]), 100)
		if roll < PREMIUM_PERCENT:
			return "premium_" + fruit
	return fruit

func _pick(player: Node, cells: Array[Vector2i], tool: String) -> String:
	var inv: RefCounted = player.inventory
	var wild := Orchard.wild_fruit(sites[cells[0]].id)
	var cost: float = player.stamina.work_cost("gather" if wild else "harvest", null, 1) * cells.size()
	if not player.stamina.can_afford(cost):
		return tr("기력이 부족해요.")
	var outputs := {}
	for cell in cells:
		var fruit := fruit_output(cell, player.grid.world_seed)
		outputs[fruit] = outputs.get(fruit, 0) + 1
	# 묶음 전체가 들어갈 때만 마지막 수확일과 기력을 변경한다.
	if not inv.exchange({}, outputs):
		return tr(FULL)
	for cell in cells:
		sites[cell].last = day
	player.stamina.spend(cost)
	for fruit: String in outputs:
		inv.progression.record_action("gather" if wild else "harvest_fruit_tree", fruit.trim_prefix("premium_"), "", outputs[fruit])
	if not tool.is_empty():
		fruit_picked.emit(tool, int(cells[0].distance_to(player.occupied_cell())))
	return _received(inv, outputs)

func place(grid: RefCounted, inv: RefCounted, standing: Vector2i, cell: Vector2i, id: String) -> String:
	if standing.distance_squared_to(cell) != 1 or sites.has(cell) or Life.ITEMS.get(id, {}).get("kind") != "field" or not grid.contains(cell):
		return tr(BLOCKED)
	if Orchard.cultivated(id) and inv.progression.level("farming") < 6:
		return inv.purchase_lock_reason(id)
	if Care.handles(id) and inv.progression.level("foraging") < 10:
		return inv.unlock_label(id)
	if id == "cultivar_bench" and inv.progression.level("farming") < 10:
		return inv.unlock_label(id)
	if id == "expanded_greenhouse":
		return tr(inv.catalog[id].description)
	if id == "greenhouse" and sites.values().any(func(site): return site.id in ["greenhouse", "expanded_greenhouse"]):
		return tr("온실은 한 동만 지을 수 있어요.")
	if id == "frost_cover":
		if grid.planted_seed(cell).is_empty() or grid.can_harvest(cell):
			return tr("자라는 작물 위에 덮어 주세요.")
	elif id == "sap_tap" or (id == "treehouse" and grid.tree_feet.has(cell)):
		if not grid.tree_feet.has(cell) or (id == "treehouse" and grid.tree_at(cell).size_class < 2):
			return tr(inv.catalog[id].description)
	else:
		var reason: String = grid._shape_placement_error(Life.Shape.new(), cell, standing, 0, Rect2i(), Rect2i(), id in WALKABLE)
		if not reason.is_empty():
			return reason
	if not inv.remove_item(id, 1):
		return tr("재료 부족")
	if Orchard.cultivated(id):
		sites[cell] = Orchard.site_at(id, day)
		var history = inv.progression.history
		if history.count("recover", id) > history.count("replant", id):
			inv.progression.record_action("replant", id)
		else:
			inv.progression.record_action("plant_fruit_tree", id)
		return ""
	sites[cell] = {"id": id, "last": day, "stock": [], "lit": false, "next": 0.0}
	if Care.handles(id):
		sites[cell].planted = day
	if id not in GROUND:
		inv.progression.record_action("place", id)
	return ""

func _recover(inv: RefCounted, cell: Vector2i) -> String:
	var site := sites[cell]
	if site.has("ingredient"):
		return tr("완성품을 먼저 받아 주세요.") if site.finished else processing_status(site, inv)
	if site.id == "kiln" and site.next > 0:
		return tr("숯을 먼저 꺼내 주세요.")
	if site.get("compost", 0) > 0:
		return tr("완성품을 먼저 받아 주세요.")
	var returns := {site.id: 1}
	if site.has("forest_input"):
		# 재배 중인 원목은 접종 재료까지 돌려준다. 나머지는 완성품을 받은 뒤 회수한다.
		if site.id != "mushroom_log":
			return tr("완성품을 먼저 받아 주세요.")
		returns[site.forest_input] = 1
	if site.id == "expanded_greenhouse":
		returns.greenhouse = 1
	if site.lit:
		returns.candle = 1
	if site.id == "stall" and not site.stock.is_empty():
		return tr("진열한 작물이 팔린 뒤 회수해 주세요.")
	for slot in site.stock:
		returns[slot.id] = returns.get(slot.id, 0) + 1
	if not inv.exchange({}, returns):
		return tr(FULL)
	sites.erase(cell)
	if site.id not in GROUND:
		inv.progression.record_action("recover", site.id)
	return _received(inv, returns)

func _received(inv: RefCounted, items: Dictionary) -> String:
	var names := PackedStringArray()
	for id: String in items:
		names.append(tr(inv.catalog[id].display_name))
	return tr("획득 · %s") % ", ".join(names)

func _convert(inv: RefCounted, source: String, product: String, count := 1, cell := NOTHING) -> String:
	if inv.quantity(source) < count:
		return "%s ×%d" % [tr(inv.catalog[source].display_name), count]
	if not inv.exchange({source: count}, {product: 1}):
		return tr(FULL)
	if cell != NOTHING:
		converted.emit(cell, source, product)
	return _received(inv, {product: 1})

func kiln_ready(cell: Vector2i, now: float) -> bool:
	if not sites.has(cell) or sites[cell].id != "kiln":
		return false
	var deadline: float = sites[cell].next
	return deadline > 0 and now >= deadline

func _kiln(inv: RefCounted, cell: Vector2i, now: float) -> String:
	var site := sites[cell]
	if kiln_ready(cell, now):
		if not inv.exchange({}, {"charcoal": KILN_YIELD}):
			return tr(FULL)
		site.next = 0.0
		return tr("숯 ×%d 획득") % KILN_YIELD
	if site.next > 0:
		return tr("숯 굽는 중 · %d초") % ceili(site.next - now)
	if not inv.exchange({"wood": KILN_WOOD}, {}):
		return tr("목재 %d개가 필요해요.") % KILN_WOOD
	site.next = now + KILN_SECONDS
	return tr("숯 굽는 중 · %d초") % int(KILN_SECONDS)

func nearest_flowers(cell: Vector2i) -> Vector2i:
	var nearest := NOTHING
	var best := HIVE_RADIUS * HIVE_RADIUS + 1
	for y in range(-HIVE_RADIUS, HIVE_RADIUS + 1):
		for x in range(-HIVE_RADIUS, HIVE_RADIUS + 1):
			var pos := cell + Vector2i(x, y)
			var distance := cell.distance_squared_to(pos)
			if distance < best and sites.has(pos) and sites[pos].id in ["flower_patch", "flowerbed", "nectar_garden"]:
				nearest = pos
				best = distance
	return nearest

func harvest_state(cell: Vector2i, season: String) -> Harvest:
	var site := sites[cell]
	if site.last >= day:
		return Harvest.WAIT
	if site.id != "sap_tap" and season == "winter":
		return Harvest.WINTER
	if site.id == "hive" and nearest_flowers(cell) == NOTHING:
		return Harvest.NO_FLOWERS
	return Harvest.READY

func processing_status(site: Dictionary, inv: RefCounted) -> String:
	var name := tr(inv.catalog[Preserves.product(site)].display_name)
	if site.finished:
		return tr("E · %s 받기") % name
	return tr("%s · %d일 남음") % [name, site.last + Preserves.RECIPES[site.id].days - day]

func _process_food(site: Dictionary, inv: RefCounted) -> String:
	if site.has("ingredient"):
		if not site.finished:
			return processing_status(site, inv)
		var result := {Preserves.product(site): 1}
		if not inv.exchange({}, result):
			return tr(FULL)
		site.erase("ingredient")
		site.erase("finished")
		return _received(inv, result)
	var held: String = inv.selected_id()
	if not Preserves.RECIPES[site.id].products.has(held) or not inv.exchange({held: 1}, {}):
		return tr(inv.catalog[site.id].description)
	site.ingredient = held
	site.last = day
	site.finished = false
	return processing_status(site, inv)

func compost_status(site: Dictionary, now: float, holding_leaves := false) -> String:
	if site.get("leaf_mold", false):
		return tr("부엽토 숙성 중 · %d초") % ceili(site.next - now) if site.next > now else tr("E · 부엽토 받기")
	if holding_leaves and not site.has("compost"):
		return tr("E · 낙엽 3개로 부엽토 만들기")
	if site.next > now:
		return tr("퇴비 숙성 중 · %d초") % ceili(site.next - now)
	if site.has("compost"):
		return tr("E · 낙엽 퇴비 받기 · %d개 남음") % site.compost
	return tr("E · 낙엽 3개와 잡초 3개 넣기")

func _compost(site: Dictionary, inv: RefCounted, now: float) -> String:
	if not site.has("compost"):
		var mold: bool = inv.selected_id() == "fallen_leaf"
		var inputs := {"fallen_leaf": 3}
		if not mold:
			inputs.weed = 3
		if not inv.exchange(inputs, {}):
			return tr("재료 부족")
		site.next = now + 60.0
		site.compost = 1 if mold else 3
		if mold:
			site.leaf_mold = true
	elif site.next <= now:
		var output := "leaf_mold" if site.get("leaf_mold", false) else "leaf_compost"
		if not inv.add_item(output):
			return tr(FULL)
		site.compost -= 1
		if site.compost == 0:
			site.erase("compost")
			site.erase("leaf_mold")
			site.next = 0.0
		return _received(inv, {output: 1})
	return compost_status(site, now)

func forest_status(site: Dictionary, inv: RefCounted, now: float) -> String:
	var state := Processing.stage(site, now)
	if state == Processing.Stage.EMPTY:
		if site.id == "cultivar_bench":
			var parent: String = inv.research_parent()
			if not parent.is_empty():
				var source := tr(inv.catalog[parent].display_name)
				return tr("E · %s 채종 · 일반 2") % source if inv.cultivar_known(parent) else tr("E · %s 연구 · 일반 1 + 희귀 1") % source
		return tr("E · %s 넣기    Shift+E · 회수") % tr(Processing.LABELS[site.id])
	var title := tr(inv.catalog[Processing.output(site)].display_name)
	var message := tr("E · %s 받기") % title if state == Processing.Stage.READY else tr("%s · %d초 남음") % [title, ceili(site.next - now)]
	return message + "    " + tr("Shift+E · 회수") if site.id == "mushroom_log" and state != Processing.Stage.READY else message

func _forest_process(site: Dictionary, inv: RefCounted, now: float) -> String:
	var held: String = inv.selected_id()
	match Processing.stage(site, now):
		Processing.Stage.EMPTY:
			if site.id == "cultivar_bench":
				var parent: String = inv.research_parent()
				if parent.is_empty():
					return tr(inv.catalog[site.id].description)
				var cost: Dictionary = inv.research_cost(parent)
				for item in cost:
					if inv.harvested_quantity(item) < cost[item]:
						return forest_status(site, inv, now)
				if not inv.exchange(cost, {}):
					return tr("재료 부족")
				site.forest_input = inv.cultivar_seeds[parent]
				site.next = now + Processing.SECONDS[site.id]
				return forest_status(site, inv, now)
			if site.id == "herb_dryer" and held in ["oyster", "shiitake"]:
				return _convert(inv, held, "dried", 1)
			if held not in Processing.INPUTS[site.id]:
				return tr(inv.catalog[site.id].description)
			if not inv.remove_item(held, 1):
				return tr("재료 부족")
			site.forest_input = held
			site.next = now + Processing.SECONDS[site.id]
		Processing.Stage.READY:
			var product := Processing.output(site)
			if not inv.add_item(product):
				return tr(FULL)
			if site.id == "cultivar_bench":
				var parent: String = inv.catalog[product].crop.parent_crop
				if not inv.cultivar_known(parent):
					inv.progression.record_action("discover_cultivar", parent)
			if site.id == "mushroom_log":
				site.next = now + Processing.SECONDS[site.id]
				inv.progression.record_action("gather", product, site.id)
			else:
				site.erase("forest_input")
				site.next = 0.0
			return _received(inv, {product: 1})
	return forest_status(site, inv, now)

func _use(grid: RefCounted, inv: RefCounted, cell: Vector2i, clock: RefCounted) -> String:
	var site := sites[cell]
	var held: String = inv.selected_id()
	var description := tr(inv.catalog[site.id].description)
	if Care.handles(site.id):
		var stage := Care.state(self, grid, cell)
		var product := Care.product(site.id, stage)
		if product.is_empty():
			match stage:
				"sun": return tr("나무 그늘이 필요해요.")
				"dry": return tr("비나 연못이 필요해요.")
				"winter": return tr("봄에 다시 자라요.")
				"sprout", "young": return tr("%d일 뒤에 다 자라요.") % (Care.MATURE - day + site.planted)
				"picked": return description if site.id == "mushroom_patch" else tr("내일 다시 살펴봐요.")
				"buds": return tr("내일 다시 살펴봐요.")
			return tr("가을에 열려요.") if site.id in Care.NUTS else description
		if not inv.exchange({}, {product: 1}):
			return tr(FULL)
		site.last = day
		inv.progression.record_action("gather", product, site.id)
		return _received(inv, {product: 1})
	if Processing.SECONDS.has(site.id):
		return _forest_process(site, inv, clock.played_seconds)
	if Preserves.RECIPES.has(site.id):
		return _process_food(site, inv)
	if DAILY.has(site.id):
		match harvest_state(cell, grid.season_id):
			Harvest.WAIT: return tr("내일 다시 살펴봐요.")
			Harvest.WINTER: return tr("봄에 다시 자라요.")
			Harvest.NO_FLOWERS: return description
		var outputs := {DAILY[site.id]: 1}
		if site.id == "hive":
			outputs.wax = 1
		if not inv.exchange({}, outputs):
			return tr(FULL)
		site.last = day
		if site.id != "sap_tap":
			inv.progression.record_action("gather", DAILY[site.id], site.id)
		return _received(inv, outputs)
	match site.id:
		"kiln": return _kiln(inv, cell, clock.played_seconds)
		"dryer":
			if held in ["oyster", "shiitake"]:
				return _convert(inv, held, "dried", 1, cell)
		"seed_press":
			var crop: Resource = inv._crops_by_produce.get(held)
			if crop != null and held == crop.id and inv.harvested_quantity(held) >= 2:
				return _convert(inv, held, held + "_seed", 2, cell)
		"large_composter": return _compost(site, inv, clock.played_seconds)
		"nursery", "greenhouse", "expanded_greenhouse", "hotbed":
			return _grow(site, grid, inv, cell, clock.played_seconds)
		"garden_lamp":
			if not site.lit and held == "candle" and inv.remove_item(held, 1):
				site.lit = true
				return tr(inv.catalog.candle.description)
		"stall":
			if site.stock.size() < 3 and inv.deliver_selected_harvest(held, "stall"):
				if site.stock.is_empty():
					site.next = clock.played_seconds + 30
				site.stock.append({"id": held})
				return tr("진열 중 · %d/3") % site.stock.size()
		"market_bell":
			if market_day == day:
				return tr("내일 다시 살펴봐요.")
			if clock.evening_or_night:
				market_day = day
				gathering_until = clock.played_seconds + 60
				for other in sites.values():
					if other.id == "stall":
						other.next = clock.played_seconds
				return tr("이웃들이 저녁 장터에 모였어요.")
			return tr("저녁이나 밤에 종을 울려 주세요.")
	return description

func _grow(site: Dictionary, grid: RefCounted, inv: RefCounted, cell: Vector2i, now: float) -> String:
	var tray: bool = site.id in ["nursery", "hotbed"]
	var limit: int = CAPACITY[site.id]
	for slot in site.stock:
		if slot.ready > now:
			continue
		var crop: Resource = inv.catalog[slot.id].crop
		if tray:
			if site.id == "hotbed" and grid.season_id != "spring":
				return tr("봄에 옆 밭으로 옮겨 주세요.")
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i.ONE]:
				var dest: Vector2i = cell + offset
				if grid.plant(dest, slot.id):
					grid.water(dest)
					grid._growth_elapsed[dest] = crop.growth_seconds * 0.5
					grid.notify_tile_updated(dest)
					inv.progression.record_action("plant", crop.id)
					site.stock.erase(slot)
					return tr("옆 밭에 모종을 옮겨 심었어요.")
			return tr("제철에 모종판 옆 밭을 갈아 주세요.")
		if not inv.add_item(crop.id, 1, crop.id):
			return tr(FULL)
		site.stock.erase(slot)
		return _received(inv, {crop.id: 1})
	var held: String = inv.selected_id()
	var item: Resource = inv.catalog.get(held)
	if site.stock.size() < limit and item != null and item.crop != null and item.crop.planting_level <= inv.progression.level("farming"):
		if site.id == "hotbed" and (grid.season_id != "winter" or not item.crop.seasons.has("spring")):
			return tr(inv.catalog.hotbed.description)
		if site.id == "nursery" and not item.crop.seasons.has(grid.season_id):
			return tr("제철에 모종판 옆 밭을 갈아 주세요.")
		if inv.remove_item(held, 1):
			site.stock.append({"id": held, "ready": now + item.crop.growth_seconds * (0.5 if tray else 1.0)})
	if site.stock.is_empty():
		return tr(inv.catalog[site.id].description)
	return tr("재배 중 · %d/%d") % [site.stock.size(), limit]

func sell_ready(inv: RefCounted, now: float) -> int:
	var income := 0
	for site in sites.values():
		if site.id != "stall" or site.stock.is_empty() or now < site.next:
			continue
		var sale: Dictionary = site.stock.pop_front()
		income += inv.catalog[sale.id].sell_price
		site.next = now + (6 if now < gathering_until else 30)
	if income > 0:
		inv.money += income
		inv.sale_income += income
		inv.changed.emit()
	return income

func snapshot() -> Dictionary:
	return {"sites": sites.duplicate(true), "picked": picked.duplicate(), "shaken": shaken.duplicate(), "day": day, "wet": wet_day, "market": market_day, "until": gathering_until}

func restore(data: Variant, grid: RefCounted, catalog: Dictionary) -> bool:
	if not data is Dictionary or not data.get("sites", {}) is Dictionary or not data.get("picked", {}) is Dictionary:
		return false
	for key in ["day", "wet", "market"]:
		if not data.get(key, -1) is int:
			return false
	if not data.get("until", 0.0) is float or not is_finite(data.get("until", 0.0)):
		return false
	var saved: Dictionary = data.get("sites", {})
	var greenhouses := 0
	for cell in saved:
		var site: Variant = saved[cell]
		if not cell is Vector2i or not grid.contains(cell) or not site is Dictionary or not site.get("id") is String or (not Orchard.wild_fruit(site.get("id", "")) and Life.ITEMS.get(site.get("id"), {}).get("kind") != "field"):
			return false
		if site.has("folded") and (site.id != "frost_cover" or not site.folded is bool):
			return false
		for flag in ["wrapped", "insulated"]:
			if site.has(flag) and (not Orchard.cultivated(site.id) or not site[flag] is bool):
				return false
		if site.has("compost") and (site.id != "large_composter" or not site.compost is int or site.compost < 1 or site.compost > 3):
			return false
		if site.has("leaf_mold") and (not site.leaf_mold is bool or not site.leaf_mold or site.get("compost") != 1):
			return false
		if Orchard.TREES.has(site.id):
			if not site.get("planted") is int or site.planted < 0 or site.planted > data.get("day", -1):
				return false
			if not site.get("last") is int or (site.last != -1 and (site.last < site.planted + Orchard.TREES[site.id].grow - int(site.get("insulated", false)) or site.last > data.day)):
				return false
		if not catalog.has(site.id):
			return false
		if not site.get("last") is int or not site.get("lit") is bool or not site.get("next") is float or not is_finite(site.next) or not site.get("stock") is Array:
			return false
		if Care.handles(site.id):
			if not site.get("planted") is int or site.planted < 0 or site.last < site.planted or site.last > data.day:
				return false
		if not Processing.valid(site, catalog) or not Preserves.valid(site, data.get("day", -1)):
			return false
		if site.lit and site.id != "garden_lamp":
			return false
		if site.id == "kiln" and site.next < 0:
			return false
		if site.id == "large_composter" and (site.next < 0 or site.has("compost") != (site.next > 0)):
			return false
		if site.id in ["greenhouse", "expanded_greenhouse"]:
			greenhouses += 1
		if greenhouses > 1 or site.stock.size() > CAPACITY.get(site.id, 0):
			return false
		for slot in site.stock:
			if not slot is Dictionary or not catalog.has(slot.get("id")):
				return false
			var item: Resource = catalog[slot.id]
			if site.id == "stall":
				if item.kind != item.Kind.CROP:
					return false
			elif item.crop == null or (site.id == "hotbed" and not item.crop.seasons.has("spring")) or not slot.get("ready") is float or not is_finite(slot.ready):
				return false
	for cell in data.get("picked", {}):
		if not cell is Vector2i or not grid.contains(cell) or not data.picked[cell] is bool:
			return false
	var dropped: Variant = data.get("shaken", {})
	if not dropped is Dictionary:
		return false
	for cell in dropped:
		if not cell is Vector2i or not grid.contains(cell) or Autumn.species(grid, cell) != "walnut" or not dropped[cell] is bool or not dropped[cell] or data.get("picked", {}).has(cell):
			return false
	shaken = dropped.duplicate()
	_wild_check = -1
	_processed_day = -1
	sites.assign(saved.duplicate(true))
	picked = data.get("picked", {}).duplicate()
	day = data.get("day", -1)
	wet_day = data.get("wet", -2)
	market_day = data.get("market", -1)
	gathering_until = data.get("until", 0.0)
	long_log = NOTHING
	return true
