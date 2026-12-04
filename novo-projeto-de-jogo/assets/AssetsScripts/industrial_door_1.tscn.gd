extends Area3D

@export var requires_key := false
@export var key_id := ""              ## ex: "chave_azul" (só vale se requires_key estiver ligado)
@export var consume_key := false      ## gasta a chave ao abrir

var is_open := false
var _player: Node3D = null

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player = body

func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_player = null

func _unhandled_input(event: InputEvent) -> void:
	if _player and not is_open and event.is_action_pressed("interact"):
		try_open()

func try_open() -> void:
	if requires_key:
		var key_items := _player.get_node_or_null("Components/KeyItemComponent") as KeyItemComponent
		if not key_items or not key_items.has_key(key_id):
			print("Porta trancada. Precisa de: ", key_id)
			return
		if consume_key:
			key_items.remove_key(key_id)

	is_open = true
	get_node("AnimationPlayer").play("door_open")
