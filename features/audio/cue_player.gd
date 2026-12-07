extends AudioStreamPlayer

## 같은 역할의 소리가 한 채널을 공유한다. 빠른 반복 입력은 쌓아 두지 않는다.
@export var cues: Dictionary[StringName, AudioStream] = {}
@export_range(0, 250) var repeat_guard_ms := 0

@onready var mix_db := volume_db
var _rng := RandomNumberGenerator.new()
var _last_usec := 0

func trigger(key: StringName, pitch := 1.0, gain_db := 0.0) -> bool:
	var clip := cues[key] as AudioStream
	var now := Time.get_ticks_usec()
	if stream == clip and playing and now - _last_usec < repeat_guard_ms * 1000:
		return false
	if stream != clip:
		stream = clip
	_last_usec = now
	pitch_scale = pitch * _rng.randf_range(0.987, 1.013)
	volume_db = mix_db + gain_db + _rng.randf_range(-0.65, 0.0)
	play()
	return true
