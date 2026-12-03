extends "res://tests/actors/verify_flight_breath.gd"
## Reuse the existing real flight/neck regression with the new display active.
func _run() -> void:
	root.child_entered_tree.connect(_enable_reference)
	await super._run()

func _enable_reference(node: Node) -> void:
	var extension := node.get_node_or_null("ReferenceFireDebug")
	if extension == null:
		return
	await physics_frame
	await physics_frame
	extension.set_mode(1)
	check(extension.mode==1,"flight regression must run with the new reference fire enabled")
	print("REFERENCE_FLIGHT optional plume enabled")
