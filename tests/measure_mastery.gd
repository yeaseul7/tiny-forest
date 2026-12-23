extends SceneTree
## Godot의 실제 이동 속도, 충돌, 작업, 성장 및 재생성 시계를 쓰는 반복 가능한 자동 플레이.
## -- farming|logging|foraging hands|hoe|axe|mattock|felling_axe|master_axe [fertilizer|bone_meal] [--patrol]

var game
var player
var grid
var inv
var work
var skill: String
var tool: String
var feed: String
var target := Vector2i(-1,-1)
var route: Array[Vector2] = []
var action := ""
var travel := 0.0
var waiting := 0.0
var working := 0.0
var blocked: Array[Vector2i] = []
var patrol := false
var waypoint := 0
var exploring := false
var search_time := 0.0
var start_ms := 0
var samples: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["farming", "logging", "foraging"]:
		push_error("측정할 숙련도와 도구를 지정하세요.")
		quit(1)
		return
	skill = args[0]
	tool = args[1]
	if skill == "logging" and tool not in ["axe", "felling_axe", "master_axe"]:
		push_error("벌목 시간 측정에는 도끼가 필요합니다.")
		quit(1)
		return
	patrol = skill != "farming" and "--patrol" in args
	feed = args[2] if args.size() > 2 and args[2] != "--patrol" else ""
	game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	grid = game.grid
	inv = game.inventory
	player = game.get_node("Farm/Player")
	work = player.get_node("Tilling")
	game.grid.events.draw = func(): return 100
	if skill == "farming":
		inv.add_item("spinach_seed", 40 - inv.quantity("spinach_seed"))
	if tool != "hands":
		inv.add_item(tool)
		inv.assign_slot(1, tool)
	if not feed.is_empty():
		inv.add_item(feed, 30)
	await process_frame
	start_ms = Time.get_ticks_msec()
	var activity: String = {"farming": "harvest", "logging": "chop", "foraging": "gather"}[skill]
	while inv.progression.history.count(activity) < 3:
		await physics_frame
		var dt: float = 1.0 / Engine.physics_ticks_per_second
		if working + travel + waiting > 1800:
			push_error("측정 시간 초과")
			quit(1)
			return
		if work.is_working():
			working += dt
			continue
		if not route.is_empty():
			var next := route[0]
			var delta: Vector2 = next - player.position
			var step: float = player.tiles_per_second * grid.tile_size * dt
			var before: Vector2 = player.position
			player.position = grid.walk_to(before, before.move_toward(next, step))
			travel += dt
			if exploring:
				search_time += dt
			if player.position.distance_to(next) < 0.1:
				route.pop_front()
				if exploring and not visible_targets().is_empty():
					route.clear()
					exploring = false
			elif before.is_equal_approx(player.position):
				blocked.append(target)
				route.clear()
				action = ""
			continue
		if not action.is_empty():
			var id: String = {"plant":"spinach_seed","water":"watering_can","fertilize":feed,"harvest":tool,"till":tool,"chop":tool,"gather":""}[action]
			if id == "hands":
				id = ""
			if id.is_empty():
				inv.select_slot(0)
			else:
				if inv.quick_index(id) < 0:
					inv.assign_slot(2, id)
				inv.select_slot(inv.quick_index(id))
			work.select_cell(target)
			if work.try_start() and work.active_action == action:
				samples[action] = int(samples.get(action,0)) + 1
				blocked.clear()
			else:
				work.cancel()
				blocked.append(target)
			action = ""
			continue
		if not plan():
			if patrol and plan_patrol():
				continue
			waiting += dt
			if int(waiting * 60) % 60 == 0:
				blocked.clear()
	var wall := (Time.get_ticks_msec()-start_ms)/1000.0
	print("숙련도 측정 ", [skill,tool,feed,inv.progression.history.count(activity),wall,working,travel,waiting,search_time,samples])
	var chime: AudioStreamPlayer = game.get_node("HUD/LevelChime")
	if chime.playing:
		await chime.finished
	game.queue_free()
	await process_frame
	quit()

