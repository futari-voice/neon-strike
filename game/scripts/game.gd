class_name Game
extends Node3D
## 試合：マップ・光と影・チーム・点数

const MODES := {
	"2v2": {"name": "2v2", "team": 2, "limit": 15, "time": 300.0, "ranked": false},
	"5v5": {"name": "5v5", "team": 5, "limit": 50, "time": 480.0, "ranked": false},
	"rank2": {"name": "ランク 2v2", "team": 2, "limit": 15, "time": 300.0, "ranked": true},
	"rank5": {"name": "ランク 5v5", "team": 5, "limit": 50, "time": 480.0, "ranked": true},
}
const BLUE_BOTS := [["ブルー1", "rifle"], ["ブルー2", "rusher"], ["ブルー3", "sniper"], ["ブルー4", "rifle"]]
const RED_BOTS := [["レッド1", "rifle"], ["レッド2", "rusher"], ["レッド3", "sniper"], ["レッド4", "rifle"], ["レッド5", "rusher"]]
const BRIGHT := [1.0, 1.3, 1.6]

var main: Node
var hud: HUD
var player: Player
var running := false
var score := {"blue": 0, "red": 0}
var mode := "5v5"
var cfg: Dictionary = MODES["5v5"]
var score_limit := 50
var team_size := 5
var bot_difficulty := 1
var my_kills := 0
var my_heads := 0
var time_left := 480.0
var goal_points: Array = []
var cover_points: Array = []
var sniper_spots := {"blue": [Vector3(-40, 0, 17), Vector3(-40, 0, -17), Vector3(-41, 0, 3)],
	"red": [Vector3(40, 0, 17), Vector3(40, 0, -17), Vector3(41, 0, -3)]}
var intel := {"blue": {"pos": Vector3.ZERO, "t": -100.0}, "red": {"pos": Vector3.ZERO, "t": -100.0}}
var player_team := "blue"
var map_rects: Array = []
var fancy_flash := true

var env: Environment
var sun: DirectionalLight3D
var lamp_lights: Array = []
var neon_lights: Array = []
var probes: Array = []
var extras: Array = []       # 雪などの、画質で消せるもの
var map_id := "city"
var ambient_base := 2.0


var online := false
var is_host := true
var avatars := {}   # 人間のプレイヤー（ID → Avatar）
var puppets := {}   # ホスト以外が見るボット（ボットID → Avatar）
var bot_seq := 0
var used_names := {}
# ボットの名前（ほかのプレイヤーっぽい名前）
const NAME_POOL := ["Kaito", "nyanta", "SHIRO", "Riku_07", "mochi", "Yuto", "R4VEN", "hinata", "ZER0", "Kuro",
	"tsubasa", "Ghost", "blaze", "ayaka", "NOVA", "sora_jp", "KITSUNE", "Haru", "Ren", "yamato", "ichigo",
	"Akira", "nekomata", "Daichi", "MIZU", "Kenji", "rin", "STORM", "Yuki", "taiga", "momo", "Saber",
	"Hikaru", "kaze", "Jin", "Natsu", "Ryo", "Aster", "Kei", "mint", "Sakuya", "tofu", "Vanta", "hayabusa",
	"Kou", "Rei", "matcha", "Orion", "Shun", "Lumi"]
var send_t := 0.0
var host_t := 0.0
const ROLES := ["rifle", "rusher", "sniper", "rifle", "rusher"]


func _ready() -> void:
	if online:
		player_team = Net.my_team()
		is_host = Net.is_host()
		mode = Net.mode_of(Net.room_id)
		map_id = Net.map_of(Net.room_id)
	map_id = Maps.pick(map_id)
	if not MODES.has(mode):
		mode = "5v5"
	cfg = MODES[mode]
	score_limit = cfg["limit"]
	team_size = cfg["team"]
	time_left = cfg["time"]
	# ランクでは、ランクが上がるほど てきのボットが強くなる
	bot_difficulty = Profile.ranked_difficulty(mode) if cfg["ranked"] else Settings.difficulty
	_build_environment()
	_build_map()
	_build_nav()
	hud = HUD.new()
	add_child(hud)
	hud.setup(self)
	player = Player.new()
	player.team = player_team
	if online:
		player.display_name = Net.my_name
	add_child(player)
	player.setup(self)
	respawn(player)
	apply_quality(Settings.quality)
	if not Settings.is_mobile:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Music.stop(0.8)
	Music.ambience(true)
	if online:
		Net.room_update.connect(_on_room_update)
		Net.room_msg.connect(_on_room_msg)
		Net.room_closed.connect(_on_room_closed)
		_on_room_update()
		running = true
		hud.countdown("GO!")
		Sfx.play(hud, "go")
		Music.play("bgm_battle", 0.3)
		hud.center_msg("%s  |  %s\n%dキル先取" % [cfg["name"], Maps.NAMES[map_id], score_limit], 3.5)
	else:
		_sync_bots()
		hud.center_msg("%s  |  %s\n%dキル先取" % [cfg["name"], Maps.NAMES[map_id], score_limit], 3.5)
		_countdown()


