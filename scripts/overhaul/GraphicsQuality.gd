extends RefCounted
## Single source of truth for the LOW / HIGH graphics preset.
##
## LOW is the phone / web baseline: reduced 3D resolution, short shadows, no
## post effects, no extra lights, and none of the optional dressing. HIGH is
## the desktop look: full resolution, MSAA + FXAA, glow, depth fog, golden-hour
## sun, longer view distance and every node tagged `hq_only`.
##
## Presets never change gameplay: collision, hiding cover, pickup visibility
## cues and course geometry are identical on both (fairness invariant).
const LOW := 0
const HIGH := 1
const LABELS := ["LOW", "HIGH"]
const SECTION := "graphics"
const KEY := "quality"
const OFFICE_GROUP := "office_graphics"
const HIGH_ONLY := "hq_only"
const LOW_ONLY := "low_only"
const LOW_SCALE := 0.75
const VIEW := {LOW: 26.0, HIGH: 58.0}
const ROOM_CULL := {LOW: 82.0, HIGH: 150.0}
const CAMERA_FAR := {LOW: 115.0, HIGH: 175.0}

static var cached: int = -1
static var surfaces: Script

## Web and phones start LOW, desktops start HIGH. A saved choice always wins.
static func default_level() -> int:
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		return LOW
	return HIGH

static func current() -> int:
	# Test / capture override: `-- --graphics=low` or `--graphics=high`.
	for argument in OS.get_cmdline_user_args():
		if argument == "--graphics=low":
			return LOW
		if argument == "--graphics=high":
			return HIGH
	if cached >= 0:
		return cached
	var config := ConfigFile.new()
	if config.load("user://settings.cfg") != OK:
		return default_level()
	return HIGH if int(config.get_value(SECTION, KEY, default_level())) >= HIGH else LOW

static func high() -> bool:
	return current() == HIGH

static func select(level: int) -> void:
	cached = clampi(level, LOW, HIGH)

## Drops the cached choice so the next read goes back to the saved file.
static func reload() -> void:
	cached = -1

## Marks a node that exists on one preset only. Returns it for chaining.
static func tier(node: Node3D, high_only := true) -> Node3D:
	node.add_to_group(HIGH_ONLY if high_only else LOW_ONLY)
	return node

## Applies the saved preset to `root` and its viewport. Safe to call again
## after the player changes the option in Settings.
static func apply(root: Node) -> void:
	if root == null:
		return
	var level := current()
	var boosted := level == HIGH and root.is_in_group(OFFICE_GROUP)
	var view := root.get_viewport()
	if view:
		# MSAA is the only anti-aliasing the Compatibility renderer offers (FXAA
		# is Forward+/Mobile only). 4x measured at roughly 12x the cost of every
		# other HIGH feature combined on a software renderer, so HIGH uses 2x.
		view.scaling_3d_scale = 1.0 if level == HIGH else LOW_SCALE
		view.msaa_3d = Viewport.MSAA_2X if level == HIGH and not "--no-msaa" in OS.get_cmdline_user_args() else Viewport.MSAA_DISABLED
	for world in root.find_children("*", "WorldEnvironment", true, false):
		_environment(world.environment, level, boosted)
	for node in root.find_children("*", "DirectionalLight3D", true, false):
		_sun(node, level, boosted)
	for node in root.find_children("*", "OmniLight3D", true, false):
		if node.is_in_group(HIGH_ONLY):
			node.visible = boosted
	for node in root.find_children("*", "", true, false):
		if node.is_in_group(HIGH_ONLY):
			node.visible = boosted
		elif node.is_in_group(LOW_ONLY):
			node.visible = not boosted
	if boosted or root.is_in_group(OFFICE_GROUP):
		if surfaces == null:
			# Loaded lazily: Surfaces depends on this script (cyclic preload).
			surfaces = load("res://scripts/overhaul/Surfaces.gd")
		surfaces.refresh(root)

static func _environment(env: Environment, level: int, boosted: bool) -> void:
	if env == null:
		return
	if not boosted:
		# Legacy scenes keep their authored look: no glow, no fog, no fog tint.
		env.glow_enabled = false
		env.fog_enabled = false
		return
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.background_mode = Environment.BG_COLOR
	if level == HIGH:
		# Friday, late afternoon: a warm key, a neutral fill, and depth haze that
		# matches the backdrop so floors further down the building fall away.
		env.background_color = Color("c3c6b8")
		env.ambient_light_color = Color("e9e6dc")
		env.ambient_light_energy = 0.62
		env.glow_enabled = true
		env.glow_intensity = 0.45
		env.glow_strength = 1.0
		env.glow_bloom = 0.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		# Only true emitters (signs, lamp shades, pick-up rings) bloom.
		env.glow_hdr_threshold = 1.25
		env.glow_hdr_scale = 2.0
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = Color("c3c6b8")
		env.fog_light_energy = 1.0
		env.fog_depth_begin = 46.0
		env.fog_depth_end = 175.0
		env.fog_depth_curve = 1.3
		env.fog_density = 0.42
		env.fog_sky_affect = 0.0
	else:
		env.background_color = Color("a3b1a7")
		env.ambient_light_color = Color("c5d0da")
		env.ambient_light_energy = 0.42
		env.glow_enabled = false
		env.fog_enabled = false

static func _sun(sun: DirectionalLight3D, level: int, boosted: bool) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = VIEW[level]
	if not boosted:
		# Legacy race scene bias, unchanged from the old preset code.
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.05
		sun.shadow_normal_bias = 1.0
	# Office scenes keep the engine's bias defaults; the tighter legacy values
	# produce visible acne across rooms this size.
	sun.light_color = Color("ffe3bd") if boosted and level == HIGH else Color("fff0d8")
	sun.light_energy = 0.85 if boosted and level == HIGH else 0.55
	sun.shadow_blur = 1.3 if level == HIGH else 2.0

static func room_cull() -> float:
	return ROOM_CULL[current()]

static func camera_far() -> float:
	return CAMERA_FAR[current()]
