extends HBoxContainer

const REWARD := preload("res://features/progression/skill_reward.tscn")
const TRUNK_WIDTH := 6
const BRANCH_WIDTH := 4
const DROP_HEIGHT := 7

var level := 1
var current := 1
var last := false

func _ready() -> void:
	sort_children.connect(queue_redraw)
	%Rewards.sort_children.connect(queue_redraw)

func present(inventory: RefCounted, skill: Resource, number: int, current_level: int, items: Array[String], is_last: bool, unlocked: ShaderMaterial) -> void:
	level = number
	current = current_level
	last = is_last
	var rank: Label = $Rank
	custom_minimum_size.y = rank.custom_minimum_size.y if last else 44
	rank.text = "Lv.%d" % level
	$Rank/Lock.visible = level > current
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if level > current else HORIZONTAL_ALIGNMENT_CENTER
	rank.accessibility_name = "%s %s" % [tr(skill.title), rank.text]
	var outline := &"inactive_outline"
	if level == current:
		outline = &"current_outline"
		rank.accessibility_name += tr(" · 현재 레벨")
	elif level < current:
		outline = &"reached_outline"
	rank.add_theme_stylebox_override("normal", get_theme_stylebox(outline, &"MasteryTree"))
	for child in %Rewards.get_children():
		%Rewards.remove_child(child)
		child.queue_free()
	for id in items:
		var leaf := REWARD.instantiate()
		%Rewards.add_child(leaf)
		leaf.present(inventory, skill, level, id, current, unlocked)
	queue_redraw()

func _draw() -> void:
	var plaque: Rect2 = $Rank.get_rect()
	var center := plaque.get_center().floor()
	var reached := get_theme_color(&"reached_link", &"MasteryTree")
	var locked := get_theme_color(&"locked_link", &"MasteryTree")
	var trunk_x := center.x - TRUNK_WIDTH * 0.5
	if level > 1:
		_draw_links([Rect2(trunk_x, 0, TRUNK_WIDTH, center.y)], reached if level <= current else locked)
	if not last:
		_draw_links([Rect2(trunk_x, center.y, TRUNK_WIDTH, size.y - center.y)], reached if level < current else locked)
	if %Rewards.get_child_count() > 0:
		_draw_branches(plaque, reached if level <= current else locked)
	draw_style_box(get_theme_stylebox(&"wood_face", &"MasteryTree"), plaque)

func _draw_branches(plaque: Rect2, color: Color) -> void:
	var fork := plaque.end.x + 6
	var rail_y := floorf(plaque.get_center().y) - BRANCH_WIDTH * 0.5
	var right := fork
	var links: Array[Rect2] = [Rect2(plaque.end.x - 1, rail_y, fork - plaque.end.x + BRANCH_WIDTH + 1, BRANCH_WIDTH)]
	for leaf: Control in %Rewards.get_children():
		var at: Vector2 = ($Margin.position + %Rewards.position + leaf.position).floor()
		var x := floorf(at.x + leaf.size.x * 0.5) - BRANCH_WIDTH * 0.5
		var y := at.y - DROP_HEIGHT
		if y != rail_y:
			links.append(Rect2(fork, minf(y, rail_y), BRANCH_WIDTH, absf(y - rail_y) + BRANCH_WIDTH))
			rail_y = y
			right = fork
		links.append(Rect2(right, y, x - right + BRANCH_WIDTH, BRANCH_WIDTH))
		links.append(Rect2(x, y, BRANCH_WIDTH, DROP_HEIGHT))
		right = x
	_draw_links(links, color)

func _draw_links(links: Array[Rect2], color: Color) -> void:
	# 접합부까지 한 색으로 이어지도록 그림자를 먼저 깔고 윗면을 겹친다.
	for rect in links:
		draw_rect(rect, color.darkened(0.23))
	for rect in links:
		draw_rect(rect.grow_individual(0, 0, -1, -1), color)
