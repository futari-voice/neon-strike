class_name Player
extends CharacterBody3D
## プレイヤー（自分）：移動・視点・4つの武器

const BASE_FOV := 75.0
const WEAPONS := [
	{"id": "AR_Rifle", "name": "アサルトライフル", "short": "AR", "sound": "ar", "dmg": 24.0, "rate": 0.1, "mag": 30, "reload": 2.0,
		"spread": 1.8, "ads_spread": 0.35, "pellets": 1, "range": 150.0, "auto": true, "ads_fov": 55.0, "kick": 0.9,
		"hold": Vector3(0.17, -0.175, -0.3), "ads": Vector3(0.0, -0.0945, -0.115), "muzzle": 0.66},
	{"id": "Shotgun", "name": "ショットガン", "short": "SG", "sound": "shotgun", "dmg": 13.0, "rate": 0.85, "mag": 6, "reload": 2.4,
		"spread": 5.5, "ads_spread": 3.8, "pellets": 9, "range": 45.0, "auto": false, "ads_fov": 62.0, "kick": 4.0,
		"hold": Vector3(0.19, -0.18, -0.28), "ads": Vector3(0.0, -0.049, -0.22), "muzzle": 0.64},
	{"id": "Sniper", "name": "スナイパーライフル", "short": "SR", "sound": "sniper", "dmg": 110.0, "rate": 1.3, "mag": 5, "reload": 2.8,
		"spread": 6.0, "ads_spread": 0.0, "pellets": 1, "range": 300.0, "auto": false, "ads_fov": 18.0, "kick": 6.0,
		"hold": Vector3(0.2, -0.2, -0.32), "ads": Vector3(0.0, -0.098, -0.16), "muzzle": 0.845, "scope": true},
	{"id": "Knife", "name": "ナイフ", "short": "KNIFE", "sound": "knife", "dmg": 55.0, "rate": 0.45, "mag": 0, "reload": 0.0,
		"spread": 0.0, "ads_spread": 0.0, "pellets": 1, "range": 2.6, "auto": true, "ads_fov": 75.0, "kick": 0.0,
		"hold": Vector3(0.16, -0.15, -0.3), "ads": Vector3(0.16, -0.15, -0.3), "muzzle": 0.2, "melee": true},
]

var game: Node
var team := "blue"
var display_name := "YOU"
var hp := 100.0
var alive := true
var crouching := false
var aiming := false

var head: Node3D
var cam: Camera3D
var holder: Node3D
var shadow_body: Rig
var fp_rig: Rig
var models: Array = []
var ammo: Array = []
var cur := 0
var fire_cd := 0.0
var reloading := 0.0
var pitch := 0.0
var recoil := 0.0
var kick_z := 0.0
var swing := 0.0
var bob_t := 0.0
var last_hurt := 10.0
var _mouse_look := Vector2.ZERO
var step_dist := 0.0
var fall_speed := 0.0
var was_floor := true
const RELOAD_SFX := {"AR_Rifle": "ar_reload", "Shotgun": "shotgun_reload", "Sniper": "sniper_reload"}


func setup(g: Node) -> void:
	game = g
	add_to_group("actor")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	floor_snap_length = 0.3
	# 自分の体（影だけ見える）
	shadow_body = Chars.make(Settings.character)
	Mats.apply_bot(shadow_body, team)
	for mi in shadow_body.meshes():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow_body)
	head = Node3D.new()
	head.position.y = 1.62
	add_child(head)
	cam = Camera3D.new()
	cam.fov = BASE_FOV
	cam.near = 0.03
	cam.far = 400.0
	head.add_child(cam)
	cam.current = true
	holder = Node3D.new()
	cam.add_child(holder)
	# 手に持った武器だけを照らすライト（街の明るさは変えない）
	var vl := OmniLight3D.new()
	vl.light_cull_mask = 2
	vl.light_energy = 0.7
	vl.omni_range = 1.6
	vl.light_color = Color(0.85, 0.9, 1.0)
	vl.position = Vector3(0.25, 0.25, 0.05)
	cam.add_child(vl)
	var vl2 := OmniLight3D.new()
	vl2.light_cull_mask = 2
	vl2.light_energy = 0.18
	vl2.omni_range = 1.2
	vl2.light_color = Color(0.7, 0.5, 1.0)
	vl2.position = Vector3(-0.3, -0.05, -0.4)
	cam.add_child(vl2)
	for w in WEAPONS:
		var m: Node3D = load("res://assets/%s.fbx" % w["id"]).instantiate()
		Mats.apply_skin(m, Settings.skin_for(w["id"]))
		m.rotation_degrees.y = 90.0
		if w["id"] == "Knife":
			var fwd := Vector3(-0.25, 0.35, -1.0).normalized()
			m.basis = Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.UP, PI / 2.0)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.layers = 3
		holder.add_child(m)
		m.visible = false
		models.append(m)
		ammo.append(w["mag"])
	fp_rig = Hold.fp_rig(cam, Settings.character, team)
	_select(0, true)


