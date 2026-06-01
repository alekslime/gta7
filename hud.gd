extends CanvasLayer

var car: VehicleBody3D

func _ready() -> void:
	await get_tree().process_frame
	car = get_tree().get_first_node_in_group("vehicle")

func _process(_delta: float) -> void:
	if not car:
		return

	var speed: float = car.linear_velocity.length() * 3.6
	$Root/Panel/Rows/TopRow/SpeedBlock/Speed.text = str(int(speed))

	var gear: int = car.get_current_gear()
	if gear == -1:
		$Root/Panel/Rows/TopRow/GearBlock/Gear.text = "R"
	else:
		$Root/Panel/Rows/TopRow/GearBlock/Gear.text = str(gear)

	var rpm: float = 0.0
	var n: int = 0
	for child in car.get_children():
		if child is VehicleWheel3D and not child.use_as_steering:
			rpm += abs(child.get_rpm())
			n += 1
	if n > 0:
		rpm /= n
	$Root/Panel/Rows/TopRow/RPMBar.value = clamp(rpm / 8000.0, 0.0, 1.0) * 100.0

	$Root/Panel/Rows/TopRow/Indicators/TCS.modulate = Color.YELLOW if car.tcs_active else Color(1,1,1,0.3)
	$Root/Panel/Rows/TopRow/Indicators/ABS.modulate = Color.YELLOW if car.abs_active else Color(1,1,1,0.3)
	$Root/Panel/Rows/TopRow/Indicators/ESP.modulate = Color.YELLOW if car.esp_active else Color(1,1,1,0.3)
