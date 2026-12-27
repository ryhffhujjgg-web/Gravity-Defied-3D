extends Node3D

@export var track_length: float = 180.0
var bike: RigidBody3D
var camera: Camera3D
var speed_label: Label

func _ready() -> void:
    _build_track()
    _build_bike()
    _build_camera()
    _build_hud()

func _physics_process(delta: float) -> void:
    if not is_instance_valid(bike):
        return
    var throttle := Input.get_action_strength("throttle")
    var brake := Input.get_action_strength("brake")
    var steer := Input.get_axis("steer_left", "steer_right")
    var forward := -bike.global_transform.basis.z
    if bike.linear_velocity.length() < 34.0:
        bike.apply_central_force(forward * throttle * 950.0)
    bike.apply_central_force(-forward * brake * 1300.0)
    bike.apply_torque(Vector3.UP * steer * 85.0)
    bike.apply_torque(bike.global_transform.basis.x * steer * -42.0)
    if is_instance_valid(camera):
        var target := bike.global_position + Vector3(0, 2.4, 0)
        var desired := bike.global_position + bike.global_transform.basis.z * 7.5 + Vector3(0, 3.2, 0)
        camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-4.0 * delta))
        camera.look_at(target, Vector3.UP)
    if is_instance_valid(speed_label):
        speed_label.text = "SPEED  %03d km/h" % int(bike.linear_velocity.length() * 3.6)

func _build_track() -> void:
    var ground := $Ground
    var mesh := $Ground/GroundMesh
    var plane := PlaneMesh.new()
    plane.size = Vector2(90, track_length)
    mesh.mesh = plane
    var shape := BoxShape3D.new()
    shape.size = Vector3(90, 1, track_length)
    $Ground/GroundCollision.shape = shape
    var ramp := StaticBody3D.new()
    ramp.name = "FirstRamp"
    ramp.position = Vector3(0, 0.45, -18)
    ramp.rotation_degrees.x = -12
    add_child(ramp)
    var ramp_mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(7, 0.8, 8)
    ramp_mesh.mesh = box
    ramp.add_child(ramp_mesh)
    var ramp_collision := CollisionShape3D.new()
    var ramp_shape := BoxShape3D.new()
    ramp_shape.size = box.size
    ramp_collision.shape = ramp_shape
    ramp.add_child(ramp_collision)

func _build_bike() -> void:
    bike = RigidBody3D.new()
    bike.name = "MotorcyclePrototype"
    bike.mass = 180.0
    bike.position = Vector3(0, 2.0, 4)
    bike.linear_damp = 0.12
    bike.angular_damp = 1.6
    add_child(bike)
    var chassis := MeshInstance3D.new()
    var chassis_mesh := BoxMesh.new()
    chassis_mesh.size = Vector3(0.48, 0.42, 1.5)
    chassis.mesh = chassis_mesh
    var body_material := StandardMaterial3D.new()
    body_material.albedo_color = Color(0.78, 0.08, 0.045)
    chassis.material_override = body_material
    bike.add_child(chassis)
    var collider := CollisionShape3D.new()
    var collider_shape := BoxShape3D.new()
    collider_shape.size = chassis_mesh.size
    collider.shape = collider_shape
    bike.add_child(collider)
    _add_wheel(Vector3(0, -0.42, -0.62))
    _add_wheel(Vector3(0, -0.42, 0.62))

func _add_wheel(offset: Vector3) -> void:
    var wheel := MeshInstance3D.new()
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = 0.36
    cylinder.bottom_radius = 0.36
    cylinder.height = 0.16
    wheel.mesh = cylinder
    wheel.position = offset
    wheel.rotation_degrees.z = 90
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.035, 0.04, 0.045)
    wheel.material_override = material
    bike.add_child(wheel)

func _build_camera() -> void:
    camera = Camera3D.new()
    camera.name = "FollowCamera"
    camera.position = Vector3(0, 5, 12)
    camera.current = true
    add_child(camera)

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var panel := PanelContainer.new()
    panel.position = Vector2(24, 24)
    layer.add_child(panel)
    speed_label = Label.new()
    speed_label.text = "SPEED  000 km/h"
    speed_label.add_theme_font_size_override("font_size", 28)
    panel.add_child(speed_label)
