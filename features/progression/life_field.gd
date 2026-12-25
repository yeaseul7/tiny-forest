extends RefCounted

signal fruit_picked(tool: String, distance: int)
signal converted(cell: Vector2i, source: String, product: String)

const Life := preload("res://config/progression/life_catalog.gd")
const Orchard := preload("res://features/progression/orchard.gd")
const FULL := "인벤토리 공간이 부족해요."
const KILN_SECONDS := 60.0
const KILN_WOOD := 2
const KILN_YIELD := 3
const BLOCKED := "시설과 겹칩니다."
const NOTHING := Vector2i(-1, -1)
const HIVE_RADIUS := 3
const WALKABLE := ["gate", "path_stone"]
const GROUND := ["path_stone", "flowerbed"]
const SEATS := ["chair", "log_bench", "platform", "treehouse", "pavilion"]
const DAILY := {"sap_tap": "sap", "berry_bush": "wild_raspberry", "flower_patch": "meadow_flower", "hive": "honey"}
enum Harvest { READY, WAIT, WINTER, NO_FLOWERS }
var sites: Dictionary[Vector2i, Dictionary] = {}
var picked := {}
var _wild_check := -1
var day := -1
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

func refresh_day(grid: RefCounted, today: int) -> void:
	if day != today:
		picked.clear()
		day = today
	if grid.raining:
		wet_day = today

# 기존 Space 채집은 그대로 둔다. 같은 날 같은 자리에서는 추가 채집을 한 번만 허용한다.
func wild_at(grid: RefCounted, cell: Vector2i, rank: int) -> String:
	if rank < 2 or sites.has(cell) or picked.has(cell):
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

func target(grid: RefCounted, inv: RefCounted, cell: Vector2i) -> String:
	var held: String = inv.selected_id()
	if sites.has(cell):
		var site := sites[cell]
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
	return wild_at(grid, cell, inv.progression.level("foraging"))

func interact(grid: RefCounted, player: Node, clock: RefCounted, recover: bool) -> String:
	var inv: RefCounted = player.inventory
	var standing: Vector2i = player.occupied_cell()
	var cell: Vector2i = standing + player.facing
	refresh_day(grid, clock.elapsed_days)
	if recover and Orchard.cultivated(sites.get(cell, {}).get("id", "")):
		return _recover(inv, cell)
	if not recover:
		var targets := Orchard.targets(sites, day, grid.season_id, standing, player.facing, inv.selected_id())
		if not targets.is_empty():
			return _pick(player, targets, inv.selected_id())
	var id := target(grid, inv, cell)
	if id.is_empty():
		return ""
	if sites.has(cell):
		if Orchard.TREES.has(sites[cell].id):
			if recover:
				return ""
			return _pick(player, [cell], "")
		if recover:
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
	var cost: float = player.stamina.work_cost("gather", null, 1)
	if not player.stamina.can_afford(cost):
		return tr("기력이 부족해요.")
	var outputs := {id: 1}
	if id == "honey":
		outputs.wax = 1
	if id == "meadow_flower" and inv.progression.level("foraging") >= 5:
		outputs.flower_patch = 1
	if not inv.exchange({}, outputs):
		return tr(FULL)
	picked[cell] = true
	player.stamina.spend(cost)
	inv.progression.record_action("gather", id)
	return _received(inv, outputs)

func _pick(player: Node, cells: Array[Vector2i], tool: String) -> String:
	var inv: RefCounted = player.inventory
	var wild := Orchard.wild_fruit(sites[cells[0]].id)
	var cost: float = player.stamina.work_cost("gather" if wild else "harvest", null, 1) * cells.size()
	if not player.stamina.can_afford(cost):
		return tr("기력이 부족해요.")
	var outputs := {}
	for cell in cells:
		var fruit: String = Orchard.TREES[sites[cell].id].fruit
		outputs[fruit] = outputs.get(fruit, 0) + 1
	# 묶음 전체가 들어갈 때만 마지막 수확일과 기력을 변경한다.
	if not inv.exchange({}, outputs):
		return tr(FULL)
	for cell in cells:
		sites[cell].last = day
	player.stamina.spend(cost)
	for fruit: String in outputs:
		inv.progression.record_action("gather" if wild else "harvest_fruit_tree", fruit, "", outputs[fruit])
	if not tool.is_empty():
		fruit_picked.emit(tool, int(cells[0].distance_to(player.occupied_cell())))
	return _received(inv, outputs)

