extends Node2D

const FOREST_ART := {
	"cultivar_bench": [
		preload("res://assets/structures/life/cultivar_bench_start.png"),
		preload("res://assets/structures/life/cultivar_bench_busy.png"),
		preload("res://assets/structures/life/cultivar_bench_ready.png"),
	],
	"mushroom_log": [
		preload("res://assets/structures/life/mushroom_log_start.png"),
		preload("res://assets/structures/life/mushroom_log_busy.png"),
		preload("res://assets/structures/life/mushroom_log_ready.png"),
	],
	"herb_dryer": [
		preload("res://assets/structures/life/herb_dryer_start.png"),
		preload("res://assets/structures/life/herb_dryer_busy.png"),
		preload("res://assets/structures/life/herb_dryer_ready.png"),
	],
	"herb_pot": [
		preload("res://assets/structures/life/herb_pot_start.png"),
		preload("res://assets/structures/life/herb_pot_busy.png"),
		preload("res://assets/structures/life/herb_pot_ready.png"),
	],
}
const PROCESS_ART := {
	"kimchi_stand": [preload("res://assets/structures/life/kimchi_stand_full.png"), preload("res://assets/structures/life/kimchi_stand_ready.png")],
	"pickle_tub": [preload("res://assets/structures/life/pickle_tub_full.png"), preload("res://assets/structures/life/pickle_tub_ready.png")],
	"juice_press": [preload("res://assets/structures/life/juice_press_full.png"), preload("res://assets/structures/life/juice_press_ready.png")],
	"persimmon_rack": [preload("res://assets/structures/life/persimmon_rack_full.png"), preload("res://assets/structures/life/persimmon_rack_ready.png")],
	"plum_jar": [preload("res://assets/structures/life/plum_jar_full.png"), preload("res://assets/structures/life/plum_jar_ready.png")],
}
const Autumn := preload("res://features/progression/autumn_forage.gd")
const AUTUMN_ART := {
	"chestnut": preload("res://assets/terrain/forage/chestnut_burr.png"),
	"ginkgo": preload("res://assets/terrain/forage/ginkgo_fruit.png"),
	"fallen_leaf": preload("res://assets/terrain/forage/leaf_pile.png"),
}
const Care := preload("res://features/progression/forest_care.gd")
const CARE_ART := {
	"oak_sapling": {
		"autumn": preload("res://assets/structures/forest_care/oak_sapling_autumn.png"),
		"spring": preload("res://assets/structures/forest_care/oak_sapling_spring.png"),
		"sprout": preload("res://assets/structures/forest_care/oak_sapling_sprout.png"),
		"summer": preload("res://assets/structures/forest_care/oak_sapling_summer.png"),
		"winter": preload("res://assets/structures/forest_care/oak_sapling_winter.png"),
	},
	"chestnut_sapling": {
		"autumn": preload("res://assets/structures/forest_care/chestnut_sapling_autumn.png"),
		"spring": preload("res://assets/structures/forest_care/chestnut_sapling_spring.png"),
		"sprout": preload("res://assets/structures/forest_care/chestnut_sapling_sprout.png"),
		"summer": preload("res://assets/structures/forest_care/chestnut_sapling_summer.png"),
		"winter": preload("res://assets/structures/forest_care/chestnut_sapling_winter.png"),
	},
	"walnut_sapling": {
		"autumn": preload("res://assets/structures/forest_care/walnut_sapling_autumn.png"),
		"spring": preload("res://assets/structures/forest_care/walnut_sapling_spring.png"),
		"sprout": preload("res://assets/structures/forest_care/walnut_sapling_sprout.png"),
		"summer": preload("res://assets/structures/forest_care/walnut_sapling_summer.png"),
		"winter": preload("res://assets/structures/forest_care/walnut_sapling_winter.png"),
	},
	"eco_pond": {
		"autumn": preload("res://assets/structures/forest_care/eco_pond_autumn.png"),
		"summer": preload("res://assets/structures/forest_care/eco_pond_summer.png"),
		"winter": preload("res://assets/structures/forest_care/eco_pond_winter.png"),
	},
	"nectar_garden": {
		"autumn": preload("res://assets/structures/forest_care/nectar_garden_autumn.png"),
		"summer": preload("res://assets/structures/forest_care/nectar_garden_summer.png"),
		"winter": preload("res://assets/structures/forest_care/nectar_garden_winter.png"),
	},
	"mushroom_patch": {
		"buds": preload("res://assets/structures/forest_care/mushroom_patch_buds.png"),
		"dry": preload("res://assets/structures/forest_care/mushroom_patch_dry.png"),
		"picked": preload("res://assets/structures/forest_care/mushroom_patch_picked.png"),
	},
	"berry_grove": {
		"autumn": preload("res://assets/structures/forest_care/berry_grove_autumn.png"),
		"picked": preload("res://assets/structures/forest_care/berry_grove_picked.png"),
		"winter": preload("res://assets/structures/forest_care/berry_grove_winter.png"),
	},
}
const Night := preload("res://features/progression/night_forage.gd")
const Life := preload("res://config/progression/life_catalog.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")
const Production := preload("res://features/progression/production_view.gd")
const SiteMotion := preload("res://features/progression/site_motion.gd")
const WOODY := preload("res://assets/npcs/woody.png")
const SUNDEOK := preload("res://assets/npcs/sundeok_front.png")
const WILD_FRUIT := {
	"wild_cherry": [
		preload("res://assets/terrain/forage/wild_cherry.png"),
		preload("res://assets/terrain/forage/wild_cherry_picked.png"),
	],
	"black_raspberry": [
		preload("res://assets/terrain/forage/black_raspberry.png"),
		preload("res://assets/terrain/forage/black_raspberry_picked.png"),
	],
	"wild_grape": [
		preload("res://assets/terrain/forage/wild_grape.png"),
		preload("res://assets/terrain/forage/wild_grape_picked.png"),
	],
	"rosehip": [
		preload("res://assets/terrain/forage/rosehip.png"),
		preload("res://assets/terrain/forage/rosehip_picked.png"),
	],
}
const ORCHARD := {
	"plum_sapling": preload("res://assets/structures/life/plum_sapling.png"),
	"plum_autumn": preload("res://assets/structures/orchard/plum_autumn.png"),
	"plum_mature": preload("res://assets/structures/orchard/plum_mature.png"),
	"plum_picked": preload("res://assets/structures/orchard/plum_picked.png"),
	"plum_ripe": preload("res://assets/structures/orchard/plum_ripe.png"),
	"plum_spring": preload("res://assets/structures/orchard/plum_spring.png"),
	"plum_winter": preload("res://assets/structures/orchard/plum_winter.png"),
	"plum_young": preload("res://assets/structures/orchard/plum_young.png"),
	"apple_sapling": preload("res://assets/structures/life/apple_sapling.png"),
	"apple_mature": preload("res://assets/structures/orchard/apple_mature.png"),
	"apple_picked": preload("res://assets/structures/orchard/apple_picked.png"),
	"apple_ripe": preload("res://assets/structures/orchard/apple_ripe.png"),
	"apple_spring": preload("res://assets/structures/orchard/apple_spring.png"),
	"apple_winter": preload("res://assets/structures/orchard/apple_winter.png"),
	"apple_young": preload("res://assets/structures/orchard/apple_young.png"),
	"persimmon_sapling": preload("res://assets/structures/life/persimmon_sapling.png"),
	"persimmon_mature": preload("res://assets/structures/orchard/persimmon_mature.png"),
	"persimmon_picked": preload("res://assets/structures/orchard/persimmon_picked.png"),
	"persimmon_ripe": preload("res://assets/structures/orchard/persimmon_ripe.png"),
	"persimmon_spring": preload("res://assets/structures/orchard/persimmon_spring.png"),
	"persimmon_winter": preload("res://assets/structures/orchard/persimmon_winter.png"),
	"persimmon_young": preload("res://assets/structures/orchard/persimmon_young.png"),
	"yuzu_sapling": preload("res://assets/structures/life/yuzu_sapling.png"),
	"yuzu_autumn": preload("res://assets/structures/orchard/yuzu_autumn.png"),
	"yuzu_mature": preload("res://assets/structures/orchard/yuzu_mature.png"),
	"yuzu_picked": preload("res://assets/structures/orchard/yuzu_picked.png"),
	"yuzu_ripe": preload("res://assets/structures/orchard/yuzu_ripe.png"),
	"yuzu_spring": preload("res://assets/structures/orchard/yuzu_spring.png"),
	"yuzu_young": preload("res://assets/structures/orchard/yuzu_young.png"),
	"peach_sapling": preload("res://assets/structures/life/peach_sapling.png"),
	"peach_autumn": preload("res://assets/structures/orchard/peach_autumn.png"),
	"peach_bud": preload("res://assets/structures/orchard/peach_bud.png"),
	"peach_mature": preload("res://assets/structures/orchard/peach_mature.png"),
	"peach_picked": preload("res://assets/structures/orchard/peach_picked.png"),
	"peach_ripe": preload("res://assets/structures/orchard/peach_ripe.png"),
	"peach_spring": preload("res://assets/structures/orchard/peach_spring.png"),
	"peach_winter": preload("res://assets/structures/orchard/peach_winter.png"),
	"peach_young": preload("res://assets/structures/orchard/peach_young.png"),
	"mulberry_autumn": preload("res://assets/structures/orchard/mulberry_autumn.png"),
	"mulberry_picked": preload("res://assets/structures/orchard/mulberry_picked.png"),
	"mulberry_ripe": preload("res://assets/structures/orchard/mulberry_ripe.png"),
	"mulberry_sapling": preload("res://assets/structures/orchard/mulberry_sapling.png"),
	"mulberry_spring": preload("res://assets/structures/orchard/mulberry_spring.png"),
	"mulberry_winter": preload("res://assets/structures/orchard/mulberry_winter.png"),
	"mulberry_young": preload("res://assets/structures/orchard/mulberry_young.png"),
}
const READY_ART := {
	"hive": preload("res://assets/structures/life/hive_ready.png"),
	"sap_tap": preload("res://assets/structures/life/sap_tap_full.png"),
}
const PICKED_ART := {
	"berry_bush": preload("res://assets/structures/life/berry_bush_picked.png"),
	"flower_patch": preload("res://assets/structures/life/flower_patch_picked.png"),
}
var game: Node
var player: Node2D
var field: RefCounted
var prompt := Label.new()
var sprites := {}
var _visible_keys := {}
var _next_refresh := 0.0
var observing := ""
var _observe_left := 0.0
var _observe_cell := Vector2i.ZERO
var _sample := Sprite2D.new()
var _flies: Dictionary[Vector2i, Sprite2D] = {}

