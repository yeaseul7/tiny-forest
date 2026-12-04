extends SceneTree

const LOCALES := ["en", "zh_CN", "ja"]
const Calendar := preload("res://game/game_calendar.gd")
var failures := 0
var messages: Dictionary[String, bool] = {}
var literal := RegEx.new()
var hangul := RegEx.new()
var format_token := RegEx.new()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func collect(directory: String) -> void:
	for name in DirAccess.get_files_at(directory):
		if name.get_extension() not in ["gd", "tres", "tscn"]:
			continue
		var source := FileAccess.get_file_as_string(directory.path_join(name))
		for hit in literal.search_all(source):
			var key := hit.get_string(1).c_unescape()
			if hangul.search(key):
				messages[key] = true
	for name in DirAccess.get_directories_at(directory):
		collect(directory.path_join(name))

func placeholders(line: String) -> PackedStringArray:
	var result := PackedStringArray()
	for hit in format_token.search_all(line):
		result.append(hit.get_string())
	return result

func _initialize() -> void:
	literal.compile('"((?:\\\\.|[^"\\\\])*)"|#[^\\n]*')
	hangul.compile("[가-힣]")
	format_token.compile("%(?:\\.\\d+)?[sdf%]")
	for directory in ["res://features", "res://game", "res://config"]:
		collect(directory)
	for locale: String in LOCALES:
		var catalog: Translation = load("res://localization/%s.po" % locale)
		check(catalog != null and catalog.locale == locale, "%s 카탈로그 로드" % locale)
		if catalog == null:
			continue
		for key in messages:
			var value := String(catalog.get_message(key))
			check(not value.is_empty() and placeholders(value) == placeholders(key), "%s 누락 또는 서식 불일치 · %s" % [locale, key])
	for locale in ["ko", "en", "zh_CN", "ja"]:
		check(locale in TranslationServer.get_loaded_locales(), "%s 지원 언어 등록" % locale)
	var calendar := Calendar.new()
	for pair in [["ko", "1년차 · 봄 1일차"], ["en", "Year 1 · Spring, Day 1"], ["zh_CN", "第1年 · 春第1天"], ["ja", "1年目 · 春1日"]]:
		TranslationServer.set_locale(pair[0])
		check(calendar.date_text() == pair[1], "%s 날짜와 계절 표시" % pair[0])
	print("다국어 원문 %d개, 실패 %d개" % [messages.size(), failures])
	quit(1 if failures else 0)
