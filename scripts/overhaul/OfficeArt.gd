extends RefCounted
## Partitions, signs and floor markings are presentation only.
const Kit = preload("res://scripts/overhaul/OfficeKit.gd")
const Closing = preload("res://scripts/overhaul/ClosingTime.gd")
const Quality = preload("res://scripts/overhaul/GraphicsQuality.gd")
const Surfaces = preload("res://scripts/overhaul/Surfaces.gd")
const FLOORS := [Color("8e9b89"), Color("a19a83"), Color("a69b8f"), Color("82958f")]
const DEPARTMENTS := [Color("356e64"), Color("8c672f"), Color("985748"), Color("466275")]
## Soft carpet upstairs; the break room and ground floor are hard flooring.
const FLOOR_SURFACE := ["carpet", "carpet", "tile", "tile"]
const RUGS := [Color("b0714f"), Color("7d8a5a"), Color("4f6d84"), Color("9a6a3c")]
const POSTERS := [Color("e0a23c"), Color("377f80"), Color("c4553a"), Color("5b6f9e"), Color("d9cfb4")]
## Wall slots between the window bays (Kit.room leaves gaps every 8 m).
const POSTER_SLOTS := [-16.0, -8.0, 8.0, 16.0]
## Cleared by the offline lightmap baker so fixtures are never baked in.
static var decorate := true

static func stage(parent: Node3D) -> void:
	var art := Node3D.new()
	parent.add_child(art)
	Kit.decor_box(art, Vector3(28, 0.4, 20), Vector3(0, -0.22, 0), Color("798a81"))
	for x in range(-12, 14, 2):
		Kit.decor_box(art, Vector3(0.018, 0.008, 20), Vector3(x, 0, 0), Color("5e7469"))
	Kit.decor_box(art, Vector3(28, 5.5, 0.3), Vector3(0, 2.7, -4.5), Color("cfc6ad"))
	Kit.decor_box(art, Vector3(28, 0.94, 0.34), Vector3(0, 0.47, -4.28), Kit.TEAL)
	for x in [-5.0, -1.7, 1.6]:
		_window(art, Vector3(x, 2.85, -4.28))
	Kit.decor_box(art, Vector3(2.05, 3.1, 0.18), Vector3(4.4, 1.55, -4.12), Kit.INK)
	Kit.decor_box(art, Vector3(1.82, 2.88, 0.18), Vector3(4.4, 1.45, -3.99), Color("b35c38"))
	Kit.decor_box(art, Vector3(1.6, 0.065, 0.08), Vector3(4.4, 1.07, -3.87), Kit.IVORY)
	Kit.sign(art, "EXIT  →", Vector3(4.4, 3.55, -3.96), Vector2(1.7, 0.48))
	var rug := Kit.decor_box(art, Vector3(3.1, 0.012, 2.5), Vector3(0.8, 0.01, 0.1), Color("afa68d"))
	rug.material_override = Surfaces.get_material("carpet", Color("d2c49b"))
	for i in 6:
		var sheet := Kit.decor_box(art, Vector3(0.22, 0.008, 0.31), Vector3(1.1 + i * 0.35, 0.02, 1.9 - i * 0.3), Kit.IVORY)
		sheet.rotation.y = i * 0.9
	Kit.batch_decor(art)
	Surfaces.dress(art)
	# HIGH only: a pendant over the desk warms the hero, and the window glass
	# picks up the late-afternoon sun.
	_pendant(art, Vector3(-0.8, 0, -1.5), Color("fff1c9"))
	Kit.prop(parent, "desk", Vector3(-0.8, 0, -2.6), 0.2, false)
	Kit.prop(parent, "plant", Vector3(3.1, 0, -3.35), 0, false)
	Kit.prop(parent, "cabinet", Vector3(6.2, 0, -2.8), 0, false)

