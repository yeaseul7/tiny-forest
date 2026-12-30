extends RefCounted

signal season_changed(new_season_id: String)
signal term_changed(term_name: String)

const START_HOUR := 6
const END_HOUR := 22
enum Period { MORNING, DAY, AFTERNOON, EVENING, NIGHT }
const PERIOD_LABELS := ["아침", "낮", "오후", "저녁", "밤"]
# 각 시간대의 실제 플레이 길이를 누적한다. 저장은 종전처럼 총 플레이 초를 사용한다.
const DAYLIGHT_START := 3 * 60
const AFTERNOON_START := DAYLIGHT_START + 4 * 60
const EVENING_START := AFTERNOON_START + 150
const NIGHT_START := EVENING_START + 150
const DAY_SECONDS := NIGHT_START + 3 * 60
const PERIOD_EDGES := [0, DAYLIGHT_START, AFTERNOON_START, EVENING_START, NIGHT_START, DAY_SECONDS]
const HOUR_EDGES := [START_HOUR, 10, 15, 18, 20, END_HOUR]
const DAYS_PER_SEASON := 30
const SeasonCatalog = preload("res://config/season_catalog.gd")
const DAYS_PER_TERM := 5
const TERMS_PER_SEASON := DAYS_PER_SEASON / DAYS_PER_TERM
const TERMS := [
	"입춘", "우수", "경칩", "춘분", "청명", "곡우",
	"입하", "소만", "망종", "하지", "소서", "대서",
	"입추", "처서", "백로", "추분", "한로", "상강",
	"입동", "소설", "대설", "동지", "소한", "대한",
]

const FESTIVAL_TERMS := ["춘분", "청명", "곡우", "소만", "하지", "대서", "처서", "추분", "상강", "소설", "동지", "대한"]
const FESTIVAL_DAYS := 3

var played_seconds := 0.0
var seconds_today: float:
	get: return fposmod(played_seconds, DAY_SECONDS)
var minute_of_day: float:
	get: return hour * 60.0
var hour: float:
	get:
		# 햇빛과 그림자는 구간별로 연속해서 움직이고 시간대 경계에 정확히 도착한다.
		var i := period
		var progress := inverse_lerp(PERIOD_EDGES[i], PERIOD_EDGES[i + 1], seconds_today)
		return lerpf(HOUR_EDGES[i], HOUR_EDGES[i + 1], progress)
var period: Period:
	get:
		var today := seconds_today
		if today >= NIGHT_START: return Period.NIGHT
		if today >= EVENING_START: return Period.EVENING
		if today >= AFTERNOON_START: return Period.AFTERNOON
		if today >= DAYLIGHT_START: return Period.DAY
		return Period.MORNING
var evening_or_night: bool:
	get: return period >= Period.EVENING
var elapsed_days: int:
	get: return floori(played_seconds / DAY_SECONDS)
var day: int:
	get: return elapsed_days % DAYS_PER_SEASON + 1
var term_index: int:
	get: return (elapsed_days / DAYS_PER_TERM) % TERMS.size()
var term: String:
	get: return tr(TERMS[term_index])
var season_id: String:
	get: return SeasonCatalog.id_at(elapsed_days / DAYS_PER_SEASON)
var season: String:
	get: return SeasonCatalog.label_for(season_id)
var year: int:
	get: return elapsed_days / (DAYS_PER_SEASON * SeasonCatalog.SEASONS.size()) + 1

func date_text() -> String:
	return tr("%d년차 · %s %d일차") % [year, season, day]

static func term_start(index: int) -> int:
	return (index % TERMS_PER_SEASON) * DAYS_PER_TERM + 1

# 이번 행사 마지막 날까지는 해당 기간을, 이후에는 다음 행사 기간을 반환한다.
func festival_window() -> Dictionary:
	for offset in TERMS.size():
		var index := (term_index + offset) % TERMS.size()
		if TERMS[index] not in FESTIVAL_TERMS:
			continue
		var start := term_start(index)
		var end := start + FESTIVAL_DAYS - 1
		if offset == 0 and day > end:
			continue
		return {"season_id": SeasonCatalog.id_at(index / TERMS_PER_SEASON), "start": start, "end": end}
	return {}

func advance(delta: float) -> void:
	var before := season_id
	var previous_term := term_index
	played_seconds += maxf(delta, 0.0)
	if season_id != before:
		season_changed.emit(season_id)
	if term_index != previous_term:
		term_changed.emit(TERMS[term_index])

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
