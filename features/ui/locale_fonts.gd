extends RefCounted

const THEME := preload("res://assets/ui/farm_theme.tres")
const EMPHASIS := preload("res://assets/fonts/locale_emphasis.tres")
const KOREAN := preload("res://assets/fonts/Galmuri11.ttf")
const FAMILIES := {
	"ko": [KOREAN, preload("res://assets/fonts/Galmuri11-Bold.ttf")],
	"ja": [preload("res://assets/fonts/PixelMplus12-Regular.ttf"), preload("res://assets/fonts/PixelMplus12-Bold.ttf")],
	"zh": [preload("res://assets/fonts/FusionPixel12-zh_Hans.otf")],
	"en": [preload("res://assets/fonts/FusionPixel12-Latin.otf")],
}
static var _language := ""

static func apply(locale: String) -> void:
	var language := TranslationServer.standardize_locale(locale).get_slice("_", 0)
	if not FAMILIES.has(language):
		language = "ko"
	if language == _language:
		return
	_language = language
	var family: Array = FAMILIES[language]
	var body := FontVariation.new()
	body.base_font = family.front()
	body.spacing_glyph = 1 if language == "ko" else 0
	# 가로줄과 빼기 기호까지 같은 픽셀 밀도로 표시한다.
	if language != "ko":
		body.fallbacks = [KOREAN]
	THEME.set_default_font(body)
	EMPHASIS.set_base_font(family.back())
	var heading: Font = preload("res://assets/fonts/Galmuri14.ttf") if language == "ko" else EMPHASIS
	for role: StringName in [&"PageTitle", &"WoodHeading", &"SkillTip"]:
		THEME.set_font(&"font", role, heading)
		THEME.set_font_size(&"font_size", role, 15 if language == "ko" else 12)
