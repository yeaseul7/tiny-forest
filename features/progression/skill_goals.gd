extends ScrollContainer

const ROW := preload("res://features/progression/mission_row.tscn")

func present(progress: RefCounted, missions: Array) -> void:
	for child in %Rows.get_children():
		%Rows.remove_child(child)
		child.queue_free()
	%Empty.visible = missions.is_empty()
	for mission: Dictionary in missions:
		var row := ROW.instantiate()
		%Rows.add_child(row)
		row.present(mission, progress.progress_for(mission), progress.completed.has(mission.id))