func respawn_at(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation = Vector3(0, yaw, 0)
	pitch = 0.0
	recoil = 0.0
	velocity = Vector3.ZERO
	hp = 100.0
	alive = true
	last_hurt = 10.0
	reloading = 0.0
	for i in WEAPONS.size():
		ammo[i] = WEAPONS[i]["mag"]
	head.rotation = Vector3.ZERO
	holder.visible = true
	_select(0, true)


func is_headshot(pos: Vector3) -> bool:
	return pos.y > global_position.y + head.position.y - 0.18


func _unhandled_input(e: InputEvent) -> void:
	if Settings.is_mobile or game == null:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_look += e.relative
	elif e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and game.running and not get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select((cur + 3) % 4)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select((cur + 1) % 4)


func _physics_process(delta: float) -> void:
	if game == null:
		return
	if not alive or not game.running:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= 20.0 * delta
		move_and_slide()
		if not alive:
			head.rotation.z = lerpf(head.rotation.z, 0.5, delta * 3.0)
			head.position.y = lerpf(head.position.y, 0.4, delta * 3.0)
		return
	var t = game.hud.touch if game.hud.touch_enabled else null
	# 視点
	var look := _mouse_look
	_mouse_look = Vector2.ZERO
	if t != null:
		look += t.take_look()
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.15:
		look += rs * 900.0 * delta
	var sens := Settings.sensitivity * (cam.fov / BASE_FOV)
	var assist := _aim_assist(delta, t != null or rs.length() > 0.15)
	if assist != Vector2.ZERO:
		sens *= 0.6
		rotate_y(assist.x)
		pitch = clampf(pitch + assist.y, -1.5, 1.5)
	rotate_y(-look.x * 0.0025 * sens)
	pitch = clampf(pitch - look.y * 0.0025 * sens, -1.5, 1.5)
	head.rotation.x = pitch + deg_to_rad(recoil)
	recoil = move_toward(recoil, 0.0, delta * 10.0)
	# 移動
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if t != null:
		iv += t.move_vec
	iv = iv.limit_length(1.0)
	crouching = Input.is_action_pressed("crouch") or (t != null and t.crouch_on)
	var sprint: bool = Input.is_action_pressed("sprint") or (t != null and t.move_vec.length() > 0.95)
	var speed := 6.0
	if crouching:
		speed = 3.0
	elif aiming:
		speed = 3.5
	elif sprint and iv.y < -0.3:
		speed = 8.5
	var dir := transform.basis * Vector3(iv.x, 0.0, iv.y)
	var accel := 12.0 if is_on_floor() else 3.0
	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(accel * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(accel * delta, 0.0, 1.0))
	if is_on_floor():
		if Input.is_action_just_pressed("jump") or (t != null and t.take("jump")):
			velocity.y = 7.0
			Sfx.play(self, "jump", randf_range(0.95, 1.05), -6.0)
	else:
		velocity.y -= 20.0 * delta
	fall_speed = velocity.y
	move_and_slide()
	# 足音・着地の音
	var on_floor := is_on_floor()
	if on_floor and not was_floor and fall_speed < -6.0:
		Sfx.play(self, "land", 1.0, -4.0)
	was_floor = on_floor
	var hspd := Vector2(velocity.x, velocity.z).length()
	if on_floor and hspd > 1.0:
		step_dist += hspd * delta
		if step_dist > (2.3 if speed > 7.0 else 1.9):
			step_dist = 0.0
			Sfx.play(self, "step", randf_range(0.9, 1.1), -16.0 if crouching else -7.0)
	head.position.y = lerpf(head.position.y, 1.05 if crouching else 1.62, clampf(10.0 * delta, 0.0, 1.0))
	if shadow_body:
		shadow_body.move(velocity, crouching, delta)
	head.rotation.z = 0.0
	_weapon_logic(delta, t)
	last_hurt += delta
	if last_hurt > 4.0 and hp < 100.0:
		hp = minf(100.0, hp + 25.0 * delta)
	if global_position.y < -20.0:
		take_damage(999.0, null, false, "")


func _aim_assist(delta: float, active: bool) -> Vector2:
	# スマホとコントローラーだけ：照準の近くの敵に、少しだけ吸いつく
	if not active or not Settings.aim_assist:
		return Vector2.ZERO
	var fwd := -cam.global_basis.z
	var best = null
	var best_dot := cos(deg_to_rad(6.0))
	for a in get_tree().get_nodes_in_group("bot"):
		if a.team == team or not a.alive:
			continue
		var to: Vector3 = a.global_position + Vector3(0, 1.1, 0) - cam.global_position
		if to.length() > 60.0:
			continue
		var d := fwd.dot(to.normalized())
		if d > best_dot:
			best_dot = d
			best = a
	if best == null:
		return Vector2.ZERO
	var to: Vector3 = (best.global_position + Vector3(0, 1.1, 0) - cam.global_position).normalized()
	var local := global_basis.inverse() * to
	var want_yaw := atan2(-local.x, -local.z)
	var want_pitch := asin(clampf(to.y, -1.0, 1.0)) - pitch
	var k := 2.5 * delta
	return Vector2(clampf(want_yaw, -k, k) * 0.5, clampf(want_pitch, -k, k) * 0.5)


func _weapon_logic(delta: float, t) -> void:
	var w: Dictionary = WEAPONS[cur]
	fire_cd -= delta
	for i in 4:
		if Input.is_action_just_pressed("weapon%d" % (i + 1)):
			_select(i)
	if t != null and t.take("switch"):
		_select((cur + 1) % 4)
	w = WEAPONS[cur]
	if Input.is_action_just_pressed("reload") or (t != null and t.take("reload")):
		_start_reload()
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			ammo[cur] = w["mag"]
	var want_aim: bool = Input.is_action_pressed("aim") or (t != null and t.aim_on)
	aiming = want_aim and reloading <= 0.0 and not w.get("melee", false)
	var firing: bool
	if w["auto"]:
		firing = Input.is_action_pressed("fire")
	else:
		firing = Input.is_action_just_pressed("fire")
	if t != null and t.fire_held:
		firing = true
	if firing and fire_cd <= 0.0 and reloading <= 0.0:
		if w.get("melee", false):
			_melee(w)
		elif ammo[cur] > 0:
			_shoot(w)
		else:
			Sfx.play(self, "empty", 1.0, -4.0)
			fire_cd = 0.3
			_start_reload()
	# 照準の先に敵がいるか
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 150.0)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	game.hud.crosshair.enemy = not hit.is_empty() and hit.collider != null and hit.collider.is_in_group("actor") and hit.collider.team != team
	# ズーム
	var target_fov: float = w["ads_fov"] if aiming else BASE_FOV
	cam.fov = lerpf(cam.fov, target_fov, clampf(14.0 * delta, 0.0, 1.0))
	var scoped: bool = aiming and w.get("scope", false) and cam.fov < 30.0
	models[cur].visible = not scoped
	game.hud.set_scope(scoped)
	# 武器のゆれ
	var hv := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hv > 0.5:
		bob_t += delta * hv * 1.6
	var bob := Vector3(sin(bob_t) * 0.012, absf(cos(bob_t)) * 0.012, 0.0) * (0.25 if aiming else 1.0)
	var base: Vector3 = w["ads"] if aiming else w["hold"]
	if reloading > 0.0:
		base += Vector3(0.0, -0.12, 0.05)
	holder.position = holder.position.lerp(base + bob + Vector3(0.0, 0.0, kick_z), clampf(16.0 * delta, 0.0, 1.0))
	kick_z = move_toward(kick_z, 0.0, delta * 0.5)
	swing = move_toward(swing, 0.0, delta * 4.0)
	var rz := deg_to_rad(30.0) if reloading > 0.0 else 0.0
	holder.rotation.z = lerpf(holder.rotation.z, rz, clampf(10.0 * delta, 0.0, 1.0))
	holder.rotation.y = sin(swing * PI) * 0.9
	holder.rotation.x = sin(swing * PI) * -0.4


