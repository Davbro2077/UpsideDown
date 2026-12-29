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
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var aabb: AABB = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.0, 0.8))
	var built_from_glb: bool = false
	var model_scale: float = 1.0
	var model_offset: Vector3 = Vector3.ZERO
	var model_ref: Node3D = null

	if asset_path != "" and ResourceLoader.exists(asset_path):
		var packed: PackedScene = null
		if resource_pool.has("packed") and (resource_pool["packed"] as Dictionary).has(asset_path):
			packed = (resource_pool["packed"] as Dictionary)[asset_path] as PackedScene
		else:
			packed = load(asset_path) as PackedScene
			if packed != null and resource_pool.has("packed"):
				(resource_pool["packed"] as Dictionary)[asset_path] = packed
		if packed != null:
			var model: Node3D = packed.instantiate() as Node3D
			if model != null:
				_visual_root.add_child(model)
				_fix_materials(model, kind == PropKind.EXPLOSIVE_BARREL)
				var raw_aabb: AABB
				if resource_pool.has("aabb") and (resource_pool["aabb"] as Dictionary).has(asset_path):
					raw_aabb = (resource_pool["aabb"] as Dictionary)[asset_path] as AABB
				else:
					raw_aabb = _compute_model_aabb(model)
					if resource_pool.has("aabb"):
						(resource_pool["aabb"] as Dictionary)[asset_path] = raw_aabb
				var raw_h: float = maxf(raw_aabb.size.y, 0.05)
				model_scale = target_height / raw_h
				model.scale = Vector3.ONE * model_scale
				# Center horizontally and rest bottom strictly at local Y = 0.
				var center: Vector3 = (raw_aabb.position + raw_aabb.size * 0.5) * model_scale
				model_offset = Vector3(-center.x, -raw_aabb.position.y * model_scale, -center.z)
				model.position = model_offset
				aabb = AABB(
					Vector3(-raw_aabb.size.x * model_scale * 0.5, 0.0, -raw_aabb.size.z * model_scale * 0.5),
					raw_aabb.size * model_scale
				)
				model_ref = model
				built_from_glb = true

	if not built_from_glb:
		var fallback_mi: MeshInstance3D = MeshInstance3D.new()
		var fallback_mat: StandardMaterial3D = StandardMaterial3D.new()
		if kind == PropKind.EXPLOSIVE_BARREL:
			var cyl_m: CylinderMesh = CylinderMesh.new()
			cyl_m.top_radius = target_height * 0.31
			cyl_m.bottom_radius = target_height * 0.31
			cyl_m.height = target_height
			cyl_m.radial_segments = 12
			fallback_mi.mesh = cyl_m
			fallback_mat.albedo_color = Color(0.90, 0.22, 0.14)
			fallback_mat.metallic = 0.15
			fallback_mat.roughness = 0.62
			aabb = AABB(
				Vector3(-cyl_m.top_radius, 0.0, -cyl_m.top_radius),
				Vector3(cyl_m.top_radius * 2.0, target_height, cyl_m.top_radius * 2.0)
			)
		else:
			var box_m: BoxMesh = BoxMesh.new()
			box_m.size = Vector3(target_height * 1.05, target_height, target_height * 0.90)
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
		var collar_packed: PackedScene = resource_pool["collar_packed"] as PackedScene if resource_pool.has("collar_packed") else null
		if collar_packed == null and ResourceLoader.exists("res://assets/models/blender/explosive_collar.glb"):
			collar_packed = load("res://assets/models/blender/explosive_collar.glb") as PackedScene
		var placed_collar: bool = false
		if collar_packed != null:
			var collar: Node3D = collar_packed.instantiate() as Node3D
			if collar != null:
				collar.scale = Vector3(band_radius, target_height * 0.85, band_radius)
				collar.position = Vector3(0.0, target_height * 0.52, 0.0)
				_fix_materials(collar, false)
				_visual_root.add_child(collar)
				placed_collar = true
		if not placed_collar:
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
			_visual_root.add_child(band)

	# Attach exact 1:1 per-mesh ConvexPolygonShape3D matching the 3D prop model.
	var added_convex: bool = false
	if built_from_glb and model_ref != null:
		var convex_cache: Dictionary = resource_pool["convex_cache"] as Dictionary if resource_pool.has("convex_cache") else {}
		var entries: Array
		if convex_cache.has(asset_path):
			entries = convex_cache[asset_path] as Array
		else:
			entries = _build_convex_entries(model_ref)
			if resource_pool.has("convex_cache"):
				convex_cache[asset_path] = entries
		for e_var: Variant in entries:
			var entry: Dictionary = e_var as Dictionary
			var c_col: CollisionShape3D = CollisionShape3D.new()
			c_col.shape = entry["shape"] as Shape3D
			var rel_xf: Transform3D = entry["xform"] as Transform3D
			c_col.transform = Transform3D(rel_xf.basis.scaled(Vector3.ONE * model_scale), model_offset + rel_xf.origin * model_scale)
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


