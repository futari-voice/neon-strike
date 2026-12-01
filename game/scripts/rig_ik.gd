class_name RigIK
extends SkeletonModifier3D
## アニメのあとで 骨を少しなおす
##  1) しゃがむ：こしを下げて、足の場所はそのままに ひざを曲げる
##  2) 銃を持つ：上半身を少しひねる・頭は前を向く・両手で銃をにぎる（2本の骨の IK）

var rig: Rig
var b := {}
const TWIST := 0.55          # 上半身のひねり（約30°、左かたが前）
# 手首の向き（銃から見た向き。銃は +X が銃口・+Y が上・+Z が右）
# 骨の +Y が 指の向き、+Z が 手の甲（手のひらは -Z）
static var FINGER_R := Vector3(0.35, -1.0, -0.15)  # 右手：指は グリップにそって 下・少し前
static var BACK_R := Vector3(0.0, 0.15, 1.0)       # 右手：手の甲は 右がわ（手のひらが グリップを右からつつむ）
static var FINGER_L := Vector3(0.2, 0.0, 1.0)    # 左手：指は 銃の下から 右へ回りこむ
static var BACK_L := Vector3(0.0, -1.0, 0.0)      # 左手：手の甲は 下（手のひらが 上で 銃をささえる）
static var CURL := 0.95                            # 指の曲げ（ラジアン）
# 手首は 銃の まん中ではなく 横・うしろにずらす（手のひらが 銃にそうように）
static var WRIST_R := Vector3(-0.035, 0.02, 0.04)
static var WRIST_L := Vector3(0.07, -0.075, -0.012)


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["Hips", "Abdomen", "Torso", "Chest", "Neck", "Head",
			"UpperArm.L", "LowerArm.L", "Wrist.L", "UpperArm.R", "LowerArm.R", "Wrist.R",
			"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]:
		b[n] = sk.find_bone(n)
	for s in ["L", "R"]:
		var f := []
		for fn in ["Index", "Middle", "Ring", "Pinky"]:
			for k in [1, 2, 3]:
				var i := sk.find_bone("%s%d.%s" % [fn, k, s])
				if i >= 0:
					f.append(i)
		b["fingers." + s] = f
		var th := []
		for k in [1, 2, 3]:
			var i := sk.find_bone("Thumb%d.%s" % [k, s])
			if i >= 0:
				th.append(i)
		b["thumb." + s] = th


func _process_modification() -> void:
	var sk := get_skeleton()
	if rig == null or sk == null or b.is_empty():
		return
	var to_sk: Transform3D = sk.global_transform.affine_inverse()
	var up: Vector3 = (to_sk.basis * Vector3.UP).normalized()
	if rig.crouch > 0.01 and not rig.dead:
		_crouch(sk, to_sk)
	if rig.dead or not rig.armed or rig.gun == null or not rig.gun.visible:
		return
	var knife: bool = rig.wid == "Knife"
	var tw: float = 0.0 if rig.fp else TWIST * (0.4 if knife else 1.0)
	_rot(sk, b["Abdomen"], Quaternion(up, tw * 0.3))
	_rot(sk, b["Torso"], Quaternion(up, tw * 0.3))
	_rot(sk, b["Chest"], Quaternion(up, tw * 0.4))
	# うつむき・見上げ（体も少し）
	var right: Vector3 = (to_sk.basis * rig.global_transform.basis.x).normalized()
	_rot(sk, b["Chest"], Quaternion(right, rig.pitch * 0.35))
	_rot(sk, b["Neck"], Quaternion(up, -tw * 0.5))
	_rot(sk, b["Head"], Quaternion(up, -tw * 0.5))
	_rot(sk, b["Head"], Quaternion(right, rig.pitch * 0.5))
	var gt: Transform3D = rig.gun.global_transform
	var p: Dictionary = Hold.PTS.get(rig.wid, Hold.PTS["AR_Rifle"])
	var rb: Basis = rig.global_transform.basis
	var gb: Basis = to_sk.basis * gt.basis.orthonormalized()
	# 右手：グリップ。ひじは 下・外がわ・少しうしろ
	var sh_r: Vector3 = sk.get_bone_global_pose(b["UpperArm.R"]).origin
	_two_bone(sk, b["UpperArm.R"], b["LowerArm.R"], b["Wrist.R"], to_sk * (gt * ((p["grip"] as Vector3) + WRIST_R)),
		sh_r + to_sk.basis * (rb * Vector3(0.45, -0.75, 0.2)))
	_hand(sk, b["Wrist.R"], gb * FINGER_R, gb * BACK_R)
	_curl(sk, "R", CURL)
	if knife and rig.fp:
		return
	if knife:
		_two_bone(sk, b["UpperArm.L"], b["LowerArm.L"], b["Wrist.L"], to_sk * (rig.global_transform * Vector3(-0.18, 1.05, -0.25)),
			sk.get_bone_global_pose(b["UpperArm.L"]).origin + to_sk.basis * (rb * Vector3(-0.4, -0.8, 0.1)))
		return
	# 左手：ハンドガード／ポンプの下。ひじは 下・内がわ
	var sh_l: Vector3 = sk.get_bone_global_pose(b["UpperArm.L"]).origin
	_two_bone(sk, b["UpperArm.L"], b["LowerArm.L"], b["Wrist.L"], to_sk * (gt * ((p["sup"] as Vector3) + WRIST_L)),
		sh_l + to_sk.basis * (rb * Vector3(-0.2, -0.9, 0.1)))
	_hand(sk, b["Wrist.L"], gb * FINGER_L, gb * BACK_L)
	_curl(sk, "L", CURL * 0.9)


func _rot(sk: Skeleton3D, bi: int, q: Quaternion) -> void:
	if bi < 0:
		return
	var t := sk.get_bone_global_pose(bi)
	sk.set_bone_global_pose(bi, Transform3D(Basis(q) * t.basis, t.origin))


## 2本の骨（u→l→w）を曲げて、w を target にとどかせる。ひじ（ひざ）は pole のほうへ
func _two_bone(sk: Skeleton3D, u: int, l: int, w: int, target: Vector3, pole: Vector3) -> void:
	if u < 0 or l < 0 or w < 0:
		return
	var tu := sk.get_bone_global_pose(u)
	var tl := sk.get_bone_global_pose(l)
	var tw := sk.get_bone_global_pose(w)
	var a := tu.origin
	var l1 := a.distance_to(tl.origin)
	var l2 := tl.origin.distance_to(tw.origin)
	if l1 < 1e-6 or l2 < 1e-6:
		return
	var to := target - a
	var d := clampf(to.length(), absf(l1 - l2) + 1e-6, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sa := sqrt(maxf(0.0, 1.0 - ca * ca))
	var pd := pole - a
	pd = pd - dir * pd.dot(dir)
	if pd.length() < 1e-6:
		return
	pd = pd.normalized()
	var e := a + dir * l1 * ca + pd * l1 * sa
	var q1 := Quaternion((tl.origin - a).normalized(), (e - a).normalized())
	sk.set_bone_global_pose(u, Transform3D(Basis(q1) * tu.basis, a))
	tl = sk.get_bone_global_pose(l)
	tw = sk.get_bone_global_pose(w)
	var want := a + dir * d
	var v1 := (tw.origin - tl.origin).normalized()
	var v2 := (want - tl.origin).normalized()
	if v1.dot(v2) < 0.99999:
		sk.set_bone_global_pose(l, Transform3D(Basis(Quaternion(v1, v2)) * tl.basis, tl.origin))


## 手首の向き：骨の +Y を指の向きに、+Z を 手の甲の向きにする
func _hand(sk: Skeleton3D, w: int, finger: Vector3, back: Vector3) -> void:
	if w < 0:
		return
	var t := sk.get_bone_global_pose(w)
	var y := finger.normalized()
	var z := (back - y * back.dot(y)).normalized()
	var x := y.cross(z).normalized()
	var s := t.basis.get_scale()
	sk.set_bone_global_pose(w, Transform3D(Basis(x * s.x, y * s.y, z * s.z), t.origin))


## 指を 手のひら（-Z）のほうへ 曲げる（骨の +X を軸に マイナスへ回す）
func _curl(sk: Skeleton3D, side: String, amt: float) -> void:
	var fs: Array = b.get("fingers." + side, [])
	for j in fs.size():
		# 1つめ（手のひらの中の骨）は少しだけ、2・3つめを しっかり曲げる
		var w: float = [0.12, 0.75, 0.6][j % 3]
		var rest := sk.get_bone_rest(fs[j]).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(fs[j], rest * Quaternion(Vector3.RIGHT, -amt * w))
	var th: Array = b.get("thumb." + side, [])
	for k in th.size():
		var rest := sk.get_bone_rest(th[k]).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(th[k], rest * Quaternion(Vector3.RIGHT, -amt * 0.3))


func _crouch(sk: Skeleton3D, to_sk: Transform3D) -> void:
	var k: float = rig.crouch
	var feet := {}
	for s in ["L", "R"]:
		if b["Foot." + s] >= 0:
			feet[s] = sk.get_bone_global_pose(b["Foot." + s])
	var th := sk.get_bone_global_pose(b["Hips"])
	var dv: Vector3 = to_sk.basis * Vector3(0, -0.42 * k, 0)
	var fwd: Vector3 = to_sk.basis * (rig.global_transform.basis * Vector3(0, 0, -1))
	sk.set_bone_global_pose(b["Hips"], Transform3D(th.basis, th.origin + dv - fwd.normalized() * fwd.length() * 0.05 * k))
	for s in feet:
		var knee_dir: Vector3 = fwd.normalized() * fwd.length() + (to_sk.basis * Vector3.UP) * 0.2
		var a: Vector3 = sk.get_bone_global_pose(b["UpperLeg." + s]).origin
		_two_bone(sk, b["UpperLeg." + s], b["LowerLeg." + s], b["Foot." + s], feet[s].origin, a + knee_dir)
		var nf := sk.get_bone_global_pose(b["Foot." + s])
		sk.set_bone_global_pose(b["Foot." + s], Transform3D(feet[s].basis, nf.origin))
