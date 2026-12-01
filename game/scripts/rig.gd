class_name Rig
extends Node3D
## アニメつきのキャラ（Quaternius の CC0 モデル）
##  ・足と体は 本物のアニメ（止まる・歩く・走る・横走り・うしろ走り・やられる）
##  ・うでは IK で 銃のグリップと ハンドガードを にぎる（RigIK）
##  ・しゃがむときは こしを下げて ひざを曲げる（RigIK）

const A := "CharacterArmature|"
const LOOPS := ["Idle", "Idle_Gun", "Idle_Neutral", "Idle_Gun_Pointing", "Run", "Run_Back", "Run_Left", "Run_Right", "Walk", "Run_Shoot"]
const RUN_SPEED := 5.2      # Run アニメが ちょうどよく見える速さ（m/s）
const WALK_SPEED := 1.7
# 銃の場所（キャラから見て。+X が右・-Z が前）。銃のモデルは +X が銃口なので Y で 90° 回す
const GUN_AT := {
	"AR_Rifle": Vector3(0.11, 1.33, -0.30),
	"Shotgun": Vector3(0.11, 1.33, -0.34),
	"Sniper": Vector3(0.11, 1.35, -0.36),
	"Knife": Vector3(0.20, 1.02, -0.34),
}
const SHOULDER := Vector3(0.17, 1.42, -0.02)

var model: Node3D
var skel: Skeleton3D
var ap: AnimationPlayer
var ik: RigIK
var gun: Node3D
var wid := "AR_Rifle"
var armed := false
var dead := false
var crouch := 0.0
var crouch_on := false
var pitch := 0.0
var cur := ""
var fp := false             # 一人称（うでだけ見せる）


static func make(file: String) -> Rig:
	var r := Rig.new()
	r.name = "Rig"
	r.model = load(file).instantiate()
	r.model.rotation.y = PI     # モデルは +Z が前なので、ゲームの前（-Z）に向ける
	r.add_child(r.model)
	r.skel = r.model.find_child("Skeleton3D", true, false)
	r.ap = r.model.find_child("AnimationPlayer", true, false)
	for nm in LOOPS:
		if r.ap.has_animation(A + nm):
			r.ap.get_animation(A + nm).loop_mode = Animation.LOOP_LINEAR
	if r.ap.has_animation(A + "Death"):
		r.ap.get_animation(A + "Death").loop_mode = Animation.LOOP_NONE
	r.ik = RigIK.new()
	r.ik.rig = r
	r.skel.add_child(r.ik)
	# アニメのあとに IK が動くように、AnimationPlayer は物理ではなく ふつうのフレームで
	r.play("Idle")
	return r


func play(nm: String, blend := 0.18, spd := 1.0) -> void:
	if ap == null:
		return
	ap.speed_scale = spd
	if cur == nm:
		return
	cur = nm
	if ap.has_animation(A + nm):
		ap.play(A + nm, blend)


## 銃を持たせる（gun はどこの子でもよい。Rig の子にする）
func set_gun(g: Node3D, weapon_id: String) -> void:
	if gun != null and gun != g and is_instance_valid(gun):
		gun.queue_free()
	gun = g
	wid = weapon_id
	armed = g != null
	if g == null:
		return
	if g.get_parent() != self:
		if g.get_parent():
			g.get_parent().remove_child(g)
		add_child(g)
	_place_gun()
	if not dead:
		cur = ""
		play("Idle_Gun")


func _place_gun() -> void:
	if gun == null:
		return
	var at: Vector3 = GUN_AT.get(wid, GUN_AT["AR_Rifle"])
	var gb := Basis(Vector3.UP, PI / 2.0)
	if wid == "Knife":
		gb = Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.FORWARD, deg_to_rad(-25.0))
	var base := Transform3D(gb, at)
	# うつ向き・上向き（かたを中心に回す）
	var piv := Transform3D(Basis(Vector3.RIGHT, pitch), SHOULDER) * Transform3D(Basis(), -SHOULDER)
	var drop := Vector3(0, -0.42 * crouch, 0)
	gun.transform = Transform3D(Basis(), drop) * piv * base


