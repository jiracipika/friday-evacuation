extends SceneTree
## Screenshot + draw-cost probe for the office scenes. Needs a display.
##   godot --path . --script tools/overhaul/Capture.gd -- <menu|wardrobe|mode> [options]
## Options: --frames=N (default 30), --bot (AI drives the local chair),
## --layout=<open_plan|cubicle_maze|executive>, --out=<name>, --steer=x,y with
## --drift / --boost to hold inputs, plus the preset flags GraphicsQuality
## reads (--graphics=low|high, --no-msaa).
func _initialize() -> void:
	call_deferred("capture")

func option(args: PackedStringArray, key: String, fallback: String) -> String:
	for argument in args:
		if argument.begins_with("--" + key + "="):
			return argument.get_slice("=", 1)
	return fallback

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	var target := "menu"
	for argument in args:
		if not argument.begins_with("--"):
			target = argument
			break
	var frames := int(option(args, "frames", "30"))
	var name := option(args, "out", target)
	var session := root.get_node("OfficeSession")
	if target not in ["menu", "wardrobe"]:
		session.configuration.mode = target
		var layout := option(args, "layout", "")
		if layout != "":
			session.configuration.layout = layout
	var path := "res://scenes/overhaul/OfficeLaunch.tscn" if target in ["menu", "wardrobe"] else "res://scenes/overhaul/OfficeGame.tscn"
	var scene: Node = load(path).instantiate()
	scene.set("test_mode", true)
	scene.set("test_bot_local", "--bot" in args)
	root.add_child(scene)
	current_scene = scene
	if target == "wardrobe":
		scene.page = "coworker"
		scene.wardrobe = true
		scene._show_wardrobe()
	# Held-input override (writes the touch channel the driver reads every
	# frame): --steer=x,y --drift --boost. Shows drift / boost effects on demand.
	# Drift doubles as the brake, so --drift-at=N --steer2=x,y holds a new line
	# and the drift only once the chair is already rolling.
	var steer := option(args, "steer", "")
	if "input" in scene: # The menu has no driver.
		if steer != "":
			scene.input.touch_move = Vector2(float(steer.get_slice(",", 0)), float(steer.get_slice(",", 1)))
		scene.input.touch_drift = "--drift" in args
		scene.input.touch_boost = "--boost" in args
	var drift_at := int(option(args, "drift-at", "-1"))
	var steer_later := option(args, "steer2", "")
	# --until=boost|drift|turbo shoots on a game state instead of a frame count,
	# because a slow renderer runs several physics ticks per drawn frame. Drift
	# and turbo steer in a widening circle so the slide never straightens out.
	var until := option(args, "until", "")
	var rider: CharacterBody3D = scene.actors.get(scene.local_id) if until != "" else null
	var straight := Vector2(0, -1)
	var turning := 0.0
	var drift_began := false
	var sliding := 0
	for i in frames:
		if i == drift_at:
			scene.input.touch_drift = true
			if steer_later != "":
				scene.input.touch_move = Vector2(float(steer_later.get_slice(",", 0)), float(steer_later.get_slice(",", 1)))
		if rider:
			var speed := Vector2(rider.velocity.x, rider.velocity.z).length()
			if until in ["drift", "turbo"] and not drift_began and speed > 5.5:
				drift_began = true
				scene.input.touch_boost = false
				scene.input.touch_drift = true
			if drift_began and until == "turbo" and rider.drift_tier >= 1:
				scene.input.touch_drift = false # Release the slide: the kick fires.
				scene.input.touch_move = straight
			if drift_began and scene.input.touch_drift:
				turning += rider.get_process_delta_time() * 2.6
				scene.input.touch_move = Vector2(sin(turning), -cos(turning))
			if until == "boost" and rider.boost_active and speed > 7.0 and rider.boost_charge < 80.0:
				break
			# A wall can end the slide early; fall back to a drawn-frame budget.
			if drift_began:
				sliding += 1
			if until == "drift" and (rider.drift_tier >= 2 or sliding >= 9):
				break
			if until == "turbo" and not scene.input.touch_drift and (rider.kick > 0.3 or sliding >= 14):
				break
		await process_frame
	await RenderingServer.frame_post_draw
	print("FRAME_PRIMITIVES ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("FRAME_DRAW_CALLS ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	root.get_texture().get_image().save_png("/tmp/friday-%s.png" % name)
	print("CAPTURED /tmp/friday-%s.png" % name)
	quit()