func _exit_tree() -> void:
	if online:
		for sig in [[Net.room_update, _on_room_update], [Net.room_msg, _on_room_msg], [Net.room_closed, _on_room_closed]]:
			if sig[0].is_connected(sig[1]):
				sig[0].disconnect(sig[1])


func _countdown() -> void:
	for i in [3, 2, 1]:
		hud.countdown(str(i))
		Sfx.play(hud, "beep")
		await get_tree().create_timer(1.0).timeout
	hud.countdown("GO!")
	Sfx.play(hud, "go")
	running = true
	Music.play("bgm_battle", 0.3)


# ------------------------------------------------------------ ボットの人数あわせ（人間が少ないチームをボットでうめる）
func real_bots() -> Array:
	return get_tree().get_nodes_in_group("bot").filter(func(b): return b is Bot)


func _sync_bots() -> void:
	if online and not is_host:
		return
	var humans := {"blue": 0, "red": 0}
	humans[player_team] += 1
	for id in avatars:
		humans[avatars[id].team] += 1
	for t in ["blue", "red"]:
		var have: Array = real_bots().filter(func(b): return b.team == t)
		var want := maxi(0, team_size - humans[t])
		while have.size() > want:
			var b: Bot = have.pop_back()
			if b.laser:
				b.laser.queue_free()
			b.remove_from_group("bot")
			b.remove_from_group("actor")
			b.queue_free()
		while have.size() < want:
			bot_seq += 1
			var nm := _bot_name()
			if online:
				nm = "[BOT] " + nm
			var b := Bot.new()
			# ホストごとにちがう名前にして、ホストが交代してもかぶらないようにする
			b.bot_id = "b%s%d" % [Net.my_id.left(4) if online else "", bot_seq]
			add_child(b)
			b.setup(self, t, nm, ROLES[have.size() % ROLES.size()])
			respawn(b)
			have.append(b)


func _bot_name() -> String:
	var pool := NAME_POOL.filter(func(n): return not used_names.has(n))
	if pool.is_empty():
		used_names.clear()
		pool = NAME_POOL.duplicate()
	var nm: String = pool[randi() % pool.size()]
	used_names[nm] = true
	return nm


func _add_bot(t: String, nm: String, role: String) -> void:
	var b := Bot.new()
	add_child(b)
	b.setup(self, t, nm, role)
	respawn(b)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func report_enemy(team: String, enemy: Node3D) -> void:
	# なかまに「ここに敵がいるよ」と知らせる
	intel[team] = {"pos": enemy.global_position, "t": _now()}
	if team == player_team and enemy.has_method("hear"):
		enemy.spotted_t = 2.5


func get_intel(team: String, from: Vector3):
	var it: Dictionary = intel[team]
	if _now() - it["t"] < 8.0 and from.distance_to(it["pos"]) < 60.0:
		return it["pos"]
	return null


func make_noise(team: String, pos: Vector3) -> void:
	for b in get_tree().get_nodes_in_group("bot"):
		if b.team != team and b.global_position.distance_to(pos) < 28.0:
			b.hear(pos)


func spawn_point(team: String) -> Vector3:
	var sx := -1.0 if team == "blue" else 1.0
	if team_size <= 2:
		# 2v2 は少し近くから始めて、すぐ会えるようにする
		var z: float = [-17.0, -2.5, 2.5, 17.0].pick_random()
		return Vector3(sx * 28.0 + randf_range(-1.5, 1.5), 0.2, z + randf_range(-1.0, 1.0))
	return Vector3(sx * 38.0 + randf_range(-3.0, 3.0), 0.2, randf_range(-8.0, 8.0))


func respawn(a: Node) -> void:
	var yaw := -PI / 2.0 if a.team == "blue" else PI / 2.0
	a.respawn_at(spawn_point(a.team), yaw)
	if a == player and hud != null:
		Sfx.play(hud, "spawn", 1.0, -6.0)


