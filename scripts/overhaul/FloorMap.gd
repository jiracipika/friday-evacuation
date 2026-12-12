extends Control
## North-up floor plan. The outer pointer uses the driver's camera instead.
const UI = preload("res://scripts/overhaul/OfficeUI.gd")
var game: Node

func _init(owner_game: Node) -> void:
	game = owner_game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -18
	offset_top = 18
	offset_bottom = 164
	offset_left = -164

func _process(_delta: float) -> void:
	visible = game.actors.has(game.local_id) and not game.paused_local and not game.results_shown and get_parent().size.x >= 465
	if visible:
		queue_redraw()

func _project(p: Vector3, zone: int) -> Vector2:
	return Vector2(73, 73) + Vector2(p.x, p.z - zone * 68).limit_length(31) * 1.74

func _draw() -> void:
	if not game.actors.has(game.local_id):
		return
	var rider = game.actors[game.local_id]
	var zone := mini(3, (rider.checkpoint + 1) / 8)
	var points: Array = game.course.points
	var center := size * 0.5
	draw_circle(center, 71, UI.INK)
	draw_arc(center, 66, 0, TAU, 64, UI.MUTED, 2, true)
	for i in range(zone * 8, zone * 8 + 7):
		var a := _project(points[i], zone)
		var b := _project(points[i + 1], zone)
		draw_line(a, b, UI.MUTED if i < rider.checkpoint else UI.PAPER, 2, true)
	for id in game.actors:
		var other = game.actors[id]
		if id != game.local_id and mini(3, (other.checkpoint + 1) / 8) == zone:
			draw_circle(_project(other.position, zone), 3, Color("79d2cc"))
	var player := _project(rider.position, zone)
	draw_circle(player, 6, UI.INK)
	draw_circle(player, 4, UI.PAPER)
	if rider.finish_time >= 0 or rider.checkpoint + 1 >= points.size():
		return
	var goal: Vector3 = points[rider.checkpoint + 1]
	draw_arc(_project(goal, zone), 6, 0, TAU, 24, UI.ORANGE, 3, true)
	var offset: Vector3 = goal - rider.position
	offset.y = 0
	var basis: Basis = game.camera.global_basis
	var forward := -basis.z
	forward.y = 0
	var bearing := Vector2(offset.dot(basis.x), -offset.dot(forward.normalized())).normalized()
	if bearing.is_zero_approx():
		return
	var wing := bearing.orthogonal() * 7
	draw_colored_polygon(PackedVector2Array([center + bearing * 73, center + bearing * 59 + wing, center + bearing * 59 - wing]), UI.ORANGE)