static func _window(parent: Node3D, position: Vector3) -> void:
	Kit.decor_box(parent, Vector3(2.84, 2.67, 0.09), position, Kit.INK)
	var pane := Kit.decor_box(parent, Vector3(2.71, 2.54, 0.07), position + Vector3(0, 0, 0.05), Kit.INK)
	pane.material_override = Closing.skyline(roundi((position.x + 5.0) / 3.3))
	for side in [-1, 1]:
		Kit.decor_box(parent, Vector3(0.052, 2.55, 0.08), position + Vector3(side * 0.45, 0, 0.1), Kit.INK)
	for i in 5:
		Kit.decor_box(parent, Vector3(2.75, 0.07, 0.13), position + Vector3(0, 1.18 - i * 0.11, 0.13), Kit.IVORY)

static func course_rooms(course: Resource, rooms: Array[Node3D]) -> void:
	for zone in rooms.size():
		var room := rooms[zone]
		if room.has_node("DepartureArt"):
			continue
		for label in room.find_children("*", "Label3D", true, false):
			if label.text.begins_with("SHORTCUT"):
				label.text = "HOP ACROSS THE CHECKERS"
				label.position.z = -3
		var art := Node3D.new()
		art.name = "DepartureArt"
		room.add_child(art)
		var accent: Color = DEPARTMENTS[zone % DEPARTMENTS.size()]
		var surface: String = FLOOR_SURFACE[zone % FLOOR_SURFACE.size()]
		_floor(art, FLOORS[zone % FLOORS.size()], surface)
		for side in [-1, 1]:
			Kit.decor_box(art, Vector3(0.09, 0.75, 43), Vector3(side * 23.69, 0.375, 0), accent)
			Kit.decor_box(art, Vector3(0.13, 0.014, 43), Vector3(side * 22.9, 0.03, 0), Kit.IVORY)
			for slot in POSTER_SLOTS.size():
				_wall_piece(art, side, zone, slot, accent)
		Kit.sign(art, "%02d  /  %s" % [4 - zone, course.zone_names[zone].to_upper()], Vector3(-16, 2.5, -20.9), Vector2(9, 1), accent)
		if zone < 3:
			var x := 13.0 if zone % 2 == 0 else -13.0
			Kit.sign(art, "EXIT  ↓  %02d" % (3 - zone), Vector3(x, 3.1, 21.1), Vector2(5.6, 0.85)).rotation.y = PI
			_hazard_stripe(art, x, 20.4, 11)
		for node in room.find_children("*", "MeshInstance3D", true, false):
			var dimensions: Vector3 = node.get_aabb().size
			if dimensions.is_equal_approx(Vector3(0.6, 4.3, 0.6)) or dimensions.is_equal_approx(Vector3(0.8, 0.14, 3)):
				node.visibility_range_begin = 7.0
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if decorate:
			Closing.windows(art)
			Closing.route(art, course, zone)
			_dress(art, room, course, zone, accent, side_offset(zone))
		Kit.batch_decor(art)
		Surfaces.dress(art)

## Every layout shares one floor plan; `side` mirrors the open end of odd floors.
static func side_offset(zone: int) -> float:
	return 1.0 if zone % 2 == 0 else -1.0

static func arena(room: Node3D, mode: String) -> void:
	var art := Node3D.new()
	room.add_child(art)
	Closing.windows(art)
	if mode == "hauled":
		_floor(art, Color("82949a"), "concrete")
		for x in [-14.0, 0.0, 14.0]:
			for z in [-10.0, 8.0]:
				_pendant(art, Vector3(x, 0, z), Color("dfe8ee"))
	else:
		_floor(art, Color("b4a98d"), "tile")
		for row in 4:
			_pendant(art, Vector3(-14.0 if row % 2 == 0 else 14.0, 0, -13.0 + row * 8.0), Color("fff1c9"))
	Surfaces.dress(art)
	if mode == "hauled":
		_hazard_stripe(art, 13, 10.7, 11)
		Kit.sign(art, "LOADING BAY  /  HANDLE WITH CARE", Vector3(0, 2.1, -21.4), Vector2(14, 0.95), Kit.INK)
	else:
		for row in 4:
			var z := -13.0 + row * 8.0
			Kit.decor_box(art, Vector3(38, 0.012, 0.085), Vector3(0, 0.03, z - 2.5), Kit.IVORY)
			var aisle := Kit.sign(art, "AISLE %02d" % (row + 1), Vector3(-23.5, 2.5, z), Vector2(2.6, 0.8))
			aisle.rotation.y = PI / 2
	Kit.batch_decor(art)