func _process(delta: float) -> void:
	if online:
		_net_tick(delta)
	if not running:
		return
	time_left -= delta
	if time_left <= 0.0 and (not online or is_host):
		time_left = 0.0
		end_match()


# ------------------------------------------------------------ たおした・たおされた
func _actor_id(a) -> String:
	if a == null or not is_instance_valid(a):
		return ""
	if a == player:
		return Net.my_id if online else "me"
	if a is Avatar and not a.is_bot:
		return a.net_id
	return ""


func on_kill(killer, victim, headshot: bool, weapon_name: String) -> void:
	if not running:
		return
	var info := {"t": "kill", "k": "？", "kt": "red" if victim.team == "blue" else "blue", "kid": _actor_id(killer),
		"v": victim.display_name, "vt": victim.team, "w": weapon_name, "h": headshot}
	if killer != null and is_instance_valid(killer):
		info["k"] = killer.display_name
		info["kt"] = killer.team
	if online:
		Net.send_room(info)
	_apply_kill(info, killer == player, victim == player)


func _apply_kill(info: Dictionary, by_me: bool, me_victim: bool) -> void:
	var kteam := "red" if info["vt"] == "blue" else "blue"
	if not online or is_host:
		score[kteam] += 1
	hud.killfeed(info["k"], info["kt"], info["v"], info["vt"], info["w"], info["h"])
	if by_me:
		hud.center_msg(("HEADSHOT  " if info["h"] else "ELIMINATED  ") + str(info["v"]), 1.2)
		Sfx.play(hud, "kill", 1.0, -2.0)
		my_kills += 1
		if info["h"]:
			my_heads += 1
		var wid := "AR_Rifle"
		for w in Player.WEAPONS:
			if w["short"] == info["w"] or w["name"] == info["w"]:
				wid = w["id"]
		for q in Profile.note_kill(wid, info["h"]):
			hud.quest_done(q)
	if me_victim:
		Sfx.play(hud, "death")
		hud.show_death(info["k"])
		get_tree().create_timer(3.0).timeout.connect(func():
			if running and is_instance_valid(player):
				respawn(player)
				hud.hide_death())
	if (not online or is_host) and score[kteam] >= score_limit:
		end_match()


# ------------------------------------------------------------ オンライン
func send_damage(target: Avatar, amount: float, attacker, headshot: bool, wname: String) -> void:
	# ほかの人（またはホストのボット）にダメージを知らせる
	var by := ""
	if attacker is Bot:
		by = attacker.bot_id
	if target.is_bot:
		Net.send_room({"t": "bdmg", "to": target.net_id, "d": snappedf(amount, 0.1), "h": headshot, "w": wname})
	else:
		Net.send_room({"t": "dmg", "to": target.net_id, "d": snappedf(amount, 0.1), "h": headshot, "w": wname, "by": by})


func send_fx(from: Vector3, to: Vector3, sound: String, team: String) -> void:
	if online:
		Net.send_room({"t": "fx", "a": _v(from), "b": _v(to), "s": sound, "tm": team})