## 銃を持たない（ロビーなど）
func relax() -> void:
	if gun != null and is_instance_valid(gun):
		gun.queue_free()
	gun = null
	armed = false
	cur = ""
	play("Idle")


## 動き方からアニメをえらぶ（vel は世界の速さ）
func move(vel: Vector3, crouching: bool, _delta: float) -> void:
	crouch_on = crouching
	if dead:
		return
	var local: Vector3 = global_transform.basis.orthonormalized().inverse() * vel
	local.y = 0.0
	var sp := local.length()
	if sp < 0.35:
		play("Idle_Gun" if armed else "Idle", 0.22)
		return
	var fwd := -local.z
	var side := local.x
	var nm := "Run"
	var k := clampf(sp / RUN_SPEED, 0.55, 1.35)
	if absf(side) > absf(fwd) * 1.15:
		nm = "Run_Right" if side > 0.0 else "Run_Left"
	elif fwd < 0.0:
		nm = "Run_Back"
	elif sp < 2.6 or crouching:
		nm = "Walk"
		k = clampf(sp / WALK_SPEED, 0.6, 1.5)
	play(nm, 0.16, k)


func _process(delta: float) -> void:
	crouch = move_toward(crouch, 1.0 if crouch_on and not dead else 0.0, delta * 5.0)
	if armed and not fp:
		_place_gun()


func die() -> void:
	dead = true
	cur = ""
	play("Death", 0.08)
	if gun:
		gun.visible = false


func revive() -> void:
	dead = false
	crouch = 0.0
	crouch_on = false
	if gun:
		gun.visible = true
	cur = ""
	play("Idle_Gun" if armed else "Idle", 0.0)


## 影だけ・一人称などで メッシュの見え方をまとめて変える
func meshes() -> Array:
	return model.find_children("*", "MeshInstance3D", true, false)


static var _arm_cache := {}

## 一人称用：体のメッシュから「うで・手」の三角形だけを 取り出して 出す（ほかは かくす）
func arms_only() -> Array:
	var out := []
	for mi in meshes():
		mi.visible = false
	for mi in meshes():
		if mi.mesh == null or mi.skin == null:
			continue
		var key := str(mi.mesh.get_instance_id())
		if not _arm_cache.has(key):
			_arm_cache[key] = _cut_arms(mi.mesh, mi.skin)
		var am: ArrayMesh = _arm_cache[key]
		if am == null or am.get_surface_count() == 0:
			continue
		var a := MeshInstance3D.new()
		a.name = String(mi.name) + "_Arms"
		a.mesh = am
		a.skin = mi.skin
		mi.get_parent().add_child(a)
		a.skeleton = a.get_path_to(skel)
		a.transform = mi.transform
		for i in am.get_surface_count():
			var src: int = am.surface_get_name(i).to_int()
			var m: Material = mi.get_surface_override_material(src)
			if m == null:
				m = mi.mesh.surface_get_material(src)
			a.set_surface_override_material(i, m)
		out.append(a)
	return out


func _cut_arms(mesh: Mesh, skin: Skin) -> ArrayMesh:
	var arm_binds := {}
	for i in skin.get_bind_count():
		var nm := String(skin.get_bind_name(i))
		if nm == "" and skin.get_bind_bone(i) >= 0:
			nm = skel.get_bone_name(skin.get_bind_bone(i))
		for key in ["UpperArm", "LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb"]:
			if nm.begins_with(key):
				arm_binds[i] = true
	var am := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var nv: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if nv == 0 or bones.size() == 0:
			continue
		var bpv: int = bones.size() / nv
		var is_arm := PackedByteArray()
		is_arm.resize(nv)
		for v in nv:
			var w := 0.0
			for k in bpv:
				if arm_binds.has(bones[v * bpv + k]):
					w += wts[v * bpv + k]
			is_arm[v] = 1 if w >= 0.5 else 0
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(nv))
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if is_arm[idx[t]] == 1 and is_arm[idx[t + 1]] == 1 and is_arm[idx[t + 2]] == 1:
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		if keep.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		var fmt: int = mesh.surface_get_format(s)
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		am.surface_set_name(am.get_surface_count() - 1, str(s))
	return am
