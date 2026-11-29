class_name Bot
extends CharacterBody3D
## ロボット兵（味方・敵）
## 役割：rifle（中くらいの距離・かくれながら撃つ）/ rusher（ショットガンでつっこむ）/ sniper（遠くからレーザーでねらう）

enum { PATROL, ENGAGE, TAKE_COVER, IN_COVER, HUNT }

const ROLE_DATA := {
	"rifle": {"weapon": "AR_Rifle", "muzzle": 0.66, "mag": 30, "reload": 2.2, "rate": 0.11, "dmg": 13.0, "pellets": 1,
		"spread": 1.2, "range": 70.0, "pref_min": 10.0, "pref_max": 28.0, "speed": 5.2, "sound": "bot", "wname": "アサルト"},
	"rusher": {"weapon": "Shotgun", "muzzle": 0.64, "mag": 6, "reload": 2.6, "rate": 0.8, "dmg": 9.0, "pellets": 8,
		"spread": 5.5, "range": 30.0, "pref_min": 0.0, "pref_max": 7.0, "speed": 6.2, "sound": "bot_shotgun", "wname": "ショットガン"},
	"sniper": {"weapon": "Sniper", "muzzle": 0.845, "mag": 5, "reload": 3.0, "rate": 1.8, "dmg": 70.0, "pellets": 1,
		"spread": 0.3, "range": 140.0, "pref_min": 25.0, "pref_max": 90.0, "speed": 4.2, "sound": "bot_sniper", "wname": "スナイパー"},
}
const DIFF := [  # かんたん / ふつう / むずかしい
	{"aim_err": 9.0, "aim_min": 2.6, "react": 0.85, "dmg": 0.6, "settle": 0.9},
	{"aim_err": 6.5, "aim_min": 1.5, "react": 0.5, "dmg": 0.85, "settle": 1.5},
	{"aim_err": 4.5, "aim_min": 0.8, "react": 0.3, "dmg": 1.0, "settle": 2.4},
]

var game: Node
var team := "red"
var role := "rifle"
var display_name := ""
var hp := 100.0
var alive := true
var crouching := false
var skin := "Default"
var bot_id := ""

var R: Dictionary
var D: Dictionary
var model: Node3D
var gun: Node3D
var legs: Array = []
var agent: NavigationAgent3D
var col: CollisionShape3D
var cap: CapsuleShape3D
var tag: Label3D
var bar_bg: MeshInstance3D
var bar_fg: MeshInstance3D
var laser: MeshInstance3D

var state := PATROL
var target = null
var last_seen := Vector3.ZERO
var has_last_seen := false
var think_t := 0.0
var fire_t := 0.0
var react_t := 0.0
var burst := 0
var ammo := 0
var reloading := 0.0
var aim_err := 8.0
var charge := 0.0
var strafe := 1.0
var strafe_t := 0.0
var anim_t := 0.0
var respawn_t := 0.0
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var last_hurt := 10.0
var cover_point := Vector3.ZERO
var cover_t := 0.0
var peek := false
var peek_t := 0.0
var jump_t := 3.0
var spotted_t := 0.0  # 青チームに見つかっている時間（ミニマップ用）
var hurt_flash := 0.0
var _step_phase := 0


func setup(g: Node, t: String, nm: String, r: String) -> void:
	game = g
	team = t
	display_name = nm
	role = r
	R = ROLE_DATA[role]
	D = DIFF[clampi(int(game.bot_difficulty), 0, 2)]
	if team == game.player_team:
		D = DIFF[1]  # 味方はいつも「ふつう」
	skin = Settings.SKINS.pick_random() if team != game.player_team else "Default"
	add_to_group("actor")
	add_to_group("bot")
	col = CollisionShape3D.new()
	cap = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	floor_snap_length = 0.3
	model = load("res://assets/Bot.fbx").instantiate()
	add_child(model)
	Mats.apply_bot(model, team, team != game.player_team)
	for n in ["Bot_LegL", "Bot_LegR"]:
		var nd := model.find_child(n, true, false)
		if nd:
			legs.append(nd)
	for n in ["Bot_ArmL", "Bot_ArmR"]:
		var nd := model.find_child(n, true, false)
		if nd:
			nd.rotation.x = deg_to_rad(80.0)
	gun = load("res://assets/%s.fbx" % R["weapon"]).instantiate()
	Mats.apply_skin(gun, skin)
	model.add_child(gun)
	gun.position = Vector3(-0.12, 1.28, -0.36)
	gun.rotation_degrees.y = 90.0
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.2
	agent.radius = 0.45
	agent.height = 1.8
	add_child(agent)
	_make_tag()
	if role == "sniper":
		laser = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.006, 0.006, 1.0)
		laser.mesh = bm
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Mats.team_color(team).lightened(0.3) * 1.6
		laser.material_override = lm
		laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		laser.visible = false
		game.add_child(laser)


