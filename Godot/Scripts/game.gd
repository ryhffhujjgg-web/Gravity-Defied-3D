extends Node3D

@export var track_length: float = 220.0
@export var max_speed: float = 34.0
@export var engine_force: float = 1550.0
@export var brake_force: float = 1900.0
@export var suspension_strength: float = 32000.0
@export var suspension_damping: float = 4200.0

var bike: RigidBody3D
var camera: Camera3D
var speed_label: Label
var front_ray: RayCast3D
var rear_ray: RayCast3D
var front_wheel: MeshInstance3D
var rear_wheel: MeshInstance3D
var touch_buttons: Array[Button] = []
var held_actions: Dictionary = {}

const WHEEL_RADIUS := 0.36
const SUSPENSION_REST := 0.48
const WHEELBASE := 1.28

func _ready() -> void:
    _build_environment()
    _build_track()
    _build_bike()
    _build_camera()
    _build_hud()
    _build_touch_controls()

func _physics_process(delta: float) -> void:
    if not is_instance_valid(bike):
        return

    var throttle := maxf(Input.get_action_strength("throttle"), 1.0 if held_actions.get("throttle", false) else 0.0)
    var brake := maxf(Input.get_action_strength("brake"), 1.0 if held_actions.get("brake", false) else 0.0)
    var steer := maxf(Input.get_action_strength("steer_right"), 1.0 if held_actions.get("steer_right", false) else 0.0) - maxf(Input.get_action_strength("steer_left"), 1.0 if held_actions.get("steer_left", false) else 0.0)
    var lean := maxf(Input.get_action_strength("lean_forward"), 1.0 if held_actions.get("lean_forward", false) else 0.0) - maxf(Input.get_action_strength("lean_back"), 1.0 if held_actions.get("lean_back", false) else 0.0)
    var forward := -bike.global_transform.basis.z
    var speed := bike.linear_velocity.length()
    var forward_speed := bike.linear_velocity.dot(forward)

    if throttle > 0.0 and absf(forward_speed) < max_speed:
        bike.apply_central_force(forward * throttle * engine_force)
    if brake > 0.0 and absf(forward_speed) > 0.15:
        bike.apply_central_force(-forward * signf(forward_speed) * brake * brake_force)
    bike.apply_central_force(-bike.linear_velocity * 24.0)

    _apply_suspension(front_ray)
    _apply_suspension(rear_ray)

    var grounded := front_ray.is_colliding() or rear_ray.is_colliding()
    var roll := bike.global_transform.basis.x.dot(Vector3.UP)
    if grounded:
        var righting := -roll * 1150.0 - bike.angular_velocity.dot(forward) * 145.0
        bike.apply_torque(forward * righting)
    else:
        bike.apply_torque(bike.global_transform.basis.x * (-lean * 190.0))
        bike.apply_torque(forward * (-steer * 95.0))

    var steer_torque := steer * clampf(absf(forward_speed) * 2.2, 0.0, 95.0)
    bike.apply_torque(Vector3.UP * steer_torque)

    _update_wheel(front_ray, front_wheel, delta)
    _update_wheel(rear_ray, rear_wheel, delta)
    _update_camera(delta)

    if is_instance_valid(speed_label):
        speed_label.text = "SPEED   %03d km/h" % int(speed * 3.6)

func _apply_suspension(ray: RayCast3D) -> void:
    if not ray.is_colliding():
        return
    var hit_point := ray.get_collision_point()
    var distance := ray.global_position.distance_to(hit_point)
    var compression := clampf(SUSPENSION_REST - (distance - WHEEL_RADIUS), 0.0, SUSPENSION_REST)
    var local_point := bike.to_local(hit_point)
    var point_velocity: Vector3 = bike.get_velocity_at_local_position(local_point)
    var spring_force := compression * suspension_strength
    var damping_force: float = point_velocity.dot(Vector3.UP) * suspension_damping
    bike.apply_force(Vector3.UP * maxf(0.0, spring_force - damping_force), hit_point - bike.global_position)

