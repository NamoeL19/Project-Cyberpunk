extends CharacterBody3D

var speed
const WALK_SPEED = 5.0
const SPRINT_SPEED = 7.5
const BACKWARD_SPEED = 3.0
const JUMP_VELOCITY = 5
const SENSITIVITY = 0.003

#VARIAVEIS PARA AGACHAR E TALS
var crounchingSpeed = 2.5
var isCrouching = false


#BOB VARIABLES
const BOB_FREQ = 2.0
const BOB_AMP = 0.08
var t_bob = 0.0

#fov variable
const BASE_FOV = 75.0
const FOV_CHANGE = 1.5

var gravity = 9.8

#CABEÇA
@onready var head = $head
@onready var camera = $head/Camera3D

#HUD IMPROVISADO TIRAR DEPOIS
@onready var health_label = $PlayerHud/CanvasLayer/HealthLabel
@onready var ammo_label = $PlayerHud/CanvasLayer/AmmoLabel

#SOM DE DANO E MORTE TIRAR DEPOIS URGEMENTE
@export var hurt_audio: FmodEventEmitter3D
@export var dead_audio: FmodEventEmitter3D

#VARIAVEIS PARA AS ESCADAS
const MAX_STEP_HEIGHT = 0.5
var _snapped_to_stairs_last_frame := false
var _last_frame_was_on_floor = -INF
@onready var stairs_below_raycast: RayCast3D = get_node_or_null("%StairsBelowRayCast3D")
@onready var stairs_ahead_raycast: RayCast3D = get_node_or_null("StairsAheadRayCast3D")

#SONS (FMOD)
@onready var footstep_emitter: FmodEventEmitter3D = get_node_or_null("FootstepEmitter")
@onready var jump_emitter: FmodEventEmitter3D = get_node_or_null("JumpEmitter")
@onready var land_emitter: FmodEventEmitter3D = get_node_or_null("LandEmitter")
const STRIDE_LENGTH = 2.5
const FOOTSTEP_MIN_SPEED = 0.5   
const LANDING_MIN_SPEED = 3.0    
var _footstep_distance := 0.0

@export var debug_surface := true  
const SURFACE_PARAM_NAME := "SurfaceType"   # igualzinho ao nome no FMOD

# índice interno de cada superfície (mesma ordem do FMOD)
const SURFACE_GROUPS := {
	"surface_concrete": 0,
	"surface_wood": 1,
	"surface_metal": 2,
	"surface_grass": 3,
}
# valor enviado ao FMOD = centro de cada trecho da timeline
const SURFACE_PARAM_VALUES := [0.1, 0.3, 0.5, 0.7]  # concreto, madeira, metal, grama
const DEFAULT_SURFACE := 0
var current_surface: int = DEFAULT_SURFACE

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	$Components/HealthComponent.died.connect(on_died)
	$Components/HealthComponent.health_changed.connect(_on_health_changed)
	$Components/WeaponController.ammo_changed.connect(_on_ammo_changed)

	if not stairs_below_raycast:
		push_warning("StairsBelowRayCast3D não encontrado: a descida suave de escadas está desativada")
	if not stairs_ahead_raycast:
		push_warning("StairsAheadRayCast3D não encontrado (precisa ser filho direto do player com esse nome exato): a subida de escadas está desativada")
	if not footstep_emitter:
		push_warning("FootstepEmitter não encontrado: som de passos desativado")
	if not jump_emitter:
		push_warning("JumpEmitter não encontrado: som de pulo desativado")
	if not land_emitter:
		push_warning("LandEmitter não encontrado: som de pouso desativado")
	
func is_surface_too_steep(normal: Vector3) -> bool:
	return normal.angle_to(Vector3.UP) > self.floor_max_angle
	
func _run_body_test_motion(from: Transform3D, motion: Vector3, result = null) -> bool:
	if not result: result = PhysicsTestMotionResult3D.new()
	var params = PhysicsTestMotionParameters3D.new()
	params.from = from
	params.motion = motion
	return PhysicsServer3D.body_test_motion(self.get_rid(), params, result)
	
#FUNÇÃO QUE VAI VERIFICAR A DECIDA DA ESCADA
func _snap_down_to_stairs_check() -> void:
	if not stairs_below_raycast:
		return

	var did_snap := false
	var floor_below: bool = stairs_below_raycast.is_colliding() and not is_surface_too_steep(stairs_below_raycast.get_collision_normal())
	var was_on_floor_last_frame = Engine.get_physics_frames() - _last_frame_was_on_floor == 1
	if not is_on_floor() and velocity.y <= 0 and (was_on_floor_last_frame or _snapped_to_stairs_last_frame) and floor_below:
		var body_test_result = PhysicsTestMotionResult3D.new()
		if _run_body_test_motion(self.global_transform, Vector3(0, -MAX_STEP_HEIGHT, 0), body_test_result):
			var translate_y = body_test_result.get_travel().y
			self.position.y += translate_y
			apply_floor_snap()
			did_snap = true
			print("DESCEU DA ONDE MEUUUUU? DAQUI Ó: ", translate_y)
	_snapped_to_stairs_last_frame = did_snap

