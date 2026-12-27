extends Node2D

## 설치물 아래에 붙는 표시 전용 노드. 저장된 생산 종료 시각이나 재료 수량을 바꾸지 않는다.
const GroundShadow := preload("res://features/farm/ground_shadow.gd")
const SMOKE := preload("res://assets/effects/field_motion/frames.tres")
const EMBERS := preload("res://assets/effects/life/kiln_coals.png")
const WINDOWS := [Vector2(-13, -10), Vector2(13, -10), Vector2(-13, -5), Vector2(13, -5)]
const IDS := ["nursery", "greenhouse", "expanded_greenhouse", "hotbed", "kiln", "dryer", "seed_press"]
const WORK_SECONDS := 0.9
const RESULT_SECONDS := 1.1
static var _roots: Dictionary[Texture2D, PackedInt32Array] = {}

var _id: String
var _parts: Array[Sprite2D] = []
var _glint := AnimatedSprite2D.new()
var _time := 0.0
var _handle: Sprite2D
var _output: Texture2D

func _part(texture: Texture2D = null, at := Vector2.ZERO, size := 1.0, region := Rect2()) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = texture
	sprite.position = at
	sprite.scale = Vector2.ONE * size
	sprite.region_enabled = region.has_area()
	sprite.region_rect = region
	add_child(sprite)
	return sprite

func setup(base: Sprite2D, id: String) -> void:
	name = "Production"
	_id = id
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 씨앗 추출기의 오른쪽 손잡이는 공중에 있어 받침 너비에서 제외한다.
	var base_width := 23 if id == "seed_press" else base.texture.get_width()
	var base_x := (base_width - base.texture.get_width()) * 0.5
	GroundShadow.fit(base, Vector2(base_width + 2, 6), Vector2(base_x, -1), true)
	base.add_child(self)
	set_process(false)
	match id:
		"nursery", "greenhouse", "expanded_greenhouse", "hotbed":
			for i in preload("res://features/progression/life_field.gd").CAPACITY[id]:
				_parts.append(_part())
			if id == "greenhouse":
				# 4개의 작물을 유리 안에 넣고 문과 창틀을 원래 위치에 덮는다.
				for rect in [Rect2(0, 22, 4, 22), Rect2(14, 22, 16, 22), Rect2(39, 22, 5, 22)]:
					_part(base.texture, rect.position - Vector2(22, 44), 1, rect)
		"kiln":
			_parts.append(_part(EMBERS, Vector2(-8, -11)))
			for i in 3:
				_parts.append(_part(null, Vector2.ZERO, 0.7))
		"dryer":
			for i in 6:
				_parts.append(_part())
		"seed_press":
			# 손잡이만 떼어 축에 고정하고 투입물은 깔때기 뒤로 보낸다.
			base.region_enabled = true
			base.region_rect = Rect2(0, 0, base_width, 32)
			_part(base.texture, Vector2(7, -20), 1, Rect2(23, 12, 2, 20))
			_handle = _part(base.texture, Vector2(7, -17), 1, Rect2(23, 0, 9, 17))
			_handle.offset = Vector2(0, -15)
			for i in 2:
				_parts.append(_part())
			_part(base.texture, Vector2(-16, -32), 1, Rect2(0, 0, 23, 18))
			for i in 3:
				_parts.append(_part())
			_parts.append(_part(null, Vector2(-12, -18), 0.55))
	_glint.sprite_frames = preload("res://assets/effects/ripe_glint_frames.tres")
	_glint.hide()
	add_child(_glint)

func _ready_mark(show_mark: bool, point: Vector2) -> void:
	_glint.position = point
	if _glint.visible == show_mark:
		return
	_glint.visible = show_mark
	if show_mark:
		_glint.play(&"twinkle")
	else:
		_glint.stop()

func refresh(site: Dictionary, catalog: Dictionary, now: float) -> void:
	match _id:
		"nursery", "greenhouse", "expanded_greenhouse", "hotbed":
			var tray := _id in ["nursery", "hotbed"]
			var ready := false
			for i in _parts.size():
				var plant := _parts[i]
				plant.visible = i < site.stock.size()
				if not plant.visible:
					continue
				var slot: Dictionary = site.stock[i]
				var crop: Resource = catalog[slot.id].crop
				var duration: float = crop.growth_seconds * (0.5 if tray else 1.0)
				var remaining: float = slot.ready - now
				var stage: int = crop.stage_at(duration - remaining)
				if tray:
					# 이식 가능한 모종은 열매가 달리기 전의 본잎까지만 표시한다.
					stage = clampi(floori((1.0 - remaining / duration) * 3), 0, 3)
				_show_plant(plant, crop.stages, stage, i, tray)
				ready = ready or remaining <= 0
			_ready_mark(ready, Vector2(11, -24) if tray else Vector2(16, -18))
		"kiln":
			var burning: bool = site.next > now
			var done: bool = site.next > 0 and not burning
			_parts[0].texture = catalog.charcoal.icon if done else EMBERS
			_parts[0].visible = done or burning
			_parts[0].scale = Vector2.ONE * (0.5 if done else 1.0)
			if done:
				_parts[0].position = Vector2(-9, -17)
				_parts[0].modulate = Color.WHITE
			for i in range(1, 4):
				_parts[i].visible = burning
			set_process(burning)
			if burning:
				_fire()
			_ready_mark(done, Vector2(5, -15))
		"seed_press":
			get_parent().offset.x = -4.5

