extends Sprite2D

const TURN_SECONDS := 2.4
@onready var spray: AnimatedSprite2D = $Outlet/Spray

func configure(art: Resource) -> void:
	texture = art.sprinkler_head
	spray.sprite_frames = art.sprinkler_spray

func advance_spray(delta: float, on_screen: bool) -> void:
	if visible != on_screen:
		visible = on_screen
		if on_screen:
			spray.play(&"spray")
		else:
			spray.pause()
	if on_screen:
		spray.rotation = fposmod(spray.rotation + TAU * delta / TURN_SECONDS, TAU)
