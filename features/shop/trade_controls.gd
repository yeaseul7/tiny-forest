extends VBoxContainer

func _ready() -> void:
	%Quantity.get_node("Stepper").add_theme_constant_override("separation", 4)

func present(buying: bool, is_recipe: bool, learned: bool, selling_all: bool, amount: int, limit: int, total: int, reason: String) -> void:
	%Quantity.visible = buying and not is_recipe
	$Sale.visible = not buying
	%Submit.visible = not learned
	%LearnedStatus.visible = learned
	%Total.visible = not is_recipe
	if buying:
		%Quantity.present(amount, limit)
		%Submit.text = tr("구매")
	else:
		%SaleCount.text = tr("판매 수량  %d개") % amount
		%SellAll.text = tr("취소") if selling_all else tr("전체 판매")
		%Submit.text = tr("판매 확정") if selling_all else tr("판매")
	%Submit.disabled = limit < 1 or not reason.is_empty()
	%Total.text = tr("합계   %d원") % total
	%Status.text = reason
	%Status.visible = not learned
