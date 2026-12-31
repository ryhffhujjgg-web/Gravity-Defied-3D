extends Node3D

@export var track_length: float = 260.0
@export var max_speed: float = 38.0
@export var engine_force: float = 2450.0
@export var brake_force: float = 3000.0
@export var suspension_strength: float = 24500.0
@export var suspension_damping: float = 3600.0

const WHEEL_RADIUS: float = 0.37
const WHEELBASE: float = 1.36
const ROAD_WIDTH: float = 7.8
const ROAD_SHOULDER: float = 2.1
const TERRAIN_X_SEGMENTS: int = 92
const TERRAIN_Z_SEGMENTS: int = 132
const TRACK_SEGMENTS: int = 250
const TRACK_ACROSS_SEGMENTS: int = 10
const CHECKPOINT_TARGETS := [0.25, 0.50, 0.75, 0.98]

var bike: RigidBody3D
var camera: Camera3D
var speed_label: Label
var distance_label: Label
var front_ray: RayCast3D
var rear_ray: RayCast3D
var front_wheel: Node3D
var rear_wheel: Node3D
var rider_visual: Node3D
var rider_limb_visuals: Array[MeshInstance3D] = []
var rider_gloves: Array[MeshInstance3D] = []
var rider_boots: Array[MeshInstance3D] = []
var front_fork_visuals: Array[MeshInstance3D] = []
var rear_swingarm_visuals: Array[MeshInstance3D] = []
var rear_shock_visual: MeshInstance3D
var chain_multimesh: MultiMesh
var front_caliper_visual: Node3D
var rear_caliper_visual: Node3D
var front_brake_hose: MeshInstance3D
var rear_brake_hose: MeshInstance3D
var held_actions: Dictionary = {}
var touch_buttons: Array[Button] = []
var road_material: Material
var terrain_material: Material
var rock_material: Material
var rear_dust_particles: GPUParticles3D
var tire_mark_mesh: MeshInstance3D
var tire_mark_points: Array[Vector3] = []
var tire_mark_sides: Array[Vector3] = []
var tire_mark_timer: float = 0.0
var tire_mark_material: StandardMaterial3D
var _camera_velocity := Vector3.ZERO
var _distance_travelled := 0.0
var _last_bike_position := Vector3.ZERO
var _recovery_cooldown: float = 0.0
var _previous_forward_speed: float = 0.0
var _rider_pitch_feedback: float = 0.0
var _was_grounded: bool = false
var _landing_reaction: float = 0.0
var race_state: String = "READY"
var race_elapsed: float = 0.0
var race_best_time: float = 0.0
var race_timer_label: Label
var race_status_label: Label
var race_result_label: Label
var race_action_button: Button
var race_overlay: PanelContainer
var race_checkpoint_progress: float = -0.018
var race_fall_count: int = 0
var race_penalty_seconds: float = 0.0
var race_checkpoint_label: Label
var engine_audio: AudioStreamPlayer
var wind_audio: AudioStreamPlayer
var ambient_audio: AudioStreamPlayer
var brake_audio: AudioStreamPlayer
var fall_audio: AudioStreamPlayer
var respawn_audio: AudioStreamPlayer
var checkpoint_audio: AudioStreamPlayer
var finish_audio: AudioStreamPlayer
var _was_braking: bool = false
var _steering_input: float = 0.0
var _steering_angle_current: float = 0.0

func _ready() -> void:
    Engine.max_fps = 60
    _build_environment()
    _build_terrain()
    _build_track()
    _build_scenery()
    _build_track_gates()
    _build_bike()
    _build_dust_effect()
    _build_tire_marks()
    _build_camera()
    _build_hud()
    _build_race_overlay()
    _build_audio()
    _load_race_record()
    _build_touch_controls()
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _notification(what: int) -> void:
    # Android can interrupt a held touch when the app loses focus or the
    # notification shade/another app takes over. Never leave throttle,
    # brake, steering or lean latched after returning to the game.
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        for action in held_actions.keys():
            Input.action_release(str(action))
        held_actions.clear()
        _steering_input = 0.0
        _steering_angle_current = 0.0
        for button in touch_buttons:
            if is_instance_valid(button):
                button.set_pressed_no_signal(false)

func _exit_tree() -> void:
    for action in held_actions.keys():
        Input.action_release(str(action))
    held_actions.clear()

func _process(delta: float) -> void:
    if race_state == "RUNNING":
        race_elapsed += delta
        _update_race_timer()

func _physics_process(delta: float) -> void:
    if not is_instance_valid(bike):
        return

    var throttle := maxf(Input.get_action_strength("throttle"), 1.0 if held_actions.get("throttle", false) else 0.0)
    var brake := maxf(Input.get_action_strength("brake"), 1.0 if held_actions.get("brake", false) else 0.0)
    var steer := maxf(Input.get_action_strength("steer_right"), 1.0 if held_actions.get("steer_right", false) else 0.0) - maxf(Input.get_action_strength("steer_left"), 1.0 if held_actions.get("steer_left", false) else 0.0)
    var lean := maxf(Input.get_action_strength("lean_forward"), 1.0 if held_actions.get("lean_forward", false) else 0.0) - maxf(Input.get_action_strength("lean_back"), 1.0 if held_actions.get("lean_back", false) else 0.0)
    if race_state != "RUNNING":
        throttle = 0.0
        brake = 0.0
        steer = 0.0
        lean = 0.0

    # Touch controls are digital, so filter their input before it reaches the
    # tire model. Faster release than engagement keeps the bike responsive
    # without snapping the front wheel when a finger moves between buttons.
    var steer_rate := 2.25 if absf(steer) > absf(_steering_input) else 3.4
    _steering_input = move_toward(_steering_input, steer, steer_rate * delta)

    var forward := -bike.global_transform.basis.z
    var forward_speed := bike.linear_velocity.dot(forward)
    var speed := bike.linear_velocity.length()

    if throttle > 0.0 and forward_speed < max_speed:
        bike.apply_central_force(forward * throttle * engine_force)
    bike.apply_central_force(-bike.linear_velocity * 19.0)

    # Front and rear axles use separate rates to reflect their different
    # loads and linkage leverage while retaining one shared suspension model.
    var front_spring_force := _apply_suspension(front_ray, 0.94, 0.98, 0.88)
    var rear_spring_force := _apply_suspension(rear_ray, 1.06, 1.04, 1.08)

    var front_grounded := front_ray.is_colliding()
    var rear_grounded := rear_ray.is_colliding()
    var grounded := front_grounded or rear_grounded
    var longitudinal_acceleration := (forward_speed - _previous_forward_speed) / maxf(delta, 0.001)
    _previous_forward_speed = forward_speed

    # Estimate longitudinal load transfer around the bike/rider centre of
    # mass. Acceleration unloads the front axle; braking loads it. Clamp the
    # estimate so bumps and collision impulses cannot create negative loads.
    var load_transfer := bike.mass * clampf(longitudinal_acceleration, -12.0, 8.0) * 0.52 / WHEELBASE
    var total_weight := bike.mass * 9.81
    var front_static_share := 0.48
    var front_dynamic_load := clampf(total_weight * front_static_share - load_transfer, total_weight * 0.15, total_weight * 0.85)
    var rear_dynamic_load := clampf(total_weight - front_dynamic_load, total_weight * 0.15, total_weight * 0.85)
    var front_contact_load := front_dynamic_load if front_grounded else 0.0
    var rear_contact_load := rear_dynamic_load if rear_grounded else 0.0
    # Suspension compression contributes transient support on hard landings,
    # while the dynamic axle estimate governs normal tire grip in steady riding.
    front_contact_load = minf(total_weight * 1.65, maxf(front_contact_load, front_spring_force * 0.22))
    rear_contact_load = minf(total_weight * 1.65, maxf(rear_contact_load, rear_spring_force * 0.22))
    # Steering angle decreases with speed to keep high-speed corrections
    # stable while preserving useful low-speed manoeuvrability.
    var speed_steering_limit := lerpf(0.245, 0.095, clampf(absf(forward_speed) / max_speed, 0.0, 1.0))
    var steering_target := _steering_input * speed_steering_limit
    _steering_angle_current = move_toward(_steering_angle_current, steering_target, 0.72 * delta)
    _apply_tire_grip(front_ray, front_contact_load, 0.92, brake, 0.62, _steering_angle_current)
    _apply_tire_grip(rear_ray, rear_contact_load, 1.08, brake, 0.38, 0.0)
    # Retain predictable braking while airborne, when neither tire can
    # transmit force through the ground contact patch.
    if brake > 0.0 and not front_grounded and not rear_grounded and absf(forward_speed) > 0.12:
        bike.apply_central_force(-forward * signf(forward_speed) * brake * brake_force)
    _rider_pitch_feedback = lerpf(_rider_pitch_feedback, clampf(-longitudinal_acceleration * 0.0028, -0.105, 0.105), 1.0 - exp(-5.5 * delta))
    if grounded and not _was_grounded:
        _landing_reaction = clampf(bike.linear_velocity.length() * 0.006, 0.0, 0.12)
    _landing_reaction = move_toward(_landing_reaction, 0.0, delta * 0.42)
    _was_grounded = grounded
    if grounded:
        var ground_normal := Vector3.ZERO
        var normal_count := 0
        if front_grounded:
            ground_normal += front_ray.get_collision_normal().normalized()
            normal_count += 1
        if rear_grounded:
            ground_normal += rear_ray.get_collision_normal().normalized()
            normal_count += 1
        ground_normal = (ground_normal / float(maxi(normal_count, 1))).normalized()
        var body_up := bike.global_transform.basis.y.normalized()
        var body_right := bike.global_transform.basis.x.normalized()
        var body_forward := -bike.global_transform.basis.z.normalized()
        var correction_axis := body_up.cross(ground_normal)
        var tilt_spin := bike.angular_velocity - ground_normal * bike.angular_velocity.dot(ground_normal)
        bike.apply_torque(correction_axis * 920.0 - tilt_spin * 138.0)
        # The front contact patch now generates steering yaw through its
        # offset from the centre of mass. Keep only mild lateral damping to
        # prevent residual drift without fighting the tire model.
        var lateral_speed := bike.linear_velocity.dot(body_right)
        bike.apply_central_force(-body_right * lateral_speed * 22.0)
    else:
        # In the air, rider inputs control pitch and roll independently.
        # Keep the torque modest so momentum remains meaningful and jumps
        # cannot be turned into instant mid-air flips.
        var air_right := bike.global_transform.basis.x.normalized()
        var air_forward := forward.normalized()
        bike.apply_torque(air_right * (-lean * 320.0))
        bike.apply_torque(air_forward * (-_steering_input * 145.0))

        # Dampen only pitch/roll spin while airborne. Yaw is left free so
        # steering and the bike's existing momentum are not artificially locked.
        var pitch_spin := bike.angular_velocity.dot(air_right)
        var roll_spin := bike.angular_velocity.dot(air_forward)
        bike.apply_torque(-air_right * pitch_spin * 52.0 - air_forward * roll_spin * 44.0)

    # Grounded pitch input is deliberately weaker than airborne control.
    # Keep the same sign convention in both states: forward lean pitches the
    # nose down, while airborne input retains enough authority for jump setup.
    if grounded and absf(lean) > 0.01:
        bike.apply_torque(-bike.global_transform.basis.x * lean * 115.0)

    _recovery_cooldown = maxf(0.0, _recovery_cooldown - delta)
    var progress_t := clampf(-bike.global_position.z / track_length, -0.035, 1.06)
    var road_point := _path_point(progress_t)
    var road_frame := _track_frame(progress_t)
    var bike_from_road := bike.global_position - road_point
    var lateral_offset := bike_from_road.dot(road_frame.x)
    var vertical_offset := bike_from_road.dot(road_frame.y)
    if race_state == "RUNNING":
        var checkpoint_advanced := false
        for checkpoint_target in CHECKPOINT_TARGETS:
            if checkpoint_target > race_checkpoint_progress + 0.001 and progress_t >= checkpoint_target:
                race_checkpoint_progress = checkpoint_target
                checkpoint_advanced = true
        if checkpoint_advanced:
            _update_checkpoint_label()
            if is_instance_valid(checkpoint_audio):
                checkpoint_audio.play()
    # Measure recovery against the local road frame. World X is not the
    # track's lateral axis on bends, and world Y is not the banked road normal.
    if _recovery_cooldown <= 0.0 and (vertical_offset < -3.0 or absf(lateral_offset) > ROAD_WIDTH * 1.25 + ROAD_SHOULDER):
        if race_state == "RUNNING":
            race_fall_count += 1
            race_penalty_seconds += 3.0
            race_elapsed += 3.0
            _update_race_timer()
            _update_checkpoint_label()
            if is_instance_valid(fall_audio):
                fall_audio.play()
        _reset_bike(race_checkpoint_progress)
        if is_instance_valid(respawn_audio):
            respawn_audio.play()
        _recovery_cooldown = 1.0

    _update_wheel(front_ray, front_wheel, delta)
    _update_wheel(rear_ray, rear_wheel, delta)
    _update_dust_effect(throttle, rear_grounded, forward_speed)
    _update_tire_marks(delta, brake, rear_grounded, forward_speed)
    _update_suspension_visuals()
    if is_instance_valid(front_wheel):
        front_wheel.rotation.y = lerpf(front_wheel.rotation.y, _steering_angle_current, 1.0 - exp(-7.0 * delta))
    _update_rider_pose(lean, _steering_input, forward_speed, delta)
    _update_camera(delta)
    _update_audio(throttle, brake, forward_speed, delta)

    _distance_travelled += bike.global_position.distance_to(_last_bike_position)
    _last_bike_position = bike.global_position
    if race_state == "RUNNING" and progress_t >= 0.995 and absf(lateral_offset) <= ROAD_WIDTH * 0.5 + 1.0 and vertical_offset >= -0.8:
        _finish_race()
    if is_instance_valid(speed_label):
        speed_label.text = "%03d  KM/H" % int(speed * 3.6)
    if is_instance_valid(distance_label):
        distance_label.text = "%04d M" % int(_distance_travelled)

