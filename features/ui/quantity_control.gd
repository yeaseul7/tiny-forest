extends HBoxContainer

func present(value: int, limit: int, frozen := false, unit := "개") -> void:
	%Count.text = "%d%s" % [value, tr(unit)]
	%Less.disabled = frozen or value <= 1
	%More.disabled = frozen or value >= limit
	%Max.disabled = frozen or limit <= 1
