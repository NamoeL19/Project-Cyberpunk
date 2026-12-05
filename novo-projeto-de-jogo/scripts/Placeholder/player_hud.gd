extends Node

@onready var tutorial: Sprite2D = $TutorialControle
@onready var hud: CanvasLayer = $CanvasLayer
@onready var close_button: Button = $TutorialControle/Button

func _ready() -> void:
	close_button.pressed.connect(close_tutorial)
	process_mode = Node.PROCESS_MODE_ALWAYS
	open_tutorial.call_deferred()

func open_tutorial() -> void:
	tutorial.visible = true
	hud.visible = false
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func close_tutorial() -> void:
	tutorial.visible = false
	hud.visible = true
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