func _on_manual_reset_pressed() -> void:
    var reset_progress := race_checkpoint_progress if race_state == "RUNNING" else -0.018
    _reset_bike(reset_progress)
    _recovery_cooldown = 1.0
    if is_instance_valid(respawn_audio):
        respawn_audio.play()

func _reset_bike(target_progress: float = -0.018) -> void:
    if not is_instance_valid(bike):
        return
    var progress_t := clampf(target_progress, -0.018, 1.02)
    var road_point := _path_point(progress_t)
    var road_frame := _track_frame(progress_t)
    # Restore the complete road frame, including banking. A world-up look_at
    # left the chassis twisted on berms and could point the suspension rays
    # away from the track after a recovery.
    bike.global_transform = Transform3D(road_frame, road_point + road_frame.y * 1.10)
    bike.linear_velocity = Vector3.ZERO
    bike.angular_velocity = Vector3.ZERO
    bike.constant_force = Vector3.ZERO
    bike.constant_torque = Vector3.ZERO
    bike.sleeping = false
    _previous_forward_speed = 0.0
    _steering_input = 0.0
    _steering_angle_current = 0.0
    _was_grounded = false
    _landing_reaction = 0.0
    _rider_pitch_feedback = 0.0
    if is_instance_valid(front_wheel):
        front_wheel.position = Vector3(0.0, -0.40, -WHEELBASE * 0.5)
    if is_instance_valid(rear_wheel):
        rear_wheel.position = Vector3(0.0, -0.40, WHEELBASE * 0.5)
    if is_instance_valid(front_ray):
        front_ray.force_raycast_update()
    if is_instance_valid(rear_ray):
        rear_ray.force_raycast_update()
    _last_bike_position = bike.global_position

func _apply_suspension(ray: RayCast3D, spring_scale: float, damping_scale: float, bump_scale: float) -> float:
    if not is_instance_valid(ray):
        return 0.0
    ray.force_raycast_update()
    if not ray.is_colliding():
        return 0.0
    var hit_point := ray.get_collision_point()
    var hit_normal := ray.get_collision_normal().normalized()
    var distance := ray.global_position.distance_to(hit_point)
    var compression := clampf(0.62 + WHEEL_RADIUS - distance, 0.0, 0.62)
    if compression <= 0.0:
        return 0.0
    var local_point := bike.to_local(hit_point)
    var point_velocity: Vector3 = bike.get_velocity_at_local_position(local_point)
    var normal_velocity := point_velocity.dot(hit_normal)
    var compression_speed := maxf(0.0, -normal_velocity)
    var rebound_speed := maxf(0.0, normal_velocity)

    # Axle-specific tuning preserves a compliant front fork and gives the
    # rear linkage a little more support under the combined bike/rider load.
    var axle_spring := suspension_strength * spring_scale
    var axle_damping := suspension_damping * damping_scale
    var compression_damping := axle_damping * (1.0 + compression * 1.6)
    compression_damping *= 1.0 + minf(compression_speed / 8.0, 1.5) * 0.45
    var rebound_damping := axle_damping * 0.72 * (1.0 + compression * 0.8)
    # Bound damper contribution independently from the spring. This keeps
    # extreme contact-point velocities from turning one physics tick into a
    # suspension impulse, while retaining firm compression and rebound control.
    var damping_force := -compression_speed * compression_damping + rebound_speed * rebound_damping
    damping_force = clampf(damping_force, -axle_spring * 1.35, axle_spring * 0.68)

    # Progressive spring and a quadratic bump stop protect the final part
    # of travel without making the initial stroke unnecessarily harsh.
    var progressive_rate := 1.0 + compression * 1.25
    var bump_stop_ratio := clampf((compression - 0.46) / 0.16, 0.0, 1.0)
    var bump_stop_force := bump_stop_ratio * bump_stop_ratio * axle_spring * 0.9 * bump_scale
    var spring_request := compression * axle_spring * progressive_rate + bump_stop_force - damping_force
    # A hard ceiling prevents a deep landing or a bad raycast frame from
    # producing an unbounded chassis kick. The progressive bump stop remains
    # active below the ceiling, so normal landings still use the full stroke.
    var max_suspension_force := axle_spring * (2.35 + 0.12 * bump_scale)
    var spring_force := clampf(spring_request, 0.0, max_suspension_force)
    bike.apply_force(hit_normal * spring_force, hit_point - bike.global_position)
    return spring_force


func _apply_tire_grip(ray: RayCast3D, normal_load: float, grip_scale: float, brake: float, brake_bias: float, steering_angle: float) -> void:
    if normal_load <= 0.0 or not is_instance_valid(ray) or not ray.is_colliding():
        return

    var hit_point := ray.get_collision_point()
    var hit_normal := ray.get_collision_normal().normalized()
    var local_point := bike.to_local(hit_point)
    var point_velocity: Vector3 = bike.get_velocity_at_local_position(local_point)

    # Resolve both tire axes onto the actual contact plane.
    # Steer the complete tire frame, not just its lateral axis. Rotating
    # both directions around the contact normal keeps the wheel plane coherent
    # on banked terrain and prevents braking from acting along a mismatched axis.
    var lateral_axis := bike.global_transform.basis.x
    var longitudinal_axis := -bike.global_transform.basis.z
    if absf(steering_angle) > 0.0001:
        lateral_axis = lateral_axis.rotated(hit_normal, steering_angle)
        longitudinal_axis = longitudinal_axis.rotated(hit_normal, steering_angle)
    lateral_axis = (lateral_axis - hit_normal * lateral_axis.dot(hit_normal)).normalized()
    longitudinal_axis = (longitudinal_axis - hit_normal * longitudinal_axis.dot(hit_normal)).normalized()
    # Remove numerical skew after projection onto sloped or banked surfaces.
    longitudinal_axis = (longitudinal_axis - lateral_axis * longitudinal_axis.dot(lateral_axis)).normalized()
    if lateral_axis.length_squared() < 0.5 or longitudinal_axis.length_squared() < 0.5:
        return

    var lateral_speed := point_velocity.dot(lateral_axis)
    var longitudinal_speed := point_velocity.dot(longitudinal_axis)
    var lateral_force := -lateral_axis * lateral_speed * bike.mass * 2.4 * grip_scale

    # Braking is transmitted at the tire contact patches and divided between
    # axles. The same friction budget limits combined cornering and braking.
    var brake_force_request := brake * brake_force * brake_bias
    var longitudinal_force := Vector3.ZERO
    if absf(longitudinal_speed) > 0.12 and brake_force_request > 0.0:
        longitudinal_force = -longitudinal_axis * signf(longitudinal_speed) * brake_force_request

    var requested_force := lateral_force + longitudinal_force
    if requested_force.length_squared() < 0.000625:
        return
    var friction_limit := normal_load * 1.12 * grip_scale
    var contact_force := requested_force.limit_length(friction_limit)
    bike.apply_force(contact_force, hit_point - bike.global_position)

func _path_point(t: float) -> Vector3:
    var x := sin(t * PI * 2.15) * 5.8 + sin(t * PI * 6.4) * 1.35 + sin(t * PI * 11.0) * 0.45
    var y := 0.92 + sin(t * PI * 3.1) * 1.1 + sin(t * PI * 8.6) * 0.34 + t * 0.55
    # Long, low-amplitude motocross rollers. Because they are part of the
    # centreline, the road mesh, banking frame, reset point and segment
    # colliders all inherit exactly the same elevation profile.
    var roller_envelope := 0.72 + 0.28 * sin(PI * clampf(t, 0.0, 1.0))
    y += roller_envelope * (sin(t * PI * 18.0 + 0.35) * 0.105 + sin(t * PI * 34.0) * 0.032)
    # A shallow tabletop-style rise and landing, spread over a long distance
    # to avoid a sharp collision edge or an abrupt suspension impulse.
    var jump_center := 0.62
    var takeoff := exp(-pow((t - (jump_center - 0.026)) / 0.018, 2.0))
    var landing := exp(-pow((t - (jump_center + 0.018)) / 0.025, 2.0))
    y += 0.24 * takeoff - 0.10 * landing
    # Two additional broad tabletop features create distinct rhythm sections.
    # Their profiles are deliberately smooth so the generated road mesh and
    # matching segment colliders remain continuous for the motorcycle.
    var first_table := exp(-pow((t - 0.285) / 0.032, 2.0))
    var first_landing := exp(-pow((t - 0.322) / 0.039, 2.0))
    var second_table := exp(-pow((t - 0.825) / 0.030, 2.0))
    var second_landing := exp(-pow((t - 0.860) / 0.037, 2.0))
    y += 0.19 * first_table - 0.075 * first_landing
    y += 0.22 * second_table - 0.085 * second_landing
    return Vector3(x, y, -t * track_length)

func _path_tangent(t: float) -> Vector3:
    return (_path_point(t + 0.001) - _path_point(t - 0.001)).normalized()


func _track_frame(t: float) -> Basis:
    var tangent := _path_tangent(t)
    var side := tangent.cross(Vector3.UP).normalized()
    var road_up := side.cross(tangent).normalized()
    var before := _path_tangent(t - 0.004)
    var after := _path_tangent(t + 0.004)
    var sample_distance := _path_point(t - 0.004).distance_to(_path_point(t + 0.004))
    var curvature := before.cross(after).y / maxf(sample_distance, 0.001)
    # A restrained motorcycle-track berm: the outside edge rises through
    # corners, while the same frame is reused by the collision segments.
    var bank_angle := clampf(curvature * 5.2, -0.19, 0.19)
    var banked_side := side * cos(bank_angle) + road_up * sin(bank_angle)
    var banked_up := road_up * cos(bank_angle) - side * sin(bank_angle)
    return Basis(banked_side, banked_up, -tangent).orthonormalized()

func _path_x_at_z(z: float) -> float:
    return _path_point(-z / track_length).x

func _terrain_height(x: float, z: float) -> float:
    var t := -z / track_length
    var path := _path_point(t)
    var distance_from_road := absf(x - path.x)
    var broad := sin(x * 0.027 + z * 0.019) * 2.8
    broad += cos(x * 0.044 - z * 0.031) * 2.1
    broad += sin((x + z) * 0.105) * 0.42
    var ridge := pow(absf(sin(x * 0.037 + z * 0.013)), 1.65) * 7.2
    var mountain_height := -1.6 + broad + ridge
    var road_clearance := path.y - 3.7
    var blend := smoothstep(7.5, 37.0, distance_from_road)
    return lerpf(road_clearance, mountain_height, blend)

