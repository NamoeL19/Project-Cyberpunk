extends CharacterBody3D

var speed
const WALK_SPEED = 5.0
const SPRINT_SPEED = 7.5
const BACKWARD_SPEED = 3.0
const JUMP_VELOCITY = 4.5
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

#VARIAVEIS PARA AS ESCADAS
const MAX_STEP_HEIGHT = 0.5
var _snapped_to_stairs_last_frame := false
var _last_frame_was_on_floor = -INF

#TESTAR O FMOD SÓ
@onready var footsteps = $FmodEventEmitter2D

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		print("Tentando reproduzir Footsteps")
		footsteps.play_one_shot()

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	$Components/HealthComponent.died.connect(on_died)
	$Components/HealthComponent.health_changed.connect(_on_health_changed)
	$Components/WeaponController.ammo_changed.connect(_on_ammo_changed)
	
func is_surface_too_steep(normal: Vector3) -> bool:
	return normal.angle_to(Vector3.UP) > self.floor_max_angle
	
func _run_body_test_motion(from: Transform3D, motion: Vector3, result = null) -> bool:
	if not result: result = PhysicsTestMotionResult3D.new()
	var params = PhysicsTestMotionParameters3D.new()
	params.from = from
	params.motion = motion
	return PhysicsServer3D.body_test_motion(self.get_rid(), params, result)
	
#FUNÇÃO QUE VAI VERIFICAR A DECIDA DA ESCADA (eu acho que foi isso que o video falou pelo menos)
func _snap_down_to_stairs_check() -> void:
	var did_snap := false
	var floor_below : bool = $StairsBelowRayCast3D.is_colliding() and not is_surface_too_steep($StairsBelowRayCast3D.get_collision_normal())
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

func _snap_up_stairs_check(delta) -> bool:
	if not is_on_floor() and not _snapped_to_stairs_last_frame:
		return false
	var expected_move_motion = self.velocity * Vector3(1, 0, 1) * delta
	var step_pos_with_clearence = self.global_transform.translated(expected_move_motion + Vector3(0, MAX_STEP_HEIGHT * 2.0, 0))
	# UM MONTE DE COMENTARIOS QUE TEM NO VIDEO MAS NÃO IREI FAZER POR PREGUIÇA
	# ELE EXPLICOU MAS TO SEM SACO PRA ESCREVER HEHE
	# Quer ver? vê o video "Smooth Up & Down Stair Handling | Godot 4 FPS Controller Tutorial"
	var down_check_result = PhysicsTestMotionResult3D.new()
	if (_run_body_test_motion(step_pos_with_clearence, Vector3(0, -MAX_STEP_HEIGHT * 2.0, 0), down_check_result) and (down_check_result.get_collider().is_class("StaticBody3D") or down_check_result.get_collider().is_class("CSGShape3D"))):
		var step_height = ((step_pos_with_clearence.origin + down_check_result.get_travel()) - self.global_position).y
		# MAIS UM MONTE DE COMENTARIOS
		if step_height > MAX_STEP_HEIGHT or step_height <= 0.01 or (down_check_result.get_collision_point() - self.global_position).y > MAX_STEP_HEIGHT:
			return false
		$StairsAheadRayCast3D.global_position = down_check_result.get_collision_point() + Vector3(0, MAX_STEP_HEIGHT, 0) + expected_move_motion.normalized() * 0.1
		$StairsAheadRayCast3D.force_raycast_update()
		if $StairsAheadRayCast3D.is_colliding() and not is_surface_too_steep($StairsAheadRayCast3D.get_collision_normal()):
			self.global_position = step_pos_with_clearence.origin + down_check_result.get_travel()
			apply_floor_snap()
			_snapped_to_stairs_last_frame = true
			return true
	return false
	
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
	#SUBIR E DESCER ESCADA
	if is_on_floor(): _last_frame_was_on_floor = Engine.get_physics_frames()
	
	
	
	#gravidade
	if not is_on_floor():
		velocity.y -= gravity * delta

	#AQUI É O PULO
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
	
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
	
	if not _snap_up_stairs_check(delta):
		#TEM UM MONTE DE COMENTARIOS AQUI TAMBEM MAS PREGUIÇA DE ESCREVER
		#MAS É ISSO AI
		move_and_slide()
		_snap_down_to_stairs_check()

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
