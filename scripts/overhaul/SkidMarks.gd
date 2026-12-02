extends MultiMeshInstance3D
## One shared, fixed-size pool of tyre marks for the whole race.
##
## Chairs drop a quad per rear caster per few centimetres while drifting. The
## pool is a ring buffer: nothing is ever allocated during play, and old marks
## fade out over `LIFE` seconds instead of popping. Presentation only.
const CAPACITY := 700
const WIDTH := 0.11
const LIFE := 9.0
const STEP := 0.22
const OPACITY := 0.5
const GROUND := 0.048
## Collapsed transform for empty slots: no area, so nothing renders anywhere.
const NOTHING := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
var born := PackedFloat32Array()
var write := 0
var alive := 0
var clock := 0.0
var pens: Dictionary = {}

static func create() -> MultiMeshInstance3D:
	var marks = load("res://scripts/overhaul/SkidMarks.gd").new()
	marks.name = "SkidMarks"
	marks.add_to_group("skid_marks")
	var quad := ArrayMesh.new()
	var h := 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = quad
	multi.instance_count = CAPACITY
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.vertex_color_use_as_albedo = true
	skin.albedo_color = Color(0.07, 0.08, 0.09)
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	marks.multimesh = multi
	marks.material_override = skin
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.born.resize(CAPACITY)
	marks.born.fill(-LIFE)
	# Unwritten slots must be empty geometry, not merely transparent: 700 stacked
	# one-metre quads at the origin showed up in the sun's shadow map as acne.
	var blank := Color(1, 1, 1, 0)
	for index in CAPACITY:
		multi.set_instance_color(index, blank)
		multi.set_instance_transform(index, NOTHING)
	marks.visible = false
	return marks

## `left` / `right` are the two rear casters on the floor. `drifting` false
## lifts the pen so the next drift starts a new strip.
func draw(rider: int, left: Vector3, right: Vector3, drifting: bool) -> void:
	if not drifting:
		pens.erase(rider)
		return
	if not pens.has(rider):
		pens[rider] = [left, right]
		return
	var pen: Array = pens[rider]
	if left.distance_to(pen[0]) < STEP:
		return
	_stretch(pen[0], left)
	_stretch(pen[1], right)
	pens[rider] = [left, right]

func _stretch(from: Vector3, to: Vector3) -> void:
	var along := to - from
	along.y = 0.0
	if along.length() < 0.01:
		return
	var basis := Basis.looking_at(along.normalized(), Vector3.UP, true)
	basis = basis.scaled(Vector3(WIDTH, 1.0, along.length() + 0.06))
	var place := Transform3D(basis, (from + to) * 0.5 + Vector3(0, GROUND - from.y, 0))
	multimesh.set_instance_transform(write, place)
	multimesh.set_instance_color(write, Color(1, 1, 1, OPACITY))
	born[write] = clock
	write = (write + 1) % CAPACITY
	alive = mini(alive + 1, CAPACITY)
	visible = true

func _process(delta: float) -> void:
	clock += delta
	if not visible:
		return
	var faded := 0
	for index in CAPACITY:
		var age := clock - born[index]
		if age < LIFE:
			multimesh.set_instance_color(index, Color(1, 1, 1, OPACITY * (1.0 - age / LIFE)))
		elif age < LIFE + delta:
			# Crossed the limit this frame: retire it once.
			multimesh.set_instance_transform(index, NOTHING)
			faded += 1
	alive = maxi(0, alive - faded)
	if alive == 0:
		visible = false
