extends Area3D

@export var key_id := "chave_azul"

func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	var key_items := body.get_node_or_null("Components/KeyItemComponent") as KeyItemComponent
	if key_items:
		key_items.add_key(key_id)
		queue_free()
