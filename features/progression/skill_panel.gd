extends VBoxContainer

signal category_changed
signal rewards_changed
var multi_row := false
var selected_id := ""
var reward_level := 0
var _inventory: RefCounted
var _skill: Resource
var _rank := 0
var _locale := ""

func _ready() -> void:
	%Tabs.chosen.connect(_choose)
	%Rewards.inspected.connect(_inspect)
	%Back.pressed.connect(close_detail)
	%Previous.pressed.connect(turn_page.bind(-1))
	%Next.pressed.connect(turn_page.bind(1))
	%RewardScroll.get_v_scroll_bar().custom_minimum_size.x = 10
	resized.connect(_fit_tabs)

func _fit_tabs() -> void:
	if _inventory != null and is_visible_in_tree():
		%Tabs.present(_inventory.progression, selected_id, size.x < 430)
		_reveal_tab.call_deferred()

func open_to(preferred: String) -> void:
	if not preferred.is_empty():
		selected_id = preferred
	reward_level = 0

func _choose(id: String) -> void:
	selected_id = id
	category_changed.emit()

func change_category(step: int) -> void:
	var tabs: HBoxContainer = %Tabs
	var current := tabs.get_node(NodePath(selected_id)).get_index()
	_choose(String(tabs.get_child(posmod(current + step, tabs.get_child_count())).name))

func refresh(inventory: RefCounted) -> void:
	var progress = inventory.progression
	if not progress.skills.has(selected_id):
		selected_id = progress.skills.keys()[0]
	var skill: Resource = progress.skills[selected_id]
	var level: int = progress.level(selected_id)
	%Tabs.present(progress, selected_id, size.x < 430)
	%Status.present(progress, skill, level)
	var reset := _inventory != inventory or skill != _skill or level != _rank or reward_level == 0
	var locale := TranslationServer.get_locale()
	if not reset and locale == _locale:
		return
	_inventory = inventory
	_skill = skill
	_rank = level
	_locale = locale
	if reset:
		reward_level = mini(level + 1, skill.level_cap)
	_show_rewards()
	_reveal_tab.call_deferred()

func _reveal_tab() -> void:
	if is_visible_in_tree():
		%TabScroll.ensure_control_visible(%Tabs.get_node(NodePath(selected_id)))

func turn_page(step: int) -> void:
	var target := clampi(reward_level + step, 1, _skill.level_cap)
	if target != reward_level:
		reward_level = target
		_show_rewards()

func _inspect(card: Control) -> void:
	%RewardScroll.hide()
	%Source.show()
	%ProductIcon.texture = card.get_node("Icon").texture
	%ProductTitle.text = card.get_node("Caption").text.replace("\n", " ")
	var book := card.name == &"forest_guide" and _rank >= 10
	%ForestGuide.visible = book
	%Route.visible = not book
	if book:
		%ForestGuide.present(_inventory)
		multi_row = true
		rewards_changed.emit()
	%Route.text = card.route
	%Route.get_parent().scroll_vertical = 0
	%Back.grab_focus()

func close_detail() -> bool:
	if not %Source.visible:
		return false
	if %ForestGuide.visible:
		%ForestGuide.hide()
		multi_row = %Rewards.get_child_count() > 9
		rewards_changed.emit()
	%Source.hide()
	%RewardScroll.show()
	return true

func _show_rewards() -> void:
	close_detail()
	%Previous.disabled = reward_level == 1
	%Next.disabled = reward_level == _skill.level_cap
	%Heading.text = tr("Lv.%d 해금 보상") % reward_level
	%Rewards.present(_inventory, _skill, reward_level)
	%Empty.visible = %Rewards.get_child_count() == 0
	%RewardScroll.scroll_vertical = 0
	var needs_rows: bool = %Rewards.get_child_count() > 9
	if multi_row != needs_rows:
		multi_row = needs_rows
		rewards_changed.emit()
