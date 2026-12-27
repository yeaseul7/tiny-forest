extends SceneTree

# 승급 목표표와 실제 날씨를 같은 일과로 대조한다. 이동·재료 조달은 포함하지 않는다.
const Progress := preload("res://features/progression/progression.gd")
const Energy := preload("res://features/player/stamina.gd")
const Calendar := preload("res://game/game_calendar.gd")
const Forecast := preload("res://config/weather/forecast.tres")
const Orchard := preload("res://features/progression/orchard.gd")
const HOE := preload("res://config/default_hoe.tres")
const MATTOCK := preload("res://config/mattock.tres")
const SEED := preload("res://config/planting_tool.tres")
const WATER := preload("res://config/watering_can_tool.tres")
const FEED := preload("res://config/fertilizer_tool.tres")
const CROPS := [preload("res://config/crops/spinach.tres"), preload("res://config/crops/lettuce.tres"),
	preload("res://config/crops/scallion.tres"), preload("res://config/crops/minari.tres")]
const Night := preload("res://features/progression/night_forage.gd")
const Home := preload("res://features/cabin/home_build.gd")
const YEAR := 4 * Calendar.DAYS_PER_SEASON
var failed := false
var progress: Progress
var energy := Energy.new()
var spent := 0.0
var seconds := 0.0
var pauses := 0

func check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		push_error(reason)

func work(action: String, count: int, tool: Resource, item := "", detail := "", duration := -1.0) -> void:
	if count <= 0:
		return
	var cost := energy.work_cost(action, tool, 1)
	var length: float = duration if duration >= 0 else tool.duration_for(action)
	if cost > Energy.MAXIMUM:
		check(false, action)
		return
	for n in count:
		while energy.current < cost:
			energy.rest(1.0, Energy.Rest.GROUND)
			pauses += 1
		energy.spend(cost)
	spent += count * cost
	seconds += count * length
	progress.record_action(action, item, detail, count)

func simulate(label: String, weather: bool, sprinkler: bool, scale: float) -> Dictionary:
	progress = Progress.new()
	var clock := Calendar.new()
	var tilled := 0
	var farm := []
	var gather := []
	var peak := 0
	var peak_day := 0
	var serial_peak := 0
	var total := 0.0
	var rest := 0
	var wet := 0
	var year_levels := []
	var proceeds := 0
	var house_day := 0
	var seeds := [preload("res://config/items/spinach_seed.tres"), preload("res://config/items/lettuce_seed.tres"),
		preload("res://config/items/scallion_seed.tres"), preload("res://config/items/minari_seed.tres")]
	for day in range(1, YEAR * 2 + 1):
		var f: int = progress.level("farming") - 1
		var g: int = progress.level("foraging") - 1
		var i := mini(f, 8)
		var j := mini(g, 8)
		energy.restore()
		energy.weather = Forecast.weather_on(day - 1, clock.season_id) if weather else Forecast.by_id(&"clear")
		spent = 0
		seconds = 0
		pauses = 0
		var crop: Resource = CROPS[mini(i, 3)]
		var tool := HOE if i == 0 else MATTOCK
		var plots := floori([12, 12, 16, 24, 28, 30, 32, 34, 36][i] * scale)
		var area := 6 if i == 0 else plots
		work("expand", area - maxi(9, tilled), tool)
		work("till", area - tilled, tool)
		tilled = area
		work("plant", plots, SEED, crop.id)
		work("fertilize", floori([0, 0, 0, 0, 8, 15, 31, 34, 30][i] * scale), FEED)
		for cycle in crop.harvests_per_plant:
			if not energy.weather.waters_farmland and (i < 3 or not sprinkler):
				work("water", plots, WATER, crop.id, "planted")
			work("harvest", plots, tool, crop.id, crop.id, tool.harvest_seconds(crop.harvest_seconds))
		# 맑음 기준에서만 기존 목표표의 가상 발효 실적을 재현한다.
		if i == 7 and not weather:
			progress.record_action("ferment")
		var mushrooms := floori(maxi(0, j - 1) * scale)
		work("gather", floori([28, 28, 30, 32, 34, 36, 40, 42, 44][j] * scale) - 2 * mushrooms, null, "twig", "", 1)
		work("gather", mushrooms, null, "oyster", "", 1)
		if progress.level("farming") > f + 1:
			farm.append(day)
		if progress.level("foraging") > g + 1:
			gather.append(day)
		proceeds += crop.produce_sell_price * plots * crop.harvests_per_plant
		proceeds -= seeds[mini(i, 3)].buy_price * (plots - (6 if day == 1 else 0))
		if house_day == 0 and proceeds >= Home.COST:
			house_day = day
		if day <= YEAR:
			var budget := ceili(seconds) + pauses
			# 같은 칸을 다시 쓸 때와 재수확할 때 일괄 대기하는 보수적인 일정.
			var batches := ceili(float(plots) / area)
			var growth := ceili(batches * (crop.growth_seconds + (crop.harvests_per_plant - 1) * crop.regrowth_seconds))
			serial_peak = maxi(serial_peak, budget + growth)
			if budget > peak:
				peak = budget
				peak_day = day
			total += spent
			rest += pauses
			wet += int(energy.weather.waters_farmland)
			if day == YEAR:
				year_levels = [progress.level("farming"), progress.level("foraging")]
			if label == "예보" and (day in [1, 2, 5, 20, 120] or day in farm):
				print(day, " ", energy.weather.id, " 기력/작업초/휴식초 ", [snappedf(spent,0.01), seconds, pauses])
		if day >= YEAR and farm.size() == 9 and gather.size() == 9:
			break
		clock.advance(Calendar.DAY_SECONDS)
	print(label, " 주택 금액 도달 ", house_day, " 농사 ", farm, " 채집 ", gather, " 연말 ", year_levels,
		" 자동강수일/평균기력/평균휴식초/최장일/초/성장포함최장초 ", [wet, total/YEAR, float(rest)/YEAR, peak_day, peak, serial_peak])
	check(serial_peak <= Calendar.DAY_SECONDS, label + " 이동 전 일과만으로 하루 초과")
	check(farm.size() == 9 and gather.size() == 9, label)
	return {"farm": farm, "gather": gather, "rest": rest}

