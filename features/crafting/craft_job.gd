extends RefCounted

signal failed(reason: String)
signal finished(item: Resource, amount: int)

var stamina: RefCounted
var inventory: RefCounted
var recipe_id := ""
var batches := 0
var elapsed := 0.0
var duration := 0.0

func start(id: String, count: int) -> bool:
	if not recipe_id.is_empty() or not inventory.craft_error(id, count).is_empty():
		return false
	if stamina != null and not stamina.can_afford(stamina.CRAFT):
		failed.emit(tr("기력이 부족해요."))
		return false
	recipe_id = id
	batches = count
	duration = inventory.progression.recipes[id].duration_seconds
	elapsed = 0.0
	return true

func cancel() -> void:
	recipe_id = ""
	batches = 0
	elapsed = 0.0
	duration = 0.0

func advance(delta: float) -> void:
	if recipe_id.is_empty():
		return
	elapsed = minf(duration, elapsed + maxf(0.0, delta))
	if elapsed < duration:
		return
	var id := recipe_id
	var count := batches
	var recipe: Resource = inventory.progression.recipes[id]
	cancel()
	if stamina != null and not stamina.can_afford(stamina.CRAFT):
		failed.emit(tr("기력이 부족해요."))
		return
	if inventory.craft(id, count):
		if stamina != null:
			stamina.spend(stamina.CRAFT)
		finished.emit(recipe.product, count * recipe.output_count)
	else:
		failed.emit(inventory.craft_error(id, count))
