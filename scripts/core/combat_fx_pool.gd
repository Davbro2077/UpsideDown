class_name CombatFXPool
extends Node3D

const WOOD_SHARD_CAP: int = 64
const FIRE_SHARD_CAP: int = 64
const BLAST_SPHERE_CAP: int = 10
const SHOCK_RING_CAP: int = 14
const FLASH_LIGHT_CAP: int = 6
const DMG_LABEL_CAP: int = 20
const GRENADE_NODE_CAP: int = 10
const DEATH_VOXEL_CAP: int = 96
const GRENADE_GLB_PATH: String = "res://assets/models/blender/plasma_grenade.glb"
const PLAYER_DISSOLVE_SHADER_PATH: String = "res://shaders/player_dissolve.gdshader"

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# MultiMesh wood & fire shards (2 draw calls total for up to 128 flying shards).
var _mm_wood: MultiMesh = null
var _wood_life: PackedFloat32Array = PackedFloat32Array()
var _wood_dur: PackedFloat32Array = PackedFloat32Array()
var _wood_start: PackedVector3Array = PackedVector3Array()
var _wood_end: PackedVector3Array = PackedVector3Array()
var _wood_rot: PackedVector3Array = PackedVector3Array()
var _wood_cursor: int = 0
var _active_wood_count: int = 0

var _mm_fire: MultiMesh = null
var _fire_life: PackedFloat32Array = PackedFloat32Array()
var _fire_dur: PackedFloat32Array = PackedFloat32Array()
var _fire_start: PackedVector3Array = PackedVector3Array()
var _fire_end: PackedVector3Array = PackedVector3Array()
var _fire_rot: PackedVector3Array = PackedVector3Array()
var _fire_cursor: int = 0
var _active_fire_count: int = 0

# MultiMesh death disintegration voxel cubes (1 draw call total for up to 96 glowing voxels).
var _mm_death_voxel: MultiMesh = null
var _voxel_life: PackedFloat32Array = PackedFloat32Array()
var _voxel_dur: PackedFloat32Array = PackedFloat32Array()
var _voxel_start: PackedVector3Array = PackedVector3Array()
var _voxel_end: PackedVector3Array = PackedVector3Array()
var _voxel_axis: PackedVector3Array = PackedVector3Array()
var _voxel_scale: PackedFloat32Array = PackedFloat32Array()
var _voxel_cursor: int = 0
var _active_death_voxel_count: int = 0
var _prewarm_dissolve_mesh: MeshInstance3D = null
var _prewarm_dissolve_timer: float = 0.0

# Pooled blast spheres, shockwave rings, and shadowless flash OmniLight3Ds.
var _blast_pool: Array[Dictionary] = []
var _blast_cursor: int = 0
var _active_blast_count: int = 0

var _ring_pool: Array[Dictionary] = []
var _ring_cursor: int = 0
var _active_ring_count: int = 0

var _flash_pool: Array[Dictionary] = []
var _flash_cursor: int = 0
var _active_flash_count: int = 0

# Pooled floating damage Label3Ds.
var _label_pool: Array[Dictionary] = []
var _label_cursor: int = 0
var _active_label_count: int = 0

# Pooled PlasmaGrenade projectile nodes.
var _grenade_pool: Array[Node3D] = []
var _grenade_in_use: Array[bool] = []
var _grenade_cursor: int = 0

var _zero_xf: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
var _prewarmed: bool = false
var _initialized: bool = false


static func get_or_create(scene_root: Node) -> CombatFXPool:
	if scene_root == null:
		return null
	var cur: Node = scene_root
	while cur != null:
		var existing: CombatFXPool = cur.get_node_or_null("CombatFXPool") as CombatFXPool
		if existing != null and is_instance_valid(existing):
			existing._ensure_initialized()
			return existing
		if cur is Window or cur.get_parent() == null:
			break
		if cur.get_parent() is Window:
			break
		cur = cur.get_parent()
	var pool: CombatFXPool = CombatFXPool.new()
	pool.name = "CombatFXPool"
	var target_root: Node = cur if cur != null else scene_root
	if target_root.is_node_ready():
		target_root.add_child(pool)
	else:
		target_root.call_deferred("add_child", pool)
	pool._ensure_initialized()
	return pool


func _ready() -> void:
	top_level = true
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_rng.randomize()
	_build_shard_multimeshes()
	_build_blast_pools()
	_build_damage_label_pool()
	_build_grenade_pool()