func _v(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _on_room_closed(reason: String) -> void:
	running = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.center_msg("サーバーから切断されました" if reason != "full" else "ルームが満員です", 5.0)
	get_tree().create_timer(2.5).timeout.connect(func(): back_to_menu())


func _on_room_update() -> void:
	var ids := {}
	for m in Net.room_members:
		var id: String = m["id"]
		ids[id] = true
		if id == Net.my_id:
			continue
		if not avatars.has(id):
			var a := Avatar.new()
			add_child(a)
			a.setup(self, id, m["name"], m["team"], false, m.get("skins", ""))
			avatars[id] = a
			hud.center_msg("%s が参加しました" % m["name"], 2.0)
	for id in avatars.keys():
		if not ids.has(id):
			hud.center_msg("%s が退出しました" % avatars[id].display_name, 2.0)
			avatars[id].queue_free()
			avatars.erase(id)
	var was_host := is_host
	is_host = Net.is_host()
	if is_host and not was_host:
		# ホストを引きつぐ：人形のボットを本物のボットに
		for bid in puppets:
			var p: Avatar = puppets[bid]
			var b := Bot.new()
			b.bot_id = bid
			b.char_id = p.skins.get("Char", "robot")
			add_child(b)
			b.setup(self, p.team, p.display_name, p.role)
			b.respawn_at(p.global_position, p.rotation.y)
			p.queue_free()
		puppets.clear()
		hud.center_msg("ホストが移行しました", 2.0)
	_sync_bots()


func _net_tick(delta: float) -> void:
	send_t -= delta
	if send_t <= 0.0 and player != null:
		send_t = 1.0 / 15.0
		var p := player.global_position
		Net.send_room({"t": "st", "p": _v(p), "y": snappedf(player.rotation.y, 0.01), "c": player.crouching,
			"al": player.alive, "hp": int(player.hp), "w": player.cur})
	if is_host:
		host_t -= delta
		if host_t <= 0.0:
			host_t = 0.1
			var bl := []
			for b in real_bots():
				bl.append([b.bot_id, snappedf(b.global_position.x, 0.01), snappedf(b.global_position.y, 0.01), snappedf(b.global_position.z, 0.01),
					snappedf(b.rotation.y, 0.01), b.alive, b.crouching, int(b.hp), b.team, b.display_name, b.role, b.skin, b.char_id])
			Net.send_room({"t": "hs", "b": bl, "s": [score["blue"], score["red"]], "tl": int(time_left), "run": running})


func _on_room_msg(m: Dictionary) -> void:
	var f: String = m.get("f", "")
	match m.get("t", ""):
		"st":
			if avatars.has(f):
				avatars[f].apply_state(_vec(m["p"]), m["y"], m["c"], m["al"], m["hp"], int(m["w"]))
		"hs":
			if is_host:
				return
			score = {"blue": int(m["s"][0]), "red": int(m["s"][1])}
			time_left = float(m["tl"])
			var seen := {}
			for e in m["b"]:
				var bid: String = e[0]
				seen[bid] = true
				if not puppets.has(bid):
					var a := Avatar.new()
					add_child(a)
					a.setup(self, bid, e[9], e[8], true, "all:%s,Char:%s" % [str(e[11]), str(e[12]) if e.size() > 12 else "robot"], e[10])
					puppets[bid] = a
				puppets[bid].apply_state(Vector3(e[1], e[2], e[3]), e[4], e[6], e[5], e[7], 0)
			for bid in puppets.keys():
				if not seen.has(bid):
					puppets[bid].queue_free()
					puppets.erase(bid)
		"fx":
			var a := _vec(m["a"])
			var b := _vec(m["b"])
			FX.tracer(self, a, b, Mats.team_color(m.get("tm", "red")).lightened(0.5))
			Sfx.play3d(self, a, m.get("s", "bot"), randf_range(0.95, 1.05))
			if avatars.has(f):
				avatars[f].spotted_t = 2.0
			if is_host:
				make_noise(m.get("tm", "red"), a)
			_whiz(a, b, m.get("tm", "red"))
		"dmg":
			if m["to"] == Net.my_id and player.alive:
				var attacker = puppets.get(m.get("by", ""), null) if m.get("by", "") != "" else avatars.get(f, null)
				player.take_damage(float(m["d"]), attacker, m["h"], m["w"])
		"bdmg":
			if is_host:
				for b in real_bots():
					if b.bot_id == m["to"]:
						b.take_damage(float(m["d"]), avatars.get(f, null), m["h"], m["w"])
		"kill":
			_apply_kill(m, m.get("kid", "") == Net.my_id, false)
		"end":
			score = {"blue": int(m["s"][0]), "red": int(m["s"][1])}
			_end_local()


func _whiz(a: Vector3, b: Vector3, team: String) -> void:
	if player == null or not player.alive or team == player_team:
		return
	var head := player.global_position + Vector3(0, 1.5, 0)
	var ab := b - a
	var k := clampf((head - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	var c := a + ab * k
	if k > 0.05 and k < 0.98 and c.distance_to(head) < 2.0:
		Sfx.play3d(self, c, "whiz", randf_range(0.9, 1.1), -2.0)


func end_match() -> void:
	if not running:
		return
	if online:
		Net.send_room({"t": "end", "s": [score["blue"], score["red"]]})
	_end_local()


func _end_local() -> void:
	if not running:
		return
	running = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var mine: int = score[player_team]
	var theirs: int = score["red" if player_team == "blue" else "blue"]
	var result := "win" if mine > theirs else ("draw" if mine == theirs else "lose")
	var rewards := Profile.finish_match(mode, result, my_kills, my_heads)
	hud.show_end(mine, theirs, rewards)
	Music.jingle("jingle_win" if mine >= theirs else "jingle_lose")


func back_to_menu() -> void:
	get_tree().paused = false
	if running and cfg["ranked"]:
		# ランクのとちゅうでぬけると負けになる
		running = false
		Profile.finish_match(mode, "leave", my_kills, my_heads)
	running = false
	if online:
		Net.leave_room()
	main.show_menu()


# ------------------------------------------------------------
# 空・光・影
# ------------------------------------------------------------
func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.008, 0.01, 0.035)
	sm.sky_horizon_color = Color(0.1, 0.06, 0.16)
	sm.ground_horizon_color = Color(0.06, 0.04, 0.1)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.015)
	sm.sun_angle_max = 2.0
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 2.0 * BRIGHT[Settings.brightness]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.25 * BRIGHT[Settings.brightness]
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.6)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.6)
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.055, 0.13)
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.25
	env.volumetric_fog_density = 0.011
	env.volumetric_fog_albedo = Color(0.85, 0.85, 1.0)
	env.volumetric_fog_emission = Color(0.008, 0.006, 0.018)
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_ambient_inject = 0.2
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.ssr_max_steps = 56
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.06
	we.environment = env
	add_child(we)
	# 月の光（建物の影を落とす）
	sun = DirectionalLight3D.new()
	sun.light_color = Color(0.55, 0.65, 1.0)
	sun.light_energy = 0.9
	sun.light_volumetric_fog_energy = 1.5
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)