func _make_tag() -> void:
	var enemy: bool = team != game.player_team
	tag = Label3D.new()
	tag.font = Settings.font_ui
	tag.text = display_name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.outline_size = 10
	tag.pixel_size = 0.0009
	tag.fixed_size = true
	tag.modulate = Mats.team_color(team).lightened(0.45)
	tag.position = Vector3(0, 2.15, 0)
	tag.no_depth_test = not enemy  # 味方の名前はかべごしでも見える
	add_child(tag)
	var mk := func(c: Color) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 0.07)
		mi.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.albedo_color = c
		m.no_depth_test = not enemy
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, 2.0, 0)
		add_child(mi)
		return mi
	bar_bg = mk.call(Color(0, 0, 0, 1))
	bar_fg = mk.call(Mats.team_color(team).lightened(0.2))
	bar_fg.position.z = 0.001


func respawn_at(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	hp = 100.0
	alive = true
	target = null
	has_last_seen = false
	state = PATROL
	collision_layer = 1
	model.rotation = Vector3.ZERO
	model.position = Vector3.ZERO
	model.visible = true
	tag.visible = team == game.player_team
	ammo = R["mag"]
	reloading = 0.0
	_set_crouch(false)
	think_t = randf_range(0.0, 0.3)
	last_pos = pos
	call_deferred("_new_goal")


func is_headshot(pos: Vector3) -> bool:
	return pos.y > global_position.y + (1.1 if crouching else 1.5)


# ------------------------------------------------------------ 移動の道具
func _new_goal() -> void:
	if game == null or game.goal_points.is_empty():
		return
	if role == "sniper" and not game.sniper_spots[team].is_empty():
		agent.target_position = game.sniper_spots[team].pick_random()
		return
	var enemy_x: float = 38.0 if team == "blue" else -38.0
	var best: Vector3 = game.goal_points.pick_random()
	for i in (3 if role == "rusher" else 2):
		var p: Vector3 = game.goal_points.pick_random()
		if absf(p.x - enemy_x) < absf(best.x - enemy_x):
			best = p
	agent.target_position = best


func _nav_dir() -> Vector3:
	if agent.is_navigation_finished():
		return Vector3.ZERO
	var d := agent.get_next_path_position() - global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else Vector3.ZERO


func _face(p: Vector3, delta: float, spd: float) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), clampf(spd * delta, 0.0, 1.0))


func _eye() -> Vector3:
	return global_position + Vector3(0, 1.1 if crouching else 1.6, 0)


func _ray_clear(from: Vector3, to: Vector3, hit_target = null) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return true
	return hit_target != null and r.collider == hit_target


func _can_see(a: Node3D) -> bool:
	var to: Vector3 = a.global_position + Vector3(0, 0.8 if a.crouching else 1.2, 0)
	var dir := to - _eye()
	var fwd := -global_basis.z
	if dir.length() > 16.0 and fwd.dot(dir.normalized()) < -0.15:
		return false  # 遠くのうしろは見えない
	return _ray_clear(_eye(), to, a)


func _set_crouch(on: bool) -> void:
	if on == crouching:
		return
	crouching = on
	cap.height = 1.25 if on else 1.8
	col.position.y = 0.625 if on else 0.9
	model.position.y = -0.4 if on else 0.0
	for l in legs:
		l.scale.y = 0.55 if on else 1.0


