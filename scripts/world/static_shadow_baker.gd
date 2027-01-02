class_name StaticShadowBaker
extends RefCounted

const FACE_RES: int = 1024
const ATLAS_W: int = 3072
const ATLAS_H: int = 2048
const MAX_BAKE_DIST: float = 135.0
const HALF_TAN: float = 1.0 + 4.0 / 1024.0
const DEPTH_SHADER_PATH: String = "res://shaders/util/static_depth_bake.gdshader"

static var _atlas_cache: Dictionary = {}
static var _image_cache: Dictionary = {}
static var _depth_shader: Shader = null
static var _last_cache_key: String = ""


static func get_last_cache_key() -> String:
	return _last_cache_key


static func get_cached_image(cache_key: String) -> Image:
	if _image_cache.has(cache_key):
		return _image_cache[cache_key] as Image
	return null


static func clear_cache() -> void:
	_atlas_cache.clear()
	_image_cache.clear()
	_last_cache_key = ""


static func enforce_static_runtime_no_shadows(scene_root: Node) -> void:
	if scene_root == null:
		return
	var static_paths: Array[String] = [
		"HollowSphere",
		"BuildingSpawner",
		"PropScatter",
		"GravityGeyserSpawner",
		"LampSpawner",
		"GrassScatter",
		"SkyClouds",
	]
	for rel_p: String in static_paths:
		var node: Node = scene_root.get_node_or_null(rel_p)
		if node != null:
			_disable_shadows_recursive(node)
	var wp_root: Node = scene_root.get_node_or_null("ShooterPropSpawner/WeaponPickups")
	if wp_root != null:
		for ch: Node in wp_root.get_children():
			for sub_name: String in ["PadBase", "PadRing", "Mount"]:
				var sub_n: Node = ch.get_node_or_null(sub_name)
				if sub_n != null:
					_disable_shadows_recursive(sub_n)


static func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


static func _build_face_defs() -> Array[Dictionary]:
	# Exact 6 cubemap bases matching shaders/util/world_shadows.gdshaderinc.
	# Godot Camera3D looks along local -Z, so Basis(right, up, -fwd).
	return [
		{"tile": Vector2i(0, 0), "basis": Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(-1.0, 0.0, 0.0))},  # +X
		{"tile": Vector2i(1, 0), "basis": Basis(Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0))},  # -X
		{"tile": Vector2i(2, 0), "basis": Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, -1.0, 0.0))},  # +Y
		{"tile": Vector2i(0, 1), "basis": Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0))},  # -Y
		{"tile": Vector2i(1, 1), "basis": Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0))}, # +Z
		{"tile": Vector2i(2, 1), "basis": Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0))},   # -Z
	]


static func _make_depth_mat(light_pos: Vector3, alpha_tex: Texture2D, alpha_cut: float) -> ShaderMaterial:
	var smat: ShaderMaterial = ShaderMaterial.new()
	smat.shader = _depth_shader
	smat.set_shader_parameter("light_world_pos", light_pos)
	smat.set_shader_parameter("max_bake_dist", MAX_BAKE_DIST)
	if alpha_tex != null:
		smat.set_shader_parameter("use_alpha_scissor", 1.0)
		smat.set_shader_parameter("alpha_tex", alpha_tex)
		smat.set_shader_parameter("alpha_cutoff", alpha_cut)
	else:
		smat.set_shader_parameter("use_alpha_scissor", 0.0)
	return smat


static func _clone_mesh_for_bake(src_mesh: Mesh, src_mi: GeometryInstance3D, light_pos: Vector3, opaque_mat: ShaderMaterial, mat_cache: Dictionary) -> Mesh:
	if src_mesh == null or src_mesh.get_surface_count() <= 0:
		return null
	var dup_mesh: ArrayMesh = null
	if src_mesh is ArrayMesh:
		dup_mesh = (src_mesh as ArrayMesh).duplicate(false) as ArrayMesh
	else:
		var arr_m: ArrayMesh = ArrayMesh.new()
		for s: int in range(src_mesh.get_surface_count()):
			var st: SurfaceTool = SurfaceTool.new()
			st.create_from(src_mesh, s)
			st.commit(arr_m)
		dup_mesh = arr_m
	if dup_mesh == null:
		return null
	for s: int in range(dup_mesh.get_surface_count()):
		var orig_mat: Material = null
		if src_mi is MeshInstance3D:
			orig_mat = (src_mi as MeshInstance3D).get_active_material(s)
		else:
			orig_mat = src_mesh.surface_get_material(s)
		var bake_mat: Material = opaque_mat
		if orig_mat is ShaderMaterial:
			var sm: ShaderMaterial = orig_mat as ShaderMaterial
			var use_sc: Variant = sm.get_shader_parameter("use_alpha_scissor")
			if use_sc != null and float(use_sc) > 0.5:
				var tex_v: Variant = sm.get_shader_parameter("albedo_texture")
				if tex_v is Texture2D:
					var cut_v: Variant = sm.get_shader_parameter("alpha_scissor")
					var cut_f: float = float(cut_v) if cut_v != null else 0.22
					var mk: String = "%d|%.2f" % [(tex_v as Texture2D).get_instance_id(), cut_f]
					if not mat_cache.has(mk):
						mat_cache[mk] = _make_depth_mat(light_pos, tex_v as Texture2D, cut_f)
					bake_mat = mat_cache[mk] as Material
		dup_mesh.surface_set_material(s, bake_mat)
	return dup_mesh


