class_name Sfx
extends RefCounted
## 効果音（audio/sfx の WAV を鳴らす）

const VARIANTS := {"ar": ["ar_shot_0", "ar_shot_1", "ar_shot_2"], "bot": ["bot_shot_0", "bot_shot_1", "bot_shot_2"],
	"step": ["step_0", "step_1", "step_2", "step_3"], "whiz": ["whiz_0", "whiz_1", "whiz_2"],
	"impact": ["impact_0", "impact_1", "impact_2"]}
const ALIAS := {"shotgun": "shotgun_shot", "sniper": "sniper_shot", "knife": "knife_swing"}
static var _cache := {}


static func stream(name: String) -> AudioStream:
	var file := name
	if VARIANTS.has(name):
		file = VARIANTS[name].pick_random()
	elif ALIAS.has(name):
		file = ALIAS[name]
	if not _cache.has(file):
		var path := "res://audio/sfx/%s.wav" % file
		_cache[file] = load(path) if ResourceLoader.exists(path) else null
	return _cache[file]


static func play(parent: Node, name: String, pitch := 1.0, vol_db := 0.0) -> void:
	var s := stream(name)
	if s == null or parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.bus = &"SFX"
	parent.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


static func play3d(parent: Node, pos: Vector3, name: String, pitch := 1.0, vol_db := 0.0) -> void:
	var s := stream(name)
	if s == null or parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.unit_size = 10.0
	p.max_distance = 110.0
	p.attenuation_filter_cutoff_hz = 6000.0
	p.bus = &"SFX"
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
