extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func run() -> void:
	var session := root.get_node("OfficeSession")
	session.configuration.bots = 1
	for mode in ["evacuation", "pizza"]:
		session.configuration.mode = mode
		var game = load("res://scenes/overhaul/OfficeGame.tscn").instantiate()
		root.add_child(game)
		game.set_physics_process(false)
		await physics_frame
		var rules = game.rules
		var player = game.actors[1]
		var rival = game.actors[-1]
		rules.countdown = 0
		rules.state.phase = "running"
		if mode == "evacuation":
			player.checkpoint = 2
			player.position = Vector3(0, 19.5, -3)
			rules.tick(0.01)
			check(player.checkpoint == 2, "Stationary jump skipped a gate")
			player.position.x = 0.04
			player.velocity = Vector3(-9, 0, 0)
			player.move_and_slide()
			rules.tick(0.01)
			check(player.checkpoint == 3, "Airborne crossing missed")
			player.stun = 0.4
			player.drift_time = 1.2
			player.respawn()
			check(player.stun == 0 and player.drift_time == 0 and player.position.x == 0, "Unsafe recovery")
			player.checkpoint = 30
			player.position = Vector3(-13, 0.6, 228.9)
			rules.tick(0.01)
			check(player.finish_time < 0, "Finished short of the line")
			player.position.z = 229.1
			rules.tick(0.01)
			check(player.finish_time > 0 and rules.state.remaining == 25, "Finish or grace clock missing")
			rival.checkpoint = 30
			rival.position = player.position
			rules.tick(0.01)
			check(game._ahead(1, -1) and rules.finished, "Close finish ranked by ID")
		else:
			var pad = rules.state.pads[0]
			player.position = pad.p + Vector3.UP * 0.45
			rules.tick(2.5)
			rival.position = player.position
			rules.tick(0.6)
			check(pad.owner == 0 and pad.progress == 0, "Contested capture")
			rival.position = Vector3.ZERO
			rules.tick(1.0)
			player.position = Vector3.ZERO
			rules.tick(0.1)
			check(pad.progress == 0 and pad.claimant == 0, "Abandoned capture retained")
		game.queue_free()
		await process_frame
	print("CLOSING_TIME_CHECK ", failures)
	quit(0 if failures.is_empty() else 1)
