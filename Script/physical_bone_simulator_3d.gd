extends PhysicalBoneSimulator3D

var simulating = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("Ragdoll Test"):
		if simulating:
			physical_bones_stop_simulation()
			simulating = false
		else:
			physical_bones_start_simulation()
			simulating = true