func _build_environment() -> void:
    var world := WorldEnvironment.new()
    world.name = "AlpineAtmosphere"
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY

    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.075, 0.15, 0.24)
    sky_material.sky_horizon_color = Color(0.72, 0.79, 0.82)
    sky_material.ground_bottom_color = Color(0.17, 0.20, 0.19)
    sky_material.ground_horizon_color = Color(0.56, 0.59, 0.55)
    sky_material.sun_angle_max = 18.0
    sky.sky_material = sky_material
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    environment.ambient_light_energy = 0.82
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.tonemap_exposure = 1.08
    environment.tonemap_white = 1.15
    environment.fog_enabled = true
    environment.fog_light_color = Color(0.66, 0.74, 0.78)
    environment.fog_light_energy = 0.9
    environment.fog_density = 0.0065
    environment.fog_sun_scatter = 0.28
    environment.fog_aerial_perspective = 0.34
    environment.adjustment_enabled = true
    environment.adjustment_contrast = 1.08
    environment.adjustment_saturation = 1.12
    # Full-screen glow is disabled for steadier mobile frame pacing.
    environment.glow_enabled = false
    world.environment = environment
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.name = "LateAfternoonSun"
    sun.rotation_degrees = Vector3(-43.0, -31.0, 0.0)
    sun.light_color = Color(1.0, 0.84, 0.66)
    sun.light_energy = 1.45
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 72.0
    sun.directional_shadow_fade_start = 0.82
    sun.shadow_bias = 0.035
    sun.shadow_normal_bias = 1.1
    add_child(sun)

func _make_shader_material(shader_path: String, base_color: Color) -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = load(shader_path) as Shader
    material.set_shader_parameter("base_color", Vector3(base_color.r, base_color.g, base_color.b))
    return material

func _make_pbr_material(asset_name: String, repeat_x: float, repeat_y: float, triplanar: bool, fallback_shader: String, fallback_color: Color) -> Material:
    var root := "res://Textures/" + asset_name
    var albedo_path := root + "_diff_2k.jpg"
    if not ResourceLoader.exists(albedo_path):
        return _make_shader_material(fallback_shader, fallback_color)

    var material := StandardMaterial3D.new()
    material.albedo_texture = load(albedo_path)
    material.roughness = 0.9
    material.metallic = 0.0
    material.uv1_scale = Vector3(repeat_x, repeat_y, 1.0)
    material.uv1_triplanar = triplanar

    var normal_path := root + "_nor_gl_2k.jpg"
    if ResourceLoader.exists(normal_path):
        material.normal_enabled = true
        material.normal_texture = load(normal_path)
        material.normal_scale = 0.88

    var roughness_path := root + "_rough_2k.png"
    if ResourceLoader.exists(roughness_path):
        material.roughness_texture = load(roughness_path)

    var ao_path := root + "_ao_2k.jpg"
    if ResourceLoader.exists(ao_path):
        material.ao_enabled = true
        material.ao_texture = load(ao_path)
        material.ao_light_affect = 0.25

    return material

func _build_terrain() -> void:
    terrain_material = _make_pbr_material("forest_ground_04", 1.0, 1.0, true, "res://Shaders/rock_surface.gdshader", Color(0.28, 0.34, 0.32))
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var x_min := -92.0
    var x_max := 92.0
    var z_min := -track_length * 1.12
    var z_max := 22.0
    for iz in range(TERRAIN_Z_SEGMENTS):
        var fz0 := float(iz) / float(TERRAIN_Z_SEGMENTS)
        var fz1 := float(iz + 1) / float(TERRAIN_Z_SEGMENTS)
        var z0 := lerpf(z_max, z_min, fz0)
        var z1 := lerpf(z_max, z_min, fz1)
        for ix in range(TERRAIN_X_SEGMENTS):
            var fx0 := float(ix) / float(TERRAIN_X_SEGMENTS)
            var fx1 := float(ix + 1) / float(TERRAIN_X_SEGMENTS)
            var x0 := lerpf(x_min, x_max, fx0)
            var x1 := lerpf(x_min, x_max, fx1)
            var a := Vector3(x0, _terrain_height(x0, z0), z0)
            var b := Vector3(x1, _terrain_height(x1, z0), z0)
            var c := Vector3(x0, _terrain_height(x0, z1), z1)
            var d := Vector3(x1, _terrain_height(x1, z1), z1)
            st.set_uv(Vector2(fx0 * 48.0, fz0 * 64.0)); st.add_vertex(a)
            st.set_uv(Vector2(fx1 * 48.0, fz0 * 64.0)); st.add_vertex(b)
            st.set_uv(Vector2(fx0 * 48.0, fz1 * 64.0)); st.add_vertex(c)
            st.set_uv(Vector2(fx1 * 48.0, fz0 * 64.0)); st.add_vertex(b)
            st.set_uv(Vector2(fx1 * 48.0, fz1 * 64.0)); st.add_vertex(d)
            st.set_uv(Vector2(fx0 * 48.0, fz1 * 64.0)); st.add_vertex(c)
    st.generate_normals()
    var terrain_mesh := st.commit()
    var terrain_body := StaticBody3D.new()
    terrain_body.name = "SculptedAlpineTerrain"
    add_child(terrain_body)
    var terrain_visual := MeshInstance3D.new()
    terrain_visual.mesh = terrain_mesh
    terrain_visual.material_override = terrain_material
    # The terrain is a single very large mesh; rendering it in the shadow pass
    # is expensive on mobile GPUs and adds little visible value under the road.
    terrain_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    terrain_body.add_child(terrain_visual)
    var terrain_collision := CollisionShape3D.new()
    terrain_collision.shape = terrain_mesh.create_trimesh_shape()
    terrain_body.add_child(terrain_collision)

func _build_track() -> void:
    road_material = _make_pbr_material("gravel_road", 6.0, 1.0, false, "res://Shaders/dirt_surface.gdshader", Color(0.48, 0.31, 0.16))
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var t_start := -0.035
    var t_end := 1.06
    var total_width := ROAD_WIDTH + ROAD_SHOULDER * 2.0

    for i in range(TRACK_SEGMENTS):
        var ta := lerpf(t_start, t_end, float(i) / float(TRACK_SEGMENTS))
        var tb := lerpf(t_start, t_end, float(i + 1) / float(TRACK_SEGMENTS))
        var ca := _path_point(ta)
        var cb := _path_point(tb)
        var frame_a := _track_frame(ta)
        var frame_b := _track_frame(tb)
        var side_a := frame_a.x
        var side_b := frame_b.x
        var up_a := frame_a.y
        var up_b := frame_b.y
        for j in range(TRACK_ACROSS_SEGMENTS):
            var u0 := float(j) / float(TRACK_ACROSS_SEGMENTS)
            var u1 := float(j + 1) / float(TRACK_ACROSS_SEGMENTS)
            var lateral0 := (u0 - 0.5) * total_width
            var lateral1 := (u1 - 0.5) * total_width
            var shoulder_drop0 := maxf(0.0, absf(lateral0) - ROAD_WIDTH * 0.5) * 0.035
            var shoulder_drop1 := maxf(0.0, absf(lateral1) - ROAD_WIDTH * 0.5) * 0.035
            var crossfall0 := (lateral0 / total_width) * 0.10 - shoulder_drop0
            var crossfall1 := (lateral1 / total_width) * 0.10 - shoulder_drop1
            var a := ca + side_a * lateral0 + up_a * crossfall0
            var b := ca + side_a * lateral1 + up_a * crossfall1
            var c := cb + side_b * lateral0 + up_b * crossfall0
            var d := cb + side_b * lateral1 + up_b * crossfall1
            st.set_uv(Vector2(u0, ta * track_length / 5.0)); st.add_vertex(a)
            st.set_uv(Vector2(u1, ta * track_length / 5.0)); st.add_vertex(b)
            st.set_uv(Vector2(u0, tb * track_length / 5.0)); st.add_vertex(c)
            st.set_uv(Vector2(u1, ta * track_length / 5.0)); st.add_vertex(b)
            st.set_uv(Vector2(u1, tb * track_length / 5.0)); st.add_vertex(d)
            st.set_uv(Vector2(u0, tb * track_length / 5.0)); st.add_vertex(c)

    st.generate_normals()
    var road_mesh := st.commit()
    var road_body := StaticBody3D.new()
    road_body.name = "MountainPassRoad"
    add_child(road_body)
    var road_visual := MeshInstance3D.new()
    road_visual.mesh = road_mesh
    road_visual.material_override = road_material
    road_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    road_body.add_child(road_visual)
    # Use short overlapping box colliders along the road centreline.
    # This avoids one-sided/open trimesh edge cases on mobile physics.
    for i in range(TRACK_SEGMENTS):
        var ta := lerpf(t_start, t_end, float(i) / float(TRACK_SEGMENTS))
        var tb := lerpf(t_start, t_end, float(i + 1) / float(TRACK_SEGMENTS))
        var ca := _path_point(ta)
        var cb := _path_point(tb)
        var midpoint := (ca + cb) * 0.5
        var collider := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = Vector3(total_width, 0.30, ca.distance_to(cb) + 0.16)
        collider.shape = box
        # Match the visible road's pitch and banking exactly so the rider
        # does not hit a flat collider beneath a visibly tilted surface.
        var road_basis := _track_frame((ta + tb) * 0.5)
        collider.transform = Transform3D(road_basis, midpoint + road_basis.y * 0.025)
        road_body.add_child(collider)

    _add_road_edge_markers()

func _add_road_edge_markers() -> void:
    var marker_material := _material(Color(0.66, 0.60, 0.46), 0.94, 0.0)
    var rng := RandomNumberGenerator.new()
    rng.seed = 38041
    var stone_mesh := SphereMesh.new()
    stone_mesh.radius = 0.085
    stone_mesh.height = 0.095
    stone_mesh.radial_segments = 7
    stone_mesh.rings = 4
    var transforms: Array[Transform3D] = []
    for i in range(150):
        var t := rng.randf_range(0.015, 1.04)
        var center := _path_point(t)
        var side := -1.0 if rng.randf() < 0.5 else 1.0
        var lateral := side * rng.randf_range(4.5, 7.6)
        var tangent := _path_tangent(t)
        var right := tangent.cross(Vector3.UP).normalized()
        var scale := Vector3(rng.randf_range(0.7, 1.8), rng.randf_range(0.4, 0.8), rng.randf_range(0.7, 1.5))
        var basis := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-PI, PI), rng.randf_range(-0.2, 0.2))).scaled(scale)
        transforms.append(Transform3D(basis, center + right * lateral + Vector3.UP * 0.025))
    _add_multimesh(stone_mesh, transforms, marker_material, "TracksideLooseGravel")

func _build_track_gates() -> void:
    # Lightweight visual arches mark the start, three intermediate sectors,
    # and the finish. They are decorative only and add no collision workload.
    var post_mesh := CylinderMesh.new()
    post_mesh.top_radius = 0.13
    post_mesh.bottom_radius = 0.18
    post_mesh.height = 3.25
    post_mesh.radial_segments = 10
    var beam_mesh := BoxMesh.new()
    beam_mesh.size = Vector3(11.0, 0.26, 0.34)
    var accent_mesh := BoxMesh.new()
    accent_mesh.size = Vector3(0.18, 0.42, 0.40)
    var post_material := _material(Color(0.075, 0.095, 0.105), 0.48, 0.62)
    var accent_materials: Array[Material] = [
        _emissive_material(Color(0.95, 0.55, 0.12), 1.15),
        _emissive_material(Color(0.20, 0.72, 0.96), 0.9),
        _emissive_material(Color(0.22, 0.82, 0.48), 0.9),
        _emissive_material(Color(0.82, 0.34, 0.16), 0.9),
        _emissive_material(Color(0.98, 0.82, 0.30), 1.4)
    ]
    var gate_progress: Array[float] = [-0.018, 0.25, 0.50, 0.75, 0.995]
    var gate_names: Array[String] = ["START", "CHECKPOINT 1", "CHECKPOINT 2", "CHECKPOINT 3", "FINISH"]
    for i in range(gate_progress.size()):
        var t := gate_progress[i]
        var center := _path_point(t)
        var frame := _track_frame(t)
        var accent: Material = accent_materials[i]
        var gate := Node3D.new()
        gate.name = "RaceGate_" + gate_names[i].replace(" ", "_")
        add_child(gate)
        for side in [-1.0, 1.0]:
            var post := MeshInstance3D.new()
            post.mesh = post_mesh
            post.material_override = post_material
            post.transform = Transform3D(frame, center + frame.x * side * 5.25 + frame.y * 1.63)
            post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
            gate.add_child(post)
            var accent_band := MeshInstance3D.new()
            accent_band.mesh = accent_mesh
            accent_band.material_override = accent
            accent_band.transform = Transform3D(frame, center + frame.x * side * 5.25 + frame.y * 2.65)
            gate.add_child(accent_band)
        var beam := MeshInstance3D.new()
        beam.mesh = beam_mesh
        beam.material_override = accent
        beam.transform = Transform3D(frame, center + frame.y * 3.22)
        beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        gate.add_child(beam)


