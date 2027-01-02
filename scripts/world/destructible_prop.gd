class_name DestructibleProp
extends StaticBody3D

enum PropKind {
	SUPPLY_CRATE,
	EXPLOSIVE_BARREL,
}

signal destroyed(prop: DestructibleProp, kind: int, world_pos: Vector3, up_dir: Vector3)
signal hit_reported(prop_id: int, damage: float)

var prop_id: int = 0
var network_controlled: bool = false
var kind: int = PropKind.SUPPLY_CRATE
var asset_path: String = ""
var resource_pool: Dictionary = {}
var target_height: float = 1.05
var max_hp: float = 50.0
var blast_radius: float = 7.5
var last_attacker_peer_id: int = 0

var _hp: float = 50.0
var _destroyed: bool = false
var _chain_queued: bool = false
var _visual_root: Node3D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

static var _merged_prop_cache: Dictionary = {}
static var _blast_shape_cache: Dictionary = {}
static var _fallback_box_cache: Dictionary = {}
static var _fallback_cyl_cache: Dictionary = {}


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	_rng.randomize()
	_hp = max_hp
	_build_prop()


func on_hit(damage: float, _hit_pos: Vector3, _hit_normal: Vector3, attacker_peer_id: int = 0) -> void:
	if _destroyed:
		return

	if attacker_peer_id > 0:
		last_attacker_peer_id = attacker_peer_id
	if _visual_root != null:
		_visual_root.scale = Vector3(1.08, 0.92, 1.08)
		var tween: Tween = create_tween()
		tween.tween_property(_visual_root, "scale", Vector3.ONE, 0.11)
	if network_controlled:
		hit_reported.emit(prop_id, damage)
		return
	_hp -= damage
	if _hp <= 0.0:
		_detonate()


func force_detonate_visual(apply_local_blast: bool = false) -> void:
	if _destroyed:
		return
	_destroyed = true

	var origin: Vector3 = global_position
	var up_dir: Vector3 = global_transform.basis.y.normalized()

	if kind == PropKind.EXPLOSIVE_BARREL:
		_spawn_explosion_fx(origin, up_dir)
		if apply_local_blast:
			_apply_blast_damage(origin, up_dir)
	else:
		_spawn_crate_shards(origin, up_dir)

	if apply_local_blast:
		destroyed.emit(self, kind, origin, up_dir)
	queue_free()


func trigger_chain_detonation(delay: float = 0.14) -> void:
	if _destroyed or _chain_queued or network_controlled:
		return
	_chain_queued = true
	var timer: SceneTreeTimer = get_tree().create_timer(delay)
	timer.timeout.connect(_on_chain_timer)


func _on_chain_timer() -> void:
	if not _destroyed and is_inside_tree():
		_detonate()


func _detonate() -> void:
	if _destroyed:
		return
	_destroyed = true

	var origin: Vector3 = global_position
	var up_dir: Vector3 = global_transform.basis.y.normalized()

	if kind == PropKind.EXPLOSIVE_BARREL:
		_spawn_explosion_fx(origin, up_dir)
		_apply_blast_damage(origin, up_dir)
	else:
		_spawn_crate_shards(origin, up_dir)

	destroyed.emit(self, kind, origin, up_dir)
	queue_free()


