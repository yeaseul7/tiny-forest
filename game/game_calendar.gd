extends RefCounted

signal season_changed(new_season_id: String)

const DAY_SECONDS := 15 * 60
const START_HOUR := 6
const END_HOUR := 22
const HOUR_SECONDS := float(DAY_SECONDS) / (END_HOUR - START_HOUR)
const DINNER_INVITATION_START := (15 - START_HOUR) * HOUR_SECONDS
const EVENING_START := (18 - START_HOUR) * HOUR_SECONDS
const DAYS_PER_SEASON := 30
const SeasonCatalog = preload("res://config/season_catalog.gd")

var played_seconds := 0.0
var minute_of_day: float:
	get: return START_HOUR * 60 + fposmod(played_seconds, DAY_SECONDS) * 60.0 / HOUR_SECONDS
var hour: float:
	get: return minute_of_day / 60.0
var elapsed_days: int:
	get: return floori(played_seconds / DAY_SECONDS)
var day: int:
	get: return elapsed_days % DAYS_PER_SEASON + 1
var season_id: String:
	get: return SeasonCatalog.id_at(elapsed_days / DAYS_PER_SEASON)
var season: String:
	get: return SeasonCatalog.label_for(season_id)
var year: int:
	get: return elapsed_days / (DAYS_PER_SEASON * SeasonCatalog.SEASONS.size()) + 1

func date_text() -> String:
	return tr("%d년차 · %s %d일차") % [year, season, day]

func advance(delta: float) -> void:
	var before := season_id
	played_seconds += maxf(delta, 0.0)
	if season_id != before:
		season_changed.emit(season_id)

func import_legacy(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file != null and file.get_length() == 8:
		var seconds := file.get_double()
		file.close()
		if is_finite(seconds) and seconds >= 0:
			played_seconds = seconds
			return true
	push_warning(tr("이전 달력 기록을 읽을 수 없습니다."))
	return false
