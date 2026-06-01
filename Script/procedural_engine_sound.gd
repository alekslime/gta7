extends Node

var car: VehicleBody3D

# Audio generators for different engine components
var base_engine_generator: AudioStreamGenerator
var exhaust_generator: AudioStreamGenerator
var intake_generator: AudioStreamGenerator
var turbo_generator: AudioStreamGenerator

# Audio players
var base_engine_player: AudioStreamPlayer
var exhaust_player: AudioStreamPlayer
var intake_player: AudioStreamPlayer
var turbo_player: AudioStreamPlayer

# Playback instances for real-time generation
var base_playback: AudioStreamGeneratorPlayback
var exhaust_playback: AudioStreamGeneratorPlayback
var intake_playback: AudioStreamGeneratorPlayback
var turbo_playback: AudioStreamGeneratorPlayback

# Engine parameters
var current_rpm = 900.0
var throttle_position = 0.0
var current_gear = 1
var is_shifting = false

# Sound synthesis parameters
@export var base_frequency = 30.0  # Base engine frequency at idle
@export var cylinders = 4  # Number of engine cylinders
@export var sample_rate = 44100.0
@export var buffer_size = 1024

# Noise generators for realism
var noise_phase = 0.0
var exhaust_pop_timer = 0.0

func _ready():
	car = get_parent()
	setup_audio_generators()
	setup_audio_players()
	start_audio_generation()

func setup_audio_generators():
	# Base engine sound generator
	base_engine_generator = AudioStreamGenerator.new()
	base_engine_generator.sample_rate = sample_rate
	base_engine_generator.buffer_length = 0.1
	
	# Exhaust sound generator
	exhaust_generator = AudioStreamGenerator.new()
	exhaust_generator.sample_rate = sample_rate
	exhaust_generator.buffer_length = 0.1
	
	# Intake sound generator
	intake_generator = AudioStreamGenerator.new()
	intake_generator.sample_rate = sample_rate
	intake_generator.buffer_length = 0.1
	
	# Turbo sound generator
	turbo_generator = AudioStreamGenerator.new()
	turbo_generator.sample_rate = sample_rate
	turbo_generator.buffer_length = 0.1

func setup_audio_players():
	# Base engine player
	base_engine_player = AudioStreamPlayer.new()
	base_engine_player.name = "BaseEnginePlayer"
	base_engine_player.stream = base_engine_generator
	base_engine_player.volume_db = -5.0
	add_child(base_engine_player)
	
	# Exhaust player
	exhaust_player = AudioStreamPlayer.new()
	exhaust_player.name = "ExhaustPlayer"
	exhaust_player.stream = exhaust_generator
	exhaust_player.volume_db = -8.0
	add_child(exhaust_player)
	
	# Intake player
	intake_player = AudioStreamPlayer.new()
	intake_player.name = "IntakePlayer"
	intake_player.stream = intake_generator
	intake_player.volume_db = -12.0
	add_child(intake_player)
	
	# Turbo player
	turbo_player = AudioStreamPlayer.new()
	turbo_player.name = "TurboPlayer"
	turbo_player.stream = turbo_generator
	turbo_player.volume_db = -15.0
	add_child(turbo_player)

func start_audio_generation():
	# Start all players
	base_engine_player.play()
	exhaust_player.play()
	intake_player.play()
	turbo_player.play()
	
	# Get playback instances
	base_playback = base_engine_player.get_stream_playback()
	exhaust_playback = exhaust_player.get_stream_playback()
	intake_playback = intake_player.get_stream_playback()
	turbo_playback = turbo_player.get_stream_playback()

func _process(delta):
	if not car:
		return
	
	update_engine_state()
	generate_engine_audio(delta)

func update_engine_state():
	# Get RPM from your engine controller
	var engine_controller = get_node("../EngineSound")
	if engine_controller and engine_controller.has_method("get_current_rpm"):
		current_rpm = engine_controller.get_current_rpm()
		current_gear = engine_controller.get_current_gear()
	
	# Get throttle input
	throttle_position = 0.0
	if Input.is_action_pressed("ui_up"):
		throttle_position = 1.0
	
	var joy_throttle = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	if joy_throttle > 0.05:
		throttle_position = max(throttle_position, joy_throttle)

