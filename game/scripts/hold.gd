class_name Hold
## 銃の持ち方（リアルに）
## ・体を少しななめ（左かたを前）にして構える
## ・右手はグリップ、左手は前の持つところ（ハンドガード／ポンプ）をにぎる
## ・ひじを曲げる（2本のほねの IK）。顔はまっすぐ前（ねらう方）を向く

const TWIST := 0.96           # 体のななめ（55°）
const GUN_SCALE := 1.0
const UPPER := 0.29           # かた → ひじ
const FORE := 0.30            # ひじ → 手のひらのまん中
# 銃の中の場所（銃は +X が前・+Y が上）。pos は体から見た銃の場所
const PTS := {
	"AR_Rifle": {"pos": Vector3(-0.17, 1.37, -0.34), "grip": Vector3(-0.08, -0.10, 0.0), "sup": Vector3(0.28, -0.03, 0.0)},
	"Shotgun": {"pos": Vector3(-0.15, 1.40, -0.40), "grip": Vector3(-0.15, -0.10, 0.0), "sup": Vector3(0.26, -0.05, 0.0)},
	"Sniper": {"pos": Vector3(-0.16, 1.40, -0.43), "grip": Vector3(-0.07, -0.10, 0.0), "sup": Vector3(0.22, -0.05, 0.0)},
	"Knife": {"pos": Vector3(-0.2, 1.1, -0.38), "grip": Vector3(-0.07, 0.0, 0.0), "sup": Vector3.ZERO},
}
# 一人称（自分の画面）で、手からひじへの向き（カメラから見て）
const FP_BACK_R := Vector3(0.3, -0.75, 0.6)
const FP_BACK_L := Vector3(-0.4, -0.65, 0.5)


static func point(node: Node3D, target: Vector3) -> void:
	# node（関節が中心）の下向き（-Y）を target（世界の位置）に向ける
	if node == null:
		return
	var parent_basis: Basis = (node.get_parent() as Node3D).global_transform.basis.orthonormalized()
	var d: Vector3 = target - node.global_position
	if d.length() < 0.001:
		return
	node.basis = Basis(Quaternion(Vector3.DOWN, (parent_basis.inverse() * d).normalized()))