#FUNÇÃO QUE VERIFICA A SUBIDA DE DEGRAU/ESCADA (devolve true se subiu, e aí o move_and_slide é pulado)
func _snap_up_stairs_check(delta: float) -> bool:
	if not stairs_ahead_raycast:
		return false
	if not is_on_floor() and not _snapped_to_stairs_last_frame:
		return false
	#não sobe degrau se estiver subindo num pulo, e nem precisa checar se estiver parado
	if velocity.y > 0 or (velocity * Vector3(1, 0, 1)).length() == 0:
		return false

	var expected_move_motion = velocity * Vector3(1, 0, 1) * delta
	#posição esperada pro próximo frame, com folga em cima (2x a altura do degrau)
	var step_pos_with_clearance = global_transform.translated(expected_move_motion + Vector3(0, MAX_STEP_HEIGHT * 2.0, 0))

	#testa "caindo" dessa posição até o chão: se bater num degrau de até MAX_STEP_HEIGHT, pode subir
	var down_check_result = PhysicsTestMotionResult3D.new()
	if _run_body_test_motion(step_pos_with_clearance, Vector3(0, -MAX_STEP_HEIGHT * 2.0, 0), down_check_result):
		var collider = down_check_result.get_collider()
		if not (collider is StaticBody3D or collider is CSGShape3D):
			return false

		var step_height = ((step_pos_with_clearance.origin + down_check_result.get_travel()) - global_position).y
		#0.01: evita tremedeira de física em degraus minúsculos
		if step_height > MAX_STEP_HEIGHT or step_height <= 0.01 or (down_check_result.get_collision_point() - global_position).y > MAX_STEP_HEIGHT:
			return false

		#confere se em cima do degrau tem chão que não seja íngreme demais
		stairs_ahead_raycast.global_position = down_check_result.get_collision_point() + Vector3(0, MAX_STEP_HEIGHT, 0) + expected_move_motion.normalized() * 0.1
		stairs_ahead_raycast.force_raycast_update()
		if stairs_ahead_raycast.is_colliding() and not is_surface_too_steep(stairs_ahead_raycast.get_collision_normal()):
			global_position = step_pos_with_clearance.origin + down_check_result.get_travel()
			apply_floor_snap()
			_snapped_to_stairs_last_frame = true
			print("SUBIU O DEGRAU! altura: ", step_height)
			return true
	return false

#SUPERFÍCIE: sobe pelos pais do nó procurando um dos grupos de SURFACE_GROUPS
func _surface_from_node(node: Node) -> int:
	var current: Node = node
	var depth := 0
	while current and depth < 4:
		for group_name in SURFACE_GROUPS:
			if current.is_in_group(group_name):
				return SURFACE_GROUPS[group_name]
		current = current.get_parent()
		depth += 1
	return DEFAULT_SURFACE

#SUPERFÍCIE: lê as colisões do próprio player no último move_and_slide.
#Só conta colisão com CHÃO (parede e teto são ignorados) e guarda a última superfície conhecida,
#porque o chão pode não aparecer na lista em todo frame.
func _update_surface_from_collisions() -> void:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if is_surface_too_steep(collision.get_normal()):
			continue

		var collider = collision.get_collider()
		if not (collider is Node):
			continue

		var new_surface := _surface_from_node(collider)
		if debug_surface and new_surface != current_surface:
			print("[Superfície] ", current_surface, " -> ", new_surface, " | chão: ", collider.name)
		current_surface = new_surface
		return

#PASSO: avisa o FMOD qual é a superfície e toca
func _play_footstep() -> void:
	if not footstep_emitter:
		return
	footstep_emitter.set_parameter(SURFACE_PARAM_NAME, SURFACE_PARAM_VALUES[current_surface])
	footstep_emitter.play()

var _last_step_index := 0

#PASSOS: toca no ponto mais baixo do head bob (seno no mínimo), sincronizado com a câmera
func _footstep_check() -> void:
	if not footstep_emitter:
		return

	var phase: float = t_bob * BOB_FREQ
	#o índice aumenta em 1 toda vez que o seno passa pelo mínimo (3π/2 + 2πk)
	var step_index: int = int(floor((phase + PI / 2.0) / TAU))

	if step_index != _last_step_index:
		_last_step_index = step_index
		var horizontal_speed := Vector2(velocity.x, velocity.z).length()
		if is_on_floor() and horizontal_speed >= FOOTSTEP_MIN_SPEED:
			_play_footstep()

#POUSO: estava no ar, agora está no chão, e caiu com velocidade suficiente
func _landing_check(was_on_floor: bool, fall_speed: float) -> void:
	if not land_emitter:
		return

	if is_on_floor() and not was_on_floor and fall_speed < -LANDING_MIN_SPEED:
		land_emitter.play_one_shot()