func _fix_materials(node: Node, hazard_red: bool) -> void:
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
					mi.set_surface_override_material(s, hazard_mat)
				else:
					var src_mat: Material = mi.get_active_material(s)
					if src_mat is BaseMaterial3D:
						var toon_sh: Shader = resource_pool["toon_shader"] as Shader if resource_pool.has("toon_shader") else null
						var prop_n: Texture2D = resource_pool["prop_normal_tex"] as Texture2D if resource_pool.has("prop_normal_tex") else null
						var key: String = "toon|" + (src_mat.resource_name if src_mat.resource_name != "" else str(src_mat.get_rid()))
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
								0.0
							)
							if cached == src_mat:
								var dup: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D
								dup.metallic = 0.0
								dup.roughness = 0.82
								cached = dup
								if resource_pool.has("mat_cache"):
									mat_cache[key] = cached
						mi.set_surface_override_material(s, cached)
	for child: Node in node.get_children():
		_fix_materials(child, hazard_red)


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
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = blast_radius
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

	var shard_mat: StandardMaterial3D = resource_pool["crate_shard_mat"] as StandardMaterial3D if resource_pool.has("crate_shard_mat") else null
	if shard_mat == null:
		shard_mat = StandardMaterial3D.new()
		shard_mat.albedo_color = Color(0.72, 0.52, 0.30)
		shard_mat.roughness = 0.85

	var shard_mesh: BoxMesh = resource_pool["crate_shard_mesh"] as BoxMesh if resource_pool.has("crate_shard_mesh") else null
	if shard_mesh == null:
		shard_mesh = BoxMesh.new()
		shard_mesh.size = Vector3(0.26, 0.14, 0.22)

	for _i: int in range(8):
		var shard: MeshInstance3D = MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = shard_mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.add_child(shard)
		shard.global_position = origin + up_dir * 0.5

		var vel_dir: Vector3 = Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0)
		).normalized()
		var target_pos: Vector3 = origin + (vel_dir + up_dir * 0.85).normalized() * _rng.randf_range(1.5, 3.6)
		var target_rot: Vector3 = Vector3(
			_rng.randf_range(-5.0, 5.0),
			_rng.randf_range(-5.0, 5.0),
			_rng.randf_range(-5.0, 5.0)
		)
		var tween: Tween = shard.create_tween()
		tween.set_parallel(true)
		tween.tween_property(shard, "global_position", target_pos, 0.48)
		tween.tween_property(shard, "rotation", target_rot, 0.48)
		tween.tween_property(shard, "scale", Vector3.ONE * 0.05, 0.48)
		tween.set_parallel(false)
		tween.tween_callback(shard.queue_free)


