extends RefCounted
## World-space PBR materials for every surface in the office.
##
## The texture set (tools/overhaul/build_textures.py) tiles in metres through
## triplanar projection, so authored GLBs and runtime boxes need no UV work and
## adjacent pieces line up. Albedo maps are neutral; the material tint supplies
## the colour, which lets one carpet map serve all four floors.
##
## LOW samples albedo only. HIGH adds normal maps and lights up the `glass` and
## `lamp` sets with emission so windows and fixtures bloom.
const Quality = preload("res://scripts/overhaul/GraphicsQuality.gd")
const Kit = preload("res://scripts/overhaul/OfficeKit.gd")
const DIR := "res://models/overhaul/textures/"
const KEY_META := "fe_surface_key"
const BOX_META := "fe_surface_box"
## scale = texture repeats per metre. relief = normal-map strength on HIGH.
const SETS := {
	"carpet": {"roughness": 1.0, "scale": 1.0, "relief": 0.7},
	"tile": {"roughness": 0.3, "scale": 0.6, "relief": 0.5},
	"wood": {"roughness": 0.5, "scale": 0.9, "relief": 0.35},
	"fabric": {"roughness": 1.0, "scale": 0.45, "relief": 0.8},
	"plaster": {"roughness": 0.92, "scale": 1.6, "relief": 0.25},
	"metal": {"roughness": 0.3, "scale": 1.0, "relief": 0.2, "metal": 0.8},
	"cheese": {"roughness": 0.42, "scale": 0.8, "relief": 0.8},
	"cork": {"roughness": 1.0, "scale": 1.0, "relief": 0.8},
	"concrete": {"roughness": 0.95, "scale": 0.5, "relief": 0.4},
	"enamel": {"roughness": 0.45, "scale": 0.25, "relief": 0.12},
	"screen": {"roughness": 0.08, "scale": 0.25, "relief": 0.0, "metal": 0.3},
	"glass": {"roughness": 0.15, "scale": 0.5, "relief": 0.0, "metal": 0.2},
	"lamp": {"roughness": 0.6, "scale": 0.4, "relief": 0.0},
}
## Which map each surface samples (defaults to a map of the same name).
const MAPS := {"enamel": "plaster", "screen": "plaster", "glass": "plaster", "lamp": "plaster"}
## Runtime box colours that deserve a real surface. Anything absent stays the
## crisp flat colour Kit.material gives it (trim, stripes, signs, pick-ups).
const BY_COLOR := {
	"697f80": "carpet", "929d99": "concrete", "7c8989": "concrete",
	"628d8c": "fabric", "bcb6a0": "metal", "a7c3c5": "glass", "fff1c9": "lamp",
	"798a81": "tile",
}
## GLB material names (before the `.00x` suffix) by prop. Unlisted names fall
## back to NAME_DEFAULTS.
const BY_PROP := {
	"desk": {"teal": "fabric", "blue": "screen"},
	"sofa": {"teal": "fabric"},
	"meeting": {"teal": "fabric", "blue": "screen"},
	"shelf": {"teal": "fabric"},
	"printer": {"blue": "screen"},
	"vending": {"teal": "enamel"},
	"pizza": {"cheese": "cheese", "crust": "cork"},
	"plant": {"green": "enamel"},
	"water": {"blue": "glass"},
}
const NAME_DEFAULTS := {"wood": "wood", "metal": "metal", "ivory": "enamel", "ink": "enamel", "paper": "enamel"}
static var cache: Dictionary = {}
static var textures: Dictionary = {}

static func _texture(map: String) -> Texture2D:
	if not textures.has(map):
		var path := DIR + map + ".png"
		textures[map] = load(path) if ResourceLoader.exists(path) else null
	return textures[map]

