extends Node2D

const Life := preload("res://config/progression/life_catalog.gd")
const Production := preload("res://features/progression/production_view.gd")
const SiteMotion := preload("res://features/progression/site_motion.gd")
const WOODY := preload("res://assets/npcs/woody.png")
const SUNDEOK := preload("res://assets/npcs/sundeok_front.png")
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

func configure(world: Node) -> void:
	game = world
	player = world.get_node("Farm/Player")
	field = game.grid.field_life
	field.converted.connect(_on_converted)
	y_sort_enabled = true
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

func use(recover: bool) -> bool:
	if not available():
		return false
	var recipient := _gift_recipient()
	if not recover and not recipient.is_empty():
		var gift: String = game.inventory.selected_id()
		if game.inventory.deliver_material(gift, 1, recipient):
			game._show_notice(tr("선물했어요 · %s") % tr(game.inventory.catalog[gift].display_name))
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
	field.refresh_day(grid, clock.elapsed_days)
	var cell: Vector2i = player.occupied_cell() + player.facing
	var ready_to_use := available()
	var action: String = field.target(grid, inv, cell) if ready_to_use else ""
	var gifting := ready_to_use and not _gift_recipient().is_empty()
	var seasonal := ""
	if ready_to_use and not gifting and not game.farm_hint.visible and (action.is_empty() or action == "berry_bush"):
		seasonal = player.get_node("Tilling").seasonal_hint()
	prompt.visible = gifting or not action.is_empty() or not seasonal.is_empty()
	if gifting:
		prompt.text = tr("E · %s 선물하기") % tr(inv.selected_item().display_name)
	elif not seasonal.is_empty():
		# 산딸기 열매 줍기와 채집 Lv.5의 덤불 채취는 서로 다른 입력이다.
		prompt.text = seasonal + ("    E · " + tr(inv.catalog[action].display_name) if action == "berry_bush" else "")
	elif prompt.visible:
		var title := tr(inv.catalog[action].display_name)
		prompt.text = tr("E · %s    Shift+E · 회수") % title if field.sites.has(cell) else "E · " + title
		if action == "kiln" and field.sites.has(cell):
			var deadline: float = field.sites[cell].next
			if field.kiln_ready(cell, clock.played_seconds):
				prompt.text = tr("Space · 숯 ×%d 꺼내기") % field.KILN_YIELD
			elif deadline > 0:
				prompt.text = tr("숯 굽는 중 · %d초") % ceili(deadline - clock.played_seconds)
			else:
				prompt.text = tr("E · 목재 %d개 넣기    Shift+E · 회수") % field.KILN_WOOD
	_next_refresh -= delta
	if _next_refresh > 0:
		return
	_next_refresh = 0.20
	_visible_keys.clear()
	var center: Vector2i = player.occupied_cell()
	for pos: Vector2i in field.sites:
		if pos.distance_squared_to(center) < 32 * 32:
			_display_site(grid, inv, clock, pos, field.sites[pos])
	var rank: int = inv.progression.level("foraging")
	if ready_to_use and not field.sites.has(cell) and action == inv.selected_id() and Life.ITEMS.get(action, {}).get("kind") == "field":
		var ghost := _show_icon("preview", Life.ITEMS[action].world, _site_foot(grid, cell, action))
		ghost.modulate.a = 0.55
	if rank >= 2:
		for y in range(center.y - 5, center.y + 6):
			for x in range(center.x - 6, center.x + 7):
				var pos := Vector2i(x, y)
				var wild: String = field.wild_at(grid, pos, rank)
				if not wild.is_empty():
					var point: Vector2 = grid.cell_center(pos) + Vector2(7, -4)
					var mark := _show_icon(pos, inv.catalog[wild].icon, point, 14)
					mark.z_index = 1
	for key in sprites.keys():
		if not _visible_keys.has(key):
			sprites[key].queue_free()
			sprites.erase(key)

