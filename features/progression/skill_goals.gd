extends ScrollContainer

const ROW := preload("res://features/progression/mission_row.tscn")
const LEVEL := preload("res://features/progression/mission_level.tscn")

func present(inventory: RefCounted, groups: Dictionary, rewards: Dictionary) -> void:
	for child in %Rows.get_children():
		%Rows.remove_child(child)
		child.queue_free()
	%Empty.visible = groups.is_empty()
	for number: int in groups:
		var section := LEVEL.instantiate()
		section.name = "Level%d" % number
		%Rows.add_child(section)
		section.get_node("Content/Rank").text = "Lv.%d" % number
		section.get_node("Rail/Line").color = get_theme_color(&"locked_link", &"MasteryTree")
		section.get_node("Rail/Line").offset_top = 8 if section.get_index() == 0 else 0
		section.get_node("Rail/Pin").color = get_theme_color(&"reached_link", &"MasteryTree")
		for entry: Dictionary in groups[number]:
			var row := ROW.instantiate()
			section.get_node("Content/Missions").add_child(row)
			row.present(entry, entry.value, entry.complete)
			row.show_reward(_reward_text(inventory, entry.get("reward_steps", []), rewards))

func _reward_text(inventory: RefCounted, steps: Array, rewards: Dictionary) -> String:
	var lines := PackedStringArray()
	for step: Dictionary in steps:
		var paid: int = inventory.paid_request_amount(step.id)
		if paid > 0:
			lines.append(tr(step.label) % paid)
		elif rewards.has(step.id):
			lines.append(tr(step.label) % inventory.remaining_request_amount(step.id, rewards[step.id]))
	return "\n".join(lines)

func reveal_latest() -> void:
	if %Rows.get_child_count() > 0:
		ensure_control_visible(%Rows.get_child(-1).get_node("Content/Rank"))