static func ik(upper: Node3D, fore: Node3D, target: Vector3, pole: Vector3) -> void:
	# かた（upper）・ひじ（fore）を曲げて、手を target にとどかせる
	if upper == null:
		return
	if fore == null:
		point(upper, target)
		return
	var s: Vector3 = upper.global_position
	var to: Vector3 = target - s
	var dir := to.normalized()
	var d := clampf(to.length(), absf(UPPER - FORE) + 0.02, UPPER + FORE - 0.003)
	var cos_a := clampf((UPPER * UPPER + d * d - FORE * FORE) / (2.0 * UPPER * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var pd: Vector3 = pole - s
	pd = pd - dir * pd.dot(dir)
	if pd.length() < 0.001:
		pd = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	pd = pd.normalized()
	var elbow: Vector3 = s + dir * UPPER * cos_a + pd * UPPER * sin_a
	point(upper, elbow)
	point(fore, s + dir * d)


static func legs(model: Node3D, sw: float, crouch: bool) -> void:
	# 歩く：ふとももをふって、うしろにある足はひざを曲げる。しゃがむ：ひざを大きく曲げる
	for side in [["L", 1.0], ["R", -1.0]]:
		var l := model.find_child("Bot_Leg" + side[0], true, false) as Node3D
		var s := model.find_child("Bot_Shin" + side[0], true, false) as Node3D
		if l == null:
			continue
		var a: float = sw * side[1]
		if crouch:
			l.rotation.x = 1.15 + a * 0.3
			if s:
				s.rotation.x = -1.75
		else:
			l.rotation.x = a
			if s:
				s.rotation.x = -maxf(0.0, -a) * 1.5 - 0.06 - absf(a) * 0.15


static func relax(model: Node3D) -> void:
	# ロビーなど：うでを下ろして、ひじを少しだけ曲げる
	for side in [["L", 1.0], ["R", -1.0]]:
		var a := model.find_child("Bot_Arm" + side[0], true, false) as Node3D
		var f := model.find_child("Bot_ForeArm" + side[0], true, false) as Node3D
		if a:
			a.rotation = Vector3(0.05, 0.0, side[1] * 0.07)
		if f:
			f.rotation = Vector3(-0.18, 0.0, 0.0)


static func pose(model: Node3D, gun: Node3D, wid: String) -> void:
	# 三人称（ボット・オンラインの人）の持ち方。model と gun は もうツリーの中にあること
	var p: Dictionary = PTS.get(wid, PTS["AR_Rifle"])
	var body := model.get_parent() as Node3D
	var arm_r := model.find_child("Bot_ArmR", true, false) as Node3D
	var arm_l := model.find_child("Bot_ArmL", true, false) as Node3D
	var fore_r := model.find_child("Bot_ForeArmR", true, false) as Node3D
	var fore_l := model.find_child("Bot_ForeArmL", true, false) as Node3D
	var head := model.find_child("Bot_Head", true, false) as Node3D
	var knife := wid == "Knife"
	model.rotation = Vector3(0.0, TWIST * (0.5 if knife else 1.0), 0.0)
	if head:
		head.rotation.y = -model.rotation.y
	var aim: Transform3D = body.global_transform
	var gb := Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * GUN_SCALE)
	if knife:
		gb = Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.FORWARD, deg_to_rad(-25.0))
	var gun_global: Transform3D = aim * Transform3D(gb, p["pos"])
	gun.global_transform = gun_global
	# ひじは下と外がわへ
	var b := aim.basis
	if arm_r:
		ik(arm_r, fore_r, gun_global * (p["grip"] as Vector3), arm_r.global_position + b * Vector3(-0.35, -0.8, 0.25))
	if knife:
		if arm_l:
			ik(arm_l, fore_l, aim * Vector3(0.2, 1.05, -0.28), arm_l.global_position + b * Vector3(0.4, -0.8, 0.1))
	elif arm_l:
		ik(arm_l, fore_l, gun_global * (p["sup"] as Vector3), arm_l.global_position + b * Vector3(0.25, -0.9, 0.0))


static func fp_arms(weapon: Node3D, char_id: String, team: String, wid: String) -> void:
	# 一人称：自分のキャラの「ひじから先」を出して、銃をにぎらせる（weapon は holder の子で、ツリーの中）
	var src := Chars.make(char_id)
	Mats.apply_bot(src, team, false)
	var p: Dictionary = PTS.get(wid, PTS["AR_Rifle"])
	var cam_basis: Basis = (weapon.get_parent() as Node3D).global_transform.basis.orthonormalized()
	var hands := [["Bot_ForeArmR", "Bot_ArmR", p["grip"], FP_BACK_R]]
	if wid != "Knife":
		hands.append(["Bot_ForeArmL", "Bot_ArmL", p["sup"], FP_BACK_L])
	for h in hands:
		var a := src.find_child(h[0], true, false) as MeshInstance3D
		if a == null:
			a = src.find_child(h[1], true, false) as MeshInstance3D
		if a == null:
			continue
		var arm := MeshInstance3D.new()
		arm.mesh = a.mesh
		for i in a.mesh.get_surface_count():
			var m: Material = a.get_surface_override_material(i)
			if m != null:
				m = m.duplicate()
				m.next_pass = null
				if m is StandardMaterial3D:
					# 画面のすぐ前なので、明るくなりすぎないように少し暗く
					var sm := m as StandardMaterial3D
					sm.albedo_color = sm.albedo_color.darkened(0.55)
					sm.metallic = 0.0
					sm.emission_energy_multiplier *= 0.3
					sm.roughness = 0.9
				arm.set_surface_override_material(i, m)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.layers = 3
		weapon.add_child(arm)
		var hand_world: Vector3 = weapon.global_transform * (h[2] as Vector3)
		var back: Vector3 = cam_basis * (h[3] as Vector3).normalized()
		arm.global_position = hand_world + back * FORE
		point(arm, hand_world)
	src.free()