func _build_prop() -> void:
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)

	var aabb: AABB = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.0, 0.8))
	var built_from_glb: bool = false
	var cached_convex: Array = []

	if asset_path != "" and ResourceLoader.exists(asset_path):
		var cache_key: String = "%s|%d|%.3f" % [asset_path, kind, target_height]
		var entry: Dictionary = {}
		if _merged_prop_cache.has(cache_key):
			entry = _merged_prop_cache[cache_key] as Dictionary
		else:
			entry = _build_merged_prop_entry(asset_path, kind == PropKind.EXPLOSIVE_BARREL, target_height)
			if not entry.is_empty():
				_merged_prop_cache[cache_key] = entry
		if not entry.is_empty():
			var merged_mesh: ArrayMesh = entry["mesh"] as ArrayMesh
			var prop_mi: MeshInstance3D = MeshInstance3D.new()
			prop_mi.name = "PropMesh"
			prop_mi.mesh = merged_mesh
			prop_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			prop_mi.visibility_range_end = 0.0
			_visual_root.add_child(prop_mi)
			aabb = entry["aabb"] as AABB
			cached_convex = entry["convex"] as Array
			built_from_glb = true

	if not built_from_glb:
		var fallback_mi: MeshInstance3D = MeshInstance3D.new()
		fallback_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		fallback_mi.visibility_range_end = 0.0
		var fallback_mat: StandardMaterial3D = StandardMaterial3D.new()
		if kind == PropKind.EXPLOSIVE_BARREL:
			var cyl_key: String = "%.3f" % target_height
			var cyl_m: CylinderMesh = _fallback_cyl_cache.get(cyl_key) as CylinderMesh
			if cyl_m == null:
				cyl_m = CylinderMesh.new()
				cyl_m.top_radius = target_height * 0.31
				cyl_m.bottom_radius = target_height * 0.31
				cyl_m.height = target_height
				cyl_m.radial_segments = 12
				_fallback_cyl_cache[cyl_key] = cyl_m
			fallback_mi.mesh = cyl_m
			fallback_mat.albedo_color = Color(0.90, 0.22, 0.14)
			fallback_mat.metallic = 0.15
			fallback_mat.roughness = 0.62
			aabb = AABB(
				Vector3(-cyl_m.top_radius, 0.0, -cyl_m.top_radius),
				Vector3(cyl_m.top_radius * 2.0, target_height, cyl_m.top_radius * 2.0)
			)
		else:
			var box_key: String = "%.3f" % target_height
			var box_m: BoxMesh = _fallback_box_cache.get(box_key) as BoxMesh
			if box_m == null:
				box_m = BoxMesh.new()
				box_m.size = Vector3(target_height * 1.05, target_height, target_height * 0.90)
				_fallback_box_cache[box_key] = box_m
			fallback_mi.mesh = box_m
			fallback_mat.albedo_color = Color(0.66, 0.48, 0.28)
			fallback_mat.metallic = 0.0
			fallback_mat.roughness = 0.84
			aabb = AABB(
				Vector3(-box_m.size.x * 0.5, 0.0, -box_m.size.z * 0.5),
				box_m.size
			)
		fallback_mi.material_override = fallback_mat
		fallback_mi.position = Vector3(0.0, target_height * 0.5, 0.0)
		_visual_root.add_child(fallback_mi)

		if kind == PropKind.EXPLOSIVE_BARREL:
			var band_radius: float = maxf(aabb.size.x, aabb.size.z) * 0.525
			var band_mesh: CylinderMesh = resource_pool["band_mesh"] as CylinderMesh if resource_pool.has("band_mesh") else null
			var band_mat: StandardMaterial3D = resource_pool["band_mat"] as StandardMaterial3D if resource_pool.has("band_mat") else null
			var band: MeshInstance3D = MeshInstance3D.new()
			if band_mesh != null:
				band.mesh = band_mesh
				band.scale = Vector3(band_radius, target_height * 0.14, band_radius)
			else:
				var bm: CylinderMesh = CylinderMesh.new()
				bm.top_radius = band_radius
				bm.bottom_radius = band_radius
				bm.height = target_height * 0.14
				bm.radial_segments = 12
				band.mesh = bm
			if band_mat == null:
				band_mat = StandardMaterial3D.new()
				band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				band_mat.albedo_color = Color(1.0, 0.72, 0.14)
			band.material_override = band_mat
			band.position = Vector3(0.0, target_height * 0.52, 0.0)
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			band.visibility_range_end = 0.0
			_visual_root.add_child(band)

	# Attach exact 1:1 per-mesh ConvexPolygonShape3D matching the 3D prop model.
	var added_convex: bool = false
	if built_from_glb and not cached_convex.is_empty():
		for e_var: Variant in cached_convex:
			var entry_c: Dictionary = e_var as Dictionary
			var c_col: CollisionShape3D = CollisionShape3D.new()
			c_col.shape = entry_c["shape"] as Shape3D
			c_col.transform = entry_c["xform"] as Transform3D
			add_child(c_col)
			added_convex = true

	if not added_convex:
		var col: CollisionShape3D = CollisionShape3D.new()
		if kind == PropKind.EXPLOSIVE_BARREL:
			var cyl_shape: CylinderShape3D = CylinderShape3D.new()
			cyl_shape.radius = maxf(aabb.size.x, aabb.size.z) * 0.52
			cyl_shape.height = maxf(aabb.size.y, 0.4)
			col.shape = cyl_shape
		else:
			var box_shape: BoxShape3D = BoxShape3D.new()
			box_shape.size = Vector3(
				maxf(aabb.size.x, 0.4),
				maxf(aabb.size.y, 0.4),
				maxf(aabb.size.z, 0.4)
			)
			col.shape = box_shape
		col.position = Vector3(0.0, aabb.size.y * 0.5, 0.0)
		add_child(col)


