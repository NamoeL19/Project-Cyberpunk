extends ColorRect

@export var health_component: HealthComponent
@export var max_alpha := 0.35
@export var fade_time := 0.3

var _last_health := -1.0
var _tween: Tween

func _ready() -> void:
	color.a = 0.0
	if not health_component:
		push_warning("DamageFlash: arraste o HealthComponent no Inspector")
		return
	health_component.health_changed.connect(_on_health_changed)

func _on_health_changed(current_health: float) -> void:
	# só pisca se a vida diminuiu (ignora cura e o valor inicial)
	if _last_health >= 0.0 and current_health < _last_health:
		flash()
	_last_health = current_health

func flash() -> void:
	if _tween:
		_tween.kill()   # se levar dano em sequência, reinicia o efeito
	color.a = max_alpha
	_tween = create_tween()
	_tween.tween_property(self, "color:a", 0.0, fade_time)
