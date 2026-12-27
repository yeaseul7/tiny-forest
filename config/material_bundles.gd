extends RefCounted

const Item := preload("res://config/item_definition.gd")
const LEVEL := 8
# 저장된 묶음의 가치를 유지하기 위해 해제에도 같은 고정 수량을 사용한다.
const UNITS := 10
const PACK := preload("res://assets/ui/pack_materials.png")
const UNPACK := preload("res://assets/ui/unpack_materials.png")
const MATERIALS := {
	"chestnut": ["알밤 묶음", preload("res://assets/items/life/chestnut_bundle.png")],
	"ginkgo": ["은행 묶음", preload("res://assets/items/life/ginkgo_bundle.png")],
	"walnut": ["호두 묶음", preload("res://assets/items/life/walnut_bundle.png")],
	"pine_cone": ["솔방울 묶음", preload("res://assets/items/life/pine_cone_bundle.png")],
	"pine_nut": ["잣 묶음", preload("res://assets/items/life/pine_nut_bundle.png")],
	"fallen_leaf": ["낙엽 묶음", preload("res://assets/items/life/fallen_leaf_bundle.png")],
}

static func is_bundle(id: String) -> bool:
	return id.ends_with("_bundle") and MATERIALS.has(id.trim_suffix("_bundle"))

static func register(catalog: Dictionary) -> void:
	for id: String in MATERIALS:
		var item := Item.new()
		item.id = id + "_bundle"
		item.kind = Item.Kind.MATERIAL
		item.display_name = MATERIALS[id][0]
		item.icon = MATERIALS[id][1]
		item.description = "가방에서 풀면 원래 재료 10개를 돌려받아요."
		catalog[item.id] = item
