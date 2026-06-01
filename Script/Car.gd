extends VehicleBody3D

# Basic vehicle settings
@export var MAX_ENGINE_FORCE = 100.0
@export var MAX_BRAKE_FORCE = 20.0
@export var MAX_STEER_ANGLE = 0.4
@export var steer_speed = 4.0

# Reverse settings
@export var REVERSE_FORCE_MULTIPLIER = 0.7  # Reverse is typically slower
@export var reverse_max_speed = 25.0  # Max reverse speed in km/h

# Downforce settings
@export var downforce_strength = 150.0
@export var downforce_speed_threshold = 3.0

# Stability systems
@export var traction_control_enabled = true
@export var abs_enabled = true
@export var esp_enabled = true

# TCS settings
@export var tcs_slip_threshold = 0.3
@export var tcs_power_reduction = 0.7

# ABS settings
@export var abs_slip_threshold = 0.2
@export var abs_pulse_frequency = 10.0

# ESP settings
@export var esp_oversteer_threshold = 1.5
@export var esp_understeer_threshold = 1.2
@export var esp_correction_strength = 1.0

var steer_target = 0.0
var steer_angle = 0.0

# Gear state
var is_in_reverse = false
var current_speed_kmh = 0.0

# System states
var tcs_active = false
var abs_active = false
var esp_active = false

# Wheel references
var front_left: VehicleWheel3D
var front_right: VehicleWheel3D
var rear_left: VehicleWheel3D
var rear_right: VehicleWheel3D

# Input settings
@export var joy_steering = JOY_AXIS_LEFT_X
@export var steering_mult = -1.0
@export var joy_throttle = JOY_AXIS_TRIGGER_RIGHT
@export var throttle_mult = 1.0
@export var joy_brake = JOY_AXIS_TRIGGER_LEFT
@export var brake_mult = 1.0

var engine_sound_pitch = 1.0

func _ready():
	add_to_group("vehicle")
	
	# CRITICAL: Much lower center of mass for anti-rollover stability
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -1.0, 0.2)
	mass = 70.0
	
	setup_wheels()
	find_wheel_references()

func find_wheel_references():
	for child in get_children():
		if child is VehicleWheel3D:
			var wheel_name = child.name.to_lower()
			if "front" in wheel_name and "left" in wheel_name:
				front_left = child
			elif "front" in wheel_name and "right" in wheel_name:
				front_right = child
			elif "rear" in wheel_name and "left" in wheel_name:
				rear_left = child
			elif "rear" in wheel_name and "right" in wheel_name:
				rear_right = child

func setup_wheels():
	for child in get_children():
		if child is VehicleWheel3D:
			# ANTI-ROLLOVER SUSPENSION TUNING
			child.suspension_travel = 0.12
			child.suspension_stiffness = 35.0
			child.suspension_max_force = 8000.0
			child.wheel_friction_slip = 2.0
			child.damping_compression = 1.1
			child.damping_relaxation = 1.3
			
			if "front" in child.name.to_lower():
				child.use_as_steering = true
				child.use_as_traction = false
			else:
				child.use_as_steering = false
				child.use_as_traction = true

func _physics_process(delta):
	var steer_val = steering_mult * Input.get_joy_axis(0, joy_steering)
	var throttle_val = throttle_mult * Input.get_joy_axis(0, joy_throttle)
	var brake_val = brake_mult * Input.get_joy_axis(0, joy_brake)
	
	# Keyboard input
	if Input.is_action_pressed("ui_up"):
		throttle_val = 1.0
	if Input.is_action_pressed("ui_down"):
		# Check if we should go into reverse or brake
		current_speed_kmh = linear_velocity.length() * 3.6
		
		if current_speed_kmh < 2.0:  # Nearly stopped
			if not is_in_reverse:
				is_in_reverse = true
				print("Shifted to REVERSE")
		
		if is_in_reverse:
			throttle_val = -1.0  # Negative for reverse
		else:
			brake_val = 1.0  # Normal braking
	else:
		# If not pressing down and moving forward, exit reverse
		if is_in_reverse and current_speed_kmh < 1.0:
			is_in_reverse = false
			print("Shifted to DRIVE")
	
	if Input.is_action_pressed("ui_left"):
		steer_val = 1.0
	elif Input.is_action_pressed("ui_right"):
		steer_val = -1.0
	
	# Handle reverse gear logic
	if is_in_reverse:
		# Limit reverse speed
		var reverse_speed_kmh = abs(linear_velocity.dot(-transform.basis.z)) * 3.6
		if reverse_speed_kmh > reverse_max_speed:
			throttle_val = 0.0
		else:
			throttle_val *= REVERSE_FORCE_MULTIPLIER
		
		# Reverse steering (more realistic)
		steer_val *= -1.0
	
	# APPLY STABILITY SYSTEMS
	throttle_val = apply_traction_control(throttle_val, delta)
	brake_val = apply_abs(brake_val, delta)
	steer_val = apply_esp(steer_val, delta)
	
	apply_enhanced_downforce()
	
	var speed = linear_velocity.length()
	var speed_factor = clamp(1.0 - (speed / 20.0), 0.25, 1.0)
	
	# Apply engine force (can be negative for reverse)
	engine_force = throttle_val * MAX_ENGINE_FORCE
	brake = brake_val * MAX_BRAKE_FORCE
	
	steer_target = steer_val * MAX_STEER_ANGLE * speed_factor
	steer_angle = move_toward(steer_angle, steer_target, steer_speed * delta)
	steering = steer_angle
	
	apply_enhanced_stability_assists(delta)