func _build_shard_multimeshes() -> void:
	var huge_aabb: AABB = AABB(Vector3(-95.0, -95.0, -95.0), Vector3(190.0, 190.0, 190.0))

	var wood_mesh: BoxMesh = BoxMesh.new()
	wood_mesh.size = Vector3(0.26, 0.14, 0.22)
	var wood_mat: StandardMaterial3D = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.72, 0.52, 0.30, 1.0)
	wood_mat.roughness = 0.85
	wood_mesh.material = wood_mat

	_mm_wood = MultiMesh.new()
	_mm_wood.transform_format = MultiMesh.TRANSFORM_3D
	_mm_wood.mesh = wood_mesh
	_mm_wood.instance_count = WOOD_SHARD_CAP
	for i: int in range(WOOD_SHARD_CAP):
		_mm_wood.set_instance_transform(i, _zero_xf)

	var mmi_wood: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi_wood.name = "MM_WoodShards"
	mmi_wood.multimesh = _mm_wood
	mmi_wood.custom_aabb = huge_aabb
	mmi_wood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi_wood)

	_wood_life.resize(WOOD_SHARD_CAP)
	_wood_dur.resize(WOOD_SHARD_CAP)
	_wood_start.resize(WOOD_SHARD_CAP)
	_wood_end.resize(WOOD_SHARD_CAP)
	_wood_rot.resize(WOOD_SHARD_CAP)
	_wood_life.fill(0.0)
	_wood_dur.fill(0.48)

	var fire_mesh: BoxMesh = BoxMesh.new()
	fire_mesh.size = Vector3.ONE * 0.24
	var fire_mat: StandardMaterial3D = StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.44, 0.12, 1.0)
	fire_mesh.material = fire_mat

	_mm_fire = MultiMesh.new()
	_mm_fire.transform_format = MultiMesh.TRANSFORM_3D
	_mm_fire.mesh = fire_mesh
	_mm_fire.instance_count = FIRE_SHARD_CAP
	for i: int in range(FIRE_SHARD_CAP):
		_mm_fire.set_instance_transform(i, _zero_xf)

	var mmi_fire: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi_fire.name = "MM_FireShards"
	mmi_fire.multimesh = _mm_fire
	mmi_fire.custom_aabb = huge_aabb
	mmi_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi_fire)

	_fire_life.resize(FIRE_SHARD_CAP)
	_fire_dur.resize(FIRE_SHARD_CAP)
	_fire_start.resize(FIRE_SHARD_CAP)
	_fire_end.resize(FIRE_SHARD_CAP)
	_fire_rot.resize(FIRE_SHARD_CAP)
	_fire_life.fill(0.0)
	_fire_dur.fill(0.50)

	var voxel_mesh: BoxMesh = BoxMesh.new()
	voxel_mesh.size = Vector3(0.11, 0.11, 0.11)
	var voxel_mat: StandardMaterial3D = StandardMaterial3D.new()
	voxel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	voxel_mat.vertex_color_use_as_albedo = true
	voxel_mat.albedo_color = Color(1.6, 1.6, 1.6, 1.0)
	voxel_mesh.material = voxel_mat

	_mm_death_voxel = MultiMesh.new()
	_mm_death_voxel.transform_format = MultiMesh.TRANSFORM_3D
	_mm_death_voxel.use_colors = true
	_mm_death_voxel.mesh = voxel_mesh
	_mm_death_voxel.instance_count = DEATH_VOXEL_CAP
	for i: int in range(DEATH_VOXEL_CAP):
		_mm_death_voxel.set_instance_transform(i, _zero_xf)
		_mm_death_voxel.set_instance_color(i, Color.WHITE)

	var mmi_voxel: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi_voxel.name = "MM_DeathVoxels"
	mmi_voxel.multimesh = _mm_death_voxel
	mmi_voxel.custom_aabb = huge_aabb
	mmi_voxel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi_voxel.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mmi_voxel)

	_voxel_life.resize(DEATH_VOXEL_CAP)
	_voxel_dur.resize(DEATH_VOXEL_CAP)
	_voxel_start.resize(DEATH_VOXEL_CAP)
	_voxel_end.resize(DEATH_VOXEL_CAP)
	_voxel_axis.resize(DEATH_VOXEL_CAP)
	_voxel_scale.resize(DEATH_VOXEL_CAP)
	_voxel_life.fill(0.0)
	_voxel_dur.fill(0.60)
	_voxel_scale.fill(1.0)

	if ResourceLoader.exists(PLAYER_DISSOLVE_SHADER_PATH):
		var d_sh: Shader = load(PLAYER_DISSOLVE_SHADER_PATH) as Shader
		if d_sh != null:
			var d_mat: ShaderMaterial = ShaderMaterial.new()
			d_mat.shader = d_sh
			d_mat.set_shader_parameter("dissolve_amount", 0.5)
			var p_box: BoxMesh = BoxMesh.new()
			p_box.size = Vector3.ONE * 0.008
			_prewarm_dissolve_mesh = MeshInstance3D.new()
			_prewarm_dissolve_mesh.name = "PrewarmDissolveProxy"
			_prewarm_dissolve_mesh.mesh = p_box
			_prewarm_dissolve_mesh.material_override = d_mat
			_prewarm_dissolve_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_prewarm_dissolve_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			_prewarm_dissolve_mesh.visible = false
			add_child(_prewarm_dissolve_mesh)