# ------------------------------------------------------------
# マップ
# ------------------------------------------------------------
func _is_solid(n: String) -> bool:
	for p in ["Ground", "Sidewalk", "Bldg", "Block", "Crate", "Barrier", "LampPole"]:
		if n.begins_with(p) and not n.contains("_Win"):
			return true
	return false


func _build_map() -> void:
	if map_id != "city":
		Maps.build(self, map_id)
		return
	var map: Node3D = load("res://assets/Map_NeonCity.fbx").instantiate()
	add_child(map)
	map.add_to_group("navsource")
	Mats.apply_map(map)
	for mi in map.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("Crate") or n.begins_with("Barrier") or n.begins_with("Block"):
			var bb: AABB = mi.global_transform * mi.get_aabb()
			var c := bb.get_center()
			var hx := bb.size.x * 0.5 + 0.9
			var hz := bb.size.z * 0.5 + 0.9
			if n.begins_with("Block"):
				for sx in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						cover_points.append(Vector3(c.x + sx * hx, 0, c.z + sz * hz))
			else:
				for o in [Vector3(hx, 0, 0), Vector3(-hx, 0, 0), Vector3(0, 0, hz), Vector3(0, 0, -hz)]:
					cover_points.append(Vector3(c.x, 0, c.z) + o)
		if n.begins_with("Bldg") or n.begins_with("Block") or n.begins_with("Crate") or n.begins_with("Barrier"):
			if not n.contains("_Win"):
				var rb: AABB = mi.global_transform * mi.get_aabb()
				map_rects.append(Rect2(rb.position.x, rb.position.z, rb.size.x, rb.size.z))
		if n.begins_with("Spawn_"):
			var sb: AABB = mi.global_transform * mi.get_aabb()
			spawn_marker("blue" if n.contains("Blue") else "red", Rect2(sb.position.x, sb.position.z, sb.size.x, sb.size.z), sb.end.y)
		if _is_solid(n):
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_convex_shape(true, true)
			body.add_child(cs)
			mi.add_child(body)
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if n.begins_with("LampHead"):
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.72, 0.42)
			l.light_energy = 3.2
			l.light_volumetric_fog_energy = 0.8
			l.omni_range = 15.0
			l.omni_attenuation = 1.2
			l.shadow_enabled = true
			l.shadow_blur = 1.2
			add_child(l)
			l.global_position = mi.global_position + Vector3(0, -0.35, 0)
			lamp_lights.append(l)
		elif n.begins_with("NeonSign"):
			var pink := false
			for s in Mats.surfaces(mi):
				if String(s[2]).contains("Pink"):
					pink = true
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.15, 0.6) if pink else Color(0.0, 0.85, 1.0)
			l.light_energy = 2.4
			l.light_volumetric_fog_energy = 1.2
			l.omni_range = 9.0
			add_child(l)
			var p: Vector3 = mi.global_position
			l.global_position = p + Vector3(0, -0.5, -signf(p.z) * 1.2)
			neon_lights.append(l)
	# まん中の通りの色つきライト
	for d in [[Vector3(-16, 4.5, 0), Color(1.0, 0.2, 0.6)], [Vector3(16, 4.5, 0), Color(0.0, 0.8, 1.0)], [Vector3(0, 5.0, 0), Color(0.6, 0.4, 1.0)]]:
		var ml := OmniLight3D.new()
		ml.light_color = d[1]
		ml.light_energy = 1.6
		ml.omni_range = 11.0
		ml.light_volumetric_fog_energy = 0.8
		add_child(ml)
		ml.position = d[0]
		neon_lights.append(ml)
	# 見えないかべ（マップの外に出ないように）
	var walls := [
		[Vector3(0, 15, -24.4), Vector3(100, 30, 0.8)], [Vector3(0, 15, 24.4), Vector3(100, 30, 0.8)],
		[Vector3(-44.4, 15, 0), Vector3(0.8, 30, 60)], [Vector3(44.4, 15, 0), Vector3(0.8, 30, 60)]]
	for w in walls:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[1]
		cs.shape = bs
		body.add_child(cs)
		body.position = w[0]
		add_child(body)
		body.add_to_group("navsource")
	# 反射（ぬれた道路に街が写る）
	for z in [-17.0, 0.0, 17.0]:
		var rp := ReflectionProbe.new()
		rp.size = Vector3(90, 16, 16)
		rp.position = Vector3(0, 5, z)
		rp.box_projection = true
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.max_distance = 120.0
		add_child(rp)
		probes.append(rp)
	# ロボット兵の目的地
	for z in [-17.0, -2.5, 2.5, 17.0]:
		for x in [-34.0, -28.0, -16.0, -7.5, 0.0, 7.5, 16.0, 28.0, 34.0]:
			goal_points.append(Vector3(x, 0, z))
	for x in [-7.5, 7.5]:
		for z in [-7.5, 7.5]:
			goal_points.append(Vector3(x, 0, z))