static func _floor(parent: Node3D, color: Color, surface := "carpet") -> void:
	var slab := Kit.decor_box(parent, Vector3(47.5, 0.008, 43.5), Vector3(0, 0.016, 0), color)
	slab.material_override = Surfaces.get_material(surface, color)
	if surface == "carpet":
		return # Carpet is continuous; hard flooring keeps its expansion joints.
	for z in range(-20, 22, 4):
		Kit.decor_box(parent, Vector3(47.5, 0.005, 0.025), Vector3(0, 0.023, z), color.darkened(0.13))
	for x in range(-20, 22, 4):
		Kit.decor_box(parent, Vector3(0.025, 0.005, 43.5), Vector3(x, 0.023, 0), color.darkened(0.13))

## Layout flavour that rides on top of the baked geometry: partitions dressed by
## department, a rug where the layout has open floor, and HIGH-only pendants.
static func _dress(art: Node3D, room: Node3D, course: Resource, zone: int, accent: Color, side: float) -> void:
	var layout: String = course.id
	var tone: Color = RUGS[zone % RUGS.size()]
	for row in 2:
		var spine_z := -9.5 + row * 13.0
		var gap_side: float = side if row == 0 else -side
		var start: float = -gap_side * 6.5
		# Boards sit flush on the open face of each spine, out of the racing line.
		for offset in [-9.0, 0.0, 9.0]:
			var x: float = start + float(offset)
			if layout == "cubicle_maze":
				Kit.decor_box(art, Vector3(2.6, 0.78, 0.05), Vector3(x, 0.62, spine_z - 0.13), Color("c7a26a")).material_override = Surfaces.get_material("cork", Color("c7a26a"))
				for note in 6:
					var hue: Color = POSTERS[(zone + note) % POSTERS.size()]
					Kit.decor_box(art, Vector3(0.2, 0.24, 0.012), Vector3(x - 1.0 + (note % 3) * 0.62, 0.5 + (note / 3) * 0.3, spine_z - 0.165), hue)
			elif layout == "executive":
				Kit.decor_box(art, Vector3(2.6, 0.78, 0.05), Vector3(x, 0.62, spine_z - 0.13), Kit.INK)
				var veneer := Kit.decor_box(art, Vector3(2.42, 0.62, 0.05), Vector3(x, 0.62, spine_z - 0.15), Color("7a4a2c"))
				veneer.material_override = Surfaces.get_material("wood", Color("7a4a2c"))
			else:
				Kit.decor_box(art, Vector3(2.6, 1.1, 0.05), Vector3(x, 0.78, spine_z - 0.13), Kit.INK)
				Kit.decor_box(art, Vector3(2.46, 0.96, 0.05), Vector3(x, 0.78, spine_z - 0.15), Color("f6f3ea"))
				for stroke in 4:
					var ink: Color = [Kit.TEAL, Kit.ORANGE, Kit.INK, Kit.TEAL][stroke]
					Kit.decor_box(art, Vector3(1.2 - stroke * 0.17, 0.035, 0.012), Vector3(x - 0.45 + stroke * 0.2, 1.05 - stroke * 0.2, spine_z - 0.18), ink)
	if layout == "executive":
		var rug := Kit.decor_box(art, Vector3(7.5, 0.012, 2.6), Vector3(0, 0.03, -3.0), tone)
		rug.material_override = Surfaces.get_material("carpet", tone)
		Kit.decor_box(art, Vector3(7.9, 0.01, 0.12), Vector3(0, 0.034, -4.36), Kit.IVORY)
		Kit.decor_box(art, Vector3(7.9, 0.01, 0.12), Vector3(0, 0.034, -1.64), Kit.IVORY)
	for spot in [Vector3(-9, 0, -9), Vector3(9, 0, -9), Vector3(-9, 0, 7), Vector3(9, 0, 7)]:
		_pendant(art, spot, Color("fff1c9") if zone < 3 else Color("ffe2b0"))

