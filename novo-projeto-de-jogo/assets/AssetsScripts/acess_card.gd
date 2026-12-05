extends Area3D

@export var key_id := ""
@export var can_interact := true:
	set(value):
		can_interact = value
		_update_prompt()

@onready var icon: Sprite3D = $"Icone_de_interação"

var _player: Node3D = null

func _ready() -> void:
	icon.visible = false

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_set_player(body)

func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_set_player(null)

func _set_player(p: Node3D) -> void:
	_player = p
	_update_prompt()

func _unhandled_input(event: InputEvent) -> void:
	if _player and can_interact and event.is_action_pressed("interact"):
		collect()

func _update_prompt() -> void:
	if not is_node_ready():
		return
	icon.visible = _player != null and can_interact

func collect() -> void:
	var key_items := _player.get_node_or_null("Components/KeyItemComponent") as KeyItemComponent
	if not key_items:
		return
	key_items.add_key(key_id)
	queue_free()