static func _collect_bake_sources(scene_root: Node, is_night: bool) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	var hs: Node = scene_root.get_node_or_null("HollowSphere/SphereMeshInstance")
	if hs is MeshInstance3D:
		out.append(hs as GeometryInstance3D)

	var bs: Node = scene_root.get_node_or_null("BuildingSpawner")
	if bs != null:
		_collect_geoms(bs, out, func(g: GeometryInstance3D) -> bool:
			var nm: String = g.name.to_lower()
			return g is MeshInstance3D and not nm.contains("beacon")
		)

	for p_sub: String in ["PropScatter/Trees", "PropScatter/Rocks"]:
		var pn: Node = scene_root.get_node_or_null(p_sub)
		if pn != null:
			_collect_geoms(pn, out, func(g: GeometryInstance3D) -> bool:
				return g is MeshInstance3D or g is MultiMeshInstance3D
			)

	var flora_n: Node = scene_root.get_node_or_null("PropScatter/FloraMultiMesh")
	if flora_n != null:
		_collect_geoms(flora_n, out, func(g: GeometryInstance3D) -> bool:
			var nm: String = g.name.to_lower()
			return (g is MultiMeshInstance3D or g is MeshInstance3D) and (nm.contains("bush") or nm.contains("fern") or nm.contains("plant_1_big"))
		)

	var wp_root: Node = scene_root.get_node_or_null("ShooterPropSpawner/WeaponPickups")
	if wp_root != null:
		for ch: Node in wp_root.get_children():
			for sub_name: String in ["PadBase", "PadRing"]:
				var sub_n: Node = ch.get_node_or_null(sub_name)
				if sub_n is GeometryInstance3D:
					out.append(sub_n as GeometryInstance3D)

	var geysers: Node = scene_root.get_node_or_null("GravityGeyserSpawner")
	if geysers != null:
		for ch: Node in geysers.get_children():
			var pv: Node = ch.get_node_or_null("PadVisual")
			if pv != null:
				_collect_geoms(pv, out, func(g: GeometryInstance3D) -> bool:
					return g is MeshInstance3D or g is MultiMeshInstance3D
				)

	if is_night:
		var lamps: Node = scene_root.get_node_or_null("LampSpawner/NightFixtures")
		if lamps != null:
			_collect_geoms(lamps, out, func(g: GeometryInstance3D) -> bool:
				var nm: String = g.name.to_lower()
				return (g is MultiMeshInstance3D or g is MeshInstance3D) and (nm.contains("lampsingle") or nm.contains("lampdouble"))
			)

	return out


static func _collect_geoms(node: Node, out: Array[GeometryInstance3D], pred: Callable) -> void:
	if node is GeometryInstance3D:
		var g: GeometryInstance3D = node as GeometryInstance3D
		if pred.call(g):
			out.append(g)
	for c: Node in node.get_children():
		_collect_geoms(c, out, pred)