func _build_merged_prop_entry(glb_path: String, is_barrel: bool, desired_h: float) -> Dictionary:
	var packed: PackedScene = null
	if resource_pool.has("packed") and (resource_pool["packed"] as Dictionary).has(glb_path):
		packed = (resource_pool["packed"] as Dictionary)[glb_path] as PackedScene
	else:
		packed = load(glb_path) as PackedScene
		if packed != null and resource_pool.has("packed"):
			(resource_pool["packed"] as Dictionary)[glb_path] = packed
	if packed == null:
		return {}

	var temp_root: Node3D = Node3D.new()
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		temp_root.free()
		return {}
	temp_root.add_child(model)
	_fix_materials(model, is_barrel, glb_path)

	var raw_aabb: AABB
	if resource_pool.has("aabb") and (resource_pool["aabb"] as Dictionary).has(glb_path):
		raw_aabb = (resource_pool["aabb"] as Dictionary)[glb_path] as AABB
	else:
		raw_aabb = _compute_model_aabb(model)
		if resource_pool.has("aabb"):
			(resource_pool["aabb"] as Dictionary)[glb_path] = raw_aabb
	var raw_h: float = maxf(raw_aabb.size.y, 0.05)
	var model_scale: float = desired_h / raw_h
	model.scale = Vector3.ONE * model_scale
	var center: Vector3 = (raw_aabb.position + raw_aabb.size * 0.5) * model_scale
	var model_offset: Vector3 = Vector3(-center.x, -raw_aabb.position.y * model_scale, -center.z)
	model.position = model_offset
	var aabb: AABB = AABB(
		Vector3(-raw_aabb.size.x * model_scale * 0.5, 0.0, -raw_aabb.size.z * model_scale * 0.5),
		raw_aabb.size * model_scale
	)

	var convex_cache: Dictionary = resource_pool["convex_cache"] as Dictionary if resource_pool.has("convex_cache") else {}
	var raw_convex: Array
	if convex_cache.has(glb_path):
		raw_convex = convex_cache[glb_path] as Array
	else:
		raw_convex = _build_convex_entries(model)
		if resource_pool.has("convex_cache"):
			convex_cache[glb_path] = raw_convex
	var scaled_convex: Array = []
	for e_var: Variant in raw_convex:
		var e: Dictionary = e_var as Dictionary
		var rel_xf: Transform3D = e["xform"] as Transform3D
		scaled_convex.append({
			"shape": e["shape"] as Shape3D,
			"xform": Transform3D(rel_xf.basis.scaled(Vector3.ONE * model_scale), model_offset + rel_xf.origin * model_scale),
		})

	if is_barrel:
		var band_radius: float = maxf(aabb.size.x, aabb.size.z) * 0.525
		var collar_packed: PackedScene = resource_pool["collar_packed"] as PackedScene if resource_pool.has("collar_packed") else null
		if collar_packed == null and ResourceLoader.exists("res://assets/models/blender/explosive_collar.glb"):
			collar_packed = load("res://assets/models/blender/explosive_collar.glb") as PackedScene
		var placed_collar: bool = false
		if collar_packed != null:
			var collar: Node3D = collar_packed.instantiate() as Node3D
			if collar != null:
				collar.scale = Vector3(band_radius, desired_h * 0.85, band_radius)
				collar.position = Vector3(0.0, desired_h * 0.52, 0.0)
				_fix_materials(collar, false, "res://assets/models/blender/explosive_collar.glb")
				temp_root.add_child(collar)
				placed_collar = true
		if not placed_collar:
			var band_mesh: CylinderMesh = resource_pool["band_mesh"] as CylinderMesh if resource_pool.has("band_mesh") else null
			var band_mat: StandardMaterial3D = resource_pool["band_mat"] as StandardMaterial3D if resource_pool.has("band_mat") else null
			var band: MeshInstance3D = MeshInstance3D.new()
			if band_mesh != null:
				band.mesh = band_mesh
				band.scale = Vector3(band_radius, desired_h * 0.14, band_radius)
			else:
				var bm: CylinderMesh = CylinderMesh.new()
				bm.top_radius = band_radius
				bm.bottom_radius = band_radius
				bm.height = desired_h * 0.14
				bm.radial_segments = 12
				band.mesh = bm
			if band_mat == null:
				band_mat = StandardMaterial3D.new()
				band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				band_mat.albedo_color = Color(1.0, 0.72, 0.14)
			band.material_override = band_mat
			band.position = Vector3(0.0, desired_h * 0.52, 0.0)
			temp_root.add_child(band)

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(temp_root, meshes)
	var surf_batches: Dictionary = {}
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var xf: Transform3D = _rel_transform(temp_root, mi)
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			var m_key: int = mat.get_instance_id() if mat != null else 0
			if not surf_batches.has(m_key):
				var st_new: SurfaceTool = SurfaceTool.new()
				st_new.begin(Mesh.PRIMITIVE_TRIANGLES)
				surf_batches[m_key] = {"st": st_new, "mat": mat}
			(surf_batches[m_key]["st"] as SurfaceTool).append_from(mi.mesh, s, xf)

	var merged: ArrayMesh = ArrayMesh.new()
	for mk_v: Variant in surf_batches.keys():
		var rec: Dictionary = surf_batches[mk_v] as Dictionary
		var s_idx: int = merged.get_surface_count()
		(rec["st"] as SurfaceTool).commit(merged)
		var m_out: Material = rec["mat"] as Material
		if m_out != null and s_idx < merged.get_surface_count():
			merged.surface_set_material(s_idx, m_out)

	temp_root.free()
	if merged.get_surface_count() == 0:
		return {}
	return {
		"mesh": merged,
		"aabb": aabb,
		"convex": scaled_convex,
	}