static func build(surface: String, tint: Color) -> StandardMaterial3D:
	var spec: Dictionary = SETS.get(surface, SETS.enamel)
	var albedo := _texture(MAPS.get(surface, surface))
	if albedo == null:
		# Textures not imported yet (fresh checkout before the import step).
		return Kit.material(tint, float(spec.roughness), float(spec.get("metal", 0.0)))
	var level := Quality.current()
	var mat := StandardMaterial3D.new()
	mat.resource_name = surface
	mat.albedo_color = tint
	mat.albedo_texture = albedo
	mat.roughness = float(spec.roughness)
	mat.metallic = float(spec.get("metal", 0.0))
	mat.texture_repeat = true
	# One texture per metre regardless of mesh UVs; world space keeps pieces aligned.
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * float(spec.scale)
	if level == Quality.HIGH:
		var relief := _texture(MAPS.get(surface, surface) + "_n")
		if relief:
			mat.normal_enabled = true
			mat.normal_texture = relief
			mat.normal_scale = float(spec.relief)
		if surface == "glass":
			# Late-afternoon sun on the far side of the glass.
			mat.emission_enabled = true
			mat.emission = Color("ffe0b0")
			mat.emission_energy_multiplier = 1.5
		elif surface == "lamp":
			mat.emission_enabled = true
			mat.emission = Color("fff3d6")
			mat.emission_energy_multiplier = 2.2
	mat.set_meta(KEY_META, surface + "|" + tint.to_html() + "|" + str(level))
	return mat

static func get_material(surface: String, tint := Color.WHITE) -> StandardMaterial3D:
	var key := surface + "|" + tint.to_html() + "|" + str(Quality.current())
	if not cache.has(key):
		var parts := key.split("|")
		cache[key] = build(parts[0], Color.html(parts[1]))
	return cache[key]

## Material for a runtime box colour, or the flat colour when unmapped.
static func for_color(color: Color) -> StandardMaterial3D:
	var surface: String = BY_COLOR.get(color.to_html(false), "")
	return get_material(surface, color) if surface != "" else Kit.material(color)

static func has_surface(color: Color) -> bool:
	return BY_COLOR.has(color.to_html(false))

## Tags every mesh under `node` with its surface so a preset change can
## re-materialise it. Idempotent.
static func dress(node: Node) -> void:
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.has_meta(KEY_META):
			continue
		var keys: Array[String] = []
		if mesh.mesh is BoxMesh and mesh.material_override is StandardMaterial3D and mesh.material_override.albedo_texture == null:
			var color: Color = mesh.material_override.albedo_color
			var surface: String = BY_COLOR.get(color.to_html(false), "")
			# Cutaway side walls share the trim colour; tell them apart by shape.
			if color.is_equal_approx(Kit.IVORY) and mesh.mesh.size.z > 5.0 and mesh.mesh.size.x < 0.6:
				surface = "plaster"
			if surface != "":
				keys.append(surface + "|" + color.to_html(false))
				mesh.set_meta(BOX_META, true)
		else:
			var prop := _prop_name(mesh)
			for surface in mesh.mesh.get_surface_count():
				var source: Material = mesh.mesh.surface_get_material(surface)
				var base := String(source.resource_name).split(".")[0].to_lower() if source else ""
				var mapped: String = BY_PROP.get(prop, {}).get(base, NAME_DEFAULTS.get(base, ""))
				if mapped != "":
					var tint: Color = source.albedo_color if source is BaseMaterial3D else Color.WHITE
					keys.append(mapped + "|" + tint.to_html(false))
			if not keys.is_empty():
				mesh.set_meta(KEY_META, keys)
				_rematerialise(mesh)

## Re-applies the saved preset's material for everything `dress` tagged.
static func refresh(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D:
			_rematerialise(node)
	for batch in root.find_children("*", "MultiMeshInstance3D", true, false):
		var override: Material = batch.material_override
		if override and override.has_meta(KEY_META):
			batch.material_override = _from_key(String(override.get_meta(KEY_META)))

static func _rematerialise(mesh: MeshInstance3D) -> void:
	if not mesh.has_meta(KEY_META):
		return
	var keys: Array = mesh.get_meta(KEY_META)
	if mesh.get_meta(BOX_META, false):
		if not keys.is_empty():
			mesh.material_override = _from_key(keys[0])
		return
	for surface in mini(keys.size(), mesh.mesh.get_surface_count()):
		mesh.set_surface_override_material(surface, _from_key(keys[surface]))

## Name of the authored prop a mesh belongs to, e.g. "desk" (the GLB root).
static func _prop_name(mesh: Node) -> String:
	var node := mesh.get_parent()
	while node:
		var candidate := String(node.name).to_lower()
		for prop in BY_PROP:
			# Instanced roots get numeric suffixes ("desk2"); match the prefix.
			if candidate.begins_with(prop):
				return prop
		node = node.get_parent()
	return ""

static func _from_key(key: String) -> Material:
	var parts := key.split("|")
	return get_material(parts[0], Color.html(parts[1]))
