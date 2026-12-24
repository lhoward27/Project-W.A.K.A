extends Area3D


#Deprecated
#@onready var flashlight: Node3D = $Flashlight
#
#func _on_body_entered(body: Node3D) -> void:
#	var item_node = body.get_node("PlayerModel/Armature/Skeleton3D/RightHandAttachment/Items")
#	var items = item_node.get_children()
#	for item in items:
#		if item.name == "Flashlight": return
#	if item_node.get_child_count() < 3:
#		var flashlight_node = flashlight.duplicate()
#		item_node.add_child(flashlight_node)
#		self.queue_free()