func configure(world: Node) -> void:
	game = world
	player = world.get_node("Farm/Player")
	field = game.grid.field_life
	field.walnut_shaken.connect(_drop_walnut)
	field.converted.connect(_on_converted)
	field.fruit_picked.connect(player.get_node("HeldItem").pick_fruit)
	y_sort_enabled = true
	_sample.hide()
	_sample.z_index = 5
	add_child(_sample)
	prompt.name = "FieldAction"
	prompt.theme_type_variation = &"HudText"
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hud: Control = game.get_node("HUD/Inventory/FieldHUD")
	hud.add_child(prompt)
	hud.resized.connect(_fit_prompt)
	_fit_prompt()

func _fit_prompt() -> void:
	# 첫 농사 안내와 같은 기준으로 좁은 창에서는 발밑을 비운다.
	var compact: bool = prompt.get_parent().size.y < 408
	prompt.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if compact else Control.PRESET_BOTTOM_WIDE)
	prompt.offset_top = 48 if compact else -97
	prompt.offset_bottom = prompt.offset_top + 22

func available() -> bool:
	return game._world_feedback_visible() and not game.editor.visible and not player.interaction_blocked and not player.is_moving and not player.get_node("Tilling").is_working() and not player.placement.active()

func _gift_recipient() -> String:
	var held: String = game.inventory.selected_id()
	if held not in ["honey_cookie", "bouquet"]:
		return ""
	var nearby: String = player.placement.resident_in_talk_range()
	if held == "honey_cookie" and nearby != "woody":
		return ""
	return nearby if nearby in ["woody", "headman", "sundeok", "couple"] else ""