static func bake_scene_static_shadows(scene_root: Node, light_pos: Vector3, is_night: bool, shadows_enabled: bool, shadow_opacity: float) -> bool:
	if scene_root == null or not scene_root.is_inside_tree():
		return false
	enforce_static_runtime_no_shadows(scene_root)
	RenderingServer.global_shader_parameter_set("baked_sun_light_pos", light_pos)

	if DisplayServer.get_name() == "headless":
		RenderingServer.global_shader_parameter_set("baked_shadow_params", Vector4(0.0, shadow_opacity, MAX_BAKE_DIST, HALF_TAN))
		return false

	var scene_tag: String = str(scene_root.scene_file_path)
	if scene_tag.is_empty():
		scene_tag = scene_root.name
	var cache_key: String = "%s|%d|%.2f_%.2f_%.2f" % [scene_tag, int(is_night), light_pos.x, light_pos.y, light_pos.z]
	_last_cache_key = cache_key

	if _atlas_cache.has(cache_key):
		var cached_tex: ImageTexture = _atlas_cache[cache_key] as ImageTexture
		if cached_tex != null:
			RenderingServer.global_shader_parameter_set("baked_shadow_atlas", cached_tex)
			RenderingServer.global_shader_parameter_set("baked_shadow_params", Vector4(1.0 if shadows_enabled else 0.0, shadow_opacity, MAX_BAKE_DIST, HALF_TAN))
			return true

	if _depth_shader == null and ResourceLoader.exists(DEPTH_SHADER_PATH):
		_depth_shader = load(DEPTH_SHADER_PATH) as Shader
	if _depth_shader == null:
		push_warning("StaticShadowBaker: missing depth shader at %s" % DEPTH_SHADER_PATH)
		return false

	var sources: Array[GeometryInstance3D] = _collect_bake_sources(scene_root, is_night)
	if sources.is_empty():
		return false

	var bake_world: World3D = World3D.new()
	var bake_env: Environment = Environment.new()
	bake_env.background_mode = Environment.BG_COLOR
	bake_env.background_color = Color(1.0, 0.0, 0.0, 1.0)
	bake_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	bake_env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	bake_env.fog_enabled = false
	bake_env.glow_enabled = false
	bake_env.ssao_enabled = false
	bake_env.ssil_enabled = false
	bake_env.adjustment_enabled = false
	bake_world.environment = bake_env

	var opaque_mat: ShaderMaterial = _make_depth_mat(light_pos, null, 0.22)
	var mat_cache: Dictionary = {}
	var fov_deg: float = rad_to_deg(2.0 * atan(HALF_TAN))
	var face_defs: Array[Dictionary] = _build_face_defs()
	var vps: Array[SubViewport] = []

	for i: int in range(6):
		var vp: SubViewport = SubViewport.new()
		vp.name = "StaticShadowBakeVP_%d" % i
		vp.size = Vector2i(FACE_RES, FACE_RES)
		vp.own_world_3d = false
		vp.world_3d = bake_world
		vp.use_hdr_2d = true
		vp.transparent_bg = false
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

		var cam: Camera3D = Camera3D.new()
		cam.fov = fov_deg
		cam.near = 0.5
		cam.far = MAX_BAKE_DIST
		cam.current = true
		cam.transform = Transform3D(face_defs[i]["basis"] as Basis, light_pos)
		vp.add_child(cam)

		scene_root.add_child(vp)
		vps.append(vp)

	var proxy_root: Node3D = Node3D.new()
	proxy_root.name = "BakeProxies"
	vps[0].add_child(proxy_root)

	for g: GeometryInstance3D in sources:
		if not is_instance_valid(g):
			continue
		if g is MultiMeshInstance3D:
			var smmi: MultiMeshInstance3D = g as MultiMeshInstance3D
			if smmi.multimesh == null or smmi.multimesh.mesh == null or smmi.multimesh.instance_count <= 0:
				continue
			var cloned_mm_mesh: Mesh = _clone_mesh_for_bake(smmi.multimesh.mesh, smmi, light_pos, opaque_mat, mat_cache)
			if cloned_mm_mesh == null:
				continue
			var mm_copy: MultiMesh = smmi.multimesh.duplicate(false) as MultiMesh
			mm_copy.mesh = cloned_mm_mesh
			var pmmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			pmmi.multimesh = mm_copy
			pmmi.global_transform = smmi.global_transform
			pmmi.custom_aabb = smmi.custom_aabb
			pmmi.visibility_range_end = 0.0
			pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			proxy_root.add_child(pmmi)
		elif g is MeshInstance3D:
			var smi: MeshInstance3D = g as MeshInstance3D
			if smi.mesh == null:
				continue
			var cloned_m: Mesh = _clone_mesh_for_bake(smi.mesh, smi, light_pos, opaque_mat, mat_cache)
			if cloned_m == null:
				continue
			var pmi: MeshInstance3D = MeshInstance3D.new()
			pmi.mesh = cloned_m
			pmi.global_transform = smi.global_transform
			pmi.visibility_range_end = 0.0
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			proxy_root.add_child(pmi)

	var tree: SceneTree = scene_root.get_tree()
	await RenderingServer.frame_post_draw
	if not is_instance_valid(scene_root) or tree == null:
		return false
	await RenderingServer.frame_post_draw
	if not is_instance_valid(scene_root):
		return false

	var imgs: Array[Image] = []
	for i: int in range(6):
		var vp: SubViewport = vps[i]
		if is_instance_valid(vp) and vp.get_texture() != null:
			var im: Image = vp.get_texture().get_image()
			if im != null:
				imgs.append(im)

	for vp: SubViewport in vps:
		if is_instance_valid(vp):
			vp.queue_free()

	if imgs.size() != 6:
		return false

	var atlas_fmt: Image.Format = Image.FORMAT_RG8
	var atlas_img: Image = Image.create_empty(ATLAS_W, ATLAS_H, false, atlas_fmt)
	for i: int in range(6):
		var tile: Vector2i = face_defs[i]["tile"] as Vector2i
		var src_img: Image = imgs[i]
		if src_img.get_format() != atlas_fmt:
			src_img.convert(atlas_fmt)
		atlas_img.blit_rect(src_img, Rect2i(0, 0, FACE_RES, FACE_RES), Vector2i(tile.x * FACE_RES, tile.y * FACE_RES))

	var atlas_tex: ImageTexture = ImageTexture.create_from_image(atlas_img)
	_atlas_cache[cache_key] = atlas_tex
	_image_cache[cache_key] = atlas_img

	RenderingServer.global_shader_parameter_set("baked_shadow_atlas", atlas_tex)
	RenderingServer.global_shader_parameter_set("baked_shadow_params", Vector4(1.0 if shadows_enabled else 0.0, shadow_opacity, MAX_BAKE_DIST, HALF_TAN))
	return true