func _build_blast_pools() -> void:
	var fb_mesh: SphereMesh = SphereMesh.new()
	fb_mesh.radius = 0.72
	fb_mesh.height = 1.44
	fb_mesh.radial_segments = 12
	fb_mesh.rings = 8

	for i: int in range(BLAST_SPHERE_CAP):
		var fb_mat: StandardMaterial3D = StandardMaterial3D.new()
		fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fb_mat.albedo_color = Color(1.0, 0.62, 0.16, 0.0)
		var fb: MeshInstance3D = MeshInstance3D.new()
		fb.name = "BlastSphere_%d" % i
		fb.mesh = fb_mesh
		fb.material_override = fb_mat
		fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fb.visible = false
		add_child(fb)
		_blast_pool.append({
			"mi": fb,
			"mat": fb_mat,
			"life": 0.0,
			"dur": 0.30,
			"target_scale": 4.2,
			"base_a": 0.94,
		})

	var ring_mesh: CylinderMesh = CylinderMesh.new()
	ring_mesh.top_radius = 1.0
	ring_mesh.bottom_radius = 1.0
	ring_mesh.height = 0.11
	ring_mesh.radial_segments = 20

	for i: int in range(SHOCK_RING_CAP):
		var r_mat: StandardMaterial3D = StandardMaterial3D.new()
		r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		r_mat.albedo_color = Color(1.0, 0.88, 0.45, 0.0)
		var ring: MeshInstance3D = MeshInstance3D.new()
		ring.name = "ShockRing_%d" % i
		ring.mesh = ring_mesh
		ring.material_override = r_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_ring_pool.append({
			"mi": ring,
			"mat": r_mat,
			"life": 0.0,
			"dur": 0.32,
			"target_radius": 5.0,
			"height_scale": 1.0,
			"base_a": 0.82,
			"quad_ease": false,
		})

	for i: int in range(FLASH_LIGHT_CAP):
		var flash: OmniLight3D = OmniLight3D.new()
		flash.name = "FlashLight_%d" % i
		flash.light_color = Color(1.0, 0.58, 0.18)
		flash.light_energy = 0.0
		flash.omni_range = 18.0
		flash.shadow_enabled = false
		flash.visible = false
		add_child(flash)
		_flash_pool.append({
			"light": flash,
			"life": 0.0,
			"dur": 0.26,
			"peak_energy": 6.0,
		})


func _build_damage_label_pool() -> void:
	var dmg_font: Font = UIThemeHelper.get_display_font()
	for i: int in range(DMG_LABEL_CAP):
		var lbl: Label3D = Label3D.new()
		lbl.name = "DmgLabel_%d" % i
		if dmg_font != null:
			lbl.font = dmg_font
		lbl.text = "100!"
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.render_priority = 15
		lbl.pixel_size = 0.0082
		lbl.font_size = 42
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.06, 0.08, 0.12, 0.92)
		lbl.visible = false
		add_child(lbl)
		_label_pool.append({
			"lbl": lbl,
			"life": 0.0,
			"dur": 0.52,
			"start_pos": Vector3.ZERO,
			"end_pos": Vector3.ZERO,
			"base_a": 1.0,
		})


func _build_grenade_pool() -> void:
	var packed: PackedScene = load(GRENADE_GLB_PATH) as PackedScene if ResourceLoader.exists(GRENADE_GLB_PATH) else null
	var core_mesh: SphereMesh = SphereMesh.new()
	core_mesh.radius = 0.14
	core_mesh.height = 0.28
	core_mesh.radial_segments = 10
	core_mesh.rings = 6
	var halo_mesh: SphereMesh = SphereMesh.new()
	halo_mesh.radius = 0.24
	halo_mesh.height = 0.48
	halo_mesh.radial_segments = 10
	halo_mesh.rings = 6
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.55, 1.0, 0.85, 1.0)
	var halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.albedo_color = Color(0.22, 0.95, 0.68, 0.36)

	for i: int in range(GRENADE_NODE_CAP):
		var g_root: Node3D = Node3D.new()
		g_root.name = "PooledGrenade_%d" % i
		var built: bool = false
		if packed != null:
			var gm: Node3D = packed.instantiate() as Node3D
			if gm != null:
				_disable_shadows_recursive(gm)
				g_root.add_child(gm)
				built = true
		if not built:
			var core: MeshInstance3D = MeshInstance3D.new()
			core.mesh = core_mesh
			core.material_override = core_mat
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_root.add_child(core)
		var halo: MeshInstance3D = MeshInstance3D.new()
		halo.mesh = halo_mesh
		halo.material_override = halo_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_root.add_child(halo)
		g_root.visible = false
		g_root.set_meta("pool_idx", i)
		add_child(g_root)
		_grenade_pool.append(g_root)
		_grenade_in_use.append(false)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