func _build_scenery() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 782301

    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.12
    trunk_mesh.bottom_radius = 0.24
    trunk_mesh.height = 3.1
    trunk_mesh.radial_segments = 8
    var canopy_mesh := CylinderMesh.new()
    canopy_mesh.top_radius = 0.0
    canopy_mesh.bottom_radius = 1.9
    canopy_mesh.height = 4.7
    canopy_mesh.radial_segments = 8

    var trunk_transforms: Array[Transform3D] = []
    var canopy_transforms: Array[Transform3D] = []
    for i in range(72):
        var t := rng.randf_range(-0.01, 1.08)
        var center := _path_point(t)
        var side := -1.0 if i % 2 == 0 else 1.0
        var x := center.x + side * rng.randf_range(14.0, 43.0)
        var z := center.z + rng.randf_range(-4.0, 4.0)
        var y := _terrain_height(x, z)
        var scale := rng.randf_range(0.72, 1.38)
        var yaw := rng.randf_range(-PI, PI)
        var basis := Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale)
        trunk_transforms.append(Transform3D(basis, Vector3(x, y + 1.48 * scale, z)))
        canopy_transforms.append(Transform3D(basis, Vector3(x, y + 4.05 * scale, z)))

    _add_multimesh(trunk_mesh, trunk_transforms, _material(Color(0.18, 0.12, 0.085), 0.96, 0.0), "PineTrunks")
    _add_multimesh(canopy_mesh, canopy_transforms, _material(Color(0.075, 0.17, 0.125), 0.93, 0.0), "PineCanopies")

    var rock_mesh := SphereMesh.new()
    rock_mesh.radius = 1.0
    rock_mesh.height = 2.0
    rock_mesh.radial_segments = 9
    rock_mesh.rings = 5
    var rock_transforms: Array[Transform3D] = []
    for i in range(190):
        var t := rng.randf_range(-0.01, 1.08)
        var center := _path_point(t)
        var side := -1.0 if rng.randf() < 0.5 else 1.0
        var lateral := rng.randf_range(8.0, 31.0)
        if i < 38:
            lateral = rng.randf_range(5.2, 8.5)
        var x := center.x + side * lateral
        var z := center.z + rng.randf_range(-2.8, 2.8)
        var y := _terrain_height(x, z)
        var scale := rng.randf_range(0.28, 1.9)
        var rot := Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-PI, PI), rng.randf_range(-0.3, 0.3))
        var basis := Basis.from_euler(rot).scaled(Vector3(scale * rng.randf_range(0.85, 1.45), scale * rng.randf_range(0.55, 1.05), scale * rng.randf_range(0.8, 1.35)))
        rock_transforms.append(Transform3D(basis, Vector3(x, y + scale * 0.34, z)))
    rock_material = _make_shader_material("res://Shaders/rock_surface.gdshader", Color(0.32, 0.34, 0.33))
    _add_multimesh(rock_mesh, rock_transforms, rock_material, "WeatheredBoulders")

    # Dense low ground cover, batched into one draw call and kept clear of the rideable track.
    var grass_mesh := CylinderMesh.new()
    grass_mesh.top_radius = 0.006
    grass_mesh.bottom_radius = 0.038
    grass_mesh.height = 0.28
    grass_mesh.radial_segments = 4
    var grass_transforms: Array[Transform3D] = []
    for i in range(1100):
        var x := rng.randf_range(-86.0, 86.0)
        var z := rng.randf_range(-track_length * 1.08, 12.0)
        var path_x := _path_x_at_z(z)
        var lateral := absf(x - path_x)
        if lateral < ROAD_WIDTH * 0.5 + ROAD_SHOULDER + 2.0:
            continue
        var y := _terrain_height(x, z)
        var height_scale := rng.randf_range(0.45, 1.55)
        var yaw := rng.randf_range(-PI, PI)
        var tilt := rng.randf_range(-0.18, 0.18)
        var basis := Basis.from_euler(Vector3(tilt, yaw, rng.randf_range(-0.12, 0.12))).scaled(Vector3(rng.randf_range(0.7, 1.25), height_scale, rng.randf_range(0.7, 1.25)))
        grass_transforms.append(Transform3D(basis, Vector3(x, y + 0.12 * height_scale, z)))
    var grass_material := _material(Color(0.19, 0.27, 0.16), 0.98, 0.0)
    _add_multimesh(grass_mesh, grass_transforms, grass_material, "AlpineGrassCover")

    # Small scrub patches break up the bare terrain without adding per-instance nodes.
    var scrub_mesh := SphereMesh.new()
    scrub_mesh.radius = 0.5
    scrub_mesh.height = 1.0
    scrub_mesh.radial_segments = 7
    scrub_mesh.rings = 4
    var scrub_transforms: Array[Transform3D] = []
    for i in range(230):
        var x := rng.randf_range(-84.0, 84.0)
        var z := rng.randf_range(-track_length * 1.06, 10.0)
        if absf(x - _path_x_at_z(z)) < ROAD_WIDTH * 0.5 + ROAD_SHOULDER + 4.0:
            continue
        var y := _terrain_height(x, z)
        var scale := rng.randf_range(0.25, 0.8)
        var basis := Basis.from_euler(Vector3(0.0, rng.randf_range(-PI, PI), 0.0)).scaled(Vector3(scale * 1.5, scale * 0.55, scale))
        scrub_transforms.append(Transform3D(basis, Vector3(x, y + scale * 0.22, z)))
    _add_multimesh(scrub_mesh, scrub_transforms, _material(Color(0.12, 0.20, 0.13), 0.96, 0.0), "AlpineScrub")

    for i in range(12):
        var mountain := MeshInstance3D.new()
        var peak := CylinderMesh.new()
        peak.top_radius = 0.0
        peak.bottom_radius = rng.randf_range(13.0, 22.0)
        peak.height = rng.randf_range(34.0, 58.0)
        peak.radial_segments = 7
        mountain.mesh = peak
        var x := rng.randf_range(-100.0, 100.0)
        var z := -rng.randf_range(78.0, 340.0)
        mountain.position = Vector3(x, -1.0 + peak.height * 0.5, z)
        mountain.rotation.y = rng.randf_range(-PI, PI)
        mountain.material_override = _material(Color(0.19, 0.25, 0.25), 0.98, 0.0)
        mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        add_child(mountain)

        if i % 2 == 0:
            var snow := MeshInstance3D.new()
            var snow_peak := CylinderMesh.new()
            snow_peak.top_radius = 0.0
            snow_peak.bottom_radius = peak.bottom_radius * 0.28
            snow_peak.height = peak.height * 0.23
            snow_peak.radial_segments = 7
            snow.mesh = snow_peak
            snow.position = mountain.position + Vector3(0.0, peak.height * 0.31, 0.0)
            snow.rotation = mountain.rotation
            snow.material_override = _material(Color(0.71, 0.77, 0.77), 0.82, 0.0)
            add_child(snow)

func _add_multimesh(mesh: Mesh, transforms: Array[Transform3D], material: Material, node_name: String) -> void:
    var multi := MultiMesh.new()
    multi.transform_format = MultiMesh.TRANSFORM_3D
    multi.mesh = mesh
    multi.instance_count = transforms.size()
    for i in range(transforms.size()):
        multi.set_instance_transform(i, transforms[i])
    var instance := MultiMeshInstance3D.new()
    instance.name = node_name
    instance.multimesh = multi
    instance.material_override = material
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(instance)

func _build_rider() -> void:
    rider_visual = Node3D.new()
    rider_visual.name = "RiderVisual"
    bike.add_child(rider_visual)

    var jacket := _material(Color(0.055, 0.075, 0.095), 0.72, 0.0)
    var gloves := _material(Color(0.018, 0.022, 0.027), 0.72, 0.0)
    var armor := _material(Color(0.82, 0.075, 0.025), 0.38, 0.12)
    var boot_mat := _material(Color(0.035, 0.045, 0.052), 0.52, 0.18)
    var dark_mat := _material(Color(0.10, 0.115, 0.12), 0.46, 0.58)

    var torso := CapsuleMesh.new()
    torso.radius = 0.22
    torso.height = 0.72
    torso.radial_segments = 14
    torso.rings = 7
    var torso_instance := MeshInstance3D.new()
    torso_instance.name = "RiderJacket"
    torso_instance.mesh = torso
    torso_instance.position = Vector3(0.0, 0.72, 0.06)
    torso_instance.rotation.x = -0.28
    torso_instance.scale = Vector3(1.0, 1.0, 0.88)
    torso_instance.material_override = jacket
    rider_visual.add_child(torso_instance)

    var helmet := SphereMesh.new()
    helmet.radius = 0.235
    helmet.height = 0.46
    helmet.radial_segments = 20
    helmet.rings = 12
    var helmet_instance := MeshInstance3D.new()
    helmet_instance.name = "RiderHelmet"
    helmet_instance.mesh = helmet
    helmet_instance.position = Vector3(0.0, 1.18, -0.18)
    helmet_instance.scale = Vector3(1.02, 1.0, 1.12)
    helmet_instance.material_override = _material(Color(0.86, 0.27, 0.035), 0.30, 0.14)
    rider_visual.add_child(helmet_instance)

    _add_box(rider_visual, "HelmetVisor", Vector3(0.0, 1.17, -0.385), Vector3(0.31, 0.13, 0.055), dark_mat)
    _add_box(rider_visual, "BackProtector", Vector3(0.0, 0.73, 0.26), Vector3(0.29, 0.42, 0.12), dark_mat)
    _add_box(rider_visual, "ChestProtector", Vector3(0.0, 0.83, -0.145), Vector3(0.34, 0.30, 0.08), armor)
    _add_box(rider_visual, "LeftShoulderArmor", Vector3(-0.22, 0.88, 0.0), Vector3(0.17, 0.18, 0.22), armor)
    _add_box(rider_visual, "RightShoulderArmor", Vector3(0.22, 0.88, 0.0), Vector3(0.17, 0.18, 0.22), armor)
    _add_box(rider_visual, "LeftKneeGuard", Vector3(-0.25, 0.10, 0.20), Vector3(0.15, 0.20, 0.12), armor)
    _add_box(rider_visual, "RightKneeGuard", Vector3(0.25, 0.10, 0.20), Vector3(0.15, 0.20, 0.12), armor)

    # Six independently posed limb segments: upper/lower arms and thighs/shins.
    rider_limb_visuals.clear()
    rider_gloves.clear()
    rider_boots.clear()
    for i in range(6):
        var material: Material = jacket if i < 4 else boot_mat
        var radius := 0.075 if i < 4 else 0.105
        rider_limb_visuals.append(_make_dynamic_tube(rider_visual, Vector3.ZERO, Vector3.UP * 0.1, radius, material))
    for side in [-1.0, 1.0]:
        var glove := _add_sphere(rider_visual, "RiderGlove", Vector3(side * 0.31, 0.48, -0.78), Vector3(0.11, 0.09, 0.13), gloves)
        rider_gloves.append(glove)
        var boot := _add_box(rider_visual, "RiderBoot", Vector3(side * 0.30, -0.22, 0.20), Vector3(0.17, 0.19, 0.31), boot_mat)
        rider_boots.append(boot)
    _update_rider_pose(0.0, 0.0, 0.0, 0.016)

