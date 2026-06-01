extends AudioStreamPlayer

var car: VehicleBody3D

# Engine and transmission settings
@export var idle_rpm = 800.0
@export var max_rpm = 7000.0
@export var rev_limiter = 6800.0
@export var gear_ratios = [3.5, 2.1, 1.4, 1.0, 0.8, 0.6]  # 6-speed transmission
@export var reverse_ratio = 4.0  # Reverse gear ratio
@export var final_drive_ratio = 3.9
@export var wheel_radius = 0.3

# Sound settings
@export var idle_pitch = 0.8
@export var max_pitch = 2.2
@export var reverse_pitch_modifier = 0.9  # Slightly different sound in reverse
@export var volume_idle = -8.0
@export var volume_max = -2.0

# Current state
var current_rpm = 800.0
var current_gear = 1
var target_rpm = 800.0
var is_shifting = false
var shift_timer = 0.0
var shift_duration = 0.3
var is_in_reverse = false

# Auto-shift settings
@export var auto_transmission = true
@export var shift_up_rpm = 6000.0
@export var shift_down_rpm = 2000.0

func _ready():
	car = get_parent()
	
	# Load your engine sound
	var engine_sound = load("res://Assets/Sounds/engine_idle.mp3")
	stream = engine_sound
	
	volume_db = volume_idle
	pitch_scale = idle_pitch
	autoplay = true
	play()
	
	current_rpm = idle_rpm

func _process(delta):
	if not car:
		return
	
	# Check if car is in reverse
	if car.has_method("is_reversing"):
		is_in_reverse = car.is_reversing()
	
	# Handle gear shifting (only for forward gears)
	if not is_in_reverse:
		handle_gear_shifting(delta)
	
	# Calculate target RPM based on current conditions
	calculate_target_rpm()
	
	# Smooth RPM changes
	var rpm_change_rate = 3000.0 if is_shifting else 5000.0
	current_rpm = move_toward(current_rpm, target_rpm, rpm_change_rate * delta)
	
	# Apply rev limiter
	if current_rpm > rev_limiter:
		current_rpm = rev_limiter
	
	# Update sound based on RPM
	update_engine_sound()
	
	# Manual looping
	if not playing:
		play()

func calculate_target_rpm():
	var speed_kmh = car.linear_velocity.length() * 3.6
	var throttle = 1.0 if Input.is_action_pressed("ui_up") else 0.0
	var is_braking = Input.is_action_pressed("ui_down")
	
	if is_shifting:
		target_rpm = idle_rpm + (current_rpm - idle_rpm) * 0.3
		return
	
	# Calculate RPM based on wheel speed and current gear
	var wheel_rpm = (speed_kmh * 1000.0) / (60.0 * 2.0 * PI * wheel_radius)
	var transmission_rpm: float
	
	if is_in_reverse:
		# Use reverse gear ratio
		transmission_rpm = wheel_rpm * final_drive_ratio * reverse_ratio
		current_gear = -1  # Set gear to reverse
	else:
		# Use forward gear ratios
		transmission_rpm = wheel_rpm * final_drive_ratio * gear_ratios[current_gear - 1]
	
	if (throttle > 0.1 and not is_in_reverse) or (is_braking and is_in_reverse):
		# Accelerating forward or reverse
		var throttle_rpm_bonus = (throttle if not is_in_reverse else 1.0) * 2000.0
		target_rpm = max(transmission_rpm + throttle_rpm_bonus, idle_rpm)
	elif is_braking and not is_in_reverse:
		# Engine braking
		target_rpm = max(transmission_rpm * 1.2, idle_rpm)
	else:
		# Coasting
		if transmission_rpm < idle_rpm:
			target_rpm = idle_rpm
		else:
			target_rpm = max(transmission_rpm, idle_rpm)
	
	# Clamp to engine limits
	target_rpm = clamp(target_rpm, idle_rpm, max_rpm)

func handle_gear_shifting(delta):
	if not auto_transmission or is_in_reverse:
		return
	
	if is_shifting:
		shift_timer -= delta
		if shift_timer <= 0.0:
			is_shifting = false
		return
	
	var should_shift_up = current_rpm > shift_up_rpm and current_gear < gear_ratios.size()
	var should_shift_down = current_rpm < shift_down_rpm and current_gear > 1
	
	# Only shift up if we're actually accelerating
	var throttle = 1.0 if Input.is_action_pressed("ui_up") else 0.0
	if should_shift_up and throttle > 0.3:
		shift_up()
	elif should_shift_down and throttle < 0.1:
		shift_down()

func shift_up():
	if current_gear < gear_ratios.size():
		current_gear += 1
		start_shift()

func shift_down():
	if current_gear > 1:
		current_gear -= 1
		start_shift()

func start_shift():
	is_shifting = true
	shift_timer = shift_duration

func update_engine_sound():
	# Calculate pitch based on RPM
	var rpm_ratio = (current_rpm - idle_rpm) / (max_rpm - idle_rpm)
	var target_pitch = idle_pitch + (max_pitch - idle_pitch) * rpm_ratio
	
	# Modify pitch slightly for reverse
	if is_in_reverse:
		target_pitch *= reverse_pitch_modifier
	
	# Add some variation during shifting
	if is_shifting:
		target_pitch *= 0.9
	
	# Smooth pitch changes
	pitch_scale = lerp(pitch_scale, target_pitch, 0.1)
	
	# Calculate volume based on throttle and RPM
	var throttle = 1.0 if Input.is_action_pressed("ui_up") else 0.0
	var reverse_throttle = 1.0 if (Input.is_action_pressed("ui_down") and is_in_reverse) else 0.0
	var effective_throttle = max(throttle, reverse_throttle)
	
	var volume_ratio = (effective_throttle * 0.7) + (rpm_ratio * 0.3)
	var target_volume = volume_idle + (volume_max - volume_idle) * volume_ratio
	
	# Smooth volume changes
	volume_db = lerp(volume_db, target_volume, 0.05)

# Optional: Add manual transmission controls
func _input(event):
	if not auto_transmission:
		if event.is_action_pressed("shift_up"):
			shift_up()
		elif event.is_action_pressed("shift_down"):
			shift_down()

# Debug function to display current state
func get_engine_info() -> String:
	var gear_text = "R" if current_gear == -1 else str(current_gear)
	return "Gear: %s | RPM: %d | Speed: %.1f km/h" % [
		gear_text, 
		int(current_rpm), 
		car.linear_velocity.length() * 3.6
	]
