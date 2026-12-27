extends VBoxContainer

const Care := preload("res://features/progression/forest_care.gd")
const Night := preload("res://features/progression/night_forage.gd")
const Forest := preload("res://features/progression/forest_forage.gd")
const HABITATS := {
	"봄 · 산벚나무 덤불": ["wild_cherry"],
	"여름 · 산열매 덤불": ["wild_raspberry", "black_raspberry"],
	"여름 · 뽕나무": ["mulberry"],
	"가을 · 머루 덤불": ["wild_grape"],
	"겨울 · 찔레 덤불": ["rosehip"],
	"밤 · 숲속": ["glow_mushroom"],
	"저녁부터 · 풀숲": ["evening_primrose"],
	"맑은 밤 · 풀숲": ["night_dew"],
	"여름밤 풀숲": ["firefly"],
	"저녁부터 밀랍초를 켠 정원등 근처": ["night_moth"],
	"가을 · 나무 아래": ["acorn", "chestnut", "ginkgo", "walnut", "pine_cone", "fallen_leaf"],
	"제작대 · 솔방울 분리": ["pine_nut"],
	"사계절 · 숲속 흙 · 뿌리삽": Forest.ROOTS,
	"사계절 · 숲속 · 이틀 주기": Forest.FUNGI,
	"습한 나무 그늘 · 봄~가을": ["shiitake"],
	"봄~가을 낮 · 밀원 정원": ["butterfly"],
	"여름 낮 · 생태 연못": ["dragonfly"],
}

func present(inv: RefCounted) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for hint in HABITATS:
		for id in HABITATS[hint]:
			var action := "craft" if id == "pine_nut" else "gather"
			var title: String
			var icon := TextureRect.new()
			if id in Night.INSECTS or id in Care.VISITORS:
				action = "observe"
				title = tr(Night.INSECTS.get(id, Care.VISITORS.get(id)))
				icon.texture = Care.ICONS.get(id, Night.JAR if id == "firefly" else Night.MOTH)
			else:
				title = tr(inv.catalog[id].display_name)
				icon.texture = inv.catalog[id].icon
			if inv.progression.history.count(action, id) == 0:
				icon.self_modulate = Color("503a2c") * Color(0.3, 0.3, 0.3)
				title = "???"
			var row := HBoxContainer.new()
			row.name = id
			add_child(row)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(24, 24)
			row.add_child(icon)
			var label := Label.new()
			label.text = title + "   ·   " + tr(hint)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(label)
