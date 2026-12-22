@tool
extends OmniLight3D

func _func_godot_apply_properties(props: Dictionary) -> void:
	if props.has("energy"):
		self.light_energy = props["energy"]
