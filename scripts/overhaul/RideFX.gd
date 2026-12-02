extends Node3D
## Presentation-only feedback for one chair. Nothing here feeds back into the
## simulation: sparks, trail and dust read motor state every frame, so local,
## remote and AI riders all get the same treatment.
##
## LOW keeps the dust but skips the glow layers (sparks, boost trail). Skid
## marks live in one shared pool (SkidMarks) because they must outlive the
## chair that drew them.
const Quality = preload("res://scripts/overhaul/GraphicsQuality.gd")
const TIER_COLORS := [Color(0.55, 0.95, 1.0), Color(1.0, 0.62, 0.2)]
## Chairs settle onto the floor for a few frames after spawning; never puff then.
const WARMUP := 0.35
var sparks: GPUParticles3D
var trail: GPUParticles3D
var dust: GPUParticles3D
var skids: Node
var rider_id := 0
var was_airborne := false
var fall_speed := 0.0
var previous_stun := 0.0
var warmup := WARMUP

func _ready() -> void:
	# Every layer exists on both presets; LOW simply never switches them on.
	sparks = _layer(48, _cube(0.075), _skin(Color(0.7, 0.95, 1.0), 2.2))
	var heat := sparks.process_material
	heat.direction = Vector3.UP
	heat.spread = 60.0
	heat.initial_velocity_min = 2.4
	heat.initial_velocity_max = 4.6
	heat.gravity = Vector3(0, -15, 0)
	heat.scale_min = 0.5
	heat.angle_min = -180.0
	heat.angle_max = 180.0
	trail = _layer(70, _quad(0.32), _skin(Color(1.0, 0.66, 0.36), 0.0, true))
	var steam := trail.process_material
	steam.direction = Vector3(0, 0.5, 1)
	steam.spread = 18.0
	steam.initial_velocity_min = 1.2
	steam.initial_velocity_max = 2.6
	steam.gravity = Vector3(0, 1.6, 0)
	steam.scale_min = 0.5
	steam.scale_max = 0.95
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.45))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	steam.color_ramp = ramp
	dust = _layer(14, _quad(0.45), _skin(Color(0.9, 0.87, 0.78), 0.0, true))
	dust.one_shot = true
	dust.explosiveness = 1.0
	var puff := dust.process_material
	puff.direction = Vector3.UP
	puff.spread = 80.0
	puff.initial_velocity_min = 1.2
	puff.initial_velocity_max = 2.6
	puff.gravity = Vector3(0, -1.2, 0)
	puff.damping_min = 2.0
	puff.damping_max = 4.0
	puff.scale_min = 0.6
	puff.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	puff.color_ramp = fade

func update(actor: CharacterBody3D, delta: float, calm: bool) -> void:
	if skids == null and actor.is_inside_tree():
		skids = actor.get_tree().get_first_node_in_group("skid_marks")
	warmup = maxf(0.0, warmup - delta)
	var airborne: bool = not actor.is_on_floor()
	# Judge the landing before the fall speed is cleared for the grounded frame.
	if was_airborne and not airborne and fall_speed < -4.0:
		_puff(clampf(-fall_speed / 16.0, 0.5, 1.6))
	fall_speed = minf(fall_speed, actor.velocity.y) if airborne else 0.0
	# A fresh stun means a hit just landed (roomba, trap or a rival shunt).
	if actor.stun > 0.0 and previous_stun <= 0.0 and actor.immunity > 1.0:
		_puff(1.4)
	previous_stun = actor.stun
	was_airborne = airborne
	if warmup > 0.0:
		dust.emitting = false
	var sliding: bool = actor.drift_active and actor.is_on_floor() and actor.drift_tier > 0
	var surging: bool = actor.boost_active or actor.kick > 0.0
	var glow: bool = Quality.high() and not calm
	sparks.emitting = sliding and glow
	if sliding:
		sparks.process_material.color = TIER_COLORS[mini(actor.drift_tier, 2) - 1]
	trail.emitting = surging and glow
	if skids and actor.is_on_floor() and actor.enabled:
		var ground: float = actor.position.y - 0.6 + 0.045
		var side := Vector3(cos(actor.facing), 0, -sin(actor.facing)) * 0.3
		skids.draw(rider_id, Vector3(actor.position.x - side.x, ground, actor.position.z - side.z), Vector3(actor.position.x + side.x, ground, actor.position.z + side.z), actor.drift_active)
	else:
		_lift()

func _puff(strength: float) -> void:
	if warmup > 0.0:
		return
	dust.amount = int(6 + 8 * strength)
	dust.restart()
	dust.emitting = true # A finished one-shot needs emitting raised again.

## Clears the strip so the next drift starts a fresh line.
func _lift() -> void:
	if skids:
		skids.draw(rider_id, Vector3.ZERO, Vector3.ZERO, false)

func _layer(count: int, mesh: Mesh, skin: Material) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = count
	particles.lifetime = 0.5
	particles.emitting = false
	particles.draw_pass_1 = mesh
	particles.material_override = skin
	particles.process_material = ParticleProcessMaterial.new()
	particles.local_coords = false
	# Soft sprites must never land in the sun's shadow map as opaque squares.
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles

static func _cube(size: float) -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	return mesh

static func _quad(size: float) -> Mesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * size
	return mesh

## Unshaded so particles read as light, not as lit plastic. `fade` layers get a
## soft radial sprite so they never show a hard square edge. HIGH adds emission
## so sparks and the boost trail bloom.
static func _skin(color: Color, glow := 0.0, fade := false) -> StandardMaterial3D:
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.vertex_color_use_as_albedo = true
	skin.albedo_color = color
	if fade:
		skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var sprite := GradientTexture2D.new()
		sprite.width = 32
		sprite.height = 32
		sprite.fill = GradientTexture2D.FILL_RADIAL
		sprite.fill_from = Vector2(0.5, 0.5)
		sprite.fill_to = Vector2(0.5, 0.0)
		var falloff := Gradient.new()
		falloff.set_color(0, Color(1, 1, 1, 1))
		falloff.set_color(1, Color(1, 1, 1, 0))
		sprite.gradient = falloff
		skin.albedo_texture = sprite
		skin.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	if glow > 0.0 and Quality.high():
		skin.emission_enabled = true
		skin.emission = color
		skin.emission_energy_multiplier = glow
	return skin