func release() -> bool:
	if observing.is_empty():
		return false
	observing = ""
	_sample.hide()
	prompt.hide()
	_next_refresh = 0.0
	return true

func _insect(cell: Vector2i) -> String:
	if game.inventory.progression.level("foraging") < 7:
		return ""
	if game.inventory.progression.level("foraging") >= 10:
		var visitor := Care.visitor(field.sites.get(cell, {}).get("id", ""), game.calendar)
		if visitor != "":
			return visitor
	return Night.insect(game.grid, cell, game.calendar)

func _observe(id: String, cell: Vector2i) -> void:
	var progress: RefCounted = game.inventory.progression
	if progress.history.count("observe", id) == 0:
		progress.record_action("observe", id)
	observing = id
	_observe_cell = cell
	_observe_left = 2.5
	_sample.texture = Care.ICONS.get(id, Night.JAR if id == "firefly" else Night.MOTH)
	_sample.position = player.position.round() + Vector2.UP * 61
	_sample.show()
	_next_refresh = 0.0

func use(recover: bool) -> bool:
	if release():
		return true
	if not available():
		return false
	var recipient := _gift_recipient()
	if not recover and not recipient.is_empty():
		var gift: String = game.inventory.selected_id()
		if game.inventory.deliver_material(gift, 1, recipient):
			game._show_notice(tr("선물했어요 · %s") % tr(game.inventory.catalog[gift].display_name))
			return true
	if not recover:
		var cell: Vector2i = player.occupied_cell() + player.facing
		var insect := _insect(cell)
		if not insect.is_empty() and (field.sites.has(cell) or field.target(game.grid, game.inventory, cell).is_empty()) and field.Orchard.targets(
			field.sites, field.day, game.grid.season_id, player.occupied_cell(), player.facing, game.inventory.selected_id()
		).is_empty():
			_observe(insect, cell)
			return true
	var text: String = field.interact(game.grid, player, game.calendar, recover)
	if text.is_empty():
		return false
	var kiln := facing_kiln()
	if recover or kiln.is_empty() or kiln.next <= game.calendar.played_seconds:
		game._show_notice(text)
	_next_refresh = 0
	return true