func _process(delta: float) -> void:
	if _active_wood_count > 0:
		var alive_w: int = 0
		for i: int in range(WOOD_SHARD_CAP):
			var life: float = _wood_life[i]
			if life <= 0.0:
				continue
			life -= delta
			_wood_life[i] = life
			if life <= 0.0:
				_mm_wood.set_instance_transform(i, _zero_xf)
			else:
				alive_w += 1
				var t: float = clampf(1.0 - life / _wood_dur[i], 0.0, 1.0)
				var pos: Vector3 = _wood_start[i].lerp(_wood_end[i], t)
				var rot: Vector3 = _wood_rot[i] * t
				var sc: float = lerpf(1.0, 0.05, t)
				_mm_wood.set_instance_transform(i, Transform3D(Basis.from_euler(rot).scaled(Vector3(sc, sc, sc)), pos))
		_active_wood_count = alive_w

	if _active_fire_count > 0:
		var alive_f: int = 0
		for i: int in range(FIRE_SHARD_CAP):
			var life_f: float = _fire_life[i]
			if life_f <= 0.0:
				continue
			life_f -= delta
			_fire_life[i] = life_f
			if life_f <= 0.0:
				_mm_fire.set_instance_transform(i, _zero_xf)
			else:
				alive_f += 1
				var tf: float = clampf(1.0 - life_f / _fire_dur[i], 0.0, 1.0)
				var pos_f: Vector3 = _fire_start[i].lerp(_fire_end[i], tf)
				var rot_f: Vector3 = _fire_rot[i] * tf
				var sc_f: float = lerpf(1.0, 0.05, tf)
				_mm_fire.set_instance_transform(i, Transform3D(Basis.from_euler(rot_f).scaled(Vector3(sc_f, sc_f, sc_f)), pos_f))
		_active_fire_count = alive_f

	if _active_death_voxel_count > 0 and _mm_death_voxel != null:
		var alive_v: int = 0
		for i: int in range(DEATH_VOXEL_CAP):
			var life_v: float = _voxel_life[i]
			if life_v <= 0.0:
				continue
			life_v -= delta
			_voxel_life[i] = life_v
			if life_v <= 0.0:
				_mm_death_voxel.set_instance_transform(i, _zero_xf)
			else:
				alive_v += 1
				var tv: float = clampf(1.0 - life_v / _voxel_dur[i], 0.0, 1.0)
				var ease_v: float = 1.0 - pow(1.0 - tv, 2.2)
				var pos_v: Vector3 = _voxel_start[i].lerp(_voxel_end[i], ease_v)
				var sc_v: float = maxf(_voxel_scale[i] * (1.0 - tv * tv), 0.005)
				var rot_b: Basis = Basis(_voxel_axis[i], tv * 3.6).scaled(Vector3(sc_v, sc_v, sc_v))
				_mm_death_voxel.set_instance_transform(i, Transform3D(rot_b, pos_v))
		_active_death_voxel_count = alive_v

	if _prewarm_dissolve_timer > 0.0:
		_prewarm_dissolve_timer -= delta
		if _prewarm_dissolve_timer <= 0.0 and _prewarm_dissolve_mesh != null:
			_prewarm_dissolve_mesh.visible = false

	var has_cam: bool = false
	var cam_pos: Vector3 = Vector3.ZERO
	if _active_blast_count > 0 or _active_ring_count > 0:
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			has_cam = true
			cam_pos = cam.global_position

	if _active_blast_count > 0:
		var alive_b: int = 0
		for rec: Dictionary in _blast_pool:
			var life_b: float = float(rec["life"])
			if life_b <= 0.0:
				continue
			life_b -= delta
			rec["life"] = life_b
			var mi: MeshInstance3D = rec["mi"] as MeshInstance3D
			if life_b <= 0.0:
				mi.visible = false
			else:
				alive_b += 1
				var tb: float = clampf(1.0 - life_b / float(rec["dur"]), 0.0, 1.0)
				var sc_b: float = lerpf(1.0, float(rec["target_scale"]), tb)
				mi.scale = Vector3(sc_b, sc_b, sc_b)
				var mat_b: StandardMaterial3D = rec["mat"] as StandardMaterial3D
				var near_fade_b: float = clampf((mi.global_position.distance_to(cam_pos) - 0.80) / 2.4, 0.20, 1.0) if has_cam else 1.0
				var final_a_b: float = float(rec["base_a"]) * (1.0 - tb) * near_fade_b
				mat_b.albedo_color.a = final_a_b
				mi.visible = final_a_b > 0.025
		_active_blast_count = alive_b

	if _active_ring_count > 0:
		var alive_r: int = 0
		for rec_r: Dictionary in _ring_pool:
			var life_r: float = float(rec_r["life"])
			if life_r <= 0.0:
				continue
			life_r -= delta
			rec_r["life"] = life_r
			var mi_r: MeshInstance3D = rec_r["mi"] as MeshInstance3D
			if life_r <= 0.0:
				mi_r.visible = false
			else:
				alive_r += 1
				var tr: float = clampf(1.0 - life_r / float(rec_r["dur"]), 0.0, 1.0)
				var eased: float = (1.0 - (1.0 - tr) * (1.0 - tr)) if bool(rec_r["quad_ease"]) else tr
				var rr: float = lerpf(0.5, float(rec_r["target_radius"]), eased)
				mi_r.scale = Vector3(rr, float(rec_r["height_scale"]), rr)
				var mat_r: StandardMaterial3D = rec_r["mat"] as StandardMaterial3D
				var near_fade_r: float = clampf((mi_r.global_position.distance_to(cam_pos) - 0.80) / 2.4, 0.20, 1.0) if has_cam else 1.0
				var final_a_r: float = float(rec_r["base_a"]) * (1.0 - tr) * near_fade_r
				mat_r.albedo_color.a = final_a_r
				mi_r.visible = final_a_r > 0.025
		_active_ring_count = alive_r

	if _active_flash_count > 0:
		var alive_fl: int = 0
		for rec_fl: Dictionary in _flash_pool:
			var life_fl: float = float(rec_fl["life"])
			if life_fl <= 0.0:
				continue
			life_fl -= delta
			rec_fl["life"] = life_fl
			var light: OmniLight3D = rec_fl["light"] as OmniLight3D
			if life_fl <= 0.0:
				light.visible = false
				light.light_energy = 0.0
			else:
				alive_fl += 1
				var tfl: float = clampf(life_fl / float(rec_fl["dur"]), 0.0, 1.0)
				light.light_energy = float(rec_fl["peak_energy"]) * tfl
		_active_flash_count = alive_fl

	if _active_label_count > 0:
		var alive_l: int = 0
		for rec_l: Dictionary in _label_pool:
			var life_l: float = float(rec_l["life"])
			if life_l <= 0.0:
				continue
			life_l -= delta
			rec_l["life"] = life_l
			var lbl: Label3D = rec_l["lbl"] as Label3D
			if life_l <= 0.0:
				lbl.visible = false
			else:
				alive_l += 1
				var tl: float = clampf(1.0 - life_l / float(rec_l["dur"]), 0.0, 1.0)
				var ease_out: float = 1.0 - (1.0 - tl) * (1.0 - tl)
				lbl.global_position = (rec_l["start_pos"] as Vector3).lerp(rec_l["end_pos"] as Vector3, ease_out)
				lbl.modulate.a = float(rec_l["base_a"]) * (1.0 - tl * tl)
		_active_label_count = alive_l