# ------------------------------------------------------------ かんがえる
func _think() -> void:
	# 1. 見える敵をさがす
	var best = null
	var bd := 1.0e9
	for a in get_tree().get_nodes_in_group("actor"):
		if a.team == team or not a.alive:
			continue
		var d: float = global_position.distance_to(a.global_position)
		if d > R["range"] or d >= bd:
			continue
		if _can_see(a):
			best = a
			bd = d
	if best != null:
		if target != best:
			react_t = D["react"] * randf_range(0.8, 1.3)
			aim_err = D["aim_err"]
			charge = 0.0
		target = best
		last_seen = best.global_position
		has_last_seen = true
		game.report_enemy(team, best)
		if state == PATROL or state == HUNT:
			state = ENGAGE
	else:
		if target != null:
			target = null
			if state == ENGAGE:
				state = HUNT
				agent.target_position = last_seen
	# 2. 体力が少ない・リロード中ならかくれる
	if (state == ENGAGE or state == HUNT) and (hp < 45.0 or reloading > 0.0) and role != "rusher":
		var cp = _find_cover()
		if cp != null:
			cover_point = cp
			state = TAKE_COVER
			agent.target_position = cover_point
			_set_crouch(false)
	if state == IN_COVER and hp >= 85.0 and reloading <= 0.0:
		state = ENGAGE if target != null else HUNT
		_set_crouch(false)
	# 3. 敵が見えないとき：なかまの情報 → 見回り
	if target == null and (state == PATROL or state == HUNT):
		var intel = game.get_intel(team, global_position)
		if intel != null and role != "sniper":
			state = HUNT
			agent.target_position = intel
		elif agent.is_navigation_finished() or stuck_t > 1.2:
			stuck_t = 0.0
			state = PATROL
			_new_goal()


func _find_cover():
	var threat: Vector3 = last_seen
	if target != null and is_instance_valid(target):
		threat = target.global_position
	var best = null
	var best_score := 1.0e9
	for cp in game.cover_points:
		var d: float = global_position.distance_to(cp)
		if d > 14.0:
			continue
		# しゃがむと敵から見えない場所
		if _ray_clear(cp + Vector3(0, 0.9, 0), threat + Vector3(0, 1.2, 0)):
			continue
		var score := d + randf() * 2.0
		if score < best_score:
			best_score = score
			best = cp
	return best


# ------------------------------------------------------------ 毎フレーム
func _physics_process(delta: float) -> void:
	if game == null:
		return
	hurt_flash = maxf(0.0, hurt_flash - delta * 3.0)
	_update_bar()
	if not alive:
		respawn_t -= delta
		if respawn_t <= 0.0 and game.running:
			game.respawn(self)
		return
	if not game.running:
		return
	spotted_t -= delta
	think_t -= delta
	if think_t <= 0.0:
		think_t = 0.2
		_think()
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			ammo = R["mag"]
	last_hurt += delta
	if last_hurt > 4.0 and hp < 100.0:
		hp = minf(100.0, hp + (20.0 if state == IN_COVER else 8.0) * delta)

	var move := Vector3.ZERO
	var spd: float = R["speed"]
	var has_t: bool = target != null and is_instance_valid(target) and target.alive
	if laser:
		laser.visible = false
	match state:
		ENGAGE:
			if not has_t:
				state = HUNT
			else:
				move = _engage(delta)
				spd *= 0.75
		TAKE_COVER:
			move = _nav_dir()
			if global_position.distance_to(cover_point) < 1.0 or agent.is_navigation_finished():
				state = IN_COVER
				_set_crouch(true)
				peek_t = randf_range(1.0, 2.0)
			if has_t:
				_face(target.global_position, delta, 6.0)
			elif move.length() > 0.1:
				_face(global_position + move, delta, 8.0)
		IN_COVER:
			peek_t -= delta
			if peek_t <= 0.0:
				peek = not peek
				peek_t = randf_range(0.9, 1.6) if peek else randf_range(1.2, 2.2)
				_set_crouch(not peek)
			if has_t:
				_face(target.global_position, delta, 6.0)
				if peek:
					_shoot_logic(delta)
		HUNT, PATROL:
			move = _nav_dir()
			if move.length() > 0.1:
				_face(global_position + move, delta, 6.0)
			if state == HUNT and agent.is_navigation_finished():
				state = PATROL
				_new_goal()
	if crouching and state != IN_COVER and state != ENGAGE:
		_set_crouch(false)
	if crouching:
		spd *= 0.5
	velocity.x = move.x * spd
	velocity.z = move.z * spd
	if is_on_floor():
		velocity.y = -0.5
		jump_t -= delta
		if role == "rusher" and state == ENGAGE and jump_t <= 0.0:
			velocity.y = 6.5
			jump_t = randf_range(2.0, 4.0)
	else:
		velocity.y -= 20.0 * delta
	move_and_slide()
	if move.length() > 0.1 and global_position.distance_to(last_pos) < 0.4 * delta * spd:
		stuck_t += delta
	else:
		stuck_t = maxf(0.0, stuck_t - delta)
	if stuck_t > 1.5 and state != IN_COVER:
		stuck_t = 0.0
		var p := global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
		agent.target_position = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)
	last_pos = global_position
	if global_position.y < -20.0:
		take_damage(999.0, null, false, "")
	_animate(delta)