## One framed piece in a wall slot: poster, clock or noticeboard by position.
static func _wall_piece(art: Node3D, side: int, zone: int, slot: int, accent: Color) -> void:
	var x := side * 23.8
	var z: float = POSTER_SLOTS[slot]
	if slot % 3 == 1:
		var face := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.34
		disc.bottom_radius = 0.34
		disc.height = 0.05
		disc.radial_segments = 24
		face.mesh = disc
		face.rotation_degrees.z = 90.0
		face.position = Vector3(x - side * 0.06, 2.45, z)
		face.material_override = Kit.material(Color("f6f3ea"), 0.6)
		art.add_child(face)
		for hand in 2:
			var needle := Kit.decor_box(art, Vector3(0.035 if hand == 0 else 0.028, 0.24 if hand == 0 else 0.17, 0.02), Vector3(x - side * 0.1, 2.45 + (0.1 if hand == 0 else 0.07), z), Kit.INK)
			needle.rotation.x = (0.4 if zone % 2 == 0 else 1.9) if hand == 0 else 2.4
	else:
		var paper: Color = POSTERS[(zone * 2 + slot) % POSTERS.size()]
		Kit.decor_box(art, Vector3(0.05, 1.42, 1.04), Vector3(x - side * 0.03, 2.05, z), Kit.INK)
		var panel := Kit.decor_box(art, Vector3(0.05, 1.28, 0.9), Vector3(x - side * 0.05, 2.05, z), paper)
		if slot % 3 == 2:
			panel.material_override = Surfaces.get_material("cork", Color("c7a26a"))
		# A department colour band ties each piece to its floor.
		Kit.decor_box(art, Vector3(0.05, 0.22, 0.9), Vector3(x - side * 0.07, 1.52, z), accent)
		for line in 3:
			Kit.decor_box(art, Vector3(0.05, 0.05, 0.5), Vector3(x - side * 0.07, 2.4 - line * 0.16, z - 0.1), Kit.IVORY)

## Hanging fixture: emissive shade plus a shadowless warm light. HIGH only.
static func _pendant(art: Node3D, spot: Vector3, tint: Color) -> void:
	var lamp := Node3D.new()
	lamp.position = spot
	art.add_child(lamp)
	Quality.tier(lamp)
	Kit.decor_box(lamp, Vector3(0.03, 0.5, 0.03), Vector3(0, 3.85, 0), Kit.INK)
	var shade := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.09
	cone.bottom_radius = 0.46
	cone.height = 0.3
	cone.radial_segments = 20
	shade.mesh = cone
	shade.position.y = 3.45
	shade.material_override = Surfaces.get_material("lamp", tint)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(shade)
	var glow := OmniLight3D.new()
	glow.position.y = 3.2
	glow.light_color = Color("ffe6c2")
	glow.light_energy = 1.15
	glow.omni_range = 8.5
	glow.omni_attenuation = 1.4
	glow.shadow_enabled = false
	Quality.tier(glow)
	lamp.add_child(glow)

static func _hazard_stripe(parent: Node3D, x: float, z: float, count: int) -> void:
	for i in count:
		var stripe := Kit.decor_box(parent, Vector3(0.25, 0.008, 0.7), Vector3(x + (i - count / 2.0) * 0.48, 0.039, z), Kit.ORANGE if i % 2 else Kit.INK)
		stripe.rotation.y = -0.38