func _update_rider_pose(lean: float, steer: float, forward_speed: float, delta: float) -> void:
    if not is_instance_valid(rider_visual) or rider_limb_visuals.size() != 6:
        return
    var speed_ratio := clampf(forward_speed / max_speed, 0.0, 1.0)
    var crouch := speed_ratio * 0.10
    var pitch_target := -lean * 0.12 - crouch + _rider_pitch_feedback + _landing_reaction
    var roll_target := -steer * 0.075
    rider_visual.rotation.x = lerp_angle(rider_visual.rotation.x, pitch_target, 1.0 - exp(-7.0 * delta))
    rider_visual.rotation.z = lerp_angle(rider_visual.rotation.z, roll_target, 1.0 - exp(-8.0 * delta))

    var arm_spread := steer * 0.035
    var elbow_drop := 0.025 + crouch * 0.22
    var left_shoulder := Vector3(-0.19, 0.88, -0.015)
    var right_shoulder := Vector3(0.19, 0.88, -0.015)
    var left_elbow := Vector3(-0.30 - arm_spread, 0.66 - elbow_drop, -0.29)
    var right_elbow := Vector3(0.30 + arm_spread, 0.66 - elbow_drop, -0.29)
    var left_wrist := Vector3(-0.32 - steer * 0.018, 0.49 - crouch * 0.12, -0.79)
    var right_wrist := Vector3(0.32 - steer * 0.018, 0.49 - crouch * 0.12, -0.79)
    var hip_z := 0.20 + crouch * 0.12
    var left_hip := Vector3(-0.14, 0.43, hip_z)
    var right_hip := Vector3(0.14, 0.43, hip_z)
    var knee_spread := 0.26 + absf(steer) * 0.025
    var left_knee := Vector3(-knee_spread, 0.10, 0.24 + crouch * 0.10)
    var right_knee := Vector3(knee_spread, 0.10, 0.24 + crouch * 0.10)
    var left_ankle := Vector3(-0.30, -0.22, 0.20)
    var right_ankle := Vector3(0.30, -0.22, 0.20)

    _set_dynamic_tube(rider_limb_visuals[0], left_shoulder, left_elbow)
    _set_dynamic_tube(rider_limb_visuals[1], left_elbow, left_wrist)
    _set_dynamic_tube(rider_limb_visuals[2], right_shoulder, right_elbow)
    _set_dynamic_tube(rider_limb_visuals[3], right_elbow, right_wrist)
    _set_dynamic_tube(rider_limb_visuals[4], left_hip, left_knee)
    _set_dynamic_tube(rider_limb_visuals[5], right_hip, right_knee)
    if rider_gloves.size() == 2:
        rider_gloves[0].position = left_wrist
        rider_gloves[1].position = right_wrist
    if rider_boots.size() == 2:
        rider_boots[0].position = left_ankle
        rider_boots[1].position = right_ankle

func _build_bike() -> void:
    bike = RigidBody3D.new()
    bike.name = "EnduroMotorcycle"
    bike.mass = 168.0
    var start_t := -0.018
    var start := _path_point(start_t)
    bike.position = start + Vector3(0.0, 1.02, 0.0)
    bike.linear_damp = 0.045
    bike.angular_damp = 1.35
    bike.continuous_cd = true
    bike.can_sleep = false
    add_child(bike)
    var tangent := _path_tangent(start_t)
    bike.look_at(bike.global_position + tangent, Vector3.UP)

    var frame_mat := _material(Color(0.075, 0.085, 0.09), 0.38, 0.68)
    var metal_mat := _material(Color(0.48, 0.53, 0.55), 0.24, 0.82)
    var dark_metal := _material(Color(0.10, 0.115, 0.12), 0.46, 0.58)
    var red_mat := _material(Color(0.72, 0.035, 0.022), 0.27, 0.24)
    var black_mat := _material(Color(0.025, 0.03, 0.035), 0.72, 0.0)
    var rubber_mat := _material(Color(0.018, 0.022, 0.024), 0.92, 0.0)
    var engine_alloy := _material(Color(0.31, 0.34, 0.35), 0.32, 0.78)
    var brass_mat := _material(Color(0.48, 0.29, 0.11), 0.34, 0.72)
        
    var chassis_shape := CollisionShape3D.new()
    var chassis_box := BoxShape3D.new()
    chassis_box.size = Vector3(0.56, 0.44, 1.32)
    chassis_shape.shape = chassis_box
    chassis_shape.position = Vector3(0.0, 0.02, 0.02)
    bike.add_child(chassis_shape)

    _add_box(bike, "EngineCore", Vector3(0.0, -0.13, 0.02), Vector3(0.42, 0.48, 0.48), dark_metal)
    for i in range(7):
        _add_box(bike, "CoolingFin%d" % i, Vector3(0.0, -0.04 + float(i) * 0.055, -0.20), Vector3(0.49, 0.025, 0.31), metal_mat)
    # Engine side covers, clutch housing and visible fasteners.
    for side in [-1.0, 1.0]:
        var cover := CylinderMesh.new()
        cover.top_radius = 0.19
        cover.bottom_radius = 0.19
        cover.height = 0.055
        cover.radial_segments = 32
        var cover_instance := MeshInstance3D.new()
        cover_instance.mesh = cover
        cover_instance.rotation.z = PI * 0.5
        cover_instance.position = Vector3(side * 0.235, -0.17, 0.02)
        cover_instance.material_override = engine_alloy
        bike.add_child(cover_instance)
        for bolt_index in range(6):
            var bolt_angle := TAU * float(bolt_index) / 6.0
            _add_sphere(bike, "EngineBolt_%d_%d" % [int(side), bolt_index], Vector3(side * 0.27, -0.17 + cos(bolt_angle) * 0.145, 0.02 + sin(bolt_angle) * 0.145), Vector3(0.018, 0.018, 0.018), brass_mat)
    _add_box(bike, "FuelTank", Vector3(0.0, 0.31, -0.20), Vector3(0.49, 0.32, 0.58), red_mat)
    _add_box(bike, "Seat", Vector3(0.0, 0.30, 0.34), Vector3(0.42, 0.14, 0.57), black_mat)
    _add_box(bike, "RearFender", Vector3(0.0, 0.15, 0.76), Vector3(0.32, 0.09, 0.47), red_mat)
    _add_box(bike, "FrontNumberPlate", Vector3(0.0, 0.33, -0.72), Vector3(0.43, 0.38, 0.09), red_mat)
    _add_box(bike, "Headlight", Vector3(0.0, 0.35, -0.79), Vector3(0.25, 0.17, 0.045), _emissive_material(Color(0.93, 0.82, 0.58), 1.5))
    _add_box(bike, "LeftSidePanel", Vector3(-0.245, 0.18, 0.36), Vector3(0.07, 0.24, 0.43), red_mat)
    _add_box(bike, "RightSidePanel", Vector3(0.245, 0.18, 0.36), Vector3(0.07, 0.24, 0.43), red_mat)

    _add_tube(bike, Vector3(0.0, -0.31, 0.66), Vector3(0.0, 0.13, 0.28), 0.052, frame_mat)
    _add_tube(bike, Vector3(0.0, 0.13, 0.28), Vector3(0.0, 0.28, -0.30), 0.052, frame_mat)
    _add_tube(bike, Vector3(0.0, -0.31, 0.66), Vector3(0.0, -0.12, -0.04), 0.048, frame_mat)
    _add_tube(bike, Vector3(0.0, -0.12, -0.04), Vector3(0.0, 0.28, -0.30), 0.048, frame_mat)
    # Reinforced subframe and triangulated cradle details.
    for side in [-1.0, 1.0]:
        _add_tube(bike, Vector3(side * 0.18, -0.28, 0.58), Vector3(side * 0.18, 0.20, 0.34), 0.032, metal_mat)
        _add_tube(bike, Vector3(side * 0.18, 0.20, 0.34), Vector3(side * 0.18, 0.26, -0.22), 0.032, metal_mat)
        _add_tube(bike, Vector3(side * 0.19, -0.12, -0.08), Vector3(side * 0.19, -0.30, 0.34), 0.026, dark_metal)
        _add_box(bike, "Footpeg_%d" % int(side), Vector3(side * 0.29, -0.28, 0.18), Vector3(0.20, 0.045, 0.09), dark_metal)
        _add_box(bike, "FootpegGrip_%d" % int(side), Vector3(side * 0.34, -0.25, 0.18), Vector3(0.10, 0.025, 0.095), metal_mat)
    for side in [-1.0, 1.0]:
        _add_tube(bike, Vector3(side * 0.16, -0.27, 0.53), Vector3(side * 0.16, -0.37, 0.67), 0.035, dark_metal)
        _add_tube(bike, Vector3(side * 0.16, 0.47, -0.57), Vector3(side * 0.16, 0.48, -0.88), 0.023, metal_mat)

    _add_tube(bike, Vector3(0.0, 0.23, -0.58), Vector3(0.0, 0.23, -0.94), 0.035, metal_mat)
    _add_tube(bike, Vector3(-0.42, 0.23, -0.94), Vector3(0.42, 0.23, -0.94), 0.033, dark_metal)
    _add_tube(bike, Vector3(0.0, -0.22, 0.30), Vector3(0.0, -0.40, 0.68), 0.075, metal_mat)
    # Suspension arms are animated from the actual raycast wheel positions.

    _add_box(bike, "ExhaustCan", Vector3(0.25, 0.02, 0.48), Vector3(0.15, 0.17, 0.63), metal_mat)
    # Four-segment exhaust header flowing from the cylinder to the silencer.
    var exhaust_points := [Vector3(0.16, -0.16, -0.13), Vector3(0.22, -0.24, -0.28), Vector3(0.27, -0.19, -0.48), Vector3(0.27, -0.02, -0.56), Vector3(0.25, 0.02, 0.18)]
    for i in range(exhaust_points.size() - 1):
        _add_tube(bike, exhaust_points[i], exhaust_points[i + 1], 0.035, brass_mat)
    _add_tube(bike, Vector3(0.18, -0.12, -0.02), Vector3(0.24, 0.0, 0.42), 0.052, metal_mat)
    _add_sphere(bike, "FrontHub", Vector3(0.0, -0.40, -0.68), Vector3(0.14, 0.14, 0.14), metal_mat)
    _add_sphere(bike, "RearHub", Vector3(0.0, -0.40, 0.68), Vector3(0.14, 0.14, 0.14), metal_mat)

    front_wheel = _make_wheel(Vector3(0.0, -0.40, -WHEELBASE * 0.5), rubber_mat, metal_mat, dark_metal)
    rear_wheel = _make_wheel(Vector3(0.0, -0.40, WHEELBASE * 0.5), rubber_mat, metal_mat, dark_metal)
    front_ray = _make_suspension_ray("FrontSuspension", Vector3(0.0, -0.16, -WHEELBASE * 0.5))
    rear_ray = _make_suspension_ray("RearSuspension", Vector3(0.0, -0.16, WHEELBASE * 0.5))

    # Swingarm cross brace, axle blocks and chain guide.
    _add_tube(bike, Vector3(-0.14, -0.24, 0.28), Vector3(0.14, -0.24, 0.28), 0.045, metal_mat)
    _add_box(bike, "ChainGuide", Vector3(-0.19, -0.28, 0.48), Vector3(0.07, 0.10, 0.34), dark_metal)
    _add_box(bike, "RearAxleBlockL", Vector3(-0.16, -0.40, 0.68), Vector3(0.11, 0.12, 0.15), engine_alloy)
    _add_box(bike, "RearAxleBlockR", Vector3(0.16, -0.40, 0.68), Vector3(0.11, 0.12, 0.15), engine_alloy)
    for side in [-1.0, 1.0]:
        front_fork_visuals.append(_make_dynamic_tube(bike, Vector3(side * 0.15, 0.31, -0.54), front_wheel.position + Vector3(side * 0.15, 0.02, -0.02), 0.038, metal_mat))
        rear_swingarm_visuals.append(_make_dynamic_tube(bike, Vector3(side * 0.14, -0.24, 0.28), rear_wheel.position + Vector3(side * 0.12, 0.0, 0.0), 0.055, frame_mat))
    rear_shock_visual = _make_dynamic_tube(bike, Vector3(0.0, 0.18, 0.34), rear_wheel.position + Vector3(0.0, 0.19, 0.0), 0.045, metal_mat)
    _build_drive_chain(metal_mat, dark_metal)
    front_caliper_visual = _build_brake_caliper("FrontBrakeCaliper", dark_metal, red_mat)
    rear_caliper_visual = _build_brake_caliper("RearBrakeCaliper", dark_metal, red_mat)
    front_brake_hose = _make_dynamic_tube(bike, Vector3(0.16, 0.30, -0.52), front_wheel.position + Vector3(0.20, 0.10, -0.13), 0.012, black_mat)
    rear_brake_hose = _make_dynamic_tube(bike, Vector3(0.17, -0.10, 0.39), rear_wheel.position + Vector3(0.20, 0.10, -0.13), 0.012, black_mat)

    _build_rider()

    var headlight := OmniLight3D.new()
    headlight.name = "HeadlightGlow"
    headlight.position = Vector3(0.0, 0.36, -0.95)
    headlight.light_color = Color(1.0, 0.82, 0.56)
    headlight.light_energy = 0.65
    headlight.omni_range = 10.0
    bike.add_child(headlight)

    _last_bike_position = bike.global_position

