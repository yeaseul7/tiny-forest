extends RefCounted

const SEASONS := [
	{"id": "spring", "label": "봄"},
	{"id": "summer", "label": "여름"},
	{"id": "autumn", "label": "가을"},
	{"id": "winter", "label": "겨울"},
]

static func id_at(index: int) -> String:
	return SEASONS[posmod(index, SEASONS.size())].id

static func label_for(id: String) -> String:
	for season: Dictionary in SEASONS:
		if season.id == id:
			return TranslationServer.translate(season.label)
	return id

static func labels_for(ids: PackedStringArray) -> PackedStringArray:
	var labels := PackedStringArray()
	for id in ids:
		var label := label_for(id)
		if not label.is_empty() and label != id:
			labels.append(label)
	return labels

static func planting_label(ids: PackedStringArray) -> String:
	var labels := labels_for(ids)
	return TranslationServer.translate("사계절") if SEASONS.all(func(entry): return ids.has(entry.id)) else " · ".join(labels)
