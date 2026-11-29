extends Node
## BGM（音楽）と環境音。曲のきりかえはフェードでなめらかに。

var players: Array = []
var cur := 0
var current_name := ""
var amb: AudioStreamPlayer
var tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Music"
		add_child(p)
		players.append(p)
	amb = AudioStreamPlayer.new()
	amb.bus = &"SFX"
	amb.volume_db = -14.0
	add_child(amb)


func _load(name: String, loop: bool) -> AudioStream:
	var path := "res://audio/music/%s.ogg" % name
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStreamOggVorbis = load(path)
	s.loop = loop
	return s


func play(name: String, fade := 1.2, loop := true) -> void:
	if name == current_name and players[cur].playing:
		return
	var s := _load(name, loop)
	if s == null:
		return
	current_name = name
	var old: AudioStreamPlayer = players[cur]
	cur = 1 - cur
	var nw: AudioStreamPlayer = players[cur]
	nw.stream = s
	nw.volume_db = -40.0
	nw.play()
	if tween:
		tween.kill()
	tween = create_tween().set_parallel(true)
	tween.tween_property(nw, "volume_db", 0.0, fade)
	if old.playing:
		tween.tween_property(old, "volume_db", -40.0, fade)
		tween.chain().tween_callback(old.stop)


func stop(fade := 1.0) -> void:
	current_name = ""
	if tween:
		tween.kill()
	tween = create_tween().set_parallel(true)
	for p in players:
		if p.playing:
			tween.tween_property(p, "volume_db", -40.0, fade)
	tween.chain().tween_callback(func():
		for p in players:
			p.stop())


func jingle(name: String) -> void:
	# 勝ち・負けの短い曲（くり返さない）
	play(name, 0.4, false)


func ambience(on: bool) -> void:
	if on:
		if not amb.playing:
			amb.stream = _load("ambience_city", true)
			amb.play()
	else:
		amb.stop()