func _build_drive_chain(metal_mat: Material, dark_mat: Material) -> void:
    # Front countershaft sprocket and a lightweight instanced chain loop.
    var front_center := Vector3(-0.17, -0.23, 0.12)
    var sprocket_mesh := CylinderMesh.new()
    sprocket_mesh.top_radius = 0.115
    sprocket_mesh.bottom_radius = 0.115
    sprocket_mesh.height = 0.038
    sprocket_mesh.radial_segments = 28
    var sprocket_instance := MeshInstance3D.new()
    sprocket_instance.mesh = sprocket_mesh
    sprocket_instance.rotation.z = PI * 0.5
    sprocket_instance.position = front_center
    sprocket_instance.material_override = metal_mat
    bike.add_child(sprocket_instance)
    for i in range(14):
        var angle := TAU * float(i) / 14.0
        var tooth := MeshInstance3D.new()
        var tooth_mesh := BoxMesh.new()
        tooth_mesh.size = Vector3(0.026, 0.026, 0.035)
        tooth.mesh = tooth_mesh
        tooth.position = front_center + Vector3(0.0, cos(angle) * 0.112, sin(angle) * 0.112)
        tooth.rotation.x = -angle
        tooth.material_override = dark_mat
        bike.add_child(tooth)

    var link_mesh := BoxMesh.new()
    link_mesh.size = Vector3(0.022, 0.046, 0.075)
    chain_multimesh = MultiMesh.new()
    chain_multimesh.transform_format = MultiMesh.TRANSFORM_3D
    chain_multimesh.mesh = link_mesh
    chain_multimesh.instance_count = 64
    var chain_instance := MultiMeshInstance3D.new()
    chain_instance.name = "LiveDriveChain"
    chain_instance.multimesh = chain_multimesh
    chain_instance.material_override = _material(Color(0.24, 0.27, 0.28), 0.38, 0.82)
    chain_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    bike.add_child(chain_instance)
    _update_chain_visuals()

func _chain_loop_points(front_center: Vector3, rear_center: Vector3) -> Array[Vector3]:
    var points: Array[Vector3] = []
    var axis := (rear_center - front_center).normalized()
    var side := Vector3(0.0, axis.z, -axis.y).normalized()
    var front_radius := 0.115
    var rear_radius := 0.205
    var front_upper := front_center + side * front_radius
    var rear_upper := rear_center + side * rear_radius
    var rear_lower := rear_center - side * rear_radius
    var front_lower := front_center - side * front_radius
    for i in range(16):
        var t := float(i) / 16.0
        points.append(front_upper.lerp(rear_upper, t))
    for i in range(16):
        var angle := PI * float(i) / 16.0
        points.append(rear_center + (side * cos(angle) + axis * sin(angle)) * rear_radius)
    for i in range(16):
        var t := float(i) / 16.0
        points.append(rear_lower.lerp(front_lower, t))
    for i in range(16):
        var angle := PI * float(i) / 16.0
        points.append(front_center + (-side * cos(angle) - axis * sin(angle)) * front_radius)
    return points

func _update_chain_visuals() -> void:
    if chain_multimesh == null or not is_instance_valid(rear_wheel):
        return
    var front_center := Vector3(-0.17, -0.23, 0.12)
    var rear_center := Vector3(-0.17, rear_wheel.position.y, rear_wheel.position.z)
    var points := _chain_loop_points(front_center, rear_center)
    for i in range(points.size()):
        var a := points[i]
        var b := points[(i + 1) % points.size()]
        var tangent := (b - a).normalized()
        var x_axis := Vector3.RIGHT
        var y_axis := tangent.cross(x_axis).normalized()
        var basis := Basis(x_axis, y_axis, tangent)
        chain_multimesh.set_instance_transform(i, Transform3D(basis, (a + b) * 0.5))

func _build_brake_caliper(node_name: String, body_material: Material, accent_material: Material) -> Node3D:
    var root := Node3D.new()
    root.name = node_name
    bike.add_child(root)
    _add_box(root, "CaliperBody", Vector3.ZERO, Vector3(0.105, 0.19, 0.17), body_material)
    _add_box(root, "CaliperBridge", Vector3(0.018, 0.07, 0.19), Vector3(0.12, 0.055, 0.20), accent_material)
    for i in range(2):
        _add_sphere(root, "Piston%d" % i, Vector3(0.058, -0.045 + float(i) * 0.09, -0.02), Vector3(0.035, 0.045, 0.045), accent_material)
    return root

func _make_suspension_ray(node_name: String, offset: Vector3) -> RayCast3D:
    var ray := RayCast3D.new()
    ray.name = node_name
    ray.position = offset
    ray.target_position = Vector3(0.0, -1.55, 0.0)
    ray.exclude_parent = true
    ray.add_exception(bike)
    ray.enabled = true
    bike.add_child(ray)
    return ray

func _make_wheel(offset: Vector3, tire_material: Material, rim_material: Material, hub_material: Material) -> Node3D:
    var wheel := Node3D.new()
    wheel.name = "DetailedWheel"
    wheel.position = offset
    bike.add_child(wheel)

    var tire := CylinderMesh.new()
    tire.top_radius = WHEEL_RADIUS
    tire.bottom_radius = WHEEL_RADIUS
    tire.height = 0.22
    tire.radial_segments = 36
    var tire_instance := MeshInstance3D.new()
    tire_instance.mesh = tire
    tire_instance.rotation.z = PI * 0.5
    tire_instance.material_override = tire_material
    wheel.add_child(tire_instance)

    var rim := CylinderMesh.new()
    rim.top_radius = 0.285
    rim.bottom_radius = 0.285
    rim.height = 0.235
    rim.radial_segments = 32
    var rim_instance := MeshInstance3D.new()
    rim_instance.mesh = rim
    rim_instance.rotation.z = PI * 0.5
    rim_instance.material_override = rim_material
    wheel.add_child(rim_instance)

    var disc := CylinderMesh.new()
    disc.top_radius = 0.215
    disc.bottom_radius = 0.215
    disc.height = 0.245
    disc.radial_segments = 32
    var disc_instance := MeshInstance3D.new()
    disc_instance.mesh = disc
    disc_instance.rotation.z = PI * 0.5
    disc_instance.material_override = hub_material
    wheel.add_child(disc_instance)

    # A perforated floating rotor on the brake side of each wheel.
    var rotor_material := _material(Color(0.52, 0.56, 0.58), 0.30, 0.88)
    var rotor_mesh := TorusMesh.new()
    rotor_mesh.inner_radius = 0.158
    rotor_mesh.outer_radius = 0.205
    rotor_mesh.rings = 8
    rotor_mesh.ring_segments = 36
    var rotor_instance := MeshInstance3D.new()
    rotor_instance.mesh = rotor_mesh
    rotor_instance.rotation.y = PI * 0.5
    rotor_instance.position.x = 0.132
    rotor_instance.material_override = rotor_material
    wheel.add_child(rotor_instance)
    var drill_material := _material(Color(0.025, 0.03, 0.035), 0.75, 0.18)
    for i in range(8):
        var angle := TAU * float(i) / 8.0
        _add_sphere(wheel, "RotorDrill%d" % i, Vector3(0.145, cos(angle) * 0.183, sin(angle) * 0.183), Vector3(0.018, 0.018, 0.018), drill_material)

    var hub := SphereMesh.new()
    hub.radius = 0.105
    hub.height = 0.21
    hub.radial_segments = 12
    hub.rings = 6
    var hub_instance := MeshInstance3D.new()
    hub_instance.mesh = hub
    hub_instance.scale = Vector3(0.75, 1.0, 1.0)
    hub_instance.material_override = rim_material
    wheel.add_child(hub_instance)

    for i in range(14):
        var angle := TAU * float(i) / 14.0
        var endpoint := Vector3(0.0, cos(angle) * 0.265, sin(angle) * 0.265)
        _add_tube(wheel, Vector3(-0.075, 0.0, 0.0), endpoint, 0.008, rim_material)
        _add_tube(wheel, Vector3(0.075, 0.0, 0.0), endpoint, 0.008, rim_material)

    # Two staggered rows of chunky motocross knobs give the tire a real
    # off-road tread silhouette instead of a smooth cylinder with thin ribs.
    for row in range(2):
        var side_x := -0.067 if row == 0 else 0.067
        for i in range(30):
            var angle := TAU * (float(i) + (0.5 if row == 1 else 0.0)) / 30.0
            var lug := MeshInstance3D.new()
            var lug_mesh := BoxMesh.new()
            lug_mesh.size = Vector3(0.088, 0.075, 0.112)
            lug.mesh = lug_mesh
            lug.position = Vector3(side_x, cos(angle) * (WHEEL_RADIUS + 0.012), sin(angle) * (WHEEL_RADIUS + 0.012))
            lug.rotation.x = -angle
            lug.rotation.z = 0.10 if row == 0 else -0.10
            lug.material_override = tire_material
            wheel.add_child(lug)

    # Rear sprocket and chain-side details.
    if offset.z > 0.0:
        var sprocket := CylinderMesh.new()
        sprocket.top_radius = 0.205
        sprocket.bottom_radius = 0.205
        sprocket.height = 0.035
        sprocket.radial_segments = 36
        var sprocket_instance := MeshInstance3D.new()
        sprocket_instance.mesh = sprocket
        sprocket_instance.rotation.z = PI * 0.5
        sprocket_instance.position.x = -0.145
        sprocket_instance.material_override = hub_material
        wheel.add_child(sprocket_instance)
        for i in range(24):
            var angle := TAU * float(i) / 24.0
            var link := MeshInstance3D.new()
            var link_mesh := BoxMesh.new()
            link_mesh.size = Vector3(0.025, 0.035, 0.075)
            link.mesh = link_mesh
            link.position = Vector3(-0.17, cos(angle) * 0.205, sin(angle) * 0.205)
            link.rotation.x = -angle
            link.material_override = rim_material
            wheel.add_child(link)
    return wheel

func _make_dynamic_tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = radius
    cylinder.bottom_radius = radius
    cylinder.height = maxf(0.01, a.distance_to(b))
    cylinder.radial_segments = 10
    var instance := MeshInstance3D.new()
    instance.mesh = cylinder
    instance.material_override = material
    parent.add_child(instance)
    _set_dynamic_tube(instance, a, b)
    return instance

func _set_dynamic_tube(instance: MeshInstance3D, a: Vector3, b: Vector3) -> void:
    if not is_instance_valid(instance):
        return
    var direction := b - a
    var length := maxf(direction.length(), 0.01)
    var cylinder := instance.mesh as CylinderMesh
    if cylinder != null and absf(cylinder.height - length) > 0.002:
        cylinder.height = length
    instance.position = (a + b) * 0.5
    instance.quaternion = Quaternion(Vector3.UP, direction.normalized())

func _update_suspension_visuals() -> void:
    if not is_instance_valid(front_wheel) or not is_instance_valid(rear_wheel):
        return
    for i in range(front_fork_visuals.size()):
        var side := -0.15 if i == 0 else 0.15
        _set_dynamic_tube(front_fork_visuals[i], Vector3(side, 0.31, -0.54), front_wheel.position + Vector3(side, 0.02, -0.02))
    for i in range(rear_swingarm_visuals.size()):
        var side := -0.14 if i == 0 else 0.14
        _set_dynamic_tube(rear_swingarm_visuals[i], Vector3(side, -0.24, 0.28), rear_wheel.position + Vector3(side * 0.86, 0.0, 0.0))
    if is_instance_valid(rear_shock_visual):
        _set_dynamic_tube(rear_shock_visual, Vector3(0.0, 0.18, 0.34), rear_wheel.position + Vector3(0.0, 0.19, 0.0))
    if is_instance_valid(front_caliper_visual):
        front_caliper_visual.position = front_wheel.position + Vector3(0.20, 0.10, -0.13)
        front_caliper_visual.rotation.y = front_wheel.rotation.y
    if is_instance_valid(rear_caliper_visual):
        rear_caliper_visual.position = rear_wheel.position + Vector3(0.20, 0.10, -0.13)
    if is_instance_valid(front_brake_hose):
        _set_dynamic_tube(front_brake_hose, Vector3(0.16, 0.30, -0.52), front_caliper_visual.position + Vector3(0.0, 0.04, 0.0))
    if is_instance_valid(rear_brake_hose):
        _set_dynamic_tube(rear_brake_hose, Vector3(0.17, -0.10, 0.39), rear_caliper_visual.position + Vector3(0.0, 0.04, 0.0))
    _update_chain_visuals()

