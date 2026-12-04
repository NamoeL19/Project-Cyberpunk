extends Area3D

@export var can_interact := true:
	set(value):
		can_interact = value
		_update_prompt()   # se mudar durante o jogo, o label atualiza na hora
@export var requires_key := false
@export var key_id := ""
@export var consume_key := false

var is_open := false
var _player: Node3D = null

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player = body
		_update_prompt()

func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_set_label(false)
		_player = null

func _unhandled_input(event: InputEvent) -> void:
	if _player and can_interact and not is_open and event.is_action_pressed("interact"):
		try_open()

func _get_label() -> Label:
	if not _player:
		return null
	return _player.get_node_or_null("PlayerHud/CanvasLayer/Label") as Label

func _set_label(show: bool) -> void:
	var label := _get_label()
	if label:
		label.visible = show

func _update_prompt() -> void:
	if not _player:
		return
	_set_label(can_interact and not is_open)

func try_open() -> void:
	if requires_key:
		var key_items := _player.get_node_or_null("Components/KeyItemComponent") as KeyItemComponent
		if not key_items or not key_items.has_key(key_id):
			print("Porta trancada. Precisa de: ", key_id)
			return
		if consume_key:
			key_items.remove_key(key_id)

	is_open = true
	_update_prompt()   # esconde o label depois de abrir
	get_node("AnimationPlayer").play("door_open")