func _build_environment() -> void:
    var world := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.10, 0.19, 0.31)
    sky_material.sky_horizon_color = Color(0.65, 0.72, 0.78)
    sky_material.ground_bottom_color = Color(0.12, 0.14, 0.13)
    sky_material.ground_horizon_color = Color(0.55, 0.57, 0.52)
    sky.sky_material = sky_material
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = environment
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
    sun.light_energy = 1.35
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 90.0
    add_child(sun)

func _build_track() -> void:
    var ground := StaticBody3D.new()
    ground.name = "Ground"
    ground.position.y = -0.5
    add_child(ground)

    var ground_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(90.0, track_length)
    ground_mesh.mesh = plane
    var ground_material := StandardMaterial3D.new()
    ground_material.albedo_color = Color(0.24, 0.29, 0.25)
    ground_material.roughness = 0.95
    ground_mesh.material_override = ground_material
    ground.add_child(ground_mesh)

    var ground_collision := CollisionShape3D.new()
    var ground_shape := BoxShape3D.new()
    ground_shape.size = Vector3(90.0, 1.0, track_length)
    ground_collision.shape = ground_shape
    ground.add_child(ground_collision)

    _add_track_box("Ramp_01", Vector3(0, 0.12, -18), Vector3(7, 0.7, 8), Vector3(-10, 0, 0), Color(0.43, 0.39, 0.31))
    _add_track_box("Landing_01", Vector3(0, -0.08, -34), Vector3(10, 0.35, 14), Vector3.ZERO, Color(0.35, 0.38, 0.34))
    _add_track_box("Platform_01", Vector3(0, 0.35, -53), Vector3(6, 0.7, 5), Vector3.ZERO, Color(0.42, 0.36, 0.27))

func _add_track_box(node_name: String, position: Vector3, size: Vector3, rotation: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = node_name
    body.position = position
    body.rotation_degrees = rotation
    add_child(body)

    var mesh_instance := MeshInstance3D.new()
    var box_mesh := BoxMesh.new()
    box_mesh.size = size
    mesh_instance.mesh = box_mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.88
    mesh_instance.material_override = material
    body.add_child(mesh_instance)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)