func _select(i: int, force := false) -> void:
	if i == cur and not force:
		return
	if not force:
		Sfx.play(self, "switch", 1.0, -6.0)
	cur = i
	reloading = 0.0
	for j in models.size():
		models[j].visible = (j == i)
	if fp_rig:
		fp_rig.gun = models[i]
		fp_rig.wid = WEAPONS[i]["id"]
		fp_rig.armed = true
	holder.position = WEAPONS[i]["hold"] + Vector3(0.0, -0.25, 0.0)
	fire_cd = 0.25


func _start_reload() -> void:
	var w: Dictionary = WEAPONS[cur]
	if w.get("melee", false) or reloading > 0.0 or ammo[cur] >= w["mag"]:
		return
	reloading = w["reload"]
	Sfx.play(self, RELOAD_SFX.get(w["id"], "ar_reload"), 1.0, -3.0)


func _shoot(w: Dictionary) -> void:
	fire_cd = w["rate"]
	ammo[cur] -= 1
	var spread: float = w["ads_spread"] if aiming else w["spread"]
	if not is_on_floor():
		spread += 2.0
	if crouching:
		spread *= 0.7
	var space := get_world_3d().direct_space_state
	var origin := cam.global_position
	var muzzle := holder.global_transform * Vector3(0.0, 0.025, -w["muzzle"])
	var hit_any := false
	var head_any := false
	var first_end := origin - cam.global_basis.z * 50.0
	for p in int(w["pellets"]):
		var dir := -cam.global_basis.z
		dir = dir.rotated(cam.global_basis.x, deg_to_rad(randf_range(-spread, spread) * 0.5))
		dir = dir.rotated(cam.global_basis.y, deg_to_rad(randf_range(-spread, spread) * 0.5))
		var to: Vector3 = origin + dir * w["range"]
		var q := PhysicsRayQueryParameters3D.create(origin, to)
		q.exclude = [get_rid()]
		var r := space.intersect_ray(q)
		var end := to
		if not r.is_empty():
			end = r.position
			var c = r.collider
			if c != null and c.is_in_group("actor") and c.team != team and c.alive:
				var hs: bool = c.is_headshot(r.position)
				var dmg: float = w["dmg"]
				if w["id"] == "Shotgun":
					dmg *= clampf(1.3 - origin.distance_to(end) / 30.0, 0.3, 1.0)
				if hs:
					dmg *= 2.0
				c.take_damage(dmg, self, hs, w["short"])
				hit_any = true
				head_any = head_any or hs
				FX.sparks(game, end, r.normal, Mats.team_color(c.team).lightened(0.4))
			else:
				FX.sparks(game, end, r.normal)
				if p == 0 and origin.distance_to(end) < 40.0:
					Sfx.play3d(game, end, "impact", randf_range(0.9, 1.15), -10.0)
		if p == 0:
			first_end = end
		if p < 3:
			FX.tracer(game, muzzle, end)
	if hit_any:
		game.hud.hitmarker(head_any)
	if game.online:
		game.send_fx(muzzle, first_end, w["sound"], team)
	FX.flash(holder, Vector3(0.0, 0.025, -w["muzzle"]))
	Sfx.play(self, w["sound"], randf_range(0.96, 1.04), -3.0)
	if w["id"] == "Shotgun" or w["id"] == "Sniper":
		var follow: String = "shotgun_pump" if w["id"] == "Shotgun" else "sniper_bolt"
		get_tree().create_timer(0.32 if w["id"] == "Shotgun" else 0.4).timeout.connect(func():
			if alive and cur < WEAPONS.size() and WEAPONS[cur]["id"] == w["id"]:
				Sfx.play(self, follow, 1.0, -4.0))
	game.make_noise(team, global_position)
	recoil += w["kick"] * (0.5 if aiming else 1.0)
	pitch += deg_to_rad(w["kick"]) * 0.15
	kick_z = 0.04
	game.hud.pulse_crosshair()


