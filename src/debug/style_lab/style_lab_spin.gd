class_name StyleLabSpin
extends Node
## Spins a model part (a pump flywheel, a mill wheel) about a local axis. A
## style-lab stand-in for the machine views' "working" animation (ART §5).

## Node to rotate.
var target: Node3D
## Local rotation axis.
var axis: Vector3 = Vector3.UP
## Radians per second.
var speed: float = 1.0


func _process(delta: float) -> void:
	if target != null:
		target.rotate_object_local(axis.normalized(), speed * delta)