func _build_bike() -> void:
    bike = RigidBody3D.new()
    bike.name = "Motorcycle"
    bike.mass = 185.0
    bike.position = Vector3(0, 1.7, 5)
    bike.linear_damp = 0.08
    bike.angular_damp = 1.25
    bike.continuous_cd = true
    bike.can_sleep = false
    add_child(bike)

    var chassis := MeshInstance3D.new()
    var chassis_mesh := BoxMesh.new()
    chassis_mesh.size = Vector3(0.42, 0.34, 1.25)
    chassis.mesh = chassis_mesh
    chassis.position.y = 0.12
    chassis.material_override = _material(Color(0.72, 0.055, 0.035), 0.32, 0.28)
    bike.add_child(chassis)

    var collider := CollisionShape3D.new()
    var collider_shape := BoxShape3D.new()
    collider_shape.size = Vector3(0.46, 0.38, 1.34)
    collider.position.y = 0.12
    collider.shape = collider_shape
    bike.add_child(collider)

    _add_colored_box("FuelTank", Vector3(0, 0.35, -0.16), Vector3(0.48, 0.32, 0.55), Color(0.88, 0.09, 0.045))
    _add_colored_box("Seat", Vector3(0, 0.37, 0.34), Vector3(0.42, 0.13, 0.52), Color(0.035, 0.04, 0.045))
    _add_colored_box("Engine", Vector3(0, -0.10, 0.02), Vector3(0.38, 0.48, 0.48), Color(0.18, 0.20, 0.22))
    _add_colored_box("FrontForkLeft", Vector3(-0.15, -0.04, -0.54), Vector3(0.075, 0.82, 0.075), Color(0.58, 0.62, 0.66))
    _add_colored_box("FrontForkRight", Vector3(0.15, -0.04, -0.54), Vector3(0.075, 0.82, 0.075), Color(0.58, 0.62, 0.66))
    _add_colored_box("RearSwingarmLeft", Vector3(-0.17, -0.25, 0.42), Vector3(0.07, 0.13, 0.70), Color(0.28, 0.31, 0.34))
    _add_colored_box("RearSwingarmRight", Vector3(0.17, -0.25, 0.42), Vector3(0.07, 0.13, 0.70), Color(0.28, 0.31, 0.34))
    _add_colored_box("RiderBody", Vector3(0, 0.72, 0.12), Vector3(0.32, 0.58, 0.30), Color(0.09, 0.16, 0.24))
    _add_colored_box("RiderArmLeft", Vector3(-0.25, 0.63, -0.28), Vector3(0.10, 0.12, 0.58), Color(0.10, 0.17, 0.25))
    _add_colored_box("RiderArmRight", Vector3(0.25, 0.63, -0.28), Vector3(0.10, 0.12, 0.58), Color(0.10, 0.17, 0.25))
    _add_colored_sphere("Helmet", Vector3(0, 1.12, -0.06), 0.22, Color(0.92, 0.35, 0.045))

    front_wheel = _make_wheel(Vector3(0, -0.38, -WHEELBASE * 0.5))
    rear_wheel = _make_wheel(Vector3(0, -0.38, WHEELBASE * 0.5))
    front_ray = _make_suspension_ray("FrontSuspension", Vector3(0, -0.30, -WHEELBASE * 0.5))
    rear_ray = _make_suspension_ray("RearSuspension", Vector3(0, -0.30, WHEELBASE * 0.5))

func _make_suspension_ray(node_name: String, offset: Vector3) -> RayCast3D:
    var ray := RayCast3D.new()
    ray.name = node_name
    ray.position = offset
    ray.target_position = Vector3(0, -1.65, 0)
    ray.exclude_parent = true
    ray.add_exception(bike)
    bike.add_child(ray)
    ray.enabled = true
    return ray

func _make_wheel(offset: Vector3) -> MeshInstance3D:
    var wheel := MeshInstance3D.new()
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = WHEEL_RADIUS
    cylinder.bottom_radius = WHEEL_RADIUS
    cylinder.height = 0.18
    wheel.mesh = cylinder
    wheel.position = offset
    wheel.rotation_degrees.z = 90.0
    wheel.material_override = _material(Color(0.025, 0.03, 0.035), 0.95, 0.0)
    bike.add_child(wheel)
    return wheel

func _add_colored_box(node_name: String, offset: Vector3, size: Vector3, color: Color) -> void:
    var mesh := MeshInstance3D.new()
    mesh.name = node_name
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    mesh.position = offset
    mesh.material_override = _material(color, 0.55, 0.12)
    bike.add_child(mesh)

func _add_colored_sphere(node_name: String, offset: Vector3, radius: float, color: Color) -> void:
    var mesh := MeshInstance3D.new()
    mesh.name = node_name
    var sphere := SphereMesh.new()
    sphere.radius = radius
    sphere.height = radius * 2.0
    mesh.mesh = sphere
    mesh.position = offset
    mesh.material_override = _material(color, 0.38, 0.22)
    bike.add_child(mesh)

func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    material.metallic = metallic
    return material

func _build_camera() -> void:
    camera = Camera3D.new()
    camera.name = "FollowCamera"
    camera.position = Vector3(0, 4.2, 10.5)
    camera.fov = 72.0
    camera.current = true
    add_child(camera)
    camera.look_at(bike.global_position + Vector3(0, 0.6, 0), Vector3.UP)

