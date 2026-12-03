class_name Weapon extends Resource

enum WeaponType { RANGED, MELEE }

@export_group("Atributos")

@export var weapon_name: String = "Pistol"
@export var weapon_type: WeaponType = WeaponType.RANGED
@export var damage: float = 25.0
@export var max_ammo: int = 12
@export var fire_rate: float = 0.2
@export var reload_time: float = 1.5
@export var weapon_range: float = 100.0
@export var weapon_model: PackedScene
@export var weapon_position: Vector3 = Vector3(0.2, -0.2, -0.3)

@export_group("Áudio (FMOD)")

## Nome EXATO do parâmetro no evento da arma no FMOD (ex: "PistolType")
@export var sound_param_name: String = "PistolType"

## nome do som -> valor do parâmetro no FMOD (o CENTRO de cada trecho).
## Som novo (ex: "pickup"): adicione uma entrada aqui e um trecho no evento do FMOD.
@export var sound_values: Dictionary = {
	"fire": 0.1,
	"dry_fire": 0.3,
	"reload": 0.5,
}
