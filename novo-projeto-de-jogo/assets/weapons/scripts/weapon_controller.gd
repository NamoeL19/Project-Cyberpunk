class_name WeaponController extends Node

signal ammo_changed(current_ammo: int, max_ammo: int, weapon_name: String)
signal reload_started(reload_time: float)
signal fired
signal dry_fired

@export var current_weapon: Weapon
@export var weapon_model_parent: Node3D
@export var muzzle_raycast: RayCast3D
@export var shooter: Node3D
@export var infinite_ammo: bool = false

@export_group("Áudio")
@export var debug_sound := true  ## imprime um diagnóstico ao iniciar e cada som tocado (desligue depois)
## Alternativa de teste: um FmodEventEmitter3D em outro lugar (ex: na cena do player).
## Se estiver preenchido, é usado NO LUGAR do que está dentro do modelo da arma.
@export var sound_emitter_override: Node

#ÁUDIO: um único FmodEventEmitter3D DENTRO da cena do modelo da arma (weapon_model), com este nome.
const SOUND_EMITTER_NAME := "WeaponSoundEmitter"

var current_weapon_model: Node3D
var current_ammo: int
var can_fire: bool = true
var is_reloading: bool = false

var _sound_emitter: Node
var _warned: Dictionary = {}

#avisa só uma vez por motivo (no Depurador, e no console se debug_sound estiver ligado)
func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	if debug_sound:
		print("[Som da arma] PROBLEMA: ", message)
	push_warning("WeaponController: " + message)

func _has_audio_props() -> bool:
	return current_weapon != null and ("sound_values" in current_weapon) and ("sound_param_name" in current_weapon)

func _ready() -> void:
	if current_weapon:
		spawn_weapon_model()
		current_ammo = current_weapon.max_ammo
		_emit_ammo_changed()

	if muzzle_raycast and shooter:
		muzzle_raycast.add_exception(shooter)
		

	_debug_report()

#diagnóstico impresso uma vez, quando o jogo começa
func _debug_report() -> void:
	if not debug_sound:
		return
	print("[Som da arma] ---------- diagnóstico ----------")
	print("  arma: ", current_weapon.weapon_name if current_weapon else "NENHUMA")
	print("  weapon_model definido na arma: ", current_weapon != null and current_weapon.weapon_model != null)
	print("  weapon_model_parent definido: ", weapon_model_parent != null)
	print("  modelo instanciado: ", current_weapon_model != null)
	print("  override definido: ", sound_emitter_override != null)
	print("  emitter encontrado: ", _sound_emitter, " | classe: ", _sound_emitter.get_class() if _sound_emitter else "-")
	if current_weapon:
		if _has_audio_props():
			print("  parâmetro: ", current_weapon.sound_param_name, " | sound_values: ", current_weapon.sound_values)
		else:
			print("  O weapon.gd NÃO tem sound_values / sound_param_name (falta o bloco 'Áudio (FMOD)')")
	print("[Som da arma] ---------------------------------")

func spawn_weapon_model():
	_sound_emitter = sound_emitter_override

	if not current_weapon or not current_weapon.weapon_model:
		return

	if current_weapon_model:
		current_weapon_model.queue_free()

	if not weapon_model_parent:
		print("WeaponController: weapon_model_parent não definido, pulando spawn do modelo visual")
		return

	current_weapon_model = current_weapon.weapon_model.instantiate()
	weapon_model_parent.add_child(current_weapon_model)
	current_weapon_model.position = current_weapon.weapon_position

	if not _sound_emitter:
		_sound_emitter = current_weapon_model.find_child(SOUND_EMITTER_NAME, true, false)

#Toca um som da arma pelo nome ("fire", "dry_fire", "reload", ...). Nomes e valores vêm do Resource da arma.
func play_weapon_sound(sound_name: String) -> void:
	if not current_weapon:
		return
	if not _has_audio_props():
		_warn_once("props", "o weapon.gd não tem sound_values / sound_param_name (falta o bloco 'Áudio (FMOD)').")
		return
	if not is_instance_valid(_sound_emitter):
		_warn_once("emitter", "nenhum emitter de som encontrado (nem '%s' dentro do modelo da arma, nem no override)." % SOUND_EMITTER_NAME)
		return
	if not current_weapon.sound_values.has(sound_name):
		_warn_once("key_" + sound_name, "o Resource da arma não tem o som '%s' em Sound Values." % sound_name)
		return
	if not (_sound_emitter.has_method("set_parameter") and _sound_emitter.has_method("play")):
		_warn_once("methods", "o emitter encontrado não tem set_parameter/play. Ele é mesmo um FmodEventEmitter3D?")
		return

	var value = current_weapon.sound_values[sound_name]
	if debug_sound:
		print("[Som da arma] tocando '", sound_name, "' -> ", current_weapon.sound_param_name, " = ", value)

	_sound_emitter.play()
	_sound_emitter.set_parameter(current_weapon.sound_param_name, value)

func fire() -> void:
	if not can_fire or not current_weapon or is_reloading:
		return

	if current_ammo <= 0 and not infinite_ammo:
		print("Sem munição! Aperte R pra recarregar")
		play_weapon_sound("dry_fire")
		dry_fired.emit()
		return

	var tree = get_tree()
	if tree == null:
		return

	can_fire = false
	if not infinite_ammo:
		current_ammo -= 1
		_emit_ammo_changed()
	print("Atirou! Munição restante: ", str(current_ammo) if not infinite_ammo else "∞")

	play_weapon_sound("fire")
	fired.emit()

	_check_hit()

	tree = get_tree()
	if tree == null:
		return

	await tree.create_timer(current_weapon.fire_rate).timeout

	if not is_instance_valid(self) or not is_inside_tree():
		return

	can_fire = true

func reload() -> void:
	if not current_weapon or is_reloading or infinite_ammo:
		return

	if current_ammo >= current_weapon.max_ammo:
		print("Munição já está cheia")
		return

	if not is_inside_tree():
		return

	is_reloading = true
	can_fire = false
	print("Recarregando...")

	play_weapon_sound("reload")
	reload_started.emit(current_weapon.reload_time)

	await get_tree().create_timer(current_weapon.reload_time).timeout

	if not is_instance_valid(self) or not is_inside_tree():
		return

	current_ammo = current_weapon.max_ammo
	is_reloading = false
	can_fire = true
	_emit_ammo_changed()
	print("Recarregou! Munição: ", current_ammo, " / ", current_weapon.max_ammo)

func _emit_ammo_changed() -> void:
	if current_weapon:
		ammo_changed.emit(current_ammo, current_weapon.max_ammo, current_weapon.weapon_name)

func _check_hit() -> void:
	if not muzzle_raycast:
		return

	muzzle_raycast.force_raycast_update()

	if not muzzle_raycast.is_colliding():
		print("Tiro não acertou nada")
		return

	var collider = muzzle_raycast.get_collider()
	print("Acertou: ", collider.name)

	if collider is HurtBoxComponent:
		collider.take_hit(current_weapon.damage)