func _add_tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> void:
    var direction := b - a
    var length := direction.length()
    if length < 0.001:
        return
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = radius
    cylinder.bottom_radius = radius
    cylinder.height = length
    cylinder.radial_segments = 8
    var instance := MeshInstance3D.new()
    instance.mesh = cylinder
    instance.position = (a + b) * 0.5
    instance.quaternion = Quaternion(Vector3.UP, direction.normalized())
    instance.material_override = material
    parent.add_child(instance)

func _add_box(parent: Node3D, node_name: String, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = size
    instance.mesh = mesh
    instance.position = position
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _add_sphere(parent: Node3D, node_name: String, position: Vector3, scale: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    var mesh := SphereMesh.new()
    mesh.radius = 0.5
    mesh.height = 1.0
    mesh.radial_segments = 12
    mesh.rings = 8
    instance.mesh = mesh
    instance.position = position
    instance.scale = scale
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    material.metallic = metallic
    material.metallic_specular = 0.72
    return material

func _emissive_material(color: Color, energy: float) -> StandardMaterial3D:
    var material := _material(color, 0.22, 0.0)
    material.emission_enabled = true
    material.emission = color
    material.emission_energy_multiplier = energy
    return material

func _build_camera() -> void:
    camera = Camera3D.new()
    camera.name = "ThirdPersonCinematicCamera"
    camera.fov = 62.0
    camera.near = 0.08
    camera.far = 520.0
    camera.current = true
    add_child(camera)
    var target := bike.global_position + Vector3(0.0, 0.72, 0.0)
    camera.global_position = bike.global_position + bike.global_transform.basis.z * 9.0 + Vector3(3.2, 4.2, 0.0)
    camera.look_at(target, Vector3.UP)

func _update_camera(delta: float) -> void:
    if not is_instance_valid(camera) or not is_instance_valid(bike):
        return
    var speed_ratio := clampf(bike.linear_velocity.length() / max_speed, 0.0, 1.0)
    var behind := bike.global_transform.basis.z * (8.5 + speed_ratio * 2.2)
    var side := bike.global_transform.basis.x * (2.8 + speed_ratio * 0.9)
    var desired := bike.global_position + behind + side + Vector3.UP * (3.4 + speed_ratio * 0.75)
    var target := bike.global_position + Vector3.UP * 0.62 + (-bike.global_transform.basis.z * 2.0)
    camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-3.2 * delta))
    camera.look_at(target, Vector3.UP)

func _update_wheel(ray: RayCast3D, wheel: Node3D, delta: float) -> void:
    if not is_instance_valid(wheel):
        return
    if ray.is_colliding():
        var hit_point := ray.get_collision_point()
        var target_position := bike.to_local(hit_point) + Vector3(0.0, WHEEL_RADIUS, 0.0)
        wheel.position = wheel.position.lerp(target_position, 1.0 - exp(-22.0 * delta))
    else:
        wheel.position.y = move_toward(wheel.position.y, -0.52, delta * 2.0)
    var forward_speed := bike.linear_velocity.dot(-bike.global_transform.basis.z)
    wheel.rotate_object_local(Vector3.RIGHT, forward_speed * delta / WHEEL_RADIUS)

func _build_dust_effect() -> void:
    # A single low-cost GPU emitter follows the rear contact patch. Existing
    # particles stay in world space, leaving a short dust trail behind the bike.
    rear_dust_particles = GPUParticles3D.new()
    rear_dust_particles.name = "RearWheelDust"
    rear_dust_particles.amount = 20
    rear_dust_particles.lifetime = 0.72
    rear_dust_particles.explosiveness = 0.0
    rear_dust_particles.randomness = 0.68
    rear_dust_particles.local_coords = false
    rear_dust_particles.emitting = false
    rear_dust_particles.visibility_aabb = AABB(Vector3(-3.0, -2.0, -5.0), Vector3(6.0, 5.0, 10.0))

    var particle_process := ParticleProcessMaterial.new()
    particle_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
    particle_process.emission_sphere_radius = 0.16
    particle_process.direction = Vector3(0.0, 0.38, 1.0)
    particle_process.spread = 34.0
    particle_process.initial_velocity_min = 1.2
    particle_process.initial_velocity_max = 3.8
    particle_process.gravity = Vector3(0.0, -2.1, 0.0)
    particle_process.damping_min = 0.4
    particle_process.damping_max = 1.3
    particle_process.scale_min = 0.10
    particle_process.scale_max = 0.27
    particle_process.color = Color(0.58, 0.48, 0.36, 0.32)
    rear_dust_particles.process_material = particle_process

    var dust_quad := QuadMesh.new()
    dust_quad.size = Vector2(0.34, 0.34)
    var dust_material := StandardMaterial3D.new()
    dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    dust_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
    dust_material.albedo_color = Color(0.62, 0.53, 0.42, 0.34)
    dust_quad.material = dust_material
    rear_dust_particles.draw_pass_1 = dust_quad
    add_child(rear_dust_particles)


func _update_dust_effect(throttle: float, rear_grounded: bool, forward_speed: float) -> void:
    if not is_instance_valid(rear_dust_particles) or not is_instance_valid(rear_wheel):
        return
    var lateral_speed := absf(bike.linear_velocity.dot(bike.global_transform.basis.x))
    var wheel_slip := lateral_speed > 2.0
    var accelerating := throttle > 0.08
    rear_dust_particles.emitting = rear_grounded and forward_speed > 3.2 and (accelerating or wheel_slip)
    var wheel_world := rear_wheel.global_position
    var emitter_position := wheel_world + bike.global_transform.basis.z * 0.16 + Vector3.DOWN * 0.12
    rear_dust_particles.global_transform = Transform3D(bike.global_transform.basis, emitter_position)


func _build_tire_marks() -> void:
    tire_mark_mesh = MeshInstance3D.new()
    tire_mark_mesh.name = "RearTireGroundMarks"
    tire_mark_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    tire_mark_material = StandardMaterial3D.new()
    tire_mark_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
    tire_mark_material.albedo_color = Color(0.105, 0.078, 0.052, 0.58)
    tire_mark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    tire_mark_material.roughness = 1.0
    tire_mark_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    tire_mark_mesh.material_override = tire_mark_material
    add_child(tire_mark_mesh)


func _update_tire_marks(delta: float, brake: float, rear_grounded: bool, forward_speed: float) -> void:
    tire_mark_timer = maxf(0.0, tire_mark_timer - delta)
    if not rear_grounded or not rear_ray.is_colliding() or absf(forward_speed) < 5.0:
        return
    var lateral_speed := absf(bike.linear_velocity.dot(bike.global_transform.basis.x))
    # Mark only hard braking or a visible rear-wheel slide, not normal cruising.
    if brake < 0.32 and lateral_speed < 2.45:
        return
    if tire_mark_timer > 0.0:
        return

    var normal := rear_ray.get_collision_normal().normalized()
    var side := bike.global_transform.basis.x
    side = (side - normal * side.dot(normal)).normalized()
    if side.length_squared() < 0.5:
        return
    var contact := rear_ray.get_collision_point() + normal * 0.014
    tire_mark_points.append(contact)
    tire_mark_sides.append(side * 0.105)
    while tire_mark_points.size() > 64:
        tire_mark_points.pop_front()
        tire_mark_sides.pop_front()
    tire_mark_timer = 0.22
    _rebuild_tire_mark_mesh()


func _rebuild_tire_mark_mesh() -> void:
    if tire_mark_points.size() < 2 or not is_instance_valid(tire_mark_mesh):
        return
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(tire_mark_points.size() - 1):
        var p0 := tire_mark_points[i]
        var p1 := tire_mark_points[i + 1]
        var s0 := tire_mark_sides[i]
        var s1 := tire_mark_sides[i + 1]
        var a := p0 - s0
        var b := p0 + s0
        var c := p1 - s1
        var d := p1 + s1
        surface.set_uv(Vector2(0.0, float(i) / 8.0)); surface.add_vertex(a)
        surface.set_uv(Vector2(1.0, float(i) / 8.0)); surface.add_vertex(b)
        surface.set_uv(Vector2(0.0, float(i + 1) / 8.0)); surface.add_vertex(c)
        surface.set_uv(Vector2(1.0, float(i) / 8.0)); surface.add_vertex(b)
        surface.set_uv(Vector2(1.0, float(i + 1) / 8.0)); surface.add_vertex(d)
        surface.set_uv(Vector2(0.0, float(i + 1) / 8.0)); surface.add_vertex(c)
    surface.generate_normals()
    tire_mark_mesh.mesh = surface.commit()



func _build_audio() -> void:
    ambient_audio = _make_audio_player("AmbientMusic", "res://Audio/AmbientSound/LikeTheSky(CanyonLevel).mp3", -19.0, true)
    engine_audio = _make_audio_player("MotorcycleEngine", "res://Audio/BikeSounds/BikeOnRoad.mp3", -24.0, true)
    wind_audio = _make_audio_player("RidingWind", "res://Audio/BikeSounds/BikeFlyWind.mp3", -32.0, true)
    brake_audio = _make_audio_player("BrakeEffect", "res://Audio/BikeSounds/BikeBrake.mp3", -7.0, false)
    fall_audio = _make_audio_player("FallEffect", "res://Audio/BikeSounds/BikeFall.mp3", -5.0, false)
    respawn_audio = _make_audio_player("RespawnEffect", "res://Audio/BikeSounds/PlayerRespawn.mp3", -8.0, false)
    checkpoint_audio = _make_audio_player("CheckpointEffect", "res://Audio/Effects/CheckpointActivated.mp3", -6.0, false)
    finish_audio = _make_audio_player("FinishEffect", "res://Audio/Effects/LevelWin.mp3", -5.0, false)
    if is_instance_valid(ambient_audio):
        ambient_audio.play()
    if is_instance_valid(engine_audio):
        engine_audio.play()
    if is_instance_valid(wind_audio):
        wind_audio.play()

func _make_audio_player(player_name: String, resource_path: String, volume: float, looped: bool) -> AudioStreamPlayer:
    if not ResourceLoader.exists(resource_path):
        push_warning("Audio resource is missing: " + resource_path)
        return null
    var player := AudioStreamPlayer.new()
    player.name = player_name
    player.stream = load(resource_path)
    player.volume_db = volume
    if player.stream is AudioStreamMP3:
        (player.stream as AudioStreamMP3).loop = looped
    add_child(player)
    return player

