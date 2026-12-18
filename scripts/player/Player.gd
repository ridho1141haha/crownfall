class_name PlayerController
extends CharacterBody2D

signal footstep
var _stride := 0.0

signal interaction_requested(player_x: float)
signal upgrade_tier_requested(player_x: float)
signal recruit_requested(player_x: float)
signal build_wall_requested(player_x: float)
signal repair_wall_requested(player_x: float)
signal manual_save_requested()
signal fast_clock_toggled()
signal kindle_flare_requested()
signal attack_requested(player_x: float, facing_dir: int)
signal dodge_started(start_x: float, dodge_dir: int)
signal dodge_finished(end_x: float)

const DODGE_SPEED: float = 420.0
const DODGE_DURATION_SEC: float = 0.22
const DODGE_DEFENSE_WINDOW_SEC: float = 0.12
const DODGE_COOLDOWN_SEC: float = 0.85

@export var move_speed: float = 240.0
@export var min_bound_x: float = WorldConstants.MIN_PLAYABLE_X
@export var max_bound_x: float = WorldConstants.MAX_PLAYABLE_X

var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity") as float
var facing_direction: int = 1
var _anim_time: float = 0.0
var _dodge_active: bool = false
var _dodge_direction: int = 1
var _dodge_time_remaining: float = 0.0
var _dodge_defense_remaining: float = 0.0
var _dodge_cooldown_remaining: float = 0.0

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func can_dodge() -> bool:
	if not is_physics_processing() or not is_processing_unhandled_input():
		return false
	if is_inside_tree() and get_tree() != null and get_tree().paused:
		return false
	if _dodge_active or _dodge_cooldown_remaining > 0.0:
		return false
	return true


func try_dodge(override_axis: float = NAN) -> bool:
	if not can_dodge():
		return false
	var axis: float = Input.get_axis("move_left", "move_right") if is_nan(override_axis) else override_axis
	var dir: int = -1 if facing_direction < 0 else 1
	if axis > 0.05:
		dir = 1
	elif axis < -0.05:
		dir = -1
	facing_direction = dir
	_dodge_direction = dir
	_dodge_active = true
	_dodge_time_remaining = DODGE_DURATION_SEC
	_dodge_defense_remaining = DODGE_DEFENSE_WINDOW_SEC
	dodge_started.emit(global_position.x, _dodge_direction)
	return true


func is_dodging() -> bool:
	return _dodge_active


func is_dodge_defensive_window_active() -> bool:
	return _dodge_active and _dodge_defense_remaining > 0.0


func is_dodge_on_cooldown() -> bool:
	return _dodge_cooldown_remaining > 0.0


func get_dodge_direction() -> int:
	return _dodge_direction


func get_dodge_time_remaining() -> float:
	return _dodge_time_remaining


func get_dodge_defense_remaining() -> float:
	return _dodge_defense_remaining if _dodge_active else 0.0


func get_dodge_cooldown_remaining() -> float:
	return _dodge_cooldown_remaining


func reset_dodge_state() -> void:
	_dodge_active = false
	_dodge_time_remaining = 0.0
	_dodge_defense_remaining = 0.0
	_dodge_cooldown_remaining = 0.0
	velocity.x = 0.0


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	if not is_on_floor():
		velocity.y += gravity * delta

	var direction: float = Input.get_axis("move_left", "move_right")
	if _dodge_active:
		var move_dt: float = minf(delta, _dodge_time_remaining)
		var slide_dt: float = get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
		if slide_dt <= 0.0:
			slide_dt = delta
		velocity.x = (float(_dodge_direction) * DODGE_SPEED * move_dt) / slide_dt
		_dodge_time_remaining = maxf(0.0, _dodge_time_remaining - delta)
		_dodge_defense_remaining = maxf(0.0, _dodge_defense_remaining - delta)
		move_and_slide()
		global_position.x = clampf(global_position.x, min_bound_x, max_bound_x)
		if _dodge_time_remaining <= 0.0:
			_dodge_active = false
			_dodge_defense_remaining = 0.0
			_dodge_cooldown_remaining = DODGE_COOLDOWN_SEC
			velocity.x = 0.0
			dodge_finished.emit(global_position.x)
		_update_sprite_animation(delta, true)
		return

	if _dodge_cooldown_remaining > 0.0:
		_dodge_cooldown_remaining = maxf(0.0, _dodge_cooldown_remaining - delta)

	velocity.x = direction * move_speed
	if direction > 0.05:
		facing_direction = 1
	elif direction < -0.05:
		facing_direction = -1

	move_and_slide()
	global_position.x = clampf(global_position.x, min_bound_x, max_bound_x)
	if is_on_floor():
		_stride += absf(get_position_delta().x)
		if _stride >= 54.0:
			_stride = 0.0
			footstep.emit()
	_update_sprite_animation(delta, absf(direction) > 0.05)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		interaction_requested.emit(global_position.x)
	elif event.is_action_pressed("upgrade_tier"):
		upgrade_tier_requested.emit(global_position.x)
	elif event.is_action_pressed("recruit_villager"):
		recruit_requested.emit(global_position.x)
	elif event.is_action_pressed("build_wall"):
		build_wall_requested.emit(global_position.x)
	elif event.is_action_pressed("repair_wall"):
		repair_wall_requested.emit(global_position.x)
	elif event.is_action_pressed("save_game"):
		manual_save_requested.emit()
	elif event.is_action_pressed("toggle_fast_clock"):
		fast_clock_toggled.emit()
	elif event.is_action_pressed("kindle_flare"):
		kindle_flare_requested.emit()
	elif event.is_action_pressed("attack", false):
		attack_requested.emit(global_position.x, facing_direction)
	elif event.is_action_pressed("dodge", false):
		try_dodge()


func _update_sprite_animation(delta: float, is_moving: bool) -> void:
	if sprite == null:
		return
	sprite.flip_h = (facing_direction < 0)
	_anim_time += delta
	if is_moving and is_on_floor():
		# Frames 4..7 = walk cycle at 10 FPS
		sprite.frame = 4 + (int(floorf(_anim_time * 10.0)) % 4)
	else:
		# Frames 0..3 = idle breathing cycle at 5 FPS
		sprite.frame = int(floorf(_anim_time * 5.0)) % 4
