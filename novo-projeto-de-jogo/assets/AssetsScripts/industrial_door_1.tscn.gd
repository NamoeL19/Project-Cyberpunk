extends Area3D

@export var can_interact := true:
	set(value):
		can_interact = value
		_update_prompt()
@export var requires_key := false
@export var key_id := ""
@export var consume_key := false

@onready var icon: Sprite3D = $"Icone_de_interação"
@onready var handle_front: Marker3D = $"Metal Door_003/Frente"
@onready var handle_back: Marker3D = $"Metal Door_003/Atrás"
@onready var anim_player: AnimationPlayer = $AnimationPlayer

var is_open := false
var _open_anim := ""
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
		toggle_door()

func _process(_delta: float) -> void:
	var overlapping := get_overlapping_bodies()

	if _player == null:
		for b in overlapping:
			if b.is_in_group("player"):
				_set_player(b)
				break
	elif not overlapping.has(_player):
		_set_player(null)

	if _player and icon.visible:
		_place_icon()

# ---------- ÍCONE ----------

func _place_icon() -> void:
	var side := to_local(_player.global_position).z
	var handle := handle_front if side > 0.0 else handle_back
	icon.global_position = handle.global_position

func _update_prompt() -> void:
	var show := _player != null and can_interact
	icon.visible = show
	if show:
		_place_icon()

# ---------- PORTA ----------

func toggle_door() -> void:
	if anim_player.is_playing():
		return
	if is_open:
		close_door()
	else:
		open_door()

func open_door() -> void:
	if requires_key:
		var key_items := _player.get_node_or_null("Components/KeyItemComponent") as KeyItemComponent
		if not key_items or not key_items.has_key(key_id):
			print("Porta trancada. Precisa de: ", key_id)
			return
		if consume_key:
			key_items.remove_key(key_id)
		requires_key = false

	var side := to_local(_player.global_position).z
	_open_anim = "door_open" if side > 0.0 else "door_open_2"
	is_open = true
	anim_player.play(_open_anim)

func close_door() -> void:
	is_open = false
	anim_player.play_backwards(_open_anim)