func _engage(delta: float) -> Vector3:
	var tp: Vector3 = target.global_position
	var dist := global_position.distance_to(tp)
	_face(tp, delta, 7.0)
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe = [-1.0, 1.0].pick_random()
		strafe_t = randf_range(0.5, 1.4)
	var side := global_basis.x * strafe
	var move := Vector3.ZERO
	if role == "sniper":
		_set_crouch(dist > 20.0)
	elif dist > R["pref_max"]:
		agent.target_position = tp
		move = _nav_dir() * 0.8 + side * 0.2
	elif dist < R["pref_min"]:
		move = global_basis.z * 0.6 + side * 0.4  # 近すぎたら下がる
	else:
		move = side * 0.65
		if role == "rifle":
			if dist > 20.0:
				_set_crouch(true)
			elif dist < 15.0:
				_set_crouch(false)
	_shoot_logic(delta)
	return move.limit_length(1.0)


func _shoot_logic(delta: float) -> void:
	# ねらいは、同じ敵を見つづけると正確になる
	var tv := Vector2(target.velocity.x, target.velocity.z).length()
	var mv := Vector2(velocity.x, velocity.z).length()
	aim_err = maxf(D["aim_min"] + tv * 0.25 + mv * 0.2, aim_err - D["settle"] * 4.0 * delta)
	react_t -= delta
	fire_t -= delta
	if reloading > 0.0 or react_t > 0.0:
		return
	if ammo <= 0:
		reloading = R["reload"]
		return
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	if (-global_basis.z).dot(to.normalized()) < 0.93:
		return
	if role == "sniper":
		# レーザーでねらってから撃つ（予告）
		charge += delta
		_show_laser()
		if charge < 1.1:
			return
		charge = 0.0
	if fire_t > 0.0:
		return
	if role == "rifle":
		if burst <= 0:
			burst = randi_range(3, 6)
		burst -= 1
		fire_t = R["rate"] if burst > 0 else randf_range(0.4, 0.8)
	else:
		fire_t = R["rate"]
	ammo -= 1
	_fire()


func _aim_point() -> Vector3:
	var h := 1.45 if randf() < 0.15 else 1.1
	if target.crouching:
		h -= 0.45
	return target.global_position + Vector3(0, h, 0)


func _fire() -> void:
	var eye := _eye()
	var base := (_aim_point() - eye).normalized()
	var muzzle := gun.global_transform * Vector3(R["muzzle"], 0.026, 0.0)
	var space := get_world_3d().direct_space_state
	var dmg_mul: float = D["dmg"]
	for p in int(R["pellets"]):
		var err := deg_to_rad(aim_err + R["spread"])
		var dir := base.rotated(Vector3.UP, randf_range(-err, err) * 0.5)
		dir = dir.rotated(global_basis.x, randf_range(-err, err) * 0.5).normalized()
		var end: Vector3 = eye + dir * R["range"]
		var q := PhysicsRayQueryParameters3D.create(eye, end)
		q.exclude = [get_rid()]
		var r := space.intersect_ray(q)
		if not r.is_empty():
			end = r.position
			var c = r.collider
			if c != null and c.is_in_group("actor") and c.team != team and c.alive:
				var hs: bool = c.is_headshot(r.position)
				var d: float = R["dmg"] * dmg_mul
				if role == "rusher":
					d *= clampf(1.4 - eye.distance_to(end) / 18.0, 0.25, 1.0)
				c.take_damage(d * (1.6 if hs else 1.0), self, hs, R["wname"])
			elif p < 2:
				FX.sparks(game, end, r.normal)
				if game.player != null and end.distance_to(game.player.global_position) < 20.0 and randf() < 0.5:
					Sfx.play3d(game, end, "impact", randf_range(0.9, 1.15), -8.0)
		_whiz_check(eye, end)
		if p < 3:
			FX.tracer(game, muzzle, end, Mats.team_color(team).lightened(0.5))
	FX.flash(gun, Vector3(R["muzzle"], 0.026, 0.0), Mats.team_color(team).lightened(0.4), game.fancy_flash)
	if game.online:
		game.send_fx(muzzle, eye + base * 60.0, R["sound"], team)
	Sfx.play3d(game, eye, R["sound"], randf_range(0.9, 1.1))
	game.make_noise(team, global_position)
	spotted_t = 2.0