func _show_plant(plant: Sprite2D, sheet: Texture2D, stage: int, index: int, tray: bool) -> void:
	var side := sheet.get_height()
	var region := Rect2(stage * side, 0, side, side)
	if plant.texture == sheet and plant.region_rect == region:
		return
	plant.texture = sheet
	plant.region_enabled = true
	plant.region_rect = region
	# 투명 여백이 다른 작물도 흙에 붙도록 첫 성장 주기의 발선을 시트별로 한 번만 읽는다.
	if not _roots.has(sheet):
		var image := sheet.get_image()
		var roots := PackedInt32Array()
		for i in 5:
			roots.append(image.get_region(Rect2i(i * side, 0, side, side)).get_used_rect().end.y)
		_roots[sheet] = roots
	var foot := Vector2(0, -11)
	var zoom := 1.15
	if _id == "expanded_greenhouse":
		# 전면 유리 안쪽에 네 포기씩 세 줄로 표시한다.
		foot = Vector2(-16 + 11 * (index % 4), -18 + 7 * floori(index / 4.0))
		zoom = 0.24
	elif _id == "greenhouse":
		foot = WINDOWS[index]
		zoom = 0.37
	elif _id == "hotbed":
		foot.y = -7
		zoom = 0.8
	plant.scale = Vector2.ONE * zoom
	plant.position = (foot - Vector2(side * 0.5, _roots[sheet][stage]) * zoom).round()
	plant.modulate = Color(0.83, 0.93, 0.84) if not tray and index < 2 else Color.WHITE

func _fire() -> void:
	var heat := _parts[0]
	heat.position = Vector2(-8, -11 - int(sin(_time * TAU * 1.25) > 0.5))
	heat.modulate = Color(1, 0.83 + 0.17 * cos(_time * TAU * 1.5), 0.7)
	for i in 3:
		var puff := _parts[i + 1]
		var u := fmod(_time * 0.5 + i / 3.0, 1.0)
		puff.texture = SMOKE.get_frame_texture(&"smoke", floori(u * 3))
		puff.position = Vector2(6 + u * 5, -34 - u * 10).round()
		puff.modulate = Color(0.8, 0.77, 0.8, (1 - smoothstep(0.65, 1.0, u)) * smoothstep(0, 0.16, u))

func play_conversion(source: Resource, product: Resource) -> void:
	_time = 0
	_output = product.icon
	for part in _parts:
		part.texture = source.icon
	if _id == "seed_press":
		for i in range(2, 5):
			_parts[i].texture = product.crop.stages
			_parts[i].region_enabled = true
			_parts[i].region_rect = Rect2(0, 0, 32, 32)
			_parts[i].scale = Vector2.ONE * 0.46
		_parts[5].texture = _output
	set_process(true)
	_process(0)

func _process(delta: float) -> void:
	_time += delta
	if _id == "kiln":
		_time = fmod(_time, 4.0)
		_fire()
		return
	var u := minf(_time / WORK_SECONDS, 1.0)
	if _id == "dryer":
		_dry(u)
	else:
		_press(u)
	_ready_mark(u == 1, Vector2(13, -18) if _id == "dryer" else Vector2(5, -19))
	if _time >= WORK_SECONDS + RESULT_SECONDS:
		for part in _parts:
			part.hide()
		_ready_mark(false, Vector2.ZERO)
		set_process(false)

func _dry(u: float) -> void:
	for i in 6:
		var item := _parts[i]
		var point := Vector2(-10 + (i % 3) * 10, -23 + (i / 3) * 11)
		var f := smoothstep(0, 0.18, u - i * 0.085)
		item.visible = f > 0
		item.modulate.a = f
		item.rotation = 0 if u == 1 else sin(2 * TAU * u + i) * 0.06
		item.scale = Vector2.ONE * (0.41 if u == 1 else 0.32)
		if u == 1:
			item.texture = _output
			item.position = point + Vector2(-7, -2)
		else:
			item.position = point + Vector2(-5, -4 - 8 * (1 - f)).round()

func _press(u: float) -> void:
	_handle.rotation = sin(PI * smoothstep(0.27, 0.89, u)) * 0.79
	for i in 2:
		var q := smoothstep(0.13 + i * 0.13, 0.45 + i * 0.13, u)
		var input := _parts[i]
		input.visible = q < 1
		input.scale = Vector2.ONE * 0.47
		input.position = Vector2(-17 + 9 * i + q * (4 - 9 * i), -43 + 15 * q + i * 2).round()
		# 투입구를 지난 잎이 깔때기 양쪽으로 새어 나오지 않게 자른다.
		input.region_enabled = true
		input.region_rect = Rect2(0, 0, 32, clampf((-27 - input.position.y) / input.scale.y, 1, 32))
	for i in 3:
		var v := clampf((u - 0.45 - i * 0.07) * 4, 0, 1)
		_parts[i + 2].visible = v > 0 and u < 1
		_parts[i + 2].position = Vector2(-15 + i * 4, roundf(-22 + 5 * v))
	_parts[5].visible = u == 1
