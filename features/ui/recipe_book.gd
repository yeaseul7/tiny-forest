extends TextureRect

const OPEN := preload("res://assets/ui/recipe_book_open.png")
const CLOSED := preload("res://assets/ui/recipe_book_closed.png")

func show_state(learned: bool, locked: bool) -> void:
	texture = OPEN if learned else CLOSED
	$Lock.visible = locked and not learned
