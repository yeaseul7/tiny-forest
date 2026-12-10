extends Node2D

## 주민 평소 동작 테스트에서 농부 대신 쓰는 최소 노드.
var interaction_blocked := false
var grid: RefCounted = null

func _ready() -> void:
	add_to_group(&"farmer")