func _show_icon(key: Variant, texture: Texture2D, foot: Vector2, edge := 0) -> Sprite2D:
	_visible_keys[key] = true
	if sprites.has(key) and sprites[key].texture != texture and sprites[key].has_node("Production"):
		sprites[key].free()
		sprites.erase(key)
	if not sprites.has(key):
		var sprite := Sprite2D.new()
		add_child(sprite)
		sprites[key] = sprite
	var sprite: Sprite2D = sprites[key]
	if sprite.texture != texture and sprite.has_node("SiteMotion"):
		sprite.get_node("SiteMotion").free()
		sprite.region_enabled = false
	sprite.position = foot.round()
	sprite.texture = texture
	sprite.offset = Vector2.UP * texture.get_height() * 0.5
	sprite.scale = Vector2.ONE if edge == 0 else Vector2.ONE * edge / maxf(texture.get_width(), texture.get_height())
	sprite.z_index = 0
	return sprite

func _site_foot(grid: RefCounted, pos: Vector2i, id: String) -> Vector2:
	if id == "sap_tap" and grid.tree_feet.has(pos):
		# 나무마다 타일 안의 줄기 위치가 다르다. 꼭지 오른쪽 고정부를 줄기에 맞춘다.
		return grid.tree_feet[pos] + Vector2(-7, 12)
	var foot: Vector2 = grid.yard_prop_foot(pos)
	if id == "path_stone":
		foot.y += 6
	return foot

func _display_site(grid: RefCounted, inv: RefCounted, clock: RefCounted, pos: Vector2i, site: Dictionary) -> void:
	var foot := _site_foot(grid, pos, site.id)
	var art: Texture2D = Life.ITEMS[site.id].world
	if field.DAILY.has(site.id):
		var ready: bool = field.harvest_state(pos, grid.season_id) == field.Harvest.READY
		art = (READY_ART if ready else PICKED_ART).get(site.id, art)
	elif site.id == "gate" and pos == player.occupied_cell():
		art = preload("res://assets/structures/life/gate_open.png")
	elif site.id == "garden_lamp" and clock.hour >= 18:
		art = preload("res://assets/structures/life/garden_lamp_lit.png")
	elif site.id == "stall" and not site.stock.is_empty():
		art = preload("res://assets/structures/life/stall_full.png")
	var sprite := _show_icon(pos, art, foot)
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
	if site.id == "path_stone":
		sprite.z_index = -1
	if grid.tree_feet.has(pos):
		sprite.z_index = 1
	if site.id in ["platform", "garden_lamp", "pavilion"]:
		var light := sprite.get_node_or_null("Light") as PointLight2D
		if not light:
			light = PointLight2D.new()
			light.name = "Light"
			light.texture = preload("res://config/art/fire_light.tres")
			light.color = Color("ffb660")
			sprite.add_child(light)
		light.visible = clock.hour >= 18
		light.texture_scale = (112.0 if site.lit else 72.0) / light.texture.get_width() / sprite.scale.x
		if site.lit and light.visible:
			for i in 2:
				var phase: float = clock.played_seconds * (3 + i)
				_show_icon(Vector3i(pos.x, pos.y, 6 + i), preload("res://assets/effects/life/moth.png"), foot + Vector2(13 * cos(phase), -15 + 8 * sin(phase)))
	if site.id == "stall":
		for i in site.stock.size():
			var item: Resource = inv.catalog[site.stock[i].id]
			var offset := Vector2((i - (site.stock.size() - 1) * 0.5) * 10, -32)
			var icon := _show_icon(Vector3i(pos.x, pos.y, i), item.icon, foot + offset, 11)
			icon.z_index = 1
	var meeting: bool = clock.played_seconds < field.gathering_until
	var buying: bool = site.id == "stall" and not site.stock.is_empty() and site.next - clock.played_seconds < 5
	if (meeting and site.id == "market_bell") or buying:
		_show_icon(Vector3i(pos.x, pos.y, 4), WOODY, foot + Vector2(23, 12), 43)
		if meeting and not buying:
			_show_icon(Vector3i(pos.x, pos.y, 5), SUNDEOK, foot + Vector2(-23, 12), 43)
