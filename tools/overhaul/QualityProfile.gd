extends SceneTree
## Dev probe: which HIGH feature costs what in the race scene. Starts with every
## feature off, then adds one per step and prints the time for 10 frames.
## Run on real hardware; a software renderer (llvmpipe) exaggerates fill cost.
##   godot --path . --script tools/overhaul/QualityProfile.gd -- --graphics=high
func _initialize() -> void:
	go.call_deferred()

func frames(count: int) -> int:
	var started := Time.get_ticks_msec()
	for i in count:
		await process_frame
	return Time.get_ticks_msec() - started

func go() -> void:
	var session := root.get_node("OfficeSession")
	session.configuration.mode = "evacuation"
	var started := Time.get_ticks_msec()
	var game: Node = load("res://scenes/overhaul/OfficeGame.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	print("build_ms ", Time.get_ticks_msec() - started)
	await frames(5)
	var world: WorldEnvironment = game.find_children("*", "WorldEnvironment", true, false)[0]
	var env := world.environment
	var lights: Array[Node] = game.find_children("*", "OmniLight3D", true, false)
	var meshes: Array[Node] = game.find_children("*", "MeshInstance3D", true, false)
	print("lights=%d meshes=%d" % [lights.size(), meshes.size()])
	for light in lights:
		light.visible = false
	tweak(meshes, "normal_enabled", false)
	tweak(meshes, "uv1_triplanar", false)
	env.glow_enabled = false
	env.fog_enabled = false
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	await step("nothing", func(): pass)
	await step("+ msaa 2x", func(): root.msaa_3d = Viewport.MSAA_2X)
	await step("+ msaa 4x", func(): root.msaa_3d = Viewport.MSAA_4X)
	await step("- msaa", func(): root.msaa_3d = Viewport.MSAA_DISABLED)
	await step("+ fog", func(): env.fog_enabled = true)
	await step("+ glow", func(): env.glow_enabled = true)
	await step("+ omni lights", func():
		for light in lights:
			light.visible = true)
	await step("+ normal maps", func(): tweak(meshes, "normal_enabled", true))
	await step("+ triplanar", func(): tweak(meshes, "uv1_triplanar", true))
	quit()

func step(label: String, change: Callable) -> void:
	change.call()
	print("%-18s %6d ms" % [label, await frames(10)])

func tweak(meshes: Array[Node], property: String, value: bool) -> void:
	for node in meshes:
		var mesh: MeshInstance3D = node
		if mesh.mesh == null:
			continue
		var materials: Array[Material] = [mesh.material_override]
		for surface in mesh.mesh.get_surface_count():
			materials.append(mesh.get_surface_override_material(surface))
		for node_material in materials:
			if node_material is BaseMaterial3D and bool(node_material.get(property)) != value:
				node_material.set(property, value)