func spawn_crate_shards(origin: Vector3, up_dir: Vector3, count: int = 8) -> void:
	if _mm_wood == null:
		return
	var start_pt: Vector3 = origin + up_dir * 0.5
	for _i: int in range(count):
		var idx: int = _wood_cursor
		_wood_cursor = (_wood_cursor + 1) % WOOD_SHARD_CAP
		var vel_dir: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		_wood_start[idx] = start_pt
		_wood_end[idx] = origin + (vel_dir + up_dir * 0.85).normalized() * _rng.randf_range(1.5, 3.6)
		_wood_rot[idx] = Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
		_wood_dur[idx] = 0.48
		_wood_life[idx] = 0.48
		_mm_wood.set_instance_transform(idx, Transform3D(Basis.IDENTITY, start_pt))
	_active_wood_count = WOOD_SHARD_CAP


func spawn_fire_shards(center_pos: Vector3, up_dir: Vector3, count: int = 10) -> void:
	if _mm_fire == null:
		return
	for _i: int in range(count):
		var idx: int = _fire_cursor
		_fire_cursor = (_fire_cursor + 1) % FIRE_SHARD_CAP
		var vel_dir: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		_fire_start[idx] = center_pos
		_fire_end[idx] = center_pos + (vel_dir + up_dir * 0.7).normalized() * _rng.randf_range(2.6, 5.8)
		_fire_rot[idx] = Vector3(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 6.0))
		_fire_dur[idx] = 0.50
		_fire_life[idx] = 0.50
		_mm_fire.set_instance_transform(idx, Transform3D(Basis.IDENTITY, center_pos))
	_active_fire_count = FIRE_SHARD_CAP


func _spawn_blast_sphere(pos: Vector3, color_val: Color, target_scale: float, duration: float) -> void:
	if _blast_pool.is_empty():
		return
	var rec: Dictionary = _blast_pool[_blast_cursor]
	_blast_cursor = (_blast_cursor + 1) % _blast_pool.size()
	var mi: MeshInstance3D = rec.get("mi") as MeshInstance3D
	var mat: StandardMaterial3D = rec.get("mat") as StandardMaterial3D
	if mi == null or mat == null or not is_instance_valid(mi):
		return
	mat.albedo_color = color_val
	rec["life"] = duration
	rec["dur"] = duration
	rec["target_scale"] = target_scale
	rec["base_a"] = color_val.a
	mi.global_position = pos
	mi.scale = Vector3.ONE
	mi.visible = true
	_active_blast_count = _blast_pool.size()


func _spawn_shock_ring(pos: Vector3, up_dir: Vector3, color_val: Color, target_radius: float, height_scale: float, duration: float, quad_ease: bool) -> void:
	if _ring_pool.is_empty():
		return
	var rec: Dictionary = _ring_pool[_ring_cursor]
	_ring_cursor = (_ring_cursor + 1) % _ring_pool.size()
	var mi: MeshInstance3D = rec.get("mi") as MeshInstance3D
	var mat: StandardMaterial3D = rec.get("mat") as StandardMaterial3D
	if mi == null or mat == null or not is_instance_valid(mi):
		return
	mat.albedo_color = color_val
	rec["life"] = duration
	rec["dur"] = duration
	rec["target_radius"] = target_radius
	rec["height_scale"] = height_scale
	rec["base_a"] = color_val.a
	rec["quad_ease"] = quad_ease
	var up_n: Vector3 = up_dir.normalized() if up_dir.length_squared() > 0.0001 else Vector3.UP
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up_n).normalized()
	var forward: Vector3 = up_n.cross(right).normalized()
	mi.global_transform = Transform3D(Basis(right, up_n, forward), pos)
	mi.scale = Vector3(0.5, height_scale, 0.5)
	mi.visible = true
	_active_ring_count = _ring_pool.size()