func first_fruit(id: String, start: int) -> int:
	var site := {"id": id, "planted": start - 1, "last": -1}
	var clock := Calendar.new()
	for day in range(start, start + YEAR + 10):
		clock.played_seconds = (day - 1) * Calendar.DAY_SECONDS
		if Orchard.stage(site, day - 1, clock.season_id) == "ripe":
			return day
	return -1

# 해금 당일 남은 시간은 보장하지 않는다. 해당 날짜의 계절과 야간 조건만 검사한다.
func check_windows(model: Dictionary) -> void:
	var clock := Calendar.new()
	var summer_nights := 0
	var clear_nights := 0
	for day in range(model.gather[5], YEAR + 1):
		clock.played_seconds = (day - 1) * Calendar.DAY_SECONDS + Calendar.NIGHT_START
		var forecast: Resource = Forecast.weather_on(day - 1, clock.season_id)
		summer_nights += int(Night.active("firefly", clock, forecast))
		clear_nights += int(Night.active("night_dew", clock, forecast))
	print("첫해 반딧불이/밤이슬 가능 일수 ", [summer_nights, clear_nights])
	check(summer_nights == maxi(0, 2 * Calendar.DAYS_PER_SEASON - model.gather[5] + 1), "여름 밤")
	for id in ["kidney_bean", "watermelon", "korean_melon", "grape", "winter_pea",
			"garlic", "onion", "napa_cabbage", "winter_spinach", "seolhyang_strawberry",
			"honey_strawberry", "truss_tomato", "chestnut_sweet_potato", "green_skirt_lettuce", "sweet_winter_spinach"]:
		var crop: Resource = load("res://config/crops/%s.tres" % id)
		var unlock: int = model.farm[crop.planting_level - 2]
		var first := unlock
		while first < unlock + YEAR:
			clock.played_seconds = (first - 1) * Calendar.DAY_SECONDS
			if crop.seasons.has(clock.season_id):
				break
			first += 1
		check(first < unlock + YEAR, id)
		print(id, " 노지 ", unlock, " → ", first)

func _initialize() -> void:
	var target := simulate("맑음", false, true, 1.0)
	var normal := simulate("예보", true, true, 1.0)
	var manual := simulate("손급수", true, false, 1.0)
	var slow := simulate("75%", true, true, 0.75)
	check(target.farm == [4, 10, 19, 29, 42, 56, 74, 94, 119], "농사 기준일")
	check(target.gather == [4, 10, 18, 27, 39, 54, 72, 92, 117], "채집 기준일")
	check(normal.gather == target.gather and normal.farm == [4, 10, 20, 30, 43, 57, 75, 95, 120], "기본 예보 승급일")
	check(first_fruit(Orchard.PEACH, normal.farm[4]) == 48, "첫해 복숭아")
	check(first_fruit(Orchard.PEACH, slow.farm[4]) == 151, "여름 말 식재 이월")
	check(manual.rest > normal.rest and manual.farm[-1] < normal.farm[-1], "급수 비용과 승급")
	check(slow.farm[-1] > YEAR and slow.gather[-1] > YEAR, "활동량 민감도")
	for model: Dictionary in [normal, slow]:
		check_windows(model)
		for id: String in Orchard.TREES:
			if Orchard.cultivated(id):
				var first := first_fruit(id, model.farm[4])
				print(id, " ", model.farm[4], " → ", first)
				check(first >= model.farm[4] + Orchard.TREES[id].grow, id)
	quit(int(failed))
