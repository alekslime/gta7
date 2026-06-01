extends CanvasLayer

var car: VehicleBody3D
var engine_sound

func _ready() -> void:
	await get_tree().process_frame
	car = get_tree().get_first_node_in_group("vehicle")
	if car:
		for child in car.get_children():
			if child is AudioStreamPlayer:
				engine_sound = child
				break

func _process(_delta: float) -> void:
	if not car:
		return

	var speed: float = car.linear_velocity.length() * 3.6
	$Root/Panel/Rows/TopRow/SpeedBlock/Speed.text = str(int(speed))

	if engine_sound:
		var gear: int = engine_sound.current_gear
		if gear == -1:
			$Root/Panel/Rows/TopRow/GearBlock/Gear.text = "R"
		else:
			$Root/Panel/Rows/TopRow/GearBlock/Gear.text = str(gear)
		$Root/Panel/Rows/TopRow/RPMBar.value = clamp(engine_sound.current_rpm / engine_sound.max_rpm, 0.0, 1.0) * 100.0

	$Root/Panel/Rows/TopRow/Indicators/TCS.modulate = Color.YELLOW if car.tcs_active else Color(1,1,1,0.3)
	$Root/Panel/Rows/TopRow/Indicators/ABS.modulate = Color.YELLOW if car.abs_active else Color(1,1,1,0.3)
	$Root/Panel/Rows/TopRow/Indicators/ESP.modulate = Color.YELLOW if car.esp_active else Color(1,1,1,0.3)
