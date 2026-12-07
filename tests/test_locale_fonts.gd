extends SceneTree

const FAMILIES := {
	"ko": ["Galmuri11.ttf", "Galmuri11-Bold.ttf", "Galmuri14.ttf"],
	"ja": ["PixelMplus12-Regular.ttf", "PixelMplus12-Bold.ttf", "PixelMplus12-Bold.ttf"],
	"zh_CN": ["FusionPixel12-zh_Hans.otf", "FusionPixel12-zh_Hans.otf", "FusionPixel12-zh_Hans.otf"],
	"en": ["FusionPixel12-Latin.otf", "FusionPixel12-Latin.otf", "FusionPixel12-Latin.otf"],
}

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func primary(font: Font) -> Font:
	return font.base_font if font is FontVariation else font

func characters(locale: String) -> String:
	var catalog: Translation = load("res://localization/%s.po" % ("en" if locale == "ko" else locale))
	var result := {}
	for key: String in catalog.get_message_list():
		var line := key if locale == "ko" else String(catalog.get_message(key))
		for character in line:
			if not character.strip_edges().is_empty():
				result[character] = true
	return "".join(result.keys())

func missing_glyphs(font: Font, letters: String) -> String:
	var server := TextServerManager.get_primary_interface()
	var missing := ""
	for character in letters:
		var found := false
		for rid in font.get_rids():
			if server.font_has_char(rid, character.unicode_at(0)):
				found = true
				break
		if not found:
			missing += character
	return missing

func run() -> void:
	var game := preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	var bench = game.get_node("HUD/Workbench")
	bench.open()
	bench._category_chosen("자원 가공품")
	var offer: Button = preload("res://features/shop/offer_row.tscn").instantiate()
	root.add_child(offer)
	var title: Label = game.get_node("HUD/Inventory/InventoryPanel/BagPage/EquipmentTitle")
	var button := game.get_node("HUD/SeedShop").trade_tabs.get_node("%BuyTab") as Button
	var keys: Label = game.get_node("HUD/Controls/Popup/Frame/Keys")
	var number: Label = game.get_node("HUD/PestGame/%Result/%Rank")
	for locale: String in ["ja", "zh_CN", "en", "ko"]:
		TranslationServer.set_locale(locale)
		await process_frame
		await process_frame
		offer.show_offer(null, 300, false, "")
		for frame in 3:
			await process_frame
		for id: String in ["recipe_fertilizer", "recipe_twig_bundle"]:
			var card: Button = bench.slots[id]
			var name_label: Label = card.get_node("Name")
			check(card.get_global_rect().encloses(name_label.get_global_rect()) and name_label.get_visible_line_count() == name_label.get_line_count(), "%s 제작 카드 전체 이름 · %s" % [locale, id])
		var price: Label = offer.get_node("Price/Value")
		var ink := price.get_theme_font("font").get_string_size(price.text, HORIZONTAL_ALIGNMENT_LEFT, -1, price.get_theme_font_size("font_size")).x
		check(ink <= price.size.x and offer.get_global_rect().encloses(price.get_global_rect()), "%s 세 자리 상점 가격" % locale)
		var fonts := [button.get_theme_font("font"), keys.get_theme_font("font"), title.get_theme_font("font")]
		check(fonts[0].spacing_glyph == (1 if locale == "ko" else 0), "%s 본문 자간" % locale)
		var letters := characters(locale)
		for i in fonts.size():
			var font: Font = fonts[i]
			check(primary(font).resource_path.get_file() == FAMILIES[locale][i], "%s 역할 %d의 실제 글꼴" % [locale, i])
			var missing := missing_glyphs(font, letters)
			check(missing.is_empty(), "%s 역할 %d의 미지원 문자 [%s]" % [locale, i, missing])
		check(number.get_theme_font("font").resource_path.ends_with("Silkscreen-Regular.ttf"), "등급 글꼴 유지")
		check(button.get_theme_font_size("font_size") == 12 and title.get_theme_font_size("font_size") == (15 if locale == "ko" else 12), "%s 본문·제목 격자" % locale)
	offer.free()
	game.free()
	print("네 언어의 실행 중 글꼴 전환·번역 문자 검사 · 실패 ", failures)
	quit(int(failures > 0))