func _on_converted(cell: Vector2i, source: String, product: String) -> void:
	# 설치 직후 같은 프레임에 조작해도 해당 시설에서만 성공 연출을 시작한다.
	_display_site(game.grid, game.inventory, game.calendar, cell, field.sites[cell])
	var view: Production = sprites[cell].get_node("Production")
	var catalog: Dictionary = game.inventory.catalog
	view.play_conversion(catalog[source], catalog[product])

func facing_kiln() -> Dictionary:
	var site: Dictionary = field.sites.get(player.occupied_cell() + player.facing, {})
	return site if site.get("id") == "kiln" else {}

func collect_kiln() -> bool:
	var cell: Vector2i = player.occupied_cell() + player.facing
	if not field.kiln_ready(cell, game.calendar.played_seconds) or not available():
		return false
	game._show_notice(field.interact(game.grid, player, game.calendar, false))
	_next_refresh = 0
	return true

func _process(delta: float) -> void:
	var grid: RefCounted = game.grid
	var inv: RefCounted = game.inventory
	var clock: RefCounted = game.calendar
	field.refresh_day(grid, clock.elapsed_days, inv)
	var cell: Vector2i = player.occupied_cell() + player.facing
	var ready_to_use := available()
	var action: String = field.target(grid, inv, cell, clock, game.weather) if ready_to_use else ""
	var insect := _insect(cell) if ready_to_use else ""
	if not observing.is_empty():
		_observe_left -= delta
		if _observe_left <= 0 or _observe_cell != cell or insect != observing:
			release()
	var gifting := ready_to_use and not _gift_recipient().is_empty()
	var seasonal := ""
	if ready_to_use and not gifting and not game.farm_hint.visible and (action.is_empty() or action == "berry_bush"):
		seasonal = player.get_node("Tilling").seasonal_hint()
	prompt.visible = gifting or not action.is_empty() or not seasonal.is_empty()
	var targets: Array[Vector2i] = []
	if ready_to_use and not gifting:
		targets = field.Orchard.targets(field.sites, field.day, grid.season_id, player.occupied_cell(), player.facing, inv.selected_id())
	var can_recover: bool = field.Orchard.cultivated(field.sites.get(cell, {}).get("id", ""))
	if ready_to_use and action == "straw_wrap":
		prompt.text = tr("E · 볏짚 감기")
	elif ready_to_use and targets.is_empty() and field.sites.get(cell, {}).get("wrapped", false):
		prompt.visible = true
		prompt.text = tr("Shift+E · 볏짚 걷기")
		if not action.is_empty():
			prompt.text = tr("E · %s 따기") % tr(inv.catalog[action].display_name) + "    " + prompt.text
	elif not targets.is_empty():
		prompt.visible = true
		if inv.selected_id() == field.Orchard.FORAGE_BASKET:
			prompt.text = tr("E · 산과일 %d곳 채집") % targets.size()
		elif inv.selected_id() == field.Orchard.BASKET:
			prompt.text = tr("E · 과수 %d그루 수확") % targets.size()
		else:
			var fruit: String = field.Orchard.TREES[field.sites[targets[0]].id].fruit
			prompt.text = tr("E · %s 따기") % tr(inv.catalog[fruit].display_name)
		if can_recover:
			prompt.text += "    " + (tr("Shift+E · 볏짚 걷기") if field.sites[cell].get("wrapped", false) else tr("Shift+E · 묘목 회수"))
	elif ready_to_use and not gifting and can_recover:
		prompt.visible = true
		prompt.text = tr("Shift+E · 묘목 회수")
		if not action.is_empty():
			prompt.text = tr("E · %s 따기") % tr(inv.catalog[action].display_name) + "    " + prompt.text
	elif gifting:
		prompt.text = tr("E · %s 선물하기") % tr(inv.selected_item().display_name)
	elif not observing.is_empty():
		prompt.visible = true
		prompt.text = tr("%s 관찰 중 · E로 놓아주기") % tr(Night.INSECTS.get(observing, Care.VISITORS.get(observing)))
	elif not insect.is_empty() and (action.is_empty() or field.sites.has(cell)):
		prompt.visible = true
		prompt.text = tr("E · %s 관찰") % tr(Night.INSECTS.get(insect, Care.VISITORS.get(insect)))
		if field.sites.has(cell):
			prompt.text += "    " + tr("Shift+E · 회수")
	elif not seasonal.is_empty():
		# 산딸기 열매 줍기와 채집 Lv.5의 덤불 채취는 서로 다른 입력이다.
		prompt.text = seasonal + ("    E · " + tr(inv.catalog[action].display_name) if action == "berry_bush" else "")
	elif prompt.visible:
		var title := tr(inv.catalog[action].display_name)
		prompt.text = tr("E · %s    Shift+E · 회수") % title if field.sites.has(cell) else "E · " + title
		if Care.handles(action) and field.sites.has(cell):
			var output := Care.product(action, Care.state(field, grid, cell))
			if output != "":
				prompt.text = tr("E · %s    Shift+E · 회수") % tr(inv.catalog[output].display_name)
		elif action == "expanded_greenhouse" and field.sites.get(cell, {}).get("id") == "greenhouse":
			prompt.text = tr("E · 온실 확장")
		elif action == "large_composter" and field.sites.has(cell):
			prompt.text = field.compost_status(field.sites[cell], clock.played_seconds, inv.selected_id() == "fallen_leaf")
			if not field.sites[cell].has("compost"):
				prompt.text += "    " + tr("Shift+E · 회수")
		elif action in FOREST_ART and field.sites.has(cell):
			prompt.text = field.forest_status(field.sites[cell], inv, clock.played_seconds)
		elif action in field.Forest.ROOTS and inv.selected_id() != field.Forest.SPADE:
			prompt.text = tr("뿌리 채집용 삽을 들어 주세요.")
		elif action == "walnut":
			prompt.text = tr("E · 호두 줍기") if field.shaken.has(cell) else tr("E · 호두나무 흔들기")
		elif action == Autumn.LEAF:
			prompt.text = tr("E · 낙엽 모으기") if inv.selected_id() == Autumn.RAKE else tr("낙엽을 모으려면 갈퀴를 들어 주세요.")
		elif WILD_FRUIT.has(action) or action in Night.COLLECT or action in Autumn.TREES or action in field.Forest.PLANTS:
			prompt.text = tr("E · %s 채집") % title
		elif action == "mulberry":
			prompt.text = tr("E · 오디 줍기")
		if field.Preserves.RECIPES.has(action) and field.sites.has(cell):
			var site: Dictionary = field.sites[cell]
			if site.has("ingredient"):
				prompt.text = field.processing_status(site, inv)
			else:
				var inputs := PackedStringArray()
				for source in field.Preserves.RECIPES[action].products:
					if source.begins_with("premium_"):
						continue
					var selected: String = inv.selected_id()
					var shown: String = selected if selected == "premium_" + source else source
					inputs.append(tr(inv.catalog[shown].display_name))
				prompt.text = tr("E · %s 넣기    Shift+E · 회수") % " / ".join(inputs)
		if action == "kiln" and field.sites.has(cell):
			var deadline: float = field.sites[cell].next
			if field.kiln_ready(cell, clock.played_seconds):
				prompt.text = tr("Space · 숯 ×%d 꺼내기") % field.KILN_YIELD
			elif deadline > 0:
				prompt.text = tr("숯 굽는 중 · %d초") % ceili(deadline - clock.played_seconds)
			else:
				prompt.text = tr("E · 목재 %d개 넣기    Shift+E · 회수") % field.KILN_WOOD
	_next_refresh -= delta
	if _next_refresh <= 0:
		_next_refresh = 0.20
		_refresh_field(grid, inv, clock, ready_to_use, cell, action)
	for pos: Vector2i in _flies:
		var fly := _flies[pos]
		var phase: float = clock.played_seconds * 3.0 + pos.x + pos.y
		fly.texture = Night.WINGS[int(clock.played_seconds * 7) % 2]
		fly.position = (grid.cell_center(pos) + Vector2(6 * cos(phase), -5 + 3 * sin(phase * 1.7))).round()
		fly.modulate.a = 0.7 + 0.3 * sin(phase)