# Get current gear for other scripts
func get_current_gear() -> int:
	if is_in_reverse:
		return -1  # Reverse gear
	
	var speed_kmh = linear_velocity.length() * 3.6
	if speed_kmh < 15:
		return 1
	elif speed_kmh < 35:
		return 2
	elif speed_kmh < 60:
		return 3
	elif speed_kmh < 90:
		return 4
	elif speed_kmh < 130:
		return 5
	else:
		return 6

func is_reversing() -> bool:
	return is_in_reverse

# TRACTION CONTROL SYSTEM
func apply_traction_control(throttle_input: float, delta: float) -> float:
	if not traction_control_enabled or not rear_left or not rear_right:
		tcs_active = false
		return throttle_input
	
	var left_slip = get_wheel_slip(rear_left)
	var right_slip = get_wheel_slip(rear_right)
	var max_slip = max(left_slip, right_slip)
	
	if max_slip > tcs_slip_threshold:
		tcs_active = true
		return throttle_input * tcs_power_reduction
	else:
		tcs_active = false
		return throttle_input

# ANTI-LOCK BRAKING SYSTEM
func apply_abs(brake_input: float, delta: float) -> float:
	if not abs_enabled:
		abs_active = false
		return brake_input
	
	var wheel_lockup = false
	for child in get_children():
		if child is VehicleWheel3D:
			if get_wheel_slip(child) > abs_slip_threshold and brake_input > 0.1:
				wheel_lockup = true
				break
	
	if wheel_lockup:
		abs_active = true
		var pulse = sin(Time.get_time_dict_from_system()["second"] * abs_pulse_frequency)
		return brake_input * (0.5 + 0.5 * pulse)
	else:
		abs_active = false
		return brake_input

# ENHANCED ELECTRONIC STABILITY PROGRAM
func apply_esp(steer_input: float, delta: float) -> float:
	if not esp_enabled:
		esp_active = false
		return steer_input
	
	var yaw_rate = angular_velocity.y
	var lateral_velocity = transform.basis.x.dot(linear_velocity)
	
	if abs(yaw_rate) > esp_oversteer_threshold:
		esp_active = true
		var correction = -sign(yaw_rate) * esp_correction_strength
		return steer_input + correction
	elif abs(lateral_velocity) > esp_understeer_threshold and abs(steer_input) > 0.1:
		esp_active = true
		apply_selective_braking(lateral_velocity)
		return steer_input * 0.7
	else:
		esp_active = false
		return steer_input

func apply_selective_braking(lateral_vel: float):
	var brake_force = 75.0
	if lateral_vel > 0:
		if front_left:
			front_left.brake = brake_force
		if rear_left:
			rear_left.brake = brake_force
	else:
		if front_right:
			front_right.brake = brake_force
		if rear_right:
			rear_right.brake = brake_force

func get_wheel_slip(wheel: VehicleWheel3D) -> float:
	if not wheel or not wheel.is_in_contact():
		return 0.0
	
	var wheel_speed = abs(wheel.get_rpm() * 0.1047)
	var ground_speed = linear_velocity.length()
	
	if ground_speed < 0.1:
		return 0.0
	
	return abs(wheel_speed - ground_speed) / ground_speed

# ENHANCED DOWNFORCE SYSTEM
func apply_enhanced_downforce():
	var speed = linear_velocity.length()
	if speed > downforce_speed_threshold:
		var downforce = downforce_strength * (speed * speed) / 350.0
		apply_central_force(Vector3(0, -downforce, 0))
		
		var lateral_velocity = transform.basis.x.dot(linear_velocity)
		if abs(lateral_velocity) > 1.0:
			var stability_force = -lateral_velocity * 80.0
			apply_central_force(transform.basis.x * stability_force)

# ENHANCED STABILITY ASSISTS
func apply_enhanced_stability_assists(delta: float):
	if abs(angular_velocity.z) > 0.6:
		angular_velocity.z *= 0.75
		var roll_correction = -angular_velocity.z * 400.0
		apply_torque(Vector3(0, 0, roll_correction))
	
	if abs(angular_velocity.x) > 1.2:
		angular_velocity.x *= 0.8
		var pitch_correction = -angular_velocity.x * 200.0
		apply_torque(Vector3(pitch_correction, 0, 0))
	
	if not is_on_floor():
		apply_central_force(Vector3(0, -400, 0))
		angular_velocity *= 0.9
		
		var up_direction = Vector3.UP
		var car_up = transform.basis.y
		var correction_torque = car_up.cross(up_direction) * 300.0
		apply_torque(correction_torque)
	
	var roll_angle = acos(transform.basis.y.dot(Vector3.UP))
	if roll_angle > deg_to_rad(45):
		var uprighting_force = Vector3.UP * 200.0
		apply_central_force(uprighting_force)
		
		var emergency_torque = transform.basis.y.cross(Vector3.UP) * 500.0
		apply_torque(emergency_torque)

func is_on_floor() -> bool:
	for child in get_children():
		if child is VehicleWheel3D and child.is_in_contact():
			return true
	return false

func get_system_status() -> String:
	var status = []
	if tcs_active:
		status.append("TCS")
	if abs_active:
		status.append("ABS")
	if esp_active:
		status.append("ESP")
	
	if status.is_empty():
		return "All systems normal"
	else:
		return "Active: " + " ".join(status)

func _input(event):
	if event.is_action_pressed("ui_accept"):
		var display = get_node("../TelemetryDisplay")
		if display:
			display.visible = !display.visible
