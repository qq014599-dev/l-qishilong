extends "res://game/actors/dragon/dragon_controller.gd"
## Test-only driver: desktop window focus is external to scripted input.
## The test explicitly enables focus notifications when checking that guard.
var test_focus_notifications := false

func _accept_focus_loss() -> bool:
	return test_focus_notifications
