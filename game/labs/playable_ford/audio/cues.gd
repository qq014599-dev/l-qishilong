extends Node3D
const Fire = preload("res://game/labs/playable_ford/audio/dragon_breath.ogg")
const Rally = preload("res://game/labs/playable_ford/audio/field_rally.ogg")
const Contact = preload("res://game/labs/playable_ford/audio/line_ready.ogg")
const Win = preload("res://game/labs/playable_ford/audio/ford_clear.ogg")
const Loss = preload("res://game/labs/playable_ford/audio/ford_lost.ogg")
var audible := DisplayServer.get_name() != "headless"
var fire := AudioStreamPlayer3D.new()
var signal_horn := AudioStreamPlayer.new()
var result := AudioStreamPlayer.new()

func _ready() -> void:
	add_child(fire)
	add_child(signal_horn)
	add_child(result)
	fire.stream = Fire
	fire.unit_size = 18.0
	fire.max_distance = 75.0
	fire.volume_db = -4.0
	signal_horn.volume_db = -15.0
	result.volume_db = -16.0

func ignite(where: Vector3) -> void:
	if not audible:
		return
	fire.global_position = where
	fire.play()

func signal_contact() -> void:
	if not audible:
		return
	signal_horn.stream = Contact
	signal_horn.play()

func rally() -> void:
	if not audible:
		return
	signal_horn.stream = Rally
	signal_horn.play()

func ceremony(won: bool) -> void:
	if not audible:
		return
	result.stream = Win if won else Loss
	result.play()

func _exit_tree() -> void:
	stop_all()

func stop_all() -> void:
	fire.stop()
	signal_horn.stop()
	result.stop()