func _spawn_flash_light(pos: Vector3, color_val: Color, peak_energy: float, duration: float) -> void:
	if _flash_pool.is_empty():
		return
	var rec: Dictionary = _flash_pool[_flash_cursor]
	_flash_cursor = (_flash_cursor + 1) % _flash_pool.size()
	var light: OmniLight3D = rec.get("light") as OmniLight3D
	if light == null or not is_instance_valid(light):
		return
	light.light_color = color_val
	light.light_energy = peak_energy
	light.global_position = pos
	light.visible = true
	rec["life"] = duration
	rec["dur"] = duration
	rec["peak_energy"] = peak_energy
	_active_flash_count = _flash_pool.size()


func spawn_explosion_fx(origin: Vector3, up_dir: Vector3, blast_radius: float) -> void:
	var center_pos: Vector3 = origin + up_dir * 0.7
	_spawn_blast_sphere(center_pos, Color(1.0, 0.62, 0.16, 0.94), 4.2, 0.30)
	_spawn_shock_ring(origin + up_dir * 0.35, up_dir, Color(1.0, 0.88, 0.45, 0.80), blast_radius * 0.95, 1.0, 0.32, false)
	_spawn_flash_light(center_pos, Color(1.0, 0.58, 0.18), 6.0, 0.26)
	spawn_fire_shards(center_pos, up_dir, 10)


func spawn_grenade_blast_fx(origin: Vector3, up_dir: Vector3, blast_radius: float) -> void:
	_spawn_blast_sphere(origin + up_dir * 0.4, Color(0.28, 1.0, 0.72, 0.90), 5.0, 0.28)
	_spawn_shock_ring(origin + up_dir * 0.2, up_dir, Color(0.62, 1.0, 0.90, 0.78), blast_radius, 1.0, 0.30, false)
	_spawn_flash_light(origin + up_dir * 0.5, Color(0.32, 1.0, 0.75), 4.5, 0.22)


func spawn_slam_ring_fx(origin: Vector3, up_dir: Vector3, slam_radius: float) -> void:
	_spawn_shock_ring(origin + up_dir * 0.18, up_dir, Color(0.28, 0.96, 1.0, 0.88), slam_radius, 1.2, 0.36, true)


func _emit_death_voxel(start_pos: Vector3, end_pos: Vector3, dur: float, v_scale: float, col: Color) -> void:
	if _mm_death_voxel == null:
		return
	var idx: int = _voxel_cursor
	_voxel_cursor = (_voxel_cursor + 1) % DEATH_VOXEL_CAP
	var ax: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if ax.length_squared() < 0.01:
		ax = Vector3.UP
	else:
		ax = ax.normalized()
	_voxel_start[idx] = start_pos
	_voxel_end[idx] = end_pos
	_voxel_dur[idx] = maxf(dur, 0.05)
	_voxel_life[idx] = _voxel_dur[idx]
	_voxel_axis[idx] = ax
	_voxel_scale[idx] = v_scale
	_mm_death_voxel.set_instance_color(idx, col)
	_mm_death_voxel.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3(v_scale, v_scale, v_scale)), start_pos))
	_active_death_voxel_count = mini(_active_death_voxel_count + 1, DEATH_VOXEL_CAP)


func spawn_player_death_fx(foot_pos: Vector3, up_dir: Vector3, accent_col: Color) -> void:
	_ensure_initialized()
	var up_n: Vector3 = up_dir.normalized() if up_dir.length_squared() > 0.0001 else Vector3.UP
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up_n).normalized()
	var back: Vector3 = right.cross(up_n).normalized()
	var core_col: Color = accent_col.lerp(Color(0.92, 0.98, 1.0, 1.0), 0.45)

	for _i: int in range(26):
		var h: float = _rng.randf_range(0.18, 1.95)
		var ang: float = _rng.randf_range(0.0, TAU)
		var rad: float = _rng.randf_range(0.10, 0.48)
		var radial: Vector3 = right * cos(ang) + back * sin(ang)
		var start_pt: Vector3 = foot_pos + up_n * h + radial * rad
		var drift_out: float = _rng.randf_range(0.45, 1.25)
		var drift_up: float = _rng.randf_range(0.75, 1.85)
		var end_pt: Vector3 = start_pt + radial * drift_out + up_n * drift_up
		var dur: float = _rng.randf_range(0.48, 0.82)
		var sc: float = _rng.randf_range(0.65, 1.35)
		var col: Color = core_col if (_i % 3 == 0) else accent_col
		_emit_death_voxel(start_pt, end_pt, dur, sc, col)

	_spawn_shock_ring(foot_pos + up_n * 0.12, up_n, Color(accent_col.r, accent_col.g, accent_col.b, 0.72), 2.35, 0.35, 0.38, true)
	_spawn_flash_light(foot_pos + up_n * 1.05, accent_col, 2.4, 0.14)