func _whiz_check(a: Vector3, b: Vector3) -> void:
	# 弾が自分の近くをかすめたら「ヒュン」と鳴らす
	var p = game.player
	if p == null or not p.alive or p.team == team:
		return
	var head: Vector3 = p.global_position + Vector3(0, 1.5, 0)
	var ab := b - a
	var k := clampf((head - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	var c := a + ab * k
	if k > 0.05 and k < 0.98 and c.distance_to(head) < 2.0:
		Sfx.play3d(game, c, "whiz", randf_range(0.9, 1.1), -2.0)


func _show_laser() -> void:
	if laser == null:
		return
	var from := gun.global_transform * Vector3(R["muzzle"], 0.026, 0.0)
	var to := _aim_point()
	var q := PhysicsRayQueryParameters3D.create(from, from + (to - from).normalized() * 150.0)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = r.position if not r.is_empty() else to
	# 自分の目の前までのばすとまぶしいので、少し手前で止める
	end = from + (end - from) * maxf(0.0, 1.0 - 1.2 / maxf(from.distance_to(end), 1.3))
	var d := from.distance_to(end)
	laser.visible = true
	laser.scale = Vector3(1, 1, d)
	laser.global_position = (from + end) * 0.5
	if d > 0.1:
		laser.look_at(end, Vector3.UP if absf((end - from).normalized().y) < 0.98 else Vector3.RIGHT)


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	anim_t += delta * hs * 2.2
	var k := clampf(hs / 5.0, 0.0, 1.0)
	var sw := sin(anim_t) * k * 0.6
	if legs.size() == 2:
		legs[0].rotation.x = sw
		legs[1].rotation.x = -sw
	if not crouching:
		model.position.y = absf(sin(anim_t)) * 0.03 * k
	# 近くのロボットの足音
	var ph := int(anim_t / PI)
	if ph != _step_phase:
		_step_phase = ph
		if hs > 1.0 and game.player != null and global_position.distance_to(game.player.global_position) < 22.0:
			Sfx.play3d(game, global_position, "step", randf_range(0.8, 0.95), -9.0)


func _update_bar() -> void:
	if bar_fg == null:
		return
	var near: bool = game.player != null and global_position.distance_to(game.player.global_position) < 30.0
	var ally: bool = team == game.player_team
	if not ally:
		# てきのボットの上には なにも出さない（名前・マーク・体力バー）
		tag.visible = false
		bar_bg.visible = false
		bar_fg.visible = false
		return
	tag.visible = alive
	var show_bar: bool = alive and near
	bar_bg.visible = show_bar
	bar_fg.visible = show_bar
	bar_fg.scale.x = maxf(0.001, hp / 100.0)
	var mat := bar_fg.material_override as StandardMaterial3D
	mat.albedo_color = Color(1, 1, 1) if hurt_flash > 0.0 else Mats.team_color(team).lightened(0.2)
	var y := 2.0 - (0.45 if crouching else 0.0)
	bar_bg.position.y = y
	bar_fg.position.y = y
	tag.position.y = y + 0.15


func hear(pos: Vector3) -> void:
	# 近くで銃の音がしたら見に行く
	if not alive or target != null or state == IN_COVER or state == TAKE_COVER:
		return
	if role == "sniper":
		_face(pos, 1.0, 1.0)
		return
	state = HUNT
	agent.target_position = pos


func take_damage(amount: float, attacker, headshot: bool, weapon_name: String) -> void:
	if not alive:
		return
	hp -= amount
	last_hurt = 0.0
	hurt_flash = 1.0
	if attacker != null and is_instance_valid(attacker):
		last_seen = attacker.global_position
		has_last_seen = true
		if target == null:
			_face(attacker.global_position, 1.0, 1.0)  # うたれたらふりむく
			state = HUNT
			agent.target_position = last_seen
		game.report_enemy(team, attacker)
	if hp <= 0.0:
		hp = 0.0
		alive = false
		respawn_t = 4.0
		collision_layer = 0
		velocity = Vector3.ZERO
		tag.visible = false
		Sfx.play3d(game, global_position + Vector3(0, 1.0, 0), "bot_death", randf_range(0.9, 1.1))
		if laser:
			laser.visible = false
		var tw := model.create_tween()
		tw.tween_property(model, "rotation:x", deg_to_rad(-88.0), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(1.2)
		tw.tween_callback(func(): model.visible = false)
		game.on_kill(attacker, self, headshot, weapon_name)
