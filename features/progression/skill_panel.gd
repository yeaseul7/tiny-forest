extends VBoxContainer

signal category_changed
var selected_id := ""
var request_reward_amounts: Callable
var received_goals: Callable
var goal_captions: Callable
var _tree_skill: Resource
var _tree_level := 0
var _tree_locale := ""

func _ready() -> void:
	%Tabs.chosen.connect(_choose)
	resized.connect(_fit_columns)
	_fit_columns()
	for scroll: ScrollContainer in [%TreeScroll, %Goals]:
		scroll.get_v_scroll_bar().custom_minimum_size.x = 10

func _fit_columns() -> void:
	var compact := size.x < 420
	$Body/Left.size_flags_stretch_ratio = 1.0 if compact else 1.45
	$Body/Right.add_theme_constant_override("separation", 2 if compact else 8)

func open_to(preferred: String) -> void:
	if not preferred.is_empty():
		selected_id = preferred
	_reveal_current.call_deferred()

func _choose(id: String) -> void:
	if selected_id != id:
		selected_id = id
		%TreeScroll.scroll_vertical = 0
		%Goals.scroll_vertical = 0
		_reveal_current.call_deferred()
	category_changed.emit()

func refresh(inventory: RefCounted) -> void:
	var progress = inventory.progression
	if not progress.skills.has(selected_id):
		selected_id = progress.skills.keys()[0]
	var skill: Resource = progress.skills[selected_id]
	var level: int = progress.level(selected_id)
	var requests: Dictionary = received_goals.call(inventory) if received_goals.is_valid() else {}
	var captions: Dictionary = goal_captions.call(inventory) if goal_captions.is_valid() else {}
	var groups: Dictionary = progress.goal_timeline(selected_id, requests, captions)
	var current: Array = groups.get(level, [])
	var done := current.filter(func(entry: Dictionary): return entry.complete).size()
	%Tabs.present(progress, selected_id)
	var missions: Array = progress.active_missions(selected_id)
	var npc_requests := not missions.is_empty() and missions.all(func(mission: Dictionary): return mission.get("on_request", false))
	$Body/Right/Heading.visible = not npc_requests
	%Status.present(skill, level, done, missions.size(), npc_requests)
	var rewards: Dictionary = request_reward_amounts.call() if request_reward_amounts.is_valid() else {}
	%Goals.present(inventory, groups, rewards)
	var locale := TranslationServer.get_locale()
	if skill != _tree_skill or level != _tree_level or locale != _tree_locale:
		var advanced := skill == _tree_skill and level > _tree_level
		_tree_skill = skill
		_tree_level = level
		_tree_locale = locale
		%Tree.present(inventory, skill, level)
		if advanced:
			_reveal_current.call_deferred()

func _reveal_current() -> void:
	if is_visible_in_tree() and _tree_level > 0:
		var rank := %Tree.get_child(_tree_level - 1).get_node("Rank") as Label
		%TreeScroll.ensure_control_visible(rank)
		%TabScroll.ensure_control_visible(%Tabs.get_node(NodePath(selected_id)))
		%Goals.reveal_latest()