func spawn_first_person_death_fx(cam_xform: Transform3D, accent_col: Color = Color(0.20, 0.92, 1.0, 1.0)) -> void:
	_ensure_initialized()
	var right: Vector3 = cam_xform.basis.x.normalized()
	var up_n: Vector3 = cam_xform.basis.y.normalized()
	var fwd: Vector3 = -cam_xform.basis.z.normalized()
	var core_col: Color = accent_col.lerp(Color(0.92, 0.98, 1.0, 1.0), 0.48)

	for _i: int in range(18):
		var start_pt: Vector3 = (
			cam_xform.origin
			+ fwd * _rng.randf_range(0.42, 0.88)
			+ right * _rng.randf_range(-0.34, 0.38)
			+ up_n * _rng.randf_range(-0.34, 0.12)
		)
		var end_pt: Vector3 = (
			start_pt
			+ fwd * _rng.randf_range(0.10, 0.42)
			+ right * _rng.randf_range(-0.38, 0.38)
			+ up_n * _rng.randf_range(0.24, 0.68)
		)
		var dur: float = _rng.randf_range(0.42, 0.68)
		var sc: float = _rng.randf_range(0.28, 0.56)
		var col: Color = core_col if (_i % 3 == 0) else accent_col
		_emit_death_voxel(start_pt, end_pt, dur, sc, col)


func get_active_death_voxel_count() -> int:
	return _active_death_voxel_count


func spawn_damage_number(world_pos: Vector3, up_dir: Vector3, amount: float, is_crit: bool) -> void:
	if amount < 1.0 or _label_pool.is_empty():
		return
	var rec: Dictionary = _label_pool[_label_cursor]
	_label_cursor = (_label_cursor + 1) % DMG_LABEL_CAP
	var lbl: Label3D = rec["lbl"] as Label3D
	var up_n: Vector3 = up_dir.normalized()
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up_n.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var right: Vector3 = ref_axis.cross(up_n).normalized()
	var start_pos: Vector3 = world_pos + up_n * 0.28 + right * _rng.randf_range(-0.18, 0.18)
	var end_pos: Vector3 = start_pos + up_n * 0.95 + right * _rng.randf_range(-0.22, 0.22)
	var is_big: bool = is_crit or amount >= 95.0
	lbl.text = ("%d!" % int(roundf(amount))) if is_big else ("%d" % int(roundf(amount)))
	lbl.pixel_size = 0.0105 if is_crit else 0.0082
	lbl.modulate = Color(1.0, 0.84, 0.20, 1.0) if is_crit else Color(0.96, 0.98, 1.0, 0.96)
	lbl.global_position = start_pos
	lbl.visible = true
	rec["life"] = 0.52
	rec["dur"] = 0.52
	rec["start_pos"] = start_pos
	rec["end_pos"] = end_pos
	rec["base_a"] = 1.0 if is_crit else 0.96
	_active_label_count = DMG_LABEL_CAP


func acquire_grenade_node(start_pos: Vector3) -> Node3D:
	for step: int in range(GRENADE_NODE_CAP):
		var idx: int = (_grenade_cursor + step) % GRENADE_NODE_CAP
		if not _grenade_in_use[idx]:
			_grenade_in_use[idx] = true
			_grenade_cursor = (idx + 1) % GRENADE_NODE_CAP
			var g_node: Node3D = _grenade_pool[idx]
			g_node.scale = Vector3.ONE
			g_node.global_position = start_pos
			g_node.visible = true
			return g_node
	# Pool saturated: reclaim oldest slot cleanly with zero allocation.
	var fallback_idx: int = _grenade_cursor
	_grenade_cursor = (fallback_idx + 1) % GRENADE_NODE_CAP
	var g_fb: Node3D = _grenade_pool[fallback_idx]
	g_fb.scale = Vector3.ONE
	g_fb.global_position = start_pos
	g_fb.visible = true
	return g_fb


