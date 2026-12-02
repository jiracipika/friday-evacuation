extends SceneTree
## Pins the LOW / HIGH preset, the drift mini-turbo and the ride effects.
## Headless. Switches presets through GraphicsQuality.select(), so run it
## WITHOUT a --graphics flag (that flag wins over select by design).
const Quality = preload("res://scripts/overhaul/GraphicsQuality.gd")
const Surfaces = preload("res://scripts/overhaul/Surfaces.gd")
const Motor = preload("res://scripts/overhaul/ChairMotor.gd")
const Command = preload("res://scripts/overhaul/DrivingCommand.gd")
const Kit = preload("res://scripts/overhaul/OfficeKit.gd")
const FX = preload("res://scripts/overhaul/RideFX.gd")
const Skids = preload("res://scripts/overhaul/SkidMarks.gd")
const STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, words: String) -> void:
	if not condition:
		failures.append(words)

func settle() -> void:
	for frame in 6:
		await process_frame

## What gameplay is made of: every collision shape's world transform and every
## pick-up / hazard position. Must be identical on both presets.
func gameplay(game: Node) -> Array:
	var shapes: Array = []
	for body in game.find_children("*", "CollisionShape3D", true, false):
		shapes.append(body.global_transform.origin.snapped(Vector3.ONE * 0.001))
	shapes.sort()
	var spots: Array = []
	for pickup in game.builder.pickups:
		spots.append(pickup.position.snapped(Vector3.ONE * 0.001))
	for hazard in game.builder.hazards:
		spots.append(hazard.base.snapped(Vector3.ONE * 0.001))
	return [shapes, spots]

func presets(session: Node) -> void:
	for level in [Quality.LOW, Quality.HIGH]:
		Quality.select(level)
		var high: bool = level == Quality.HIGH
		var launch: Node = load("res://scenes/overhaul/OfficeLaunch.tscn").instantiate()
		root.add_child(launch)
		await settle()
		var world: WorldEnvironment = launch.find_children("*", "WorldEnvironment", true, false)[0]
		var env := world.environment
		check(is_equal_approx(root.scaling_3d_scale, 1.0 if high else Quality.LOW_SCALE), "3D resolution scale follows the preset")
		check(root.msaa_3d == (Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED), "MSAA follows the preset")
		check(env.glow_enabled == high and env.fog_enabled == high, "Glow and fog are HIGH only")
		var fixtures := 0
		for node in launch.find_children("*", "", true, false):
			if node.is_in_group(Quality.HIGH_ONLY):
				fixtures += 1
				check(node.visible == high, "HIGH-only dressing visibility: " + str(node.name))
		check(fixtures > 0, "The menu stage carries HIGH-only dressing")
		var sun: DirectionalLight3D = launch.find_children("*", "DirectionalLight3D", true, false)[0]
		check(is_equal_approx(sun.directional_shadow_max_distance, Quality.VIEW[level]), "Shadow distance follows the preset")
		check(Surfaces.get_material("carpet").normal_enabled == high, "Normal maps are HIGH only")
		check(Surfaces.get_material("lamp").emission_enabled == high, "Lamp emission is HIGH only")
		check(Surfaces.get_material("glass").emission_enabled == high, "Window glow is HIGH only")
		launch.queue_free()
		await settle()
	# A saved preset survives without touching any option (regression guard for
	# the cache: the menu and the game must agree without re-reading the file).
	Quality.select(Quality.LOW)
	check(Quality.current() == Quality.LOW and not Quality.high(), "LOW reads back as LOW")