func _refresh_field(grid: RefCounted, inv: RefCounted, clock: RefCounted, ready_to_use: bool, cell: Vector2i, action: String) -> void:
	_visible_keys.clear()
	_flies.clear()
	var center: Vector2i = player.occupied_cell()
	for pos: Vector2i in field.sites:
		if pos.distance_squared_to(center) < 32 * 32:
			_display_site(grid, inv, clock, pos, field.sites[pos])
	var rank: int = inv.progression.level("foraging")
	if ready_to_use and not field.sites.has(cell) and action != "expanded_greenhouse" and action == inv.selected_id() and Life.ITEMS.get(action, {}).get("kind") == "field":
		var ghost := _show_icon("preview", Life.ITEMS[action].world, _site_foot(grid, cell, action))
		ghost.modulate.a = 0.55
	if rank >= 2:
		for y in range(center.y - 5, center.y + 6):
			for x in range(center.x - 6, center.x + 7):
				var pos := Vector2i(x, y)
				if rank >= 7:
					_display_night(grid, pos, clock)
				var wild: String = field.wild_at(grid, pos, rank, true)
				if wild in field.Forest.PLANTS:
					var art: Texture2D = field.Forest.texture(wild, pos, field.day, field.picked.has(pos))
					_show_icon(pos, art, grid.cell_center(pos) + Vector2.DOWN * 9, 0, wild)
				elif wild in Autumn.TREES or wild == Autumn.LEAF:
					if wild != "walnut" or field.shaken.has(pos):
						_show_autumn(pos, wild)
				elif not wild.is_empty():
					var point: Vector2 = grid.cell_center(pos) + Vector2(7, -4)
					_show_icon(pos, inv.catalog[wild].icon, point, 14)
	for key in sprites.keys():
		if not _visible_keys.has(key):
			sprites[key].queue_free()
			sprites.erase(key)