func place(grid: RefCounted, inv: RefCounted, standing: Vector2i, cell: Vector2i, id: String) -> String:
	if standing.distance_squared_to(cell) != 1 or sites.has(cell) or Life.ITEMS.get(id, {}).get("kind") != "field" or not grid.contains(cell):
		return tr(BLOCKED)
	if Orchard.cultivated(id) and inv.progression.level("farming") < 6:
		return inv.purchase_lock_reason(id)
	if id == "greenhouse" and sites.values().any(func(site): return site.id == "greenhouse"):
		return tr("온실은 한 동만 지을 수 있어요.")
	if id == "sap_tap" or (id == "treehouse" and grid.tree_feet.has(cell)):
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
	if id not in GROUND:
		inv.progression.record_action("place", id)
	return ""

func _recover(inv: RefCounted, cell: Vector2i) -> String:
	var site := sites[cell]
	if site.id == "kiln" and site.next > 0:
		return tr("숯을 먼저 꺼내 주세요.")
	var returns := {site.id: 1}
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
			if distance < best and sites.has(pos) and sites[pos].id in ["flower_patch", "flowerbed"]:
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

func _use(grid: RefCounted, inv: RefCounted, cell: Vector2i, clock: RefCounted) -> String:
	var site := sites[cell]
	var held: String = inv.selected_id()
	var description := tr(inv.catalog[site.id].description)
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
		"nursery", "greenhouse":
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
			if clock.hour >= 18 and clock.hour < 21:
				market_day = day
				gathering_until = clock.played_seconds + 60
				for other in sites.values():
					if other.id == "stall":
						other.next = clock.played_seconds
				return tr("이웃들이 저녁 장터에 모였어요.")
			return tr("저녁 6시부터 9시 사이에 울려 주세요.")
	return description

func _grow(site: Dictionary, grid: RefCounted, inv: RefCounted, cell: Vector2i, now: float) -> String:
	var tray: bool = site.id == "nursery"
	var limit := 1 if tray else 4
	for slot in site.stock:
		if slot.ready > now:
			continue
		var crop: Resource = inv.catalog[slot.id].crop
		if tray:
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
		if tray and not item.crop.seasons.has(grid.season_id):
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
	return {"sites": sites.duplicate(true), "picked": picked.duplicate(), "day": day, "wet": wet_day, "market": market_day, "until": gathering_until}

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
		if Orchard.TREES.has(site.id):
			if not site.get("planted") is int or site.planted < 0 or site.planted > data.get("day", -1):
				return false
			if not site.get("last") is int or (site.last != -1 and (site.last < site.planted + Orchard.TREES[site.id].grow or site.last > data.day)):
				return false
		if not catalog.has(site.id):
			return false
		if not site.get("last") is int or not site.get("lit") is bool or not site.get("next") is float or not is_finite(site.next) or not site.get("stock") is Array:
			return false
		if site.lit and site.id != "garden_lamp":
			return false
		if site.id == "kiln" and site.next < 0:
			return false
		if site.id == "greenhouse":
			greenhouses += 1
		if greenhouses > 1 or site.stock.size() > {"greenhouse": 4, "nursery": 1, "stall": 3}.get(site.id, 0):
			return false
		for slot in site.stock:
			if not slot is Dictionary or not catalog.has(slot.get("id")):
				return false
			var item: Resource = catalog[slot.id]
			if site.id == "stall":
				if item.kind != item.Kind.CROP:
					return false
			elif item.crop == null or not slot.get("ready") is float or not is_finite(slot.ready):
				return false
	for cell in data.get("picked", {}):
		if not cell is Vector2i or not grid.contains(cell) or not data.picked[cell] is bool:
			return false
	_wild_check = -1
	sites.assign(saved.duplicate(true))
	picked = data.get("picked", {}).duplicate()
	day = data.get("day", -1)
	wet_day = data.get("wet", -2)
	market_day = data.get("market", -1)
	gathering_until = data.get("until", 0.0)
	long_log = NOTHING
	return true
