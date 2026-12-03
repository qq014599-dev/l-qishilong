extends "res://tests/fire/verify_reference_fire_flight.gd"
## The ground wheel must yield to the flight camera when airborne.
func _enable_reference(node: Node) -> void:
	await super._enable_reference(node)
	var low := node.get_node_or_null("LowBreathDebug")
	var dragon := node.get_node_or_null("Dragon")
	if low==null or dragon==null:
		return
	while is_instance_valid(dragon) and not dragon.lava_held:
		await physics_frame
	if not is_instance_valid(dragon):
		return
	var air := node.get_node("FlightCombatDebug")
	var before: float = air.settings[&"camera_back"]
	for i in 8:
		var scroll := InputEventMouseButton.new()
		scroll.button_index = MOUSE_BUTTON_WHEEL_DOWN
		scroll.pressed = true
		Input.parse_input_event(scroll)
	# Deliver queued input before checking which camera consumed it.
	Input.flush_buffered_events()
	await physics_frame
	check(low.amount==0.0 and low.get_zoom_fraction()==0.0 and air.settings[&"camera_back"]>before,
		"airborne wheel must control the flight camera without moving the ground wheel")
