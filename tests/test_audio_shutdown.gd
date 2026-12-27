extends SceneTree

const Title := preload("res://game/title.tscn")
var failures := 0

func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func add_sounds(parent: Node, folder: String) -> void:
	for entry in ResourceLoader.list_directory(folder):
		var path := folder.path_join(entry)
		if entry.ends_with("/"):
			add_sounds(parent, path)
		elif entry.get_extension() in ["mp3", "wav", "ogg", "tres"]:
			var sound := AudioStreamPlayer.new()
			sound.stream = load(path)
			parent.add_child(sound)

func run() -> void:
	var title := Title.instantiate()
	change_scene_to_node(title)
	await scene_changed
	check(not auto_accept_quit, "창 닫기에서 오디오 정리 전에 바로 종료하지 않는다")
	var sounds := Node.new()
	title.add_child(sounds)
	add_sounds(sounds, "res://assets/audio")
	check(sounds.get_child_count() > 0, "게임 오디오 목록")
	# 위치 기반 효과음은 물리 프레임에 재생을 시작한다.
	var impact := AudioStreamPlayer2D.new()
	impact.stream = preload("res://assets/audio/tree_land.wav")
	title.add_child(impact)
	impact.play()
	await physics_frame
	await physics_frame
	check(impact.has_stream_playback(), "위치 기반 효과음 재생")
	var handles: Array[WeakRef] = [weakref(impact.get_stream_playback())]
	for sound: AudioStreamPlayer in sounds.get_children():
		sound.play()
		check(sound.has_stream_playback(), "재생 시작 " + sound.stream.resource_path)
		handles.append(weakref(sound.get_stream_playback()))
	paused = true
	await title.get_node("AudioShutdown").request_quit()
	for handle in handles:
		check(handle.get_ref() == null, "일시정지 중 종료해도 믹서가 재생 객체를 해제한다")
	print("오디오 종료 검증 %d개, 실패 %d개" % [handles.size(), failures])
	quit(int(failures > 0))
