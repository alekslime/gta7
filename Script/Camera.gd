extends Camera3D

# Export variables for the editor
@export var follow_this_path: NodePath
@export var target_distance = 4.0  
@export var target_height = 3.5    # MUCH HIGHER - like professional racing games!
@export var follow_speed = 8.0     
@export var look_speed = 6.0       

# Internal variables
var follow_this = null
var last_lookat: Vector3

func _ready():
	if follow_this_path:
		follow_this = get_node(follow_this_path)
		if follow_this:
			last_lookat = follow_this.global_position
		else:
			print("Error: Could not find node at path: ", follow_this_path)
	else:
		print("Warning: follow_this_path not set!")

func _physics_process(delta):
	if not follow_this:
		return
	
	# Get car's velocity for better camera positioning
	var car_velocity = Vector3.ZERO
	if follow_this.has_method("get_linear_velocity"):
		car_velocity = follow_this.linear_velocity
	
	var speed = car_velocity.length()
	
	# Calculate camera position
	var delta_v = global_position - follow_this.global_position
	var target_pos = global_position
	
	# Ignore y for horizontal distance calculation
	delta_v.y = 0.0
	
	# Dynamic distance based on speed
	var dynamic_distance = target_distance + (speed * 0.1)
	dynamic_distance = clamp(dynamic_distance, target_distance * 0.7, target_distance * 1.5)
	
	if delta_v.length() > dynamic_distance:
		delta_v = delta_v.normalized() * dynamic_distance
		delta_v.y = target_height
		target_pos = follow_this.global_position + delta_v
	else:
		target_pos.y = follow_this.global_position.y + target_height
	
	# Smooth camera movement
	global_position = global_position.lerp(target_pos, delta * follow_speed)
	
	# Look ahead MORE and DOWN to show more track (key for racing games!)
	var look_target = follow_this.global_position
	if speed > 2.0:
		# Look much further ahead in the direction of movement
		look_target += car_velocity.normalized() * 8.0  # Increased from 2.0 to 8.0
	
	# Add slight downward angle to see more track
	look_target.y -= 0.5  # This angles the camera down slightly
	
	last_lookat = last_lookat.lerp(look_target, delta * look_speed)
	look_at(last_lookat, Vector3.UP)
