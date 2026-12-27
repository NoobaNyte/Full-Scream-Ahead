extends Node

func _ready() -> void:
	if "visible" in self:
		self.visible = false
