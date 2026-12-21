extends TextureRect

# 원본 PNG의 눈 영역. 이미 웃거나 지그시 감은 표정은 그대로 둔다.
const EYES := {
	"seongho": [Vector4(55,49,13,7), Vector4(75,46,10,7)],
	"eunju": [Vector4(45,51,11,8), Vector4(66,47,12,8)],
	"village_headman": [Vector4(60,35,8,6), Vector4(75,32,6,6)],
	"woody": [Vector4(62,38,12,7), Vector4(80,38,5,7)],
	"woody_2": [Vector4(319,37,11,9), Vector4(336,36,5,9)],
	"shopkeeper_2": [Vector4(353,61,19,19), Vector4(384,57,12,16)],
	"shopkeeper": [Vector4(65,62,19,18), Vector4(96,58,13,14)],
}
# 눈 바로 위에 안경이나 짙은 음영이 있는 원화의 속눈썹과 피부 표본 좌표.
const SAMPLES := {
	"seongho": Vector4(57, 50, 68, 47),
	"village_headman": Vector4(78, 34, 70, 34),
	"shopkeeper": Vector4(73, 63, 87, 63),
	"shopkeeper_2": Vector4(367, 61, 375, 63),
}
var speaking_left := false
var _clock := 0.0
var _face: Texture2D
var _motion := ShaderMaterial.new()

func _ready() -> void:
	_motion.shader = preload("res://features/greeting/portrait_motion.gdshader")
	visibility_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	_clock = 0.0
	_face = null
	material = null
	set_process(is_visible_in_tree())

func _process(delta: float) -> void:
	if texture == null:
		return
	if _face != texture:
		_face = texture
		var sheet: Texture2D = texture.atlas if texture is AtlasTexture else texture
		var id: String = sheet.resource_path.get_file().get_basename()
		if not (EYES.has(id) or id.begins_with("farm_couple") or id == "sundeok_portrait"):
			material = null
			return
		if texture is AtlasTexture and texture.region.position.x > 0:
			id += "_%d" % int(texture.region.position.x / texture.region.size.x)
		var open := EYES.has(id)
		_motion.set_shader_parameter("samples", SAMPLES.get(id, Vector4.ZERO))
		_motion.set_shader_parameter("eye_a", EYES[id][0] if open else Vector4.ZERO)
		_motion.set_shader_parameter("eye_b", EYES[id][1] if open else Vector4.ZERO)
		_motion.set_shader_parameter("pair", id.begins_with("farm_couple"))
		_motion.set_shader_parameter("frame_height", float(texture.get_height()))
		_clock = 0.0
		material = _motion
	if material == null:
		return
	_clock = fmod(_clock + delta, 5.6)
	_motion.set_shader_parameter("seconds", _clock)
	_motion.set_shader_parameter("speaking_left", speaking_left)
