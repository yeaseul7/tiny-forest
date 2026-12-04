extends VBoxContainer

func _ready() -> void:
	%Quantity.get_node("Stepper").add_theme_constant_override("separation", 4)

func present(buying: bool, is_recipe: bool, learned: bool, bulk: bool, amount: int, limit: int, total: int, reason: String) -> void:
	%Quantity.visible = not is_recipe
	%Submit.visible = not learned
	%LearnedStatus.visible = learned
	%Total.visible = not is_recipe
	%Quantity.present(amount, limit, bulk)
	%SellAll.disabled = bulk
	%Submit.disabled = limit < 1 or not reason.is_empty()
	%Submit.text = tr("모두 팔기") if bulk else (tr("구매") if buying else tr("판매"))
	%Total.text = tr("합계   %d원") % total
	%Status.text = reason
	%Status.visible = not learned