func spawn_marker(team: String, r: Rect2, y: float) -> void:
	# スタート地点のふちに、細く光る線
	var c := Mats.team_color(team)
	var m := Mats.glow(c, 2.5)
	var t := 0.08
	for e in [[Vector3(r.get_center().x, y + 0.02, r.position.y), Vector3(r.size.x, 0.03, t)],
			[Vector3(r.get_center().x, y + 0.02, r.end.y), Vector3(r.size.x, 0.03, t)],
			[Vector3(r.position.x, y + 0.02, r.get_center().y), Vector3(t, 0.03, r.size.y)],
			[Vector3(r.end.x, y + 0.02, r.get_center().y), Vector3(t, 0.03, r.size.y)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = e[1]
		mi.mesh = bm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = e[0]


func _build_nav() -> void:
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"navsource"
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.filter_baking_aabb = AABB(Vector3(-45, -1, -25), Vector3(90, 5, 50))
	region.navigation_mesh = nm
	add_child(region)
	region.bake_navigation_mesh(false)


# ------------------------------------------------------------
# 画質（0=低 1=中 2=高 3=ウルトラ）
# ------------------------------------------------------------
func apply_quality(q: int) -> void:
	var fplus := RenderingServer.get_current_rendering_method() == "forward_plus"
	var vp := get_viewport()
	env.ssao_enabled = fplus and q >= 2
	env.ssr_enabled = fplus and q >= 2
	env.volumetric_fog_enabled = fplus and q >= 2
	env.ssil_enabled = fplus and q >= 3
	env.glow_enabled = q >= 1
	env.fog_enabled = true
	sun.shadow_enabled = q >= 1
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0 if q >= 2 else 45.0
	for l in lamp_lights:
		l.shadow_enabled = q >= 2 or (q == 1 and not Settings.is_mobile)
	for l in neon_lights:
		l.visible = q >= 1
	fancy_flash = q >= 2
	vp.scaling_3d_scale = [0.6, 0.8, 1.0, 1.0][q]
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if (q < 2 and fplus) else Viewport.SCALING_3D_MODE_BILINEAR
	# スマホ用の描き方は少し暗くなるので明るくする
	env.ambient_light_energy = ambient_base * BRIGHT[Settings.brightness] * (1.0 if fplus else 1.5)
	for e in extras:
		e.visible = q >= 1
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q <= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 4096 if q >= 2 else 2048
	RenderingServer.directional_shadow_atlas_set_size(4096 if q >= 2 else 2048, true)
	var sq: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q]
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(sq)