func _build_convex_entries(model: Node3D) -> Array:
	var out: Array = []
	var list: Array[MeshInstance3D] = []
	_collect_meshes(model, list)
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var convex: ConvexPolygonShape3D = mi.mesh.create_convex_shape(true, true)
		if convex != null:
			out.append({
				"shape": convex,
				"xform": _rel_transform(model, mi),
			})
	return out


func _fix_materials(node: Node, hazard_red: bool, source_path: String = "") -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var hazard_mat: StandardMaterial3D = resource_pool["hazard_mat"] as StandardMaterial3D if resource_pool.has("hazard_mat") else null
			var mat_cache: Dictionary = resource_pool["mat_cache"] as Dictionary if resource_pool.has("mat_cache") else {}
			for s: int in range(mi.mesh.get_surface_count()):
				if hazard_red:
					if hazard_mat == null:
						hazard_mat = StandardMaterial3D.new()
						hazard_mat.albedo_color = Color(0.90, 0.22, 0.14)
						hazard_mat.metallic = 0.15
						hazard_mat.roughness = 0.62
					hazard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, hazard_mat)
				else:
					var src_mat: Material = mi.get_active_material(s)
					if src_mat is BaseMaterial3D:
						var base: BaseMaterial3D = src_mat as BaseMaterial3D
						var toon_sh: Shader = resource_pool["toon_shader"] as Shader if resource_pool.has("toon_shader") else null
						var tex_path: String = base.albedo_texture.resource_path if base.albedo_texture != null else ""
						var pack_dir: String = source_path.get_base_dir().get_file()
						var key: String = "toon_dp|%s|%s|%s|%d" % [pack_dir, tex_path, base.albedo_color.to_html(true), base.cull_mode]
						if tex_path == "":
							key += "|%s" % str(src_mat.get_rid())
						var cached: Material
						if mat_cache.has(key):
							cached = mat_cache[key] as Material
						else:
							cached = ToonMaterialHelper.create_toon_material(
								toon_sh,
								src_mat,
								mat_cache,
								key,
								Color.WHITE,
								Color(0.24, 0.36, 0.54, 1.0),
								Color(1.0, 0.90, 0.65, 1.0),
								0.16,
								3.0,
								null,
								0.0,
								false,
								0.0,
								-1.0,
								true
							)
							if cached == src_mat:
								var dup: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D
								dup.metallic = 0.0
								dup.roughness = 0.82
								dup.cull_mode = BaseMaterial3D.CULL_DISABLED
								cached = dup
							if resource_pool.has("mat_cache"):
								mat_cache[key] = cached
						mi.set_surface_override_material(s, cached)
	for child: Node in node.get_children():
		_fix_materials(child, hazard_red, source_path)