#HUD IMPROVISADO TIRAR DEPOIS
func _on_health_changed(current_health: float) -> void:
	health_label.text = "Vida: %d" % current_health

#HUD IMPROVISADO TIRAR DEPOIS
func _on_ammo_changed(current_ammo: int, max_ammo: int, weapon_name: String) -> void:
	ammo_label.text = "Munição: %d/%d" % [current_ammo, max_ammo]

func _unhandled_input(event):
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * SENSITIVITY)
		camera.rotate_x(-event.relative.y * SENSITIVITY)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-40), deg_to_rad(60))
		
	if event.is_action_pressed("attack"):
		$Components/WeaponController.fire()
		
	if event.is_action_pressed("reload_weapon"):
		$Components/WeaponController.reload()
		
func _physics_process(delta: float) -> void:
	#estado do chão no começo do frame (resultado do move_and_slide do frame anterior)
	var was_on_floor := is_on_floor()

	#SUBIR E DESCER ESCADA
	if is_on_floor(): _last_frame_was_on_floor = Engine.get_physics_frames()
	
	#gravidade
	if not is_on_floor():
		velocity.y -= gravity * delta

	#AQUI É O PULO
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		if jump_emitter:
			jump_emitter.play_one_shot()
	
	#AQUI É A MOVIMENTAÇÃO BASICA DE ANDAR (movido pra cima, pois a velocidade agora depende da direção)
	var input_dir := Input.get_vector("left", "right", "up", "down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	#CORRERRRRR (e impedir correr/andar rápido de costas)
	if isCrouching:
		speed = crounchingSpeed
	elif input_dir.y > 0:
		#andando de costas (input_dir.y positivo = segurando "down")
		speed = BACKWARD_SPEED
	elif Input.is_action_pressed("sprint"):
		speed = SPRINT_SPEED
	else:
		speed = WALK_SPEED
		
	#AQUI AGACHAAA
	if Input.is_action_just_pressed("crouch"):
		if isCrouching == false:
			movementStateChange("crouch")
			speed = crounchingSpeed
			print("estou furtivo igual o batman")
			
		elif isCrouching == true:
			movementStateChange("uncrouch")
			speed = WALK_SPEED
		
	if is_on_floor():
		if direction:
			velocity.x = direction.x * speed
			velocity.z = direction.z * speed
		else:
			velocity.x = lerp(velocity.x, direction.x * speed, delta * 7.5)
			velocity.z = lerp(velocity.z, direction.z * speed, delta * 7.5)
	else:
		velocity.x = lerp(velocity.x, direction.x * speed, delta * 2.5)
		velocity.z = lerp(velocity.z, direction.z * speed, delta * 2.5)
		
	#head bob
	t_bob += delta * velocity.length() * float(is_on_floor())
	var target_bob = _headbob(t_bob) if direction.length() > 0.1 and is_on_floor() else Vector3.ZERO
	camera.transform.origin = camera.transform.origin.lerp(target_bob, delta * 6.0)
	
	#FOV
	var velocity_clamped = clamp(velocity.length(), 0.5, SPRINT_SPEED * 2)
	var target_fov = BASE_FOV + FOV_CHANGE * velocity_clamped
	camera.fov = lerp(camera.fov, target_fov, delta * 8.0)
	
	#guarda a velocidade de queda ANTES do move_and_slide (que zera velocity.y ao pousar)
	var fall_speed := velocity.y
	
	#SUBIR ESCADA: se subiu um degrau, pula o move_and_slide desse frame (o snap já moveu o player)
	if not _snap_up_stairs_check(delta):
		move_and_slide()
		_update_surface_from_collisions()
		_snap_down_to_stairs_check()

	_landing_check(was_on_floor, fall_speed)
	_footstep_check()

func _headbob(time) -> Vector3:
	var pos = Vector3.ZERO
	pos.y = sin(time * BOB_FREQ) * BOB_AMP
	pos.x = cos(time * BOB_FREQ / 2) * BOB_AMP
	return pos
	
func movementStateChange(changeType):
	match changeType:
		"crouch":
			$AnimationPlayer.play("StadingToCrounch")
			isCrouching = true
			changeCollisionShapeTo("crouching")
		"uncrouch":
			$AnimationPlayer.play_backwards("StadingToCrounch")
			isCrouching = false
			changeCollisionShapeTo("standing")
			
#Change collision shapes for standing, crouch, crawl
func changeCollisionShapeTo(shape):
	match shape:
		"crouching":
			#Disabled == false is enabled!
			$CrounchCollisionShape.disabled = false
			$StandingCollisionShape.disabled = true
		"standing":
			#Disabled == false is enabled!
			$StandingCollisionShape.disabled = false
			$CrounchCollisionShape.disabled = true
			
func on_died() -> void:
	get_tree().call_deferred("reload_current_scene")
