extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const Inventory := preload("res://features/inventory/inventory.gd")
const Life := preload("res://config/progression/life_catalog.gd")
const Settings := preload("res://config/initial_inventory.tres")
var failures := 0
var checks := 0
var game
var grid
var player
var clock
var field
var inv

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func hold(id: String, amount := 1) -> void:
	if inv.quantity(id) < amount:
		check(inv.add_item(id, amount - inv.quantity(id)), id + " 준비")
	check(inv.assign_slot(0, id), id + " 등록")
	inv.select_slot(0)

func tap(recover := false, code := KEY_E) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.shift_pressed = recover
		root.push_input(event, true)

func check_life_art() -> void:
	var catalog: Dictionary = Inventory.new(Settings).catalog
	for id: String in Life.ITEMS:
		var icon: Texture2D = catalog[id].icon
		check(icon.resource_path == "res://assets/items/life/%s.png" % id and icon.get_size() == Vector2(32, 32), id + " 전용 아이콘")
		if Life.ITEMS[id].kind == "field":
			var world: Texture2D = Life.ITEMS[id].world
			check(world.resource_path == "res://assets/structures/life/%s.png" % id, id + " 필드 원화")
	var axe: Resource = catalog.master_axe
	for animation in axe.sprite_frames.get_animation_names():
		var expected: Texture2D = axe.work_texture if animation.begins_with("work_") else axe.held_texture
		for i in axe.sprite_frames.get_frame_count(animation):
			var frame: AtlasTexture = axe.sprite_frames.get_frame_texture(animation, i)
			check(frame.atlas == expected and expected.resource_path.begins_with("res://assets/items/life/master_axe_"), "장인의 도끼 " + animation)

func check_recipes() -> void:
	for id: String in Life.ITEMS:
		var item: Dictionary = Life.ITEMS[id]
		if not item.has("materials"):
			continue
		var fresh := Inventory.new(Settings)
		var recipe := "recipe_" + id
		if item.has("skill"):
			fresh.progression.restore({"levels": {item.skill: item.level - 1}})
			check(not fresh.progression.learned.has(recipe), id + " 해금 전")
			fresh.progression.restore({"levels": {item.skill: item.level}})
		if Life.service(id):
			fresh.money = fresh.purchase_price(id)
			check(not fresh.purchase(id, 1, true) and not fresh.progression.learn_recipe(recipe), id + " 재료와 공임 필요")
			check(not fresh.progression.learned.has(recipe), id + " 건축·강화 자격으로 제작법 습득 불가")
		elif Life.WOODY_RECIPES.has(recipe):
			fresh.money = Life.WOODY_RECIPES[recipe]
			check(fresh.purchase(recipe, 1, true) and fresh.money == 0, id + " 목공소 제작법 구매")
		elif Life.WOODY_PRICES.has(id):
			check(not fresh.progression.learn_recipe(recipe), id + " 신규 농장에서는 완성품만 판매")
			fresh.progression.restore({"levels": {"installation": 5}, "recipes": [recipe]})
		elif not item.has("skill"):
			check(fresh.progression.learned.has(recipe), id + " 기본 제작법")
		for source: String in item.materials:
			check(fresh.catalog.has(source) and fresh.add_item(source, item.materials[source]), source + " 재료")
		if Life.service(id):
			check(fresh.purchase(id, 1, true) and fresh.quantity(id) == 1 and fresh.money == 0, id + " 의뢰")
		else:
			check(fresh.craft(recipe, 1) and fresh.quantity(id) == 1, id + " 제작")
		check(Inventory.new(Settings).restore_snapshot(fresh.snapshot()), id + " 가방 저장 복원")

func open_game(path: String) -> void:
	game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	# 시설 검증은 아래에서 달력을 직접 넘긴다. 재접속 프레임의 주민 방문과 시계 진행을 분리한다.
	game.set_process(false)
	Fixture.finish_first_greeting(game)
	await process_frame
	grid = game.grid
	player = game.get_node("Farm/Player")
	inv = game.inventory
	field = grid.field_life
	clock = game.calendar

func free_cell(near_bed: bool) -> Vector2i:
	var area: Rect2i = grid.bed_rect.grow(1) if near_bed else grid.home
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var pos := Vector2i(x, y)
			if grid.can_move(pos + Vector2i.UP, pos) and grid.can_place_shape(Life.Shape.new(), pos, pos + Vector2i.UP):
				return pos
	return Vector2i(-1, -1)

