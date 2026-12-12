extends RefCounted
## Runtime art shared by imported courses, procedural rooms and the lobby.
const Kit = preload("res://scripts/overhaul/OfficeKit.gd")
static var views: Dictionary = {}

static func skyline(index: int) -> StandardMaterial3D:
	if views.has(index):
		return views[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 475 + index
	var image := Image.create_empty(384, 160, false, Image.FORMAT_RGB8)
	for y in 160:
		var sky := Color("6086a8").lerp(Color("ffad82"), smoothstep(0, 95, y))
		image.fill_rect(Rect2i(0, y, 384, 1), sky)
	if index == 1:
		for y in range(-24, 25):
			var radius := int(sqrt(576 - y * y))
			image.fill_rect(Rect2i(224 - radius, 66 + y, radius * 2 + 1, 1), Color("fff1bd"))
	for layer in 3:
		var x := 0
		while x < 384:
			var w := rng.randi_range(14, 34)
			var top := rng.randi_range(47, 98) + layer * 19
			var shade: Color = [Color("b07d83"), Color("665f79"), Color("30465a")][layer]
			shade = shade.lightened(rng.randf() * 0.12)
			image.fill_rect(Rect2i(x, top, w, 160 - top), shade)
			image.fill_rect(Rect2i(x + 4, top - 5, 7, 5), shade)
			image.fill_rect(Rect2i(x, top, 3, 160 - top), shade.lightened(0.16))
			for row in range(top + 4, 159, 6):
				for col in range(x + 5, x + w - 2, 5):
					if rng.randf() < 0.32:
						image.fill_rect(Rect2i(col, row, 3, 2), Color("ffcf92"))
			x += w
	image.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	views[index] = mat
	return mat

static func windows(art: Node3D) -> void:
	for side in [-1, 1]:
		for bay in 6:
			var z := -20.0 + bay * 8
			var pane := Kit.decor_box(art, Vector3(0.025, 2.16, 5.66), Vector3(side * 23.77, 2, z), Kit.INK)
			pane.material_override = skyline(bay if side == 1 else 5 - bay + 6)
			for offset in [-2.8, -0.94, 0.94, 2.8]:
				Kit.decor_box(art, Vector3(0.07, 2.2, 0.055), Vector3(side * 23.72, 2, z + offset), Kit.INK)
			Kit.decor_box(art, Vector3(0.08, 0.05, 5.65), Vector3(side * 23.72, 2.66, z), Kit.INK)

static func route(art: Node3D, course: Resource, zone: int) -> void:
	# Use the actual route so the wider executive floor and mirrored turns match.
	for i in range(zone * 8, zone * 8 + 6):
		var start: Vector3 = course.points[i] - Vector3(0, course.points[i].y - 0.04, zone * 68)
		var leg: Vector3 = course.points[i + 1] - course.points[i]
		var direction := leg.normalized()
		for step in range(3, int(leg.length()) - 1, 3):
			var center := start + direction * step
			for side in [-1, 1]:
				var wing := Kit.decor_box(art, Vector3(0.14, 0.009, 0.52), center + Vector3(direction.z, 0, -direction.x) * side * 0.19, Kit.IVORY)
				wing.rotation.y = atan2(direction.x, direction.z) - side * 0.85
	# Takeoff bars and the actual airborne crossing.
	var sign_x := 1 if zone % 2 == 0 else -1
	for n in 4:
		Kit.decor_box(art, Vector3(0.12, 0.012, 2.2), Vector3(sign_x * (3.6 - n * 0.35), 0.054, -3), Kit.ORANGE)
	for n in 10:
		Kit.decor_box(art, Vector3(0.38, 0.012, 0.5), Vector3(0, 0.054, -5.25 + n * 0.5), Kit.INK if n % 2 else Kit.IVORY)