func generate_engine_audio(delta):
	if not base_playback:
		return
	
	# Calculate how many frames we need to fill
	var frames_available = base_playback.get_frames_available()
	if frames_available == 0:
		return
	
	# Generate audio for each component
	generate_base_engine_sound(frames_available, delta)
	generate_exhaust_sound(frames_available, delta)
	generate_intake_sound(frames_available, delta)
	generate_turbo_sound(frames_available, delta)

func generate_base_engine_sound(frames: int, delta: float):
	var frames_to_fill = min(frames, buffer_size)
	var audio_buffer = PackedFloat32Array()
	audio_buffer.resize(frames_to_fill * 2)  # Stereo
	
	# Calculate engine frequency based on RPM
	var engine_freq = (current_rpm / 60.0) * (cylinders / 2.0)  # Firing frequency
	var phase_increment = (engine_freq * 2.0 * PI) / sample_rate
	
	for i in range(frames_to_fill):
		var time = i / sample_rate
		var sample = 0.0
		
		# Base engine tone (fundamental frequency)
		sample += sin(noise_phase) * 0.4
		
		# Add harmonics for engine character
		sample += sin(noise_phase * 2.0) * 0.3  # Second harmonic
		sample += sin(noise_phase * 3.0) * 0.2  # Third harmonic
		sample += sin(noise_phase * 4.0) * 0.1  # Fourth harmonic
		
		# Add engine roughness (random noise)
		var roughness = (randf() - 0.5) * 0.15 * (current_rpm / 7000.0)
		sample += roughness
		
		# Add load-based modulation
		var load_modulation = sin(noise_phase * 0.5) * throttle_position * 0.2
		sample += load_modulation
		
		# Apply volume envelope based on RPM and throttle
		var volume = 0.3 + (current_rpm / 7000.0) * 0.4 + throttle_position * 0.3
		sample *= volume
		
		# Clamp to prevent distortion
		sample = clamp(sample, -1.0, 1.0)
		
		# Stereo output
		audio_buffer[i * 2] = sample      # Left
		audio_buffer[i * 2 + 1] = sample  # Right
		
		noise_phase += phase_increment
		if noise_phase > 2.0 * PI:
			noise_phase -= 2.0 * PI
	
	base_playback.push_buffer(audio_buffer)

func generate_exhaust_sound(frames: int, delta: float):
	var frames_to_fill = min(frames, buffer_size)
	var audio_buffer = PackedFloat32Array()
	audio_buffer.resize(frames_to_fill * 2)
	
	# Exhaust has lower frequency and more distortion
	var exhaust_freq = (current_rpm / 60.0) * (cylinders / 4.0)
	var phase_increment = (exhaust_freq * 2.0 * PI) / sample_rate
	var exhaust_phase = noise_phase * 0.7
	
	# Update exhaust pop timer
	exhaust_pop_timer += delta
	
	for i in range(frames_to_fill):
		var sample = 0.0
		
		# Base exhaust rumble
		sample += sin(exhaust_phase) * 0.6
		sample += sin(exhaust_phase * 1.5) * 0.4
		
		# Add distortion for exhaust character
		var distorted = sin(exhaust_phase) * 3.0
		distorted = clamp(distorted, -1.0, 1.0)  # Hard clipping for distortion
		sample += distorted * 0.2
		
		# Exhaust pops during deceleration
		if throttle_position < 0.1 and current_rpm > 2000 and exhaust_pop_timer > 0.5:
			if randf() < 0.001:  # Random pops
				sample += (randf() - 0.5) * 2.0
				exhaust_pop_timer = 0.0
		
		# Volume based on RPM and throttle
		var volume = 0.2 + (current_rpm / 7000.0) * 0.3 + throttle_position * 0.5
		sample *= volume
		
		sample = clamp(sample, -1.0, 1.0)
		
		audio_buffer[i * 2] = sample * 0.7      # Left (slightly quieter)
		audio_buffer[i * 2 + 1] = sample        # Right
		
		exhaust_phase += phase_increment
		if exhaust_phase > 2.0 * PI:
			exhaust_phase -= 2.0 * PI
	
	exhaust_playback.push_buffer(audio_buffer)

