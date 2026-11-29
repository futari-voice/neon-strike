class_name Avatar
extends CharacterBody3D
## オンラインのほかのプレイヤー（またはホストが動かすボット）を画面に出すための「人形」
## 位置はネットから届き、なめらかに動かす。撃たれたら持ち主にダメージを送る。

var game: Node
var net_id := ""      # 人間ならプレイヤーID、ボットならボットID
var is_bot := false
var team := "red"
var display_name := ""
var role := "rifle"
var skins := {}
var weapon_idx := 0
var hp := 100.0
var alive := true
var crouching := false
var spotted_t := 0.0
var hurt_flash := 0.0

var model: Node3D
var gun: Node3D
var gun_id := ""
var legs: Array = []
var col: CollisionShape3D
var cap: CapsuleShape3D
var tag: Label3D
var bar_bg: MeshInstance3D
var bar_fg: MeshInstance3D

var target_pos := Vector3.ZERO
var target_yaw := 0.0
var last_pos := Vector3.ZERO
var anim_t := 0.0
var has_state := false
var _step_phase := 0


func setup(g: Node, id: String, nm: String, t: String, bot: bool, skin_str := "", r := "rifle") -> void:
	game = g
	net_id = id
	display_name = nm
	team = t
	is_bot = bot
	role = r
	skins = parse_skins(skin_str)
	add_to_group("actor")
	add_to_group("bot")
	col = CollisionShape3D.new()
	cap = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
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
	_make_tag()
	_set_weapon(0)


static func parse_skins(s: String) -> Dictionary:
	var d := {}
	for part in s.split(",", false):
		var kv := part.split(":")
		if kv.size() == 2 and Mats.SKIN_DEFS.has(kv[1]):
			d[kv[0]] = kv[1]
	return d


func _set_weapon(i: int) -> void:
	var wid: String
	if is_bot:
		wid = {"rifle": "AR_Rifle", "rusher": "Shotgun", "sniper": "Sniper"}.get(role, "AR_Rifle")
	else:
		wid = Player.WEAPONS[clampi(i, 0, 3)]["id"]
	if wid == gun_id:
		return
	gun_id = wid
	if gun:
		gun.queue_free()
	gun = load("res://assets/%s.fbx" % wid).instantiate()
	Mats.apply_skin(gun, skins.get(wid, skins.get("all", "Default")))
	model.add_child(gun)
	gun.position = Vector3(-0.12, 1.28, -0.36)
	gun.rotation_degrees.y = 90.0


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
	tag.no_depth_test = not enemy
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


func apply_state(pos: Vector3, yaw: float, crouch: bool, is_alive: bool, new_hp: float, weapon: int) -> void:
	target_pos = pos
	target_yaw = yaw
	if not has_state:
		global_position = pos
		rotation.y = yaw
		last_pos = pos
		has_state = true
	if crouch != crouching:
		crouching = crouch
		cap.height = 1.25 if crouch else 1.8
		col.position.y = 0.625 if crouch else 0.9
		for l in legs:
			l.scale.y = 0.55 if crouch else 1.0
	hp = new_hp
	if is_alive != alive:
		_set_alive(is_alive)
	if not is_bot and weapon != weapon_idx:
		weapon_idx = weapon
		_set_weapon(weapon)


func _set_alive(v: bool) -> void:
	alive = v
	collision_layer = 1 if v else 0
	tag.visible = v and not (is_bot and team != game.player_team)
	if v:
		model.rotation = Vector3.ZERO
		model.visible = true
		global_position = target_pos
	else:
		Sfx.play3d(game, global_position + Vector3(0, 1.0, 0), "bot_death", randf_range(0.9, 1.1))
		var tw := model.create_tween()
		tw.tween_property(model, "rotation:x", deg_to_rad(-88.0), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(1.2)
		tw.tween_callback(func():
			if not alive:
				model.visible = false)


func is_headshot(pos: Vector3) -> bool:
	return pos.y > global_position.y + (1.1 if crouching else 1.5)


func hear(_pos: Vector3) -> void:
	pass


func take_damage(amount: float, attacker, headshot: bool, weapon_name: String) -> void:
	if not alive:
		return
	hurt_flash = 1.0
	game.send_damage(self, amount, attacker, headshot, weapon_name)


func _physics_process(delta: float) -> void:
	spotted_t -= delta
	hurt_flash = maxf(0.0, hurt_flash - delta * 3.0)
	if not has_state:
		return
	var prev := global_position
	if alive:
		if global_position.distance_to(target_pos) > 6.0:
			global_position = target_pos
		else:
			global_position = global_position.lerp(target_pos, clampf(14.0 * delta, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(14.0 * delta, 0.0, 1.0))
	var v := (global_position - prev) / maxf(delta, 0.001)
	velocity = velocity.lerp(v, 0.3)
	# 歩くアニメーション
	var hs := Vector2(velocity.x, velocity.z).length()
	anim_t += delta * hs * 2.2
	var k := clampf(hs / 5.0, 0.0, 1.0)
	var sw := sin(anim_t) * k * 0.6
	if legs.size() == 2:
		legs[0].rotation.x = sw
		legs[1].rotation.x = -sw
	model.position.y = (-0.4 if crouching else absf(sin(anim_t)) * 0.03 * k)
	var ph := int(anim_t / PI)
	if ph != _step_phase:
		_step_phase = ph
		if hs > 1.0 and game.player != null and global_position.distance_to(game.player.global_position) < 22.0:
			Sfx.play3d(game, global_position, "step", randf_range(0.8, 0.95), -9.0)
	# 名前と体力バー
	var near: bool = game.player != null and global_position.distance_to(game.player.global_position) < 30.0
	var ally: bool = team == game.player_team
	if is_bot and not ally:
		# てきのボットの上には なにも出さない（名前・マーク・体力バー）
		tag.visible = false
		bar_bg.visible = false
		bar_fg.visible = false
		return
	tag.visible = alive and (ally or spotted_t > 0.0 or near)
	if not ally:
		tag.text = "▼ " + display_name if spotted_t > 0.0 else display_name
	var show_bar: bool = alive and near and (hp < 99.0 or ally)
	bar_bg.visible = show_bar
	bar_fg.visible = show_bar
	bar_fg.scale.x = maxf(0.001, hp / 100.0)
	(bar_fg.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1) if hurt_flash > 0.0 else Mats.team_color(team).lightened(0.2)
	var y := 2.0 - (0.45 if crouching else 0.0)
	bar_bg.position.y = y
	bar_fg.position.y = y
	tag.position.y = y + 0.15