func _spawn_explosion_fx(origin: Vector3, up_dir: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var center_pos: Vector3 = origin + up_dir * 0.7

	# Fireball sphere
	var fb_mesh: SphereMesh = resource_pool["fb_mesh"] as SphereMesh if resource_pool.has("fb_mesh") else null
	if fb_mesh == null:
		fb_mesh = SphereMesh.new()
		fb_mesh.radius = 0.85
		fb_mesh.height = 1.70
		fb_mesh.radial_segments = 12
		fb_mesh.rings = 8
	var fb_mat: StandardMaterial3D = StandardMaterial3D.new()
	fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fb_mat.albedo_color = Color(1.0, 0.62, 0.16, 0.94)
	var fb: MeshInstance3D = MeshInstance3D.new()
	fb.mesh = fb_mesh
	fb.material_override = fb_mat
	fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene_root.add_child(fb)
	fb.global_position = center_pos

	var fb_tween: Tween = fb.create_tween()
	fb_tween.set_parallel(true)
	fb_tween.tween_property(fb, "scale", Vector3.ONE * 4.2, 0.30)
	fb_tween.tween_property(fb_mat, "albedo_color:a", 0.0, 0.30)
	fb_tween.set_parallel(false)
	fb_tween.tween_callback(fb.queue_free)

	# Expanding shockwave ring oriented along local up_dir
	var ring_mesh: CylinderMesh = resource_pool["ring_mesh"] as CylinderMesh if resource_pool.has("ring_mesh") else null
	if ring_mesh == null:
		ring_mesh = CylinderMesh.new()
		ring_mesh.top_radius = 1.0
		ring_mesh.bottom_radius = 1.0
		ring_mesh.height = 0.12
		ring_mesh.radial_segments = 20
	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.88, 0.45, 0.80)
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up_dir).normalized()
	var forward: Vector3 = up_dir.cross(right).normalized()
	scene_root.add_child(ring)
	ring.global_transform = Transform3D(Basis(right, up_dir, forward), origin + up_dir * 0.35)

	var ring_tween: Tween = ring.create_tween()
	ring_tween.set_parallel(true)
	ring_tween.tween_property(ring, "scale", Vector3(blast_radius * 0.95, 1.0, blast_radius * 0.95), 0.32)
	ring_tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.32)
	ring_tween.set_parallel(false)
	ring_tween.tween_callback(ring.queue_free)

	# Dynamic orange light flash
	var flash: OmniLight3D = OmniLight3D.new()
	flash.light_color = Color(1.0, 0.58, 0.18)
	flash.light_energy = 6.0
	flash.omni_range = 18.0
	scene_root.add_child(flash)
	flash.global_position = center_pos

	var light_tween: Tween = flash.create_tween()
	light_tween.tween_property(flash, "light_energy", 0.0, 0.26)
	light_tween.tween_callback(flash.queue_free)

	# Fiery flying shards
	var shard_mat: StandardMaterial3D = StandardMaterial3D.new()
	shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mat.albedo_color = Color(1.0, 0.42, 0.12, 0.95)
	var shard_mesh: BoxMesh = resource_pool["fire_shard_mesh"] as BoxMesh if resource_pool.has("fire_shard_mesh") else null
	if shard_mesh == null:
		shard_mesh = BoxMesh.new()
		shard_mesh.size = Vector3.ONE * 0.24

	for _i: int in range(10):
		var shard: MeshInstance3D = MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = shard_mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.add_child(shard)
		shard.global_position = center_pos

		var vel_dir: Vector3 = Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0)
		).normalized()
		var target_pos: Vector3 = center_pos + (vel_dir + up_dir * 0.7).normalized() * _rng.randf_range(2.6, 5.8)
		var target_rot: Vector3 = Vector3(
			_rng.randf_range(-6.0, 6.0),
			_rng.randf_range(-6.0, 6.0),
			_rng.randf_range(-6.0, 6.0)
		)
		var tween: Tween = shard.create_tween()
		tween.set_parallel(true)
		tween.tween_property(shard, "global_position", target_pos, 0.50)
		tween.tween_property(shard, "rotation", target_rot, 0.50)
		tween.tween_property(shard, "scale", Vector3.ONE * 0.05, 0.50)
		tween.set_parallel(false)
		tween.tween_callback(shard.queue_free)
