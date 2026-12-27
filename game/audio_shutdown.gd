extends Node
## 시작 화면과 농장 씬에서 창 닫기와 메뉴 종료를 같은 순서로 처리한다.

var _quitting := false
var _handles_close := false

func _ready() -> void:
	var tree := get_tree()
	if tree.current_scene == get_parent() and tree.auto_accept_quit:
		tree.auto_accept_quit = false
		tree.root.close_requested.connect(request_quit)
		_handles_close = true

func _exit_tree() -> void:
	if _handles_close:
		var tree := get_tree()
		tree.root.close_requested.disconnect(request_quit)
		tree.auto_accept_quit = true
	if not _quitting:
		stop_players(get_parent())

func request_quit() -> void:
	if _quitting:
		return
	_quitting = true
	var tree := get_tree()
	tree.root.gui_disable_input = true
	tree.paused = true
	var pending := stop_players(get_parent())
	await wait_for_release(tree, pending)
	tree.quit()

static func stop_players(scene: Node) -> Array[WeakRef]:
	var pending: Array[WeakRef] = []
	# 동적으로 생성한 모닥불, 수확음과 위치 기반 타격음도 포함한다.
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer2D"]:
		for player in scene.find_children("*", kind, true, false):
			if player.has_stream_playback():
				pending.append(weakref(player.get_stream_playback()))
			player.stop()
	return pending

static func wait_for_release(tree: SceneTree, pending: Array[WeakRef]) -> void:
	# stop() 직후에는 오디오 믹서에 참조가 남는다. 장치가 멈춰도 종료를 막지 않는다.
	var deadline := Time.get_ticks_msec() + 500
	while pending.any(func(ref: WeakRef): return ref.get_ref() != null) and Time.get_ticks_msec() < deadline:
		await tree.process_frame