func _update_camera(delta: float) -> void:
    if not is_instance_valid(camera):
        return
    var target := bike.global_position + Vector3(0, 0.55, 0)
    var desired := bike.global_position + bike.global_transform.basis.z * 7.8 + Vector3(0, 3.1, 0)
    camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-3.8 * delta))
    camera.look_at(target, Vector3.UP)

func _update_wheel(ray: RayCast3D, wheel: MeshInstance3D, delta: float) -> void:
    if ray.is_colliding():
        var hit_point := ray.get_collision_point()
        var target_position := bike.to_local(hit_point) + Vector3(0, WHEEL_RADIUS, 0)
        wheel.position = wheel.position.lerp(target_position, 1.0 - exp(-18.0 * delta))
    else:
        wheel.position.y = move_toward(wheel.position.y, -0.58, delta * 1.8)
    var rotation_amount := bike.linear_velocity.length() * delta / WHEEL_RADIUS
    wheel.rotate_object_local(Vector3.RIGHT, rotation_amount)

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    layer.name = "HUD"
    add_child(layer)

    var panel := PanelContainer.new()
    panel.position = Vector2(22, 20)
    layer.add_child(panel)
    speed_label = Label.new()
    speed_label.text = "SPEED   000 km/h"
    speed_label.add_theme_font_size_override("font_size", 25)
    speed_label.add_theme_color_override("font_color", Color(0.94, 0.96, 0.98))
    panel.add_child(speed_label)

    var hint := Label.new()
    hint.text = "W / ↑  GAS     S / SPACE  BRAKE     A / D  STEER     Q / E  AIR CONTROL"
    hint.position = Vector2(22, 70)
    hint.add_theme_font_size_override("font_size", 15)
    hint.add_theme_color_override("font_color", Color(0.88, 0.91, 0.94))
    layer.add_child(hint)

func _build_touch_controls() -> void:
    var layer := CanvasLayer.new()
    layer.name = "TouchControls"
    add_child(layer)

    _add_touch_button(layer, "LEFT", "steer_left", Vector2(28, -142), Vector2(92, 92), Color(0.12, 0.19, 0.27, 0.88))
    _add_touch_button(layer, "RIGHT", "steer_right", Vector2(132, -142), Vector2(92, 92), Color(0.12, 0.19, 0.27, 0.88))
    _add_touch_button(layer, "BRAKE", "brake", Vector2(-220, -142), Vector2(92, 92), Color(0.66, 0.12, 0.08, 0.92))
    _add_touch_button(layer, "GAS", "throttle", Vector2(-116, -142), Vector2(92, 92), Color(0.08, 0.38, 0.20, 0.92))
    _add_touch_button(layer, "LEAN", "lean_back", Vector2(-116, -246), Vector2(92, 72), Color(0.16, 0.25, 0.39, 0.88))
    _add_touch_button(layer, "PITCH", "lean_forward", Vector2(-116, -326), Vector2(92, 72), Color(0.16, 0.25, 0.39, 0.88))

func _add_touch_button(parent: CanvasLayer, caption: String, action: String, offset: Vector2, size: Vector2, color: Color) -> void:
    var button := Button.new()
    button.text = caption
    button.focus_mode = Control.FOCUS_NONE
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.custom_minimum_size = size
    button.size = size
    button.anchor_left = 0.0 if offset.x >= 0.0 else 1.0
    button.anchor_right = button.anchor_left
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = offset
    button.add_theme_font_size_override("font_size", 17)
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.corner_radius_top_left = 18
    style.corner_radius_top_right = 18
    style.corner_radius_bottom_left = 18
    style.corner_radius_bottom_right = 18
    button.add_theme_stylebox_override("normal", style)
    button.add_theme_stylebox_override("pressed", style)
    button.button_down.connect(func():
        held_actions[action] = true
        Input.action_press(action)
    )
    button.button_up.connect(func():
        held_actions[action] = false
        Input.action_release(action)
    )
    parent.add_child(button)
    touch_buttons.append(button)
