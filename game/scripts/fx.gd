class_name FX
extends RefCounted
## 演出：弾のすじ（トレーサー）、火花、マズルフラッシュ

static var _mats := {}
static var _spark_mesh: QuadMesh
static var _flash_mesh: SphereMesh


static func _unshaded(c: Color, energy: float) -> StandardMaterial3D:
	var key := c.to_html() + str(energy)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c * energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_mats[key] = m
	return m


static func tracer(parent: Node, from: Vector3, to: Vector3, color := Color(1.0, 0.8, 0.45)) -> void:
	var d := from.distance_to(to)
	if d < 0.6:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.014, 0.014, d)
	mi.mesh = bm
	mi.material_override = _unshaded(color, 3.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = (from + to) * 0.5
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.look_at(to, up)
	var tw := mi.create_tween()
	tw.tween_interval(0.045)
	tw.tween_callback(mi.queue_free)


static func sparks(parent: Node, pos: Vector3, normal: Vector3, color := Color(1.0, 0.65, 0.25)) -> void:
	if _spark_mesh == null:
		_spark_mesh = QuadMesh.new()
		_spark_mesh.size = Vector2(0.035, 0.035)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.mesh = _spark_mesh
	var m := _unshaded(color, 3.0).duplicate()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	p.material_override = m
	p.direction = normal if normal.length() > 0.1 else Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos + normal * 0.02
	p.emitting = true
	p.finished.connect(p.queue_free)


static func flash(parent: Node3D, local_pos: Vector3, color := Color(1.0, 0.75, 0.4), light := true) -> void:
	if _flash_mesh == null:
		_flash_mesh = SphereMesh.new()
		_flash_mesh.radius = 0.04
		_flash_mesh.height = 0.08
		_flash_mesh.radial_segments = 8
		_flash_mesh.rings = 4
	var s := MeshInstance3D.new()
	s.mesh = _flash_mesh
	s.material_override = _unshaded(color, 4.0)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.scale = Vector3(1.0, 1.0, 2.2) * randf_range(0.8, 1.3)
	parent.add_child(s)
	s.position = local_pos
	if light:
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = 3.0
		l.omni_range = 5.0
		s.add_child(l)
	var tw := s.create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(s.queue_free)