func _update_audio(throttle: float, brake: float, forward_speed: float, delta: float) -> void:
    var speed_ratio := clampf(absf(forward_speed) / maxf(max_speed, 1.0), 0.0, 1.0)
    if is_instance_valid(engine_audio):
        engine_audio.pitch_scale = lerpf(0.78, 1.42, clampf(speed_ratio * 0.72 + throttle * 0.28, 0.0, 1.0))
        engine_audio.volume_db = lerpf(-23.0, -8.0, clampf(speed_ratio * 0.82 + throttle * 0.18, 0.0, 1.0))
    if is_instance_valid(wind_audio):
        wind_audio.volume_db = lerpf(-36.0, -13.0, speed_ratio)
    if brake > 0.28 and not _was_braking and absf(forward_speed) > 2.0 and is_instance_valid(brake_audio):
        brake_audio.play()
    _was_braking = brake > 0.28

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    layer.name = "RaceHUD"
    add_child(layer)

    var title := Label.new()
    title.text = "GRAVITY DEFIED 3D"
    title.position = Vector2(26.0, 18.0)
    title.add_theme_font_size_override("font_size", 25)
    title.add_theme_color_override("font_color", Color(0.95, 0.97, 0.98))
    title.add_theme_constant_override("outline_size", 3)
    title.add_theme_color_override("font_outline_color", Color(0.03, 0.045, 0.055, 0.82))
    layer.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "ALPINE PASS  /  STAGE 01"
    subtitle.position = Vector2(28.0, 55.0)
    subtitle.add_theme_font_size_override("font_size", 14)
    subtitle.add_theme_color_override("font_color", Color(0.81, 0.87, 0.88))
    layer.add_child(subtitle)

    var panel := PanelContainer.new()
    panel.position = Vector2(25.0, 92.0)
    panel.custom_minimum_size = Vector2(188.0, 62.0)
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.025, 0.04, 0.055, 0.72)
    panel_style.corner_radius_top_left = 10
    panel_style.corner_radius_top_right = 10
    panel_style.corner_radius_bottom_left = 10
    panel_style.corner_radius_bottom_right = 10
    panel_style.content_margin_left = 14
    panel_style.content_margin_right = 14
    panel_style.content_margin_top = 7
    panel_style.content_margin_bottom = 7
    panel.add_theme_stylebox_override("panel", panel_style)
    layer.add_child(panel)

    var info := VBoxContainer.new()
    panel.add_child(info)
    speed_label = Label.new()
    speed_label.text = "000  KM/H"
    speed_label.add_theme_font_size_override("font_size", 26)
    speed_label.add_theme_color_override("font_color", Color(0.97, 0.98, 0.98))
    info.add_child(speed_label)
    distance_label = Label.new()
    distance_label.text = "0000 M"
    distance_label.add_theme_font_size_override("font_size", 13)
    distance_label.add_theme_color_override("font_color", Color(0.67, 0.78, 0.80))
    info.add_child(distance_label)

    var hint := Label.new()
    hint.text = "W / GAS     S / BRAKE     A-D / STEER     Q-E / LEAN"
    hint.position = Vector2(27.0, 166.0)
    hint.add_theme_font_size_override("font_size", 12)
    hint.add_theme_color_override("font_color", Color(0.82, 0.87, 0.89))
    layer.add_child(hint)
    race_timer_label = Label.new()
    race_timer_label.text = "TIME  00:00.00"
    race_timer_label.position = Vector2(28.0, 190.0)
    race_timer_label.add_theme_font_size_override("font_size", 18)
    race_timer_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.48))
    race_timer_label.add_theme_constant_override("outline_size", 3)
    race_timer_label.add_theme_color_override("font_outline_color", Color(0.03, 0.045, 0.055, 0.82))
    layer.add_child(race_timer_label)
    race_checkpoint_label = Label.new()
    race_checkpoint_label.text = "CHECKPOINT  0/4   FALLS  0   PENALTY  +0S"
    race_checkpoint_label.position = Vector2(28.0, 216.0)
    race_checkpoint_label.add_theme_font_size_override("font_size", 13)
    race_checkpoint_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.86))
    race_checkpoint_label.add_theme_constant_override("outline_size", 3)
    race_checkpoint_label.add_theme_color_override("font_outline_color", Color(0.03, 0.045, 0.055, 0.82))
    layer.add_child(race_checkpoint_label)

func _build_race_overlay() -> void:
    var layer := CanvasLayer.new()
    layer.name = "RaceFlow"
    layer.layer = 5
    add_child(layer)
    race_overlay = PanelContainer.new()
    race_overlay.name = "RaceStartFinishPanel"
    race_overlay.anchor_left = 0.5
    race_overlay.anchor_top = 0.5
    race_overlay.anchor_right = 0.5
    race_overlay.anchor_bottom = 0.5
    race_overlay.position = Vector2(-210.0, -116.0)
    race_overlay.custom_minimum_size = Vector2(420.0, 232.0)
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.018, 0.032, 0.045, 0.92)
    panel_style.border_color = Color(0.75, 0.62, 0.34, 0.88)
    panel_style.set_border_width_all(1)
    panel_style.corner_radius_top_left = 18
    panel_style.corner_radius_top_right = 18
    panel_style.corner_radius_bottom_left = 18
    panel_style.corner_radius_bottom_right = 18
    panel_style.content_margin_left = 24
    panel_style.content_margin_right = 24
    panel_style.content_margin_top = 20
    panel_style.content_margin_bottom = 20
    race_overlay.add_theme_stylebox_override("panel", panel_style)
    layer.add_child(race_overlay)
    var content := VBoxContainer.new()
    content.alignment = BoxContainer.ALIGNMENT_CENTER
    content.add_theme_constant_override("separation", 12)
    race_overlay.add_child(content)
    race_status_label = Label.new()
    race_status_label.text = "ALPINE PASS  /  STAGE 01"
    race_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    race_status_label.add_theme_font_size_override("font_size", 15)
    race_status_label.add_theme_color_override("font_color", Color(0.82, 0.87, 0.88))
    content.add_child(race_status_label)
    race_result_label = Label.new()
    race_result_label.text = "READY TO RIDE?"
    race_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    race_result_label.add_theme_font_size_override("font_size", 29)
    race_result_label.add_theme_color_override("font_color", Color(0.98, 0.98, 0.96))
    content.add_child(race_result_label)
    race_action_button = Button.new()
    race_action_button.text = "START RACE"
    race_action_button.custom_minimum_size = Vector2(260.0, 54.0)
    race_action_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    race_action_button.focus_mode = Control.FOCUS_NONE
    race_action_button.add_theme_font_size_override("font_size", 18)
    var action_style := StyleBoxFlat.new()
    action_style.bg_color = Color(0.12, 0.43, 0.24, 1.0)
    action_style.corner_radius_top_left = 12
    action_style.corner_radius_top_right = 12
    action_style.corner_radius_bottom_left = 12
    action_style.corner_radius_bottom_right = 12
    race_action_button.add_theme_stylebox_override("normal", action_style)
    race_action_button.add_theme_stylebox_override("hover", action_style)
    race_action_button.add_theme_stylebox_override("pressed", action_style)
    race_action_button.pressed.connect(_on_race_action_pressed)
    content.add_child(race_action_button)
    race_overlay.visible = true

func _on_race_action_pressed() -> void:
    if race_state == "READY" or race_state == "FINISHED":
        _start_race()

func _start_race() -> void:
    race_state = "RUNNING"
    race_elapsed = 0.0
    _distance_travelled = 0.0
    race_checkpoint_progress = -0.018
    race_fall_count = 0
    race_penalty_seconds = 0.0
    # Every attempt begins at the actual start gate, including retries after
    # finishing; never inherit the previous run's track position.
    bike.global_position = _path_point(-0.018) + Vector3.UP * 1.08
    _reset_bike()
    race_overlay.visible = false
    if is_instance_valid(race_timer_label):
        race_timer_label.text = "TIME  00:00.00"
    _update_checkpoint_label()

func _finish_race() -> void:
    if race_state != "RUNNING":
        return
    race_state = "FINISHED"
    if race_best_time <= 0.0 or race_elapsed < race_best_time:
        race_best_time = race_elapsed
        var config := ConfigFile.new()
        config.set_value("records", "alpine_pass_best", race_best_time)
        config.save("user://race_records.cfg")
    race_status_label.text = "STAGE 01  /  FINISH"
    race_result_label.text = "FINISH  " + _format_race_time(race_elapsed)
    if race_fall_count > 0:
        race_status_label.text = "%d FALLS  /  +%d SEC PENALTY" % [race_fall_count, int(race_penalty_seconds)]
    race_action_button.text = "RACE AGAIN"
    if is_instance_valid(finish_audio):
        finish_audio.play()
    race_overlay.visible = true

func _load_race_record() -> void:
    var config := ConfigFile.new()
    if config.load("user://race_records.cfg") == OK:
        race_best_time = float(config.get_value("records", "alpine_pass_best", 0.0))
    if race_best_time > 0.0:
        race_status_label.text = "PERSONAL BEST  " + _format_race_time(race_best_time)

func _update_race_timer() -> void:
    if is_instance_valid(race_timer_label):
        race_timer_label.text = "TIME  " + _format_race_time(race_elapsed)

func _update_checkpoint_label() -> void:
    if is_instance_valid(race_checkpoint_label):
        var checkpoint_number := 0
        for checkpoint_target in CHECKPOINT_TARGETS:
            if race_checkpoint_progress >= checkpoint_target - 0.001:
                checkpoint_number += 1
        race_checkpoint_label.text = "CHECKPOINT  %d/4   FALLS  %d   PENALTY  +%dS" % [checkpoint_number, race_fall_count, int(race_penalty_seconds)]

func _format_race_time(seconds: float) -> String:
    var minutes := int(floor(seconds / 60.0))
    var whole_seconds := int(floor(fmod(seconds, 60.0)))
    var centiseconds := int(floor(fmod(seconds, 1.0) * 100.0))
    return "%02d:%02d.%02d" % [minutes, whole_seconds, centiseconds]

func _build_touch_controls() -> void:
    var layer := CanvasLayer.new()
    layer.name = "TouchControls"
    add_child(layer)
    _add_touch_button(layer, "LEFT", "steer_left", Vector2(24.0, -126.0), Vector2(104.0, 92.0), Color(0.045, 0.085, 0.12, 0.88), false)
    _add_touch_button(layer, "RIGHT", "steer_right", Vector2(140.0, -126.0), Vector2(104.0, 92.0), Color(0.045, 0.085, 0.12, 0.88), false)
    _add_touch_button(layer, "BRAKE", "brake", Vector2(-242.0, -126.0), Vector2(104.0, 92.0), Color(0.56, 0.075, 0.055, 0.92), true)
    _add_touch_button(layer, "GAS", "throttle", Vector2(-126.0, -126.0), Vector2(104.0, 92.0), Color(0.055, 0.36, 0.18, 0.92), true)
    _add_touch_button(layer, "LEAN", "lean_back", Vector2(-126.0, -232.0), Vector2(104.0, 72.0), Color(0.075, 0.15, 0.22, 0.88), false)
    _add_touch_button(layer, "PITCH", "lean_forward", Vector2(-126.0, -316.0), Vector2(104.0, 72.0), Color(0.075, 0.15, 0.22, 0.88), false)
    var reset := Button.new()
    reset.name = "Touch_ResetBike"
    reset.text = "RESET"
    reset.focus_mode = Control.FOCUS_NONE
    reset.custom_minimum_size = Vector2(104.0, 54.0)
    reset.size = reset.custom_minimum_size
    reset.anchor_left = 1.0
    reset.anchor_right = 1.0
    reset.anchor_top = 1.0
    reset.anchor_bottom = 1.0
    reset.position = Vector2(-126.0, -382.0)
    reset.add_theme_font_size_override("font_size", 15)
    var reset_style := StyleBoxFlat.new()
    reset_style.bg_color = Color(0.16, 0.20, 0.23, 0.92)
    reset_style.corner_radius_top_left = 12
    reset_style.corner_radius_top_right = 12
    reset_style.corner_radius_bottom_left = 12
    reset_style.corner_radius_bottom_right = 12
    reset.add_theme_stylebox_override("normal", reset_style)
    reset.add_theme_stylebox_override("hover", reset_style)
    reset.add_theme_stylebox_override("pressed", reset_style)
    reset.pressed.connect(_on_manual_reset_pressed)
    layer.add_child(reset)

func _add_touch_button(parent: CanvasLayer, caption: String, action: String, offset: Vector2, size: Vector2, color: Color, right_side: bool) -> void:
    var button := Button.new()
    button.name = "Touch_" + action
    button.text = caption
    button.focus_mode = Control.FOCUS_NONE
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
    button.custom_minimum_size = size
    button.size = size
    button.anchor_left = 1.0 if right_side else 0.0
    button.anchor_right = button.anchor_left
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = offset
    button.add_theme_font_size_override("font_size", 18)
    button.add_theme_color_override("font_color", Color(0.97, 0.98, 0.98))
    button.add_theme_color_override("font_hover_color", Color.WHITE)

    var normal := StyleBoxFlat.new()
    normal.bg_color = color
    normal.border_color = Color(0.78, 0.86, 0.88, 0.45)
    normal.set_border_width_all(1)
    normal.corner_radius_top_left = 15
    normal.corner_radius_top_right = 15
    normal.corner_radius_bottom_left = 15
    normal.corner_radius_bottom_right = 15
    var pressed := normal.duplicate() as StyleBoxFlat
    pressed.bg_color = color.lightened(0.22)
    button.add_theme_stylebox_override("normal", normal)
    button.add_theme_stylebox_override("hover", normal)
    button.add_theme_stylebox_override("pressed", pressed)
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