func put(id: String, pos: Vector2i) -> void:
	Fixture.stand_by(player, pos)
	hold(id)
	game.field_view._process(0.25)
	var ghost: Sprite2D = game.field_view.sprites["preview"]
	var foot := ghost.position
	check(ghost.texture == Life.ITEMS[id].world and ghost.scale == Vector2.ONE, id + " 설치 미리보기 원화와 크기")
	tap()
	check(field.sites.get(pos, {}).get("id") == id, id + " E 설치")
	game.field_view._process(0.25)
	var placed: Sprite2D = game.field_view.sprites[pos]
	check(placed.position == foot and placed.scale == Vector2.ONE, id + " 설치 전후 접지와 배율 유지")

func check_art(pos: Vector2i, name_: String) -> void:
	game.field_view._process(0.25)
	var sprite: Sprite2D = game.field_view.sprites[pos]
	check(sprite.texture.resource_path == "res://assets/structures/life/%s.png" % name_, name_ + " 상태 원화")
	check(sprite.texture.get_size() == Life.ITEMS[field.sites[pos].id].world.get_size(), name_ + " 표시 크기 유지")

func production(pos: Vector2i):
	game.field_view._process(0.25)
	return game.field_view.sprites[pos].get_node("Production")

func kiln_shot(tag: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	game.set_process(true)
	for i in 4:
		await process_frame
	game.set_process(false)
	game._follow_player()
	game.get_node("Farm/Camera2D").force_update_scroll()
	for i in 4:
		await process_frame
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("res://.godot/kiln-" + tag + ".png")

func run() -> void:
	check_life_art()
	check_recipes()
	var temp := FileAccess.create_temp(FileAccess.READ_WRITE, "tiny-forest-life")
	var path := temp.get_path_absolute() + ".save"
	await open_game(path)
	var pavilion_spot := free_cell(false)
	put("pavilion", pavilion_spot)
	tap()
	check(player.is_seated and game.field_view.sprites[pavilion_spot].has_node("Light"), "채집 승급 전에도 기존 정자 설치·휴식·조명 유지")
	if player.is_seated:
		player.stand_up()
	tap(true)
	check(inv.quantity("pavilion") == 1 and not field.sites.has(pavilion_spot), "보유한 정자 회수")
	inv.remove_item("pavilion", 1)
	inv.progression.restore({"levels": {"farming": 5, "foraging": 5}})
	var entry: Vector2i = grid.boundary.gate_cell()
	put("gate", entry)
	check(not field.blocks(entry) and grid.can_move(entry + Vector2i.UP, entry), "밭 입구의 대문은 통행 가능")
	player.position = grid.cell_center(entry)
	game.field_view._process(0.25)
	check(game.field_view.sprites[entry].texture == preload("res://assets/structures/life/gate_open.png"), "통과 중 열린 대문")
	Fixture.stand_by(player, entry)
	game.field_view._process(0.25)
	check(game.field_view.sprites[entry].texture == Life.ITEMS.gate.world, "통과 후 닫힌 대문")
	tap(true)
	var cell := free_cell(true)
	check(grid.home.has_point(cell), "밭 옆 빈칸")
	put("nursery", cell)
	var tray = production(cell)
	check(not tray._parts[0].visible and not tray._glint.visible, "빈 모종판에 흙만 표시")
	for y in range(grid.bed_rect.position.y, grid.bed_rect.end.y):
		for x in range(grid.bed_rect.position.x, grid.bed_rect.end.x):
			grid.till(Vector2i(x, y))
	hold("spinach_seed")
	var before: int = inv.progression.history.count("plant")
	tap()
	var sprout: Sprite2D = production(cell)._parts[0]
	check(sprout.visible and sprout.texture == inv.catalog.spinach_seed.crop.stages and sprout.region_rect.position.x == 0, "모종판 파종 원화")
	clock.advance(16)
	check(production(cell)._parts[0].region_rect.position.x == 32 and not tray._glint.visible, "성장 중인 시금치 모종")
	clock.advance(74)
	check(production(cell)._glint.visible and sprout.region_rect.position.x == 96, "이식 가능하면 성숙 직전 본잎 표시")
	tap()
	check(not production(cell)._parts[0].visible and not tray._glint.visible, "이식 후 모종과 반짝임 제거")
	check(grid._planted_cells.size() == 1 and inv.progression.history.count("plant") == before + 1, "모종 이식과 중복 경험치 차단")
	tap(true)
	check(not field.sites.has(cell) and inv.quantity("nursery") == 1, "Shift+E 회수")
	put("seed_press", cell)
	await process_frame
	var press = production(cell)
	check(not is_instance_valid(tray) and not press.is_processing(), "시설 교체 시 모종판 표시 정리")
	inv.add_item("spinach", 2, "spinach")
	hold("spinach", 2)
	before = inv.quantity("spinach_seed")
	tap()
	check(inv.quantity("spinach_seed") == before + 1 and inv.harvested_quantity("spinach") == 0, "채종과 납품 수량 차감")
	check(press.is_processing() and press._parts[0].texture == inv.catalog.spinach.icon, "실제 투입 작물 표시")
	press._process(0.5)
	check(press._handle.rotation > 0 and press._parts[2].visible, "채종 손잡이 회전과 씨앗 낙하")
	press._process(0.5)
	check(press._parts[5].visible and press._parts[5].texture == inv.catalog.spinach_seed.icon, "채종 결과물과 일치하는 씨앗 봉투")
	press._process(1.1)
	tap()
	check(not press.is_processing() and not press._glint.visible and inv.quantity("spinach_seed") == before + 1, "재료 없을 때 채종 연출과 지급 없음")
	tap(true)
	put("greenhouse", cell)
	hold("eggplant_seed", 5)
	for i in 5:
		tap()
	check(inv.quantity("eggplant_seed") == 1, "온실 비제철 네 포기 제한")
	var house = production(cell)
	check(house._parts.size() == 4 and house._parts.all(func(p): return p.visible and p.texture == inv.catalog.eggplant_seed.crop.stages), "온실 네 칸에 실제 가지 성장 시트 표시")
	var spot := free_cell(false)
	put("kiln", spot)
	game.field_view._process(0.25)
	check(game.field_view.sprites[spot].texture == preload("res://assets/structures/life/kiln.png"), "설치한 숯가마 필드 전용 원화")
	hold("wood", 4)
	var stamina: float = player.stamina.current
	tap()
	var deadline: float = field.sites[spot].next
	check(inv.quantity("wood") == 2 and inv.quantity("charcoal") == 0 and is_equal_approx(deadline - clock.played_seconds, 60.0), "목재 두 개로 60초 굽기 시작")
	check(player.stamina.current == stamina, "숯 굽기 기력 소모 없음")
	var kiln = production(spot)
	check(kiln.is_processing() and kiln._parts[0].texture == kiln.EMBERS and kiln._parts[1].visible, "숯 굽는 동안 불씨와 연기 표시")
	await kiln_shot("working")
	clock.advance(28)
	tap()
	tap(true)
	check(field.sites.has(spot) and inv.quantity("wood") == 2, "굽는 중 중복 투입과 회수 거절")
	check(game._save_game(), "숯가마 생산 중 저장")
	await open_game(path)
	Fixture.stand_by(player, spot)
	check(field.sites.has(spot) and is_equal_approx(field.sites[spot].next, deadline), "재접속 후 숯가마 마감 시각 유지")
	kiln = production(spot)
	check(kiln.is_processing() and kiln._parts[1].visible, "저장 복원 후 숯불과 연기 재개")
	clock.played_seconds = deadline - 0.1
	tap()
	check(inv.quantity("charcoal") == 0, "완료 직전 수령 불가")
	clock.advance(0.2)
	check(production(spot)._glint.visible and not kiln._parts[1].visible and kiln._parts[0].texture == inv.catalog.charcoal.icon, "완성된 숯과 반짝임만 표시")
	await kiln_shot("ready")
	tap(true)
	check(field.kiln_ready(spot, clock.played_seconds), "완성품 수령 전 회수 금지")
	var fill: int = inv.available("wood")
	inv.add_item("wood", fill)
	tap(false, KEY_SPACE)
	check(inv.quantity("charcoal") == 0 and field.kiln_ready(spot, clock.played_seconds), "가방 포화 시 숯 보존")
	inv.remove_item("wood", fill)
	tap(false, KEY_SPACE)
	tap(false, KEY_SPACE)
	check(inv.quantity("charcoal") == 3 and field.sites[spot].next == 0.0, "Space로 숯 세 개 한 번만 수령")
	check(not production(spot)._glint.visible and not kiln._parts[0].visible, "숯 수령 후 빈 화구")
	tap(true)
	put("stall", spot)
	inv.add_item("spinach", 3, "spinach")
	hold("spinach", 3)
	for i in 3:
		tap()
	check(inv.quantity("spinach") == 0, "직접 수확한 작물 세 개 진열")
	game.field_view._process(0.25)
	check(game.field_view.sprites[spot].texture == preload("res://assets/structures/life/stall_full.png"), "상품이 있는 좌판")
	var chest_pos := free_cell(false)
	Fixture.stand_by(player, chest_pos)
	hold("wooden_chest")
	check(grid.place_chest(chest_pos, player.occupied_cell(), inv), "상자 설치")
	hold("chest_upgrade")
	tap()
	check(grid.chests[chest_pos].store.slots.size() == 24 and inv.quantity("chest_upgrade") == 0, "24칸 확장")
	var boxes = game.get_node("Farm/Chests")
	check(boxes.sprites[chest_pos].sprite_frames == boxes.EXPANDED_FRAMES, "필드 확장 즉시 철띠 표시")
	var tree: Vector2i = grid.tree_feet.keys().filter(func(c): return grid.tree_at(c).size_class == 2)[0]
	put("sap_tap", tree)
	hold("master_axe")
	check(not player.get_node("Tilling")._can_apply("chop", tree, inv.selected_item().tilling_tool), "수액통이 있는 나무 보호")
	tap()
	check(inv.quantity("sap") == 0, "설치 당일 채취 불가")
	check_art(tree, "sap_tap")
	var tap_sprite: Sprite2D = game.field_view.sprites[tree]
	var flow = tap_sprite.get_node("SiteMotion")
	check(tap_sprite.position == (grid.tree_feet[tree] + Vector2(-7, 12)).round(), "수액 꼭지를 줄기에 고정")
	flow._time = 1.0
	flow._process(0)
	var start_y: float = flow._parts[1].position.y
	flow._process(0.45)
	check(flow._parts[1].visible and flow._parts[1].position.y > start_y, "수액이 통으로 떨어짐")
	flow._process(0.2)
	check(not flow._parts[1].visible and inv.quantity("sap") == 0, "수액 낙하는 채취를 대신하지 않음")
	clock.advance(clock.DAY_SECONDS)
	grid.season_id = "winter"
	check_art(tree, "sap_tap_full")
	check(tap_sprite.region_enabled and tap_sprite.region_rect.position.y == 13, "가득 찬 통에도 고정 물방울 중복 없음")
	tap()
	check_art(tree, "sap_tap")
	grid.season_id = "spring"
	tap()
	check(inv.quantity("sap") == 1, "다음날 한 번만 수액 채취")
	tap(true)
	var kind: Resource = grid.tree_at(tree)
	check(field.logs(kind, inv, tree).has("hardwood"), "큰 나무 단단한 목재")
	tap()
	check(field.logs(kind, inv, tree) == {"timber": 1}, "장인의 도끼 긴 원목 선택")
	var work = player.get_node("Tilling")
	var timber_before: int = inv.quantity("timber")
	var wood_before: int = inv.quantity("wood")
	player.stamina.restore()
	work.select_cell(tree)
	check(work.try_start() and is_equal_approx(work._duration, 3.75), "장인의 도끼로 큰 나무 벌목 시작")
	work.advance(3.74)
	check(inv.quantity("timber") == timber_before and grid.tree_feet.has(tree), "긴 원목 조기 지급 없음")
	work.advance(0.02)
	check(inv.quantity("timber") == timber_before + 1 and inv.quantity("wood") == wood_before and not grid.tree_feet.has(tree), "긴 원목 한 개만 지급")
	check(field.long_log == field.NOTHING and not grid.stumps.has(tree), "선택 해제와 그루터기 없는 벌목")
	var wild: Vector2i = grid.forage.find_key(inv.catalog.vine)
	Fixture.stand_by(player, wild)
	tap()
	tap()
	check(inv.quantity("herb") == 1, "들풀 중복 채집 불가")
	var invalid: Dictionary = field.snapshot()
	invalid.sites[cell].stock.append({"id": "spinach_seed"})
	check(not field.restore(invalid, grid, inv.catalog), "온실 저장 데이터 검사")
	check(game._save_game(), "새 시설 게임 저장")
	await open_game(path)
	check(field.sites.has(cell) and field.sites[cell].stock.size() == 4 and field.picked.has(wild), "온실·채집 위치 재접속")
	check(grid.chests.has(chest_pos) and grid.chests[chest_pos].store.slots.size() == 24, "확장한 상자 복원")
	boxes = game.get_node("Farm/Chests")
	check(boxes.sprites[chest_pos].sprite_frames == boxes.EXPANDED_FRAMES, "저장 복원 후 철띠 표시")
	check(grid.remove_chest(chest_pos, inv) and inv.quantity("chest_upgrade") == 1, "상자 회수 시 확장 재료 반환")
	Fixture.stand_by(player, cell)
	house = production(cell)
	check(house._glint.visible and house._parts.all(func(p): return p.region_rect.position.x == 128), "재접속 후 성숙한 온실 작물 복원")
	tap()
	check(inv.harvested_quantity("eggplant") == 1, "온실 수확")
	check(not production(cell)._parts[3].visible and house._parts[2].visible, "온실 수확 후 세 포기 유지")
	before = inv.money
	for i in 3:
		clock.advance(31)
		field.sell_ready(inv, clock.played_seconds)
	check(inv.money > before and field.sites[spot].stock.is_empty(), "좌판 판매 정산")
	Fixture.stand_by(player, spot)
	game.field_view._process(0.25)
	check(game.field_view.sprites[spot].texture == Life.ITEMS.stall.world, "판매 후 빈 좌판")
	tap(true)
	put("market_bell", spot)
	clock.played_seconds = clock.elapsed_days * clock.DAY_SECONDS + clock.EVENING_START - 1
	tap()
	check(field.market_day != clock.elapsed_days, "오후에는 장터를 열 수 없음")
	clock.played_seconds = clock.elapsed_days * clock.DAY_SECONDS + clock.EVENING_START
	tap()
	check(field.gathering_until > clock.played_seconds, "저녁 장터 열기")
	var end: float = field.gathering_until
	clock.advance(2)
	tap()
	check(field.gathering_until == end, "하루 한 번만 장터 개최")
	clock.played_seconds = (clock.elapsed_days + 2) * clock.DAY_SECONDS - 1
	tap()
	check(field.market_day == clock.elapsed_days, "다음 날 밤 마지막까지 장터 개최 가능")
	tap(true)
	put("garden_lamp", spot)
	hold("candle")
	tap()
	check(field.sites[spot].lit and inv.quantity("candle") == 0, "밀랍초 사용")
	game.field_view._process(0.25)
	check(game.field_view.sprites[spot].texture == preload("res://assets/structures/life/garden_lamp_lit.png"), "저녁에 불 켠 정원등")
	check(game.field_view.sprites[Vector3i(spot.x, spot.y, 6)].texture == preload("res://assets/effects/life/moth.png"), "밀랍초 주변 밤나방")
	await create_timer(0.3).timeout
	tap(true)
	check(inv.quantity("candle") == 1, "철거 시 밀랍초 반환")
	put("dryer", spot)
	hold("shiitake", 2)
	fill = inv.available("wood")
	inv.add_item("wood", fill)
	tap()
	check(not production(spot).is_processing() and inv.quantity("dried") == 0 and inv.quantity("shiitake") == 2, "가방 포화 시 건조 연출과 교환 없음")
	inv.remove_item("wood", fill)
	tap()
	check(inv.quantity("dried") == 1 and inv.sale_quote({"dried": 1}) > 0, "버섯 건조·판매")
	var dryer = production(spot)
	dryer._process(0.3)
	check(dryer._parts[0].visible and not dryer._parts[5].visible, "건조대에 표고버섯을 차례로 걸기")
	dryer._process(0.7)
	check(dryer._parts.all(func(p): return p.visible and p.texture == inv.catalog.dried.icon), "건조대 양쪽 줄에 건조 결과 표시")
	hold("oyster")
	tap()
	check(dryer._parts[0].texture == inv.catalog.oyster.icon and inv.quantity("dried") == 2, "완료 연출 중 느타리 재사용과 즉시 교환")
	tap(true)
	put("chair", spot)
	await process_frame
	check(not is_instance_valid(dryer), "건조 중 시설 회수 후 잔상 없음")
	tap()
	check(player.is_seated, "나무 의자에서 휴식")
	if player.is_seated:
		player.stand_up()
	tap(true)
	put("path_stone", spot)
	check(not field.blocks(spot) and grid.can_move(spot + Vector2i.UP, spot), "디딤돌 통행")
	tap(true)
	put("hive", spot)
	clock.advance(clock.DAY_SECONDS)
	check_art(spot, "hive")
	check(not game.field_view.sprites[spot].get_node("SiteMotion").visible, "꽃 없는 벌통에는 벌이 없음")
	var garden := Vector2i(-1, -1)
	for delta in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]:
		var dest: Vector2i = spot + delta
		if grid.can_place_shape(Life.Shape.new(), dest, dest + Vector2i.UP):
			garden = dest
			break
	check(grid.contains(garden), "벌통 옆 화단 자리")
	if grid.contains(garden):
		put("flower_patch", garden)
		check_art(garden, "flower_patch_picked")
		clock.advance(clock.DAY_SECONDS)
		check_art(spot, "hive_ready")
		check_art(garden, "flower_patch")
		var flight = game.field_view.sprites[spot].get_node("SiteMotion")
		check(flight.visible and flight._parts.size() == 2 and flight._flower == grid.yard_prop_foot(garden) - grid.yard_prop_foot(spot), "두 마리가 실제 꽃으로 이동")
		var bee: Sprite2D = flight._parts[0]
		var origin := bee.position
		var wing := bee.texture
		flight._process(0.5)
		check(bee.position != origin and bee.texture != wing, "꿀벌 날갯짓과 비행")
		grid.season_id = "winter"
		check_art(spot, "hive")
		check(not game.field_view.sprites[spot].get_node("SiteMotion").visible, "겨울에는 꿀벌을 숨김")
		check_art(garden, "flower_patch_picked")
		grid.season_id = "spring"
		Fixture.stand_by(player, garden)
		var gathered: int = inv.progression.xp.foraging
		tap()
		check(inv.progression.xp.foraging == gathered + 1, "재배한 들꽃 채집 1점")
		check_art(garden, "flower_patch_picked")
		check_art(spot, "hive_ready")
		Fixture.stand_by(player, spot)
		tap()
		check(inv.progression.xp.foraging == gathered + 3, "토종 벌통 2점과 밀랍 추가 점수 없음")
		tap()
		check(inv.progression.xp.foraging == gathered + 3, "벌통 재채취 중복 점수 없음")
		check(inv.quantity("honey") == 1 and inv.quantity("wax") == 1, "꽃 옆 벌통에서 들꿀과 밀랍 채취")
		check_art(spot, "hive")
		tap(true)
		put("berry_bush", spot)
		check_art(spot, "berry_bush_picked")
		check(not game.field_view.sprites[spot].has_node("SiteMotion"), "시설 교체 시 벌 제거")
		clock.advance(clock.DAY_SECONDS)
		check_art(spot, "berry_bush")
		var full := Inventory.new(Settings)
		full.add_item("wood", full.available("wood"))
		check(field._use(grid, full, spot, clock) == tr(field.FULL), "가방이 가득 차면 채집 거절")
		check(full.progression.xp.foraging == 0, "채집 실패 시 경험치 없음")
		check_art(spot, "berry_bush")
		tap()
		check_art(spot, "berry_bush_picked")
		clock.advance(clock.DAY_SECONDS)
		check_art(spot, "berry_bush")
		check(inv.progression.xp.foraging == gathered + 4, "재배한 산딸기 채집 1점")
	hold("twig")
	player.stamina.restore()
	field.refresh_day(grid, clock.elapsed_days)
	var wild_points := {"honey": 3, "oyster": 2, "shiitake": 2}
	for foot: Vector2i in grid.tree_feet:
		var id: String = field.wild_at(grid, foot, inv.progression.level("foraging"))
		if not wild_points.has(id):
			continue
		Fixture.stand_by(player, foot)
		var points: int = inv.progression.xp.foraging
		var count: int = inv.quantity(id)
		field.interact(grid, player, clock, false)
		check(inv.quantity(id) == count + 1 and inv.progression.xp.foraging == points + wild_points[id], id + " 야생 채취 시 한 번만 지급")
		wild_points.erase(id)
		if wild_points.is_empty():
			break
	check(wild_points.is_empty(), "야생 벌집과 두 종류의 버섯 채취")
	await Fixture.finish_scene(game)
	print("생활 숙련도 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
