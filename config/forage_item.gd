extends "res://config/item_definition.gd"

const Calendar := preload("res://game/game_calendar.gd")

@export var world_texture: Texture2D
@export var season: String
@export var term_counts: PackedInt32Array
@export var habitat: StringName
@export var picked_texture: Texture2D

@export_range(1, 10) var required_gather_level := 1

func can_gather(progression: RefCounted) -> bool:
	return progression.level("foraging") >= required_gather_level

func count_for_term(index: int) -> int:
	if season != Calendar.SeasonCatalog.id_at(index / Calendar.TERMS_PER_SEASON):
		return 0
	return term_counts[index % Calendar.TERMS_PER_SEASON]
