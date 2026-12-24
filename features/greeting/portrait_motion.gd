extends TextureRect

const PORTRAIT_SHADER := preload("res://features/greeting/portrait_motion.gdshader")

# 높이 100 기준의 눈 영역. 같은 시트에서 웃을 때 감은 눈만 가져온다.
const EYES := {
	"seongho": Vector4(32, 38, 70, 49),
	"eunju": Vector4(33, 40, 70, 51),
	"village_headman": Vector4(34, 37, 67, 44),
	"woody": Vector4(37, 33, 68, 39),
	"shopkeeper": Vector4(32, 30, 69, 38),
	"sundeok_portrait": Vector4(33, 36, 71, 44),
	"farmer_thought": Vector4(35, 33, 68, 44),
}

static func face(sheet: Texture2D, index := 0) -> AtlasTexture:
	var side := sheet.get_height()
	var portrait := AtlasTexture.new()
	portrait.atlas = sheet
	portrait.region = Rect2(side * index, 0, side, side)
	return portrait

var speaking_left := false
var _clock := 0.0
var _face: Texture2D
var _motion := ShaderMaterial.new()

func _ready() -> void:
	_motion.shader = PORTRAIT_SHADER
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
		if not (EYES.has(id) or id.begins_with("farm_couple")):
			material = null
			return
		var neutral: bool = texture is AtlasTexture and texture.region.position.x == 0
		_motion.set_shader_parameter("eyes", EYES.get(id, Vector4.ZERO) if neutral else Vector4.ZERO)
		_motion.set_shader_parameter("pair", id.begins_with("farm_couple"))
		_clock = 0.0
		material = _motion
	if material == null:
		return
	_clock = fmod(_clock + delta, 5.6)
	_motion.set_shader_parameter("seconds", _clock)
	_motion.set_shader_parameter("speaking_left", speaking_left)
