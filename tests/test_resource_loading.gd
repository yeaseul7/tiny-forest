extends SceneTree

var failures := 0
var checked := 0

func _initialize() -> void:
	for directory in ["res://game", "res://features", "res://config", "res://assets", "res://tests"]:
		check_directory(directory)
	print("스크립트·씬·리소스 %d개, 실패 %d개" % [checked, failures])
	quit(int(failures > 0))

func check_directory(directory: String) -> void:
	for entry in ResourceLoader.list_directory(directory):
		var path := directory.path_join(entry)
		if entry.ends_with("/"):
			check_directory(path)
		elif entry.get_extension() in ["gd", "gdshader", "tres", "tscn"]:
			checked += 1
			if load(path) == null:
				failures += 1
				push_error("리소스 로드 실패 · " + path)
