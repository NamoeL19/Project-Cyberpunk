extends Control

@onready var resume_button: Button = $Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # precisa funcionar com o jogo pausado
	visible = false
	resume_button.pressed.connect(resume)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):   # ESC
		return
	if visible:
		resume()
	elif not get_tree().paused:   # não abre o pause se o tutorial já pausou o jogo
		pause()
	get_viewport().set_input_as_handled()

func pause() -> void:
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func resume() -> void:
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