## Race scene on each preset: gameplay identical, cues present on both.
func race(session: Node, level: int) -> Array:
	Quality.select(level)
	var high := level == Quality.HIGH
	session.configuration.mode = "evacuation"
	session.configuration.bots = 2
	var game: Node = load("res://scenes/overhaul/OfficeGame.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	current_scene = game
	await settle()
	var facts := gameplay(game)
	for pickup in game.builder.pickups:
		check(pickup.node.get_node_or_null("Halo") != null, "Pick-up cue exists on " + Quality.LABELS[level])
	for hazard in game.builder.hazards:
		check(hazard.node.get_node_or_null("Halo") != null, "Hazard cue exists on " + Quality.LABELS[level])
	check(game.checkpoint_marker.visible, "Checkpoint ring is visible on " + Quality.LABELS[level])
	check(game.checkpoint_beam.visible == high, "Checkpoint light shaft is HIGH only")
	check(game.find_children("*", "OmniLight3D", true, false).any(func(light): return light.visible) == high, "Pendant lights switch with the preset")
	check(is_equal_approx(game.camera.far, Quality.CAMERA_FAR[level]), "View distance follows the preset")
	check(game.get_node("SkidMarks") != null, "Skid pool exists on " + Quality.LABELS[level])
	for actor in game.actors.values():
		check(actor.fx != null and actor.fx.sparks != null, "Every rider has effects on " + Quality.LABELS[level])
	game.queue_free()
	await settle()
	return facts

func parity(session: Node) -> void:
	var low: Array = await race(session, Quality.LOW)
	var high: Array = await race(session, Quality.HIGH)
	check(low[0] == high[0], "Collision layout is identical on LOW and HIGH")
	check(low[1] == high[1], "Pick-up and hazard placement is identical on LOW and HIGH")

## One chair on a big floor. Returns once it has settled onto the ground.
func rider(profile := "balanced") -> CharacterBody3D:
	var world := Node3D.new()
	root.add_child(world)
	world.add_to_group("fx_world")
	Kit.solid(world, Vector3(500, 0.3, 500), Vector3(0, -0.15, 0), Color.GRAY)
	world.add_child(Skids.create())
	var actor := Motor.new()
	actor.profile_id = profile
	actor.position = Vector3(0, 0.7, 0)
	world.add_child(actor)
	var fx := FX.new()
	fx.rider_id = 1
	actor.visual_heading.add_child(fx)
	actor.fx = fx
	# Long enough to land: is_on_floor() is only valid after the first contact.
	for frame in 14:
		await physics_frame
		actor.step(Command.make(), STEP, false)
	return actor

## Slide for `seconds`, steering a fixed angle off the current heading.
func slide(actor: CharacterBody3D, seconds: float, offset := 0.5) -> void:
	for tick in int(seconds / STEP):
		await physics_frame
		var heading := Vector2(actor.velocity.x, actor.velocity.z).normalized()
		actor.step(Command.make(heading.rotated(offset), false, true), STEP)

func mini_turbo() -> void:
	var events: Array = []
	var actor := await rider()
	actor.motor_event.connect(func(kind: String, _strength: float): events.append(kind))
	actor.velocity = Vector3(6, 0, 0)
	await slide(actor, 1.25)
	check(actor.drift_active and actor.drift_tier == 1, "A 1.25 s slide banks tier 1")
	check(actor.kick == 0.0, "Nothing fires while the slide is held")
	actor.step(Command.make(Vector2.RIGHT), STEP)
	check(is_equal_approx(actor.kick, Motor.KICK_TIME[1]), "Releasing a tier-1 slide fires the mini-turbo")
	check(events.back() == "turbo", "The mini-turbo raises a motor event")
	for tick in 25:
		await physics_frame
		actor.step(Command.make(Vector2.RIGHT), STEP)
	var kicked := Vector2(actor.velocity.x, actor.velocity.z).length()
	check(actor.kick > 0.0 and kicked > 6.8, "The kick outruns plain top speed")
	for tick in 60:
		await physics_frame
		actor.step(Command.make(Vector2.RIGHT), STEP)
	check(actor.kick == 0.0, "The kick runs out")
	check(events.count("turbo") == 1, "The kick never re-fires on its own")
	actor.velocity = Vector3(6, 0, 0)
	actor.position = Vector3(0, 0.7, 0)
	await slide(actor, 2.5)
	check(actor.drift_tier == 2, "A 2.4 s slide banks tier 2")
	actor.step(Command.make(Vector2.RIGHT), STEP)
	check(is_equal_approx(actor.kick, Motor.KICK_TIME[2]), "Releasing a tier-2 slide fires the longer kick")
	# Drifting in a straight line is just a brake: no bank, no kick.
	actor.velocity = Vector3(6, 0, 0)
	await slide(actor, 3.0, 0.0)
	check(actor.drift_tier == 0, "A straight drift banks nothing")
	actor.step(Command.make(Vector2.RIGHT), STEP)
	check(actor.kick == 0.0 and events.count("turbo") == 2, "No kick without a real slide")
	# State travels: a snapshot taken mid-slide restores the same bank.
	actor.velocity = Vector3(6, 0, 0)
	await slide(actor, 1.3)
	var state: Dictionary = actor.snapshot()
	check(state.has("k") and state.has("dt"), "Snapshots carry the mini-turbo state")
	actor.kick = 0.0
	actor.drift_time = 0.0
	actor.restore(state)
	check(is_equal_approx(actor.drift_time, float(state.dt)) and actor.drift_tier == 1, "Restore brings back the bank")
	actor.get_parent().free()

func effects() -> void:
	for level in [Quality.LOW, Quality.HIGH]:
		Quality.select(level)
		var high: bool = level == Quality.HIGH
		var actor := await rider("agile")
		var fx: Node = actor.fx
		actor.velocity = Vector3(6, 0, 0)
		var pool: MultiMeshInstance3D = actor.get_tree().get_first_node_in_group("skid_marks")
		var marks := 0
		for tick in 90:
			await physics_frame
			var heading := Vector2(actor.velocity.x, actor.velocity.z).normalized()
			actor.step(Command.make(heading.rotated(0.5), false, true), STEP)
			fx.update(actor, STEP, false)
			if tick == 40:
				marks = pool.alive
		check(actor.drift_active, "Chair is sliding on " + Quality.LABELS[level])
		check(fx.sparks.emitting == (high and actor.drift_tier > 0), "Sparks glow on HIGH only, once a tier is banked")
		check(fx.trail.emitting == (high and actor.boost_active), "Boost trail follows the boost on HIGH only")
		check(marks > 0 and pool.visible, "Drifting lays skid marks on " + Quality.LABELS[level])
		check(not fx.dust.emitting, "No dust while simply sliding")
		# A hard landing puffs; the spawn settle does not.
		var settled := await rider("agile")
		settled.fx.fall_speed = -9.0
		settled.fx.was_airborne = true
		settled.fx.update(settled, STEP, false)
		check(not settled.fx.dust.emitting, "No dust during the spawn warm-up")
		settled.fx.warmup = 0.0
		settled.fx.was_airborne = true
		settled.fx.fall_speed = -9.0
		settled.fx.update(settled, STEP, false)
		check(settled.fx.dust.emitting, "A hard landing puffs dust")
		for node in fx.find_children("*", "GPUParticles3D", true, false):
			check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Effects never cast shadows")
		actor.get_parent().free()
		settled.get_parent().free()

func run() -> void:
	var session := root.get_node("OfficeSession")
	await presets(session)
	await parity(session)
	await mini_turbo()
	await effects()
	Quality.reload()
	print("GRAPHICS_CHECK failures=", failures)
	quit(0 if failures.is_empty() else 1)