func plan() -> bool:
	var choices: Array = []
	if skill == "foraging":
		choices = grid.forage.keys()
	elif skill == "logging":
		choices = grid.tree_feet.keys()
	else:
		for y in range(grid.bed_rect.position.y,grid.bed_rect.end.y):
			for x in range(grid.bed_rect.position.x,grid.bed_rect.end.x):
				var cell := Vector2i(x,y)
				if not farm_action(cell).is_empty():
					choices.append(cell)
	if patrol:
		choices = visible_targets()
	choices.sort_custom(func(a,b): return player.position.distance_squared_to(point(a)) < player.position.distance_squared_to(point(b)))
	for cell: Vector2i in choices:
		if cell in blocked:
			continue
		target = cell
		if path_to_target(point(target)):
			exploring = false
			action = "gather" if skill == "foraging" else ("chop" if skill == "logging" else farm_action(target))
			return true
		blocked.append(cell)
	return false

func farm_action(cell: Vector2i) -> String:
	if grid.can_harvest(cell): return "harvest"
	if grid.can_till(cell): return "till"
	if grid.can_plant(cell): return "plant"
	if not feed.is_empty() and grid.can_fertilize(cell): return "fertilize"
	if grid.can_water(cell): return "water"
	return ""

func point(cell: Vector2i) -> Vector2:
	return grid.tree_feet[cell] if skill == "logging" else grid.cell_center(cell)

func visible_targets() -> Array:
	var targets: Array = grid.forage.keys() if skill == "foraging" else grid.tree_feet.keys()
	var farm: Node2D = game.get_node("Farm")
	var rect: Rect2 = farm.get_global_transform_with_canvas().affine_inverse() * root.get_visible_rect()
	return targets.filter(func(cell): return rect.has_point(point(cell)) and cell not in blocked)

func plan_patrol() -> bool:
	# 보이는 자원이 없으면 월드를 지그재그로 돌며, 이동 중 시야에 들어온 자원을 먼저 찾는다.
	var row := (waypoint / 5) % 8
	var col := waypoint % 5 if row % 2 == 0 else 4 - waypoint % 5
	var destination: Vector2 = Vector2((col+0.5)/5, (row+0.5)/8) * Vector2(grid.size) * grid.tile_size
	if player.position.distance_to(destination) < grid.tile_size or not path_to_target(destination):
		waypoint = (waypoint+1)%40
		blocked.clear()
		return false
	exploring = true
	return true

func path_to_target(dest: Vector2) -> bool:
	var origin: Vector2 = player.position
	var stride: float = grid.tile_size * 0.5
	# 반 칸 단위 A* 경로에서 같은 충돌 판정으로 울타리 입구와 나무 사이를 통과한다.
	var first := Vector2i.ZERO
	var frontier: Array[Vector2i] = [first]
	var parents := {first:first}
	var costs := {first:0.0}
	var scores := {first:origin.distance_to(dest)}
	while not frontier.is_empty():
		var at := frontier[0]
		for n in frontier:
			if scores[n] < scores[at]: at = n
		frontier.erase(at)
		var foot := origin + Vector2(at)*stride
		var gap := foot.distance_to(dest)
		if gap <= grid.tile_size*0.85 and gap >= grid.tile_size*0.25 and not grid.crosses_fence(foot,dest):
			while at != first:
				route.push_front(origin + Vector2(at)*stride)
				at = parents[at]
			return true
		for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i(-1,-1),Vector2i(-1,1),Vector2i(1,-1),Vector2i.ONE]:
			var n: Vector2i = at + d
			var pos := origin + Vector2(n)*stride
			var cost: float = costs[at] + foot.distance_to(pos)
			if cost >= costs.get(n,INF) or cost > origin.distance_to(dest)+grid.tile_size*10: continue
			if not grid.walk_to(foot,pos).is_equal_approx(pos): continue
			parents[n]=at
			costs[n]=cost
			scores[n]=cost+pos.distance_to(dest)
			if not n in frontier: frontier.append(n)
	return false
