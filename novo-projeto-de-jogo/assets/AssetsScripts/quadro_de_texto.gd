extends Area3D

signal note_opened
signal note_closed

@export var note_image: Texture2D   ## opcional: se preenchido, troca a imagem do TextureRect
@export var can_interact := true:
	set(value):
		can_interact = value
		_update_prompt()

@onready var icon: Sprite3D = $"Icone_de_interação"
@onready var layer: CanvasLayer = $Popup
@onready var image: TextureRect = $Popup/Popup/TextureRect
@onready var close_button: Button = $Popup/Popup/Button

var is_open := false
var _player: Node3D = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # recebe ESC com o jogo pausado
	icon.visible = false
	layer.visible = false
	if note_image:
		image.texture = note_image
	close_button.pressed.connect(close_note)

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player = body
		_update_prompt()

func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_player = null
		_update_prompt()

func _update_prompt() -> void:
	if not is_node_ready():
		return
	icon.visible = _player != null and can_interact and not is_open

func _unhandled_input(event: InputEvent) -> void:
	if is_open:
		if event.is_action_pressed("ui_cancel"):
			close_note()
			get_viewport().set_input_as_handled()
		return
	if _player and can_interact and event.is_action_pressed("interact"):
		open_note()

func open_note() -> void:
	is_open = true
	layer.visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_update_prompt()
	note_opened.emit()

func close_note() -> void:
	is_open = false
	layer.visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_update_prompt()
	note_closed.emit()