func generate_intake_sound(frames: int, delta: float):
	var frames_to_fill = min(frames, buffer_size)
	var audio_buffer = PackedFloat32Array()
	audio_buffer.resize(frames_to_fill * 2)
	
	# Intake sound is higher frequency, more like white noise
	for i in range(frames_to_fill):
		var sample = 0.0
		
		# High frequency hiss for air intake
		sample += (randf() - 0.5) * throttle_position * 0.8
		
		# Add some tonal component
		var intake_freq = 200.0 + (throttle_position * 800.0)
		var intake_phase = (i / sample_rate) * intake_freq * 2.0 * PI
		sample += sin(intake_phase) * throttle_position * 0.3
		
		# Volume based primarily on throttle
		var volume = throttle_position * 0.6
		sample *= volume
		
		sample = clamp(sample, -1.0, 1.0)
		
		audio_buffer[i * 2] = sample
		audio_buffer[i * 2 + 1] = sample
	
	intake_playback.push_buffer(audio_buffer)

func generate_turbo_sound(frames: int, delta: float):
	var frames_to_fill = min(frames, buffer_size)
	var audio_buffer = PackedFloat32Array()
	audio_buffer.resize(frames_to_fill * 2)
	
	# Turbo whistle - high frequency sine wave
	var turbo_active = throttle_position > 0.3 and current_rpm > 2000
	
	for i in range(frames_to_fill):
		var sample = 0.0
		
		if turbo_active:
			# Turbo whistle frequency increases with RPM and throttle
			var turbo_freq = 800.0 + (current_rpm / 7000.0) * 1200.0 + throttle_position * 400.0
			var turbo_phase = (i / sample_rate) * turbo_freq * 2.0 * PI
			
			# Main whistle
			sample += sin(turbo_phase) * 0.4
			
			# Add some harmonics
			sample += sin(turbo_phase * 2.0) * 0.2
			
			# Volume based on throttle and RPM
			var volume = (throttle_position - 0.3) * 1.43 * (current_rpm / 7000.0)  # Scale from 0.3-1.0 throttle to 0.0-1.0 volume
			sample *= volume
		
		sample = clamp(sample, -1.0, 1.0)
		
		audio_buffer[i * 2] = sample
		audio_buffer[i * 2 + 1] = sample
	
	turbo_playback.push_buffer(audio_buffer)

# Update volumes based on engine state
func update_audio_volumes():
	# Base engine volume
	var base_volume = -5.0 + (current_rpm / 7000.0) * 8.0 + throttle_position * 5.0
	base_engine_player.volume_db = clamp(base_volume, -20.0, 5.0)
	
	# Exhaust volume
	var exhaust_volume = -8.0 + (current_rpm / 7000.0) * 6.0 + throttle_position * 8.0
	exhaust_player.volume_db = clamp(exhaust_volume, -25.0, 3.0)
	
	# Intake volume (mainly throttle dependent)
	var intake_volume = -12.0 + throttle_position * 15.0
	intake_player.volume_db = clamp(intake_volume, -30.0, 0.0)
	
	# Turbo volume
	var turbo_volume = -15.0
	if throttle_position > 0.3 and current_rpm > 2000:
		turbo_volume += (throttle_position - 0.3) * 20.0 + (current_rpm / 7000.0) * 5.0
	turbo_player.volume_db = clamp(turbo_volume, -30.0, 0.0)

func _physics_process(delta):
	update_audio_volumes()

# Call this when gear shifts occur
func on_gear_shift():
	# Brief audio interruption during shifts
	var original_volumes = [
		base_engine_player.volume_db,
		exhaust_player.volume_db,
		intake_player.volume_db,
		turbo_player.volume_db
	]
	
	# Quick volume dip
	base_engine_player.volume_db -= 8.0
	exhaust_player.volume_db -= 6.0
	intake_player.volume_db -= 10.0
	turbo_player.volume_db -= 12.0
	
	# Restore volumes after shift
	await get_tree().create_timer(0.2).timeout
	base_engine_player.volume_db = original_volumes[0]
	exhaust_player.volume_db = original_volumes[1]
	intake_player.volume_db = original_volumes[2]
	turbo_player.volume_db = original_volumes[3]
