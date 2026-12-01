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
@onready var stairs_below_raycast: RayCast3D = get_node_or_null("%StairsBelowRayCast3D")

#SONS- TESTE
@onready var jump_emitter: FmodEventEmitter3D = get_node_or_null("JumpEmitter")
@onready var land_emitter: FmodEventEmitter3D = get_node_or_null("LandEmitter")
const STRIDE_LENGTH = 2.5        
const FOOTSTEP_MIN_SPEED = 0.5  
const LANDING_MIN_SPEED = 3.0   
var _footstep_distance := 0.0
var _position_warned := false    


@export var footstep_event_path := "event:/Player/Footstep"  
@export var debug_footsteps := false  
const SURFACE_PARAM_NAME := "Surface"  


const SURFACE_GROUPS := {
	"surface_concrete": 0,
	"surface_grass": 1,
	"surface_wood": 2,
	"surface_metal": 3,
}
const DEFAULT_SURFACE := 0

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	$Components/HealthComponent.died.connect(on_died)
	$Components/HealthComponent.health_changed.connect(_on_health_changed)
	$Components/WeaponController.ammo_changed.connect(_on_ammo_changed)

	if not stairs_below_raycast:
		push_warning("StairsBelowRayCast3D não encontrado: a descida suave de escadas está desativada")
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
	_snapped_to_stairs_last_frame = did_snap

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

func _get_surface_value() -> int:
	var result := PhysicsTestMotionResult3D.new()
	if not _run_body_test_motion(global_transform, Vector3(0, -0.3, 0), result):
		return DEFAULT_SURFACE

	var collider = result.get_collider()
	if not (collider is Node):
		return DEFAULT_SURFACE

	var surface := _surface_from_node(collider)
	if debug_footsteps:
		print("[Passo] chão: ", collider.name, " | grupos: ", collider.get_groups(), " -> superfície ", surface)
	return surface

func _set_event_position(event: FmodEvent) -> void:
	if event.has_method("set_3d_attributes"):
		event.set_3d_attributes(global_transform)
	elif event.has_method("set_transform_3d"):
		event.set_transform_3d(global_transform)
	elif event.has_method("set_node_attributes"):
		event.set_node_attributes(self)
	elif not _position_warned:
		_position_warned = true
		var candidates: Array = []
		for method_info in event.get_method_list():
			var method_name: String = method_info["name"]
			if "3d" in method_name or "transform" in method_name or "attribute" in method_name or "position" in method_name:
				candidates.append(method_name)
		push_warning("FmodEvent sem método de posição conhecido. Métodos parecidos: " + str(candidates))

func _play_footstep() -> void:
	var event: FmodEvent = FmodServer.create_event_instance(footstep_event_path)
	if not event:
		push_warning("Evento de passo não encontrado: " + footstep_event_path)
		return

	event.set_parameter_by_name(SURFACE_PARAM_NAME, _get_surface_value())
	_set_event_position(event)
	event.start()
	event.release()

func _footstep_check(delta: float) -> void:
	if footstep_event_path.is_empty():
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	
	if not is_on_floor() or horizontal_speed < FOOTSTEP_MIN_SPEED:
		_footstep_distance = STRIDE_LENGTH * 0.5
		return

	_footstep_distance += horizontal_speed * delta
	if _footstep_distance >= STRIDE_LENGTH:
		_footstep_distance -= STRIDE_LENGTH
		_play_footstep()
		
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
	var was_on_floor := is_on_floor()
	if is_on_floor(): _last_frame_was_on_floor = Engine.get_physics_frames()
	if not is_on_floor():
		velocity.y -= gravity * delta
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		if jump_emitter:
			jump_emitter.play_one_shot()
	var input_dir := Input.get_vector("left", "right", "up", "down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	#CORRERRRRR
	if isCrouching:
		speed = crounchingSpeed
	elif input_dir.y > 0:
		#andando de costas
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
	var fall_speed := velocity.y
	
	move_and_slide()
	_landing_check(was_on_floor, fall_speed)
	_snap_down_to_stairs_check()
	_footstep_check(delta)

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
			$CrounchCollisionShape.disabled = false
			$StandingCollisionShape.disabled = true
		"standing":
			$StandingCollisionShape.disabled = false
			$CrounchCollisionShape.disabled = true
			
func on_died() -> void:
	get_tree().call_deferred("reload_current_scene")
