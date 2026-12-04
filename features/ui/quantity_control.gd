extends HBoxContainer

func present(value: int, limit: int, frozen := false) -> void:
	%Count.text = "%d개" % value
	%Less.disabled = frozen or value <= 1
	%More.disabled = frozen or value >= limit
	%Max.disabled = frozen or limit <= 1