func _show_autumn(cell: Vector2i, id: String) -> Sprite2D:
	var grid: RefCounted = game.grid
	var foot: Vector2 = grid.cell_center(cell) + Vector2.DOWN * 9
	if grid.tree_feet.has(cell):
		foot = grid.tree_feet[cell] + Vector2(10, 10)
	return _show_icon(cell, AUTUMN_ART.get(id, game.inventory.catalog[id].icon), foot, 21 if AUTUMN_ART.has(id) else 14, id)

func _drop_walnut(cell: Vector2i) -> void:
	game.get_node("Farm/FarmView").shake_tree(cell, player.position)
	var drop := _show_autumn(cell, "walnut")
	var rest := drop.offset.y
	drop.offset.y -= 32.0 / drop.scale.y
	drop.create_tween().tween_property(drop, "offset:y", rest, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _display_night(grid: RefCounted, pos: Vector2i, clock: RefCounted) -> void:
	var id := Night.habitat(grid, pos, field.day)
	if id.is_empty():
		return
	var active := Night.active(id, clock, game.weather)
	var foot: Vector2 = grid.cell_center(pos) + Vector2.DOWN * 8
	if id == "firefly":
		if active and (observing != id or _observe_cell != pos):
			var fly := _show_icon(pos, Night.WINGS[0], grid.cell_center(pos), 0, id)
			_flies[pos] = fly
			_light(fly, Color("dcff74"), 32)
		return
	var stage := 2 if field.picked.has(pos) else (1 if active else 0)
	if id == "night_dew" and not active:
		return
	var plant := _show_icon(pos, Night.PLANTS[id][stage], foot, 0, id)
	if id == "glow_mushroom":
		_light(plant, Color("70ffe3"), 47).visible = stage == 1

func _light(sprite: Sprite2D, color: Color, diameter: float) -> PointLight2D:
	var light := sprite.get_node_or_null("Glow") as PointLight2D
	if light == null:
		light = PointLight2D.new()
		light.name = "Glow"
		light.texture = preload("res://config/art/fire_light.tres")
		light.color = color
		light.energy = 0.65
		light.position.y = -8
		light.texture_scale = diameter / light.texture.get_width()
		sprite.add_child(light)
	return light

func _show_icon(key: Variant, texture: Texture2D, foot: Vector2, edge := 0, site_id := "") -> Sprite2D:
	_visible_keys[key] = true
	# 같은 칸을 다른 시설이나 채집물이 쓰면 기존 조명·그림자·동작도 함께 해제한다.
	if sprites.has(key) and sprites[key].get_meta("site_id", "") != site_id:
		sprites[key].free()
		sprites.erase(key)
	if not sprites.has(key):
		var sprite := Sprite2D.new()
		if not site_id.is_empty():
			sprite.set_meta("site_id", site_id)
		add_child(sprite)
		sprites[key] = sprite
	var sprite: Sprite2D = sprites[key]
	sprite.position = foot.round()
	# 낙하 중인 호두의 위치는 트윈이 관리한다.
	if site_id != "walnut" or sprite.texture == null:
		sprite.offset = Vector2.UP * texture.get_height() * 0.5
	sprite.texture = texture
	sprite.scale = Vector2.ONE if edge == 0 else Vector2.ONE * edge / maxf(texture.get_width(), texture.get_height())
	sprite.z_index = 0
	return sprite

func _site_foot(grid: RefCounted, pos: Vector2i, id: String) -> Vector2:
	if grid.tree_feet.has(pos):
		# 타일 안에서 어긋난 실제 줄기에 맞춘다. 사다리는 줄기 바로 앞, 통은 뿌리 앞에 놓인다.
		if id == "treehouse":
			return grid.tree_feet[pos] + Vector2.DOWN
		if id == "sap_tap":
			return grid.tree_feet[pos] + Vector2(-7, 12)
	if id == "frost_cover":
		return grid.cell_center(pos) + Vector2.DOWN * 12
	var foot: Vector2 = grid.yard_prop_foot(pos)
	if id == "path_stone":
		foot.y += 6
	return foot

func _display_site(grid: RefCounted, inv: RefCounted, clock: RefCounted, pos: Vector2i, site: Dictionary) -> void:
	var foot := _site_foot(grid, pos, site.id)
	if WILD_FRUIT.has(site.id):
		if field.Orchard.TREES[site.id].season == grid.season_id:
			var picked := int(site.last == field.day)
			var bush := _show_icon(pos, WILD_FRUIT[site.id][picked], foot, 0, site.id)
			GroundShadow.fit(bush, Vector2(24, 5), Vector2.ZERO, true)
		return
	if field.Orchard.TREES.has(site.id):
		var wild: bool = site.id == field.Orchard.WILD
		var stage: String = field.Orchard.stage(site, field.day, grid.season_id)
		var tree := _show_icon(pos, ORCHARD[field.Orchard.TREES[site.id].fruit + "_" + stage], foot, 0, site.id)
		var width := 12 if stage == "sapling" else (22 if stage == "young" else 34)
		# 뿌리의 접지는 고정하고 같은 줄에서 수확하는 인물이 앞에 오게 한다.
		var base := Vector2.ZERO if stage == "sapling" else Vector2.DOWN * roundf(grid.tile_size * 0.25)
		tree.position -= base
		tree.offset += base
		if site.get("wrapped", false):
			_show_icon(Vector3i(pos.x, pos.y, 15), preload("res://assets/effects/life/straw_cuff.png"), foot + Vector2.DOWN)
		GroundShadow.fit(tree, Vector2(width, 7), base, true)
		var behind := player.position.y < tree.position.y and tree.position.y - player.position.y < 92
		tree.self_modulate.a = 0.47 if behind and absf(player.position.x - tree.position.x) < width * 1.25 else 1.0
		if stage == "ripe" and field.hive_reaches(pos):
			_show_icon(Vector3i(pos.x, pos.y, 16), inv.catalog.hive.icon, foot + Vector2(14, 0), 14)
		if wild and stage == "ripe":
			for delta in [Vector2i(-18, 6), Vector2i(0, 12), Vector2i(15, 7)]:
				_show_icon(Vector4i(pos.x, pos.y, delta.x, delta.y), inv.catalog.mulberry.icon, foot + Vector2(delta), 12)
		return
	var art: Texture2D = Life.ITEMS[site.id].world
	if Care.handles(site.id):
		var stage := Care.state(field, grid, pos)
		if site.id == "mushroom_patch" and stage in ["sun", "winter"]:
			stage = "dry"
		art = CARE_ART[site.id].get(stage, art)
		if site.id == "berry_grove" and stage in ["spring", "winter"]:
			art = WILD_FRUIT[Care.product(site.id, stage)][0]
		elif site.id == "berry_grove" and stage == "picked" and grid.season_id == "winter":
			art = CARE_ART.berry_grove.winter
		elif site.id in Care.NUTS and stage == "picked":
			art = CARE_ART[site.id].autumn
		elif site.id in Care.NUTS and stage == "autumn":
			_show_icon(Vector3i(pos.x, pos.y, 13), inv.catalog[Care.NUTS[site.id]].icon, foot + Vector2(11, 2), 12)
		var visitor := Care.visitor(site.id, clock)
		if visitor != "" and not (observing == visitor and pos == _observe_cell):
			var phase: float = clock.played_seconds * 2.0 + pos.x
			var offset := Vector2(8 * sin(phase), -28 + 2 * cos(phase * 1.5))
			_show_icon(Vector3i(pos.x, pos.y, 12), Care.ICONS[visitor], foot + offset, 14)
	elif site.has("forest_input"):
		var phase: int = field.Processing.stage(site, clock.played_seconds)
		art = FOREST_ART[site.id][phase - 1]
		if phase == field.Processing.Stage.READY:
			var result: String = field.Processing.output(site)
			_show_icon(Vector3i(pos.x, pos.y, 9), inv.catalog[result].icon, foot + Vector2.UP * (art.get_height() + 2), 18)
	elif site.id == "large_composter" and site.has("compost"):
		art = preload("res://assets/structures/life/large_composter_full.png") if site.next > clock.played_seconds else preload("res://assets/structures/life/large_composter_ready.png")
		if site.get("leaf_mold", false) and site.next <= clock.played_seconds:
			_show_icon(Vector3i(pos.x, pos.y, 9), inv.catalog.leaf_mold.icon, foot + Vector2.UP * (art.get_height() + 2), 18)
	elif site.id == "frost_cover" and not site.get("folded", false):
		art = preload("res://assets/structures/life/frost_cover_full.png")
	elif site.has("ingredient"):
		art = PROCESS_ART[site.id][int(site.finished)]
		if site.finished:
			var output: String = field.Preserves.product(site)
			_show_icon(Vector3i(pos.x, pos.y, 9), inv.catalog[output].icon, foot + Vector2.UP * (art.get_height() + 2), 18)
	elif field.DAILY.has(site.id):
		var ready: bool = field.harvest_state(pos, grid.season_id) == field.Harvest.READY
		art = (READY_ART if ready else PICKED_ART).get(site.id, art)
	elif site.id == "gate" and pos == player.occupied_cell():
		art = preload("res://assets/structures/life/gate_open.png")
	elif site.id == "garden_lamp" and clock.evening_or_night:
		art = preload("res://assets/structures/life/garden_lamp_lit.png")
	elif site.id == "stall" and not site.stock.is_empty():
		art = preload("res://assets/structures/life/stall_full.png")
	var sprite := _show_icon(pos, art, foot, 0, site.id)
	if site.id in Care.NUTS:
		var delta := foot - player.position
		sprite.self_modulate.a = 0.47 if delta.y > 0 and delta.y < art.get_height() and absf(delta.x) < art.get_width() * 0.5 else 1.0
	if site.id == "frost_cover":
		sprite.self_modulate.a = 1.0 if site.get("folded", false) else 0.68
	if site.id in ["hive", "sap_tap"]:
		var motion := sprite.get_node_or_null("SiteMotion") as SiteMotion
		if motion == null:
			motion = SiteMotion.new()
			motion.setup(site.id == "sap_tap", pos)
			sprite.add_child(motion)
		var target := Vector2.ZERO
		if site.id == "hive" and grid.season_id != "winter":
			var flowers: Vector2i = field.nearest_flowers(pos)
			if flowers != field.NOTHING:
				target = grid.yard_prop_foot(flowers) - foot
		motion.refresh(sprite, target)
	if site.id in Production.IDS:
		var production := sprite.get_node_or_null("Production") as Production
		if production == null:
			production = Production.new()
			production.setup(sprite, site.id)
		production.refresh(site, inv.catalog, clock.played_seconds)
		return
	if site.id in ["path_stone", "autumn_leaf_pile"]:
		sprite.z_index = -1
	elif not sprite.has_node("GroundShadow"):
		var width := 18.0 if site.id in Care.NUTS else float(art.get_width())
		if site.id == "garden_lamp":
			width *= 0.6
		# 꽃과 수액통은 낮은 접지 그림자만 둔다. 통의 꼭지는 나무 그림자에 포함된다.
		var directional: bool = site.id not in ["flower_patch", "flowerbed", "sap_tap", "eco_pond", "nectar_garden", "mushroom_patch"]
		GroundShadow.fit(sprite, Vector2(width + 2, 6), Vector2(0, -1), directional)
	if site.id == "mushroom_lamp":
		var glow := _light(sprite, Color("70ffe3"), 86)
		glow.position.y = -22
		glow.visible = clock.evening_or_night
	elif site.id == "observation_jar":
		var visiting := Night.active("firefly", clock, null) and not (observing == "firefly" and pos == _observe_cell)
		if visiting:
			var phase: float = clock.played_seconds * 3.0
			var wing: Texture2D = Night.WINGS[int(clock.played_seconds * 3) % 2]
			var fly := _show_icon(Vector3i(pos.x, pos.y, 8), wing, foot + Vector2(6 * cos(phase), -20 + 3 * sin(phase)))
			_light(fly, Color("dcff74"), 32)
	if site.id in ["platform", "garden_lamp", "pavilion"]:
		var light := sprite.get_node_or_null("Light") as PointLight2D
		if not light:
			light = PointLight2D.new()
			light.name = "Light"
			light.texture = preload("res://config/art/fire_light.tres")
			light.color = Color("ffb660")
			sprite.add_child(light)
		light.visible = clock.evening_or_night
		light.texture_scale = (112.0 if site.lit else 72.0) / light.texture.get_width() / sprite.scale.x
		if site.lit and light.visible and not (observing == "night_moth" and pos == _observe_cell):
			for i in 2:
				var phase: float = clock.played_seconds * (3 + i)
				_show_icon(Vector3i(pos.x, pos.y, 6 + i), preload("res://assets/effects/life/moth.png"), foot + Vector2(13 * cos(phase), -15 + 8 * sin(phase)))
	if site.id == "stall":
		for i in site.stock.size():
			var item: Resource = inv.catalog[site.stock[i].id]
			# 상품도 좌판 발선에서 정렬하고 원화만 상판 높이로 올린다.
			var x: float = (i - (site.stock.size() - 1) * 0.5) * 10
			var icon := _show_icon(Vector3i(pos.x, pos.y, i), item.icon, foot + Vector2(x, 1), 11)
			icon.offset.y -= 8.0 / icon.scale.y
	var meeting: bool = clock.played_seconds < field.gathering_until
	var buying: bool = site.id == "stall" and not site.stock.is_empty() and site.next - clock.played_seconds < 5
	if (meeting and site.id == "market_bell") or buying:
		_show_icon(Vector3i(pos.x, pos.y, 4), WOODY, foot + Vector2(23, 12), 43)
		if meeting and not buying:
			_show_icon(Vector3i(pos.x, pos.y, 5), SUNDEOK, foot + Vector2(-23, 12), 43)