func _compute_model_aabb(root: Node3D) -> AABB:
	var list: Array[MeshInstance3D] = []
	_collect_meshes(root, list)
	var has_bounds: bool = false
	var combined: AABB = AABB()
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var rel: Transform3D = _rel_transform(root, mi)
		var local_box: AABB = rel * mi.get_aabb()
		if not has_bounds:
			combined = local_box
			has_bounds = true
		else:
			combined = combined.merge(local_box)
	if not has_bounds:
		return AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.0, 0.8))
	return combined


func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out_list)


func _rel_transform(ancestor: Node3D, descendant: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = descendant
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _apply_blast_damage(origin: Vector3, up_dir: Vector3) -> void:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var rad_key: int = int(roundf(blast_radius * 10.0))
	var sphere: SphereShape3D = _blast_shape_cache.get(rad_key) as SphereShape3D
	if sphere == null:
		sphere = SphereShape3D.new()
		sphere.radius = blast_radius
		_blast_shape_cache[rad_key] = sphere
	var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, origin + up_dir * 0.6)
	params.collision_mask = 2 | 4 | 8 | 16
	params.exclude = [get_rid()]

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 32)
	for h: Dictionary in hits:
		var col: Object = h.get("collider") as Object
		if col == null:
			continue
		if col is SphereTarget:
			(col as SphereTarget).on_hit(120.0, origin, up_dir)
		elif col is RemotePlayer:
			var rp: RemotePlayer = col as RemotePlayer
			if rp.is_ally:
				continue
			var to_rp: Vector3 = rp.global_position - origin
			var d_rp: float = to_rp.length()
			var falloff_rp: float = lerpf(1.0, 0.30, clampf(d_rp / blast_radius, 0.0, 1.0))
			var push_rp: Vector3 = (origin - rp.global_position).normalized() if d_rp > 0.05 else -up_dir
			rp.on_hit(85.0 * falloff_rp, rp.global_position + up_dir * 1.1, push_rp, 1.0, 13.5 * falloff_rp, false)
		elif col is DestructibleProp:
			(col as DestructibleProp).trigger_chain_detonation(0.14)
		elif col is PlayerController:
			var pc: PlayerController = col as PlayerController
			var to_player: Vector3 = pc.global_position - origin
			var dist: float = to_player.length()
			var falloff_p: float = lerpf(1.0, 0.30, clampf(dist / blast_radius, 0.0, 1.0))
			var push_dir: Vector3 = (to_player.normalized() if dist > 0.05 else up_dir)
			var force: float = lerpf(13.5, 4.0, clampf(dist / blast_radius, 0.0, 1.0))
			pc.apply_impulse((push_dir + up_dir * 0.65).normalized() * force)
			var nm_node: Node = get_node_or_null("/root/NetworkManager")
			var is_net: bool = nm_node != null and bool(nm_node.call("is_online"))
			if not is_net:
				pc.take_damage(32.0 * falloff_p, origin)


func _spawn_crate_shards(origin: Vector3, up_dir: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var pool: CombatFXPool = CombatFXPool.get_or_create(scene_root)
	if pool != null:
		pool.spawn_crate_shards(origin, up_dir, 8)


func _spawn_explosion_fx(origin: Vector3, up_dir: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var pool: CombatFXPool = CombatFXPool.get_or_create(scene_root)
	if pool != null:
		pool.spawn_explosion_fx(origin, up_dir, blast_radius)