func release_grenade_node(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.visible = false
	if node.has_meta("pool_idx"):
		var idx: int = int(node.get_meta("pool_idx"))
		if idx >= 0 and idx < _grenade_in_use.size():
			_grenade_in_use[idx] = false


func get_active_fx_counts() -> Dictionary:
	var g_used: int = 0
	for used: bool in _grenade_in_use:
		if used:
			g_used += 1
	return {
		"wood": _active_wood_count,
		"fire": _active_fire_count,
		"blast": _active_blast_count,
		"ring": _active_ring_count,
		"flash": _active_flash_count,
		"label": _active_label_count,
		"death_voxel": _active_death_voxel_count,
		"grenade": g_used,
	}


func reset_all_active_fx() -> void:
	for i: int in range(WOOD_SHARD_CAP):
		_wood_life[i] = 0.0
		if _mm_wood != null:
			_mm_wood.set_instance_transform(i, _zero_xf)
	_active_wood_count = 0

	for i: int in range(FIRE_SHARD_CAP):
		_fire_life[i] = 0.0
		if _mm_fire != null:
			_mm_fire.set_instance_transform(i, _zero_xf)
	_active_fire_count = 0

	for i: int in range(DEATH_VOXEL_CAP):
		_voxel_life[i] = 0.0
		if _mm_death_voxel != null:
			_mm_death_voxel.set_instance_transform(i, _zero_xf)
	_active_death_voxel_count = 0
	if _prewarm_dissolve_mesh != null:
		_prewarm_dissolve_mesh.visible = false
	_prewarm_dissolve_timer = 0.0

	for rec: Dictionary in _blast_pool:
		rec["life"] = 0.0
		(rec["mi"] as MeshInstance3D).visible = false
	_active_blast_count = 0

	for rec_r: Dictionary in _ring_pool:
		rec_r["life"] = 0.0
		(rec_r["mi"] as MeshInstance3D).visible = false
	_active_ring_count = 0

	for rec_fl: Dictionary in _flash_pool:
		rec_fl["life"] = 0.0
		var fl: OmniLight3D = rec_fl["light"] as OmniLight3D
		fl.visible = false
		fl.light_energy = 0.0
	_active_flash_count = 0

	for rec_l: Dictionary in _label_pool:
		rec_l["life"] = 0.0
		(rec_l["lbl"] as Label3D).visible = false
	_active_label_count = 0

	for i: int in range(_grenade_pool.size()):
		_grenade_pool[i].visible = false
		_grenade_in_use[i] = false


func prewarm_shaders(cam: Camera3D, weapon_shooter: WeaponShooter, water_sphere: WaterSphere) -> void:
	if _prewarmed or DisplayServer.get_name() == "headless" or cam == null or not is_inside_tree():
		return
	_prewarmed = true

	var cam_fwd: Vector3 = -cam.global_transform.basis.z.normalized()
	var cam_up: Vector3 = cam.global_transform.basis.y.normalized()
	var pt: Vector3 = cam.global_position + cam_fwd * 0.65

	# Warm wood/fire MultiMeshes, blast sphere, shockwave ring, flash light, damage Label3D, and grenade GLB.
	if _mm_wood != null:
		_wood_start[0] = pt
		_wood_end[0] = pt
		_wood_rot[0] = Vector3.ZERO
		_wood_dur[0] = 0.25
		_wood_life[0] = 0.25
		_mm_wood.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.004), pt))
		_active_wood_count = 1
	if _mm_fire != null:
		_fire_start[0] = pt
		_fire_end[0] = pt
		_fire_rot[0] = Vector3.ZERO
		_fire_dur[0] = 0.25
		_fire_life[0] = 0.25
		_mm_fire.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.004), pt))
		_active_fire_count = 1

	_spawn_blast_sphere(pt, Color(1.0, 0.62, 0.16, 0.02), 0.01, 0.25)
	_spawn_shock_ring(pt, cam_up, Color(1.0, 0.88, 0.45, 0.02), 0.02, 0.02, 0.25, false)
	_spawn_flash_light(pt, Color(1.0, 0.58, 0.18), 0.01, 0.25)
	_emit_death_voxel(pt, pt + cam_up * 0.02, 0.06, 0.04, Color(0.20, 0.92, 1.0, 1.0))
	if _prewarm_dissolve_mesh != null:
		_prewarm_dissolve_mesh.global_position = pt
		_prewarm_dissolve_mesh.visible = true
		_prewarm_dissolve_timer = 0.06
	spawn_damage_number(pt, cam_up, 100.0, true)
	var g_warm: Node3D = acquire_grenade_node(pt)
	g_warm.scale = Vector3.ONE * 0.004

	if weapon_shooter != null and weapon_shooter.has_method("prewarm_weapon_fx"):
		weapon_shooter.call("prewarm_weapon_fx", cam.global_position + cam_fwd * 1.4, -cam_fwd)
	if water_sphere != null:
		water_sphere.spawn_splash(pt + cam_fwd * 0.3, cam_up, 0.05)

	# Compile outline & ally X-ray PSOs on tiny one-shot proxies.
	var proxy_root: Node3D = Node3D.new()
	proxy_root.name = "OutlinePrewarmProxies"
	add_child(proxy_root)
	var proxy_mesh: BoxMesh = BoxMesh.new()
	proxy_mesh.size = Vector3.ONE * 0.004
	var shader_paths: Array[String] = [
		"res://shaders/enemy_outline.gdshader",
		"res://shaders/ally_outline.gdshader",
		"res://shaders/ally_xray.gdshader",
	]
	for sp: String in shader_paths:
		if not ResourceLoader.exists(sp):
			continue
		var sh: Shader = load(sp) as Shader
		if sh == null:
			continue
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = sh
		var pmi: MeshInstance3D = MeshInstance3D.new()
		pmi.mesh = proxy_mesh
		pmi.material_override = sm
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		proxy_root.add_child(pmi)
		pmi.global_position = pt

	await RenderingServer.frame_post_draw
	if is_instance_valid(self):
		await RenderingServer.frame_post_draw
	if is_instance_valid(proxy_root):
		proxy_root.queue_free()
	if is_instance_valid(self):
		reset_all_active_fx()