func _melee(w: Dictionary) -> void:
	fire_cd = w["rate"]
	swing = 1.0
	Sfx.play(self, "knife")
	var fwd := -cam.global_basis.z
	for a in get_tree().get_nodes_in_group("actor"):
		if a == self or a.team == team or not a.alive:
			continue
		var to: Vector3 = a.global_position + Vector3(0, 1.0, 0) - cam.global_position
		if to.length() < w["range"] and to.normalized().dot(fwd) > 0.5:
			var back: bool = (-a.global_basis.z).dot(-global_basis.z) > 0.5
			a.take_damage(w["dmg"] * (2.0 if back else 1.0), self, false, w["short"])
			Sfx.play(self, "knife_hit", randf_range(0.95, 1.05))
			game.hud.hitmarker(back)
			FX.sparks(game, a.global_position + Vector3(0, 1.2, 0), -fwd, Mats.team_color(a.team).lightened(0.4))
			break


func take_damage(amount: float, attacker, headshot: bool, weapon_name: String) -> void:
	if not alive:
		return
	hp -= amount
	last_hurt = 0.0
	game.hud.hurt(amount, attacker)
	if hp <= 0.0:
		hp = 0.0
		alive = false
		holder.visible = false
		game.hud.set_scope(false)
		game.on_kill(attacker, self, headshot, weapon_name)
