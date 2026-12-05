class_name Fighter3D
extends CharacterBody3D
## Luchador 3D: máquina de estados, ataques con Hitbox, bloqueo, knockback y KO.
## Movimiento en el plano X/Z. El "adelante" del luchador es -Z local.

enum State { IDLE, WALK, JUMP, ATTACK, HURT, BLOCK, KO }
enum AttackType { LIGHT, HEAVY }

signal health_changed(current: int, maximum: int)
signal state_changed(old_state: State, new_state: State)
signal attack_started(attack_name: StringName)
signal hit_landed(target: Fighter3D, damage: int)
signal hit_taken(impact_position: Vector3, blocked: bool)
signal died(fighter: Fighter3D)

@export_group("Identidad")
@export var player_id: int = 1
@export var display_name: String = "JUGADOR"
@export var body_color: Color = Color(0.9, 0.25, 0.25)
@export var is_bot: bool = false

@export_group("Vida")
@export var max_health: int = 100

@export_group("Movimiento")
@export var move_speed: float = 5.0
@export var ground_acceleration: float = 60.0
@export var air_acceleration: float = 20.0
@export var jump_velocity: float = 8.0
@export var gravity: float = 24.0
@export var turn_speed: float = 12.0
## Fricción horizontal en ataque / hitstun / bloqueo (hace que el knockback se frene).
@export var friction: float = 18.0

@export_group("Ataque ligero")
@export var light_damage: int = 7
@export var light_knockback: float = 4.0
@export var light_hitstun: float = 0.25
@export var light_startup: float = 0.08
@export var light_active: float = 0.10
@export var light_recovery: float = 0.22
@export var light_lunge: float = 1.5
@export var light_hitbox_size: Vector3 = Vector3(0.8, 0.5, 1.0)

@export_group("Ataque fuerte")
@export var heavy_damage: int = 16
@export var heavy_knockback: float = 8.0
@export var heavy_hitstun: float = 0.45
@export var heavy_startup: float = 0.28
@export var heavy_active: float = 0.12
@export var heavy_recovery: float = 0.45
@export var heavy_lunge: float = 4.0
@export var heavy_hitbox_size: Vector3 = Vector3(1.0, 0.7, 1.4)

@export_group("Bloqueo")
## 0.0 = anula todo el daño, 1.0 = no reduce nada.
@export_range(0.0, 1.0) var block_damage_multiplier: float = 0.1
## Fracción del knockback que se aplica como retroceso al bloquear.
@export_range(0.0, 2.0) var block_pushback_factor: float = 0.6

@export_group("Animaciones")
## Nombre lógico -> ruta del FBX de Mixamo (descargado "Without Skin"). Los que falten se omiten.
@export var animation_files: Dictionary = {
    "idle": "res://models/anims/idle.fbx",
    "walk": "res://models/anims/walk.fbx",
    "jump": "res://models/anims/jump.fbx",
    "light_attack": "res://models/anims/light_attack.fbx",
    "heavy_attack": "res://models/anims/heavy_attack.fbx",
    "block": "res://models/anims/block.fbx",
    "hurt": "res://models/anims/hurt.fbx",
    "ko": "res://models/anims/ko.fbx",
}

var state: State = State.IDLE
var state_time: float = 0.0
var health: int = 100
var opponent: Fighter3D
var controls_enabled: bool = false
var ai: FighterAI

# Entrada "normalizada": la rellena el teclado o la IA.
var in_move: Vector2 = Vector2.ZERO
var in_jump: bool = false
var in_light: bool = false
var in_heavy: bool = false
var in_block: bool = false

var _current_attack: Dictionary = {}
var _hit_done: bool = false
var _lunged: bool = false
var _hitbox_active: bool = false
var _hitstun: float = 0.0
var _flash_mat: StandardMaterial3D
var animator: FighterAnimator
var _flash_tween: Tween
var _ko_tween: Tween

@onready var model: Node3D = $Model
@onready var visual: Node3D = $Model/Visual
@onready var hurtbox: Area3D = $Hurtbox
@onready var hitbox: Area3D = $Hitbox
@onready var hitbox_shape: CollisionShape3D = $Hitbox/CollisionShape3D
@onready var attack_vfx: MeshInstance3D = $Hitbox/AttackVFX
@onready var impact_point: Marker3D = $ImpactPoint


func _ready() -> void:
    # Los sub-recursos de una escena instanciada se comparten: duplicamos para que
    # cada luchador pueda cambiar el tamaño de su propio hitbox.
    hitbox_shape.shape = hitbox_shape.shape.duplicate()
    _setup_visuals()
    attack_vfx.visible = false
    health = max_health
    set_bot(is_bot)


func set_bot(value: bool) -> void:
    is_bot = value
    if ai != null:
        ai.queue_free()
        ai = null
    if is_bot:
        ai = FighterAI.new()
        ai.fighter = self
        add_child(ai)


func reset_fighter(spawn_position: Vector3) -> void:
    if _ko_tween != null and _ko_tween.is_valid():
        _ko_tween.kill()
    global_position = spawn_position
    velocity = Vector3.ZERO
    health = max_health
    _hitstun = 0.0
    _current_attack = {}
    controls_enabled = false
    _set_hitbox_active(false)
    model.rotation = Vector3.ZERO
    model.position = Vector3.ZERO
    _flash_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
    _set_state(State.IDLE)
    _face_opponent_instant()
    health_changed.emit(health, max_health)


# ----------------------------------------------------------------------------
# Bucle principal
# ----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
    state_time += delta
    _apply_gravity(delta)

    if state == State.KO:
        _apply_friction(delta)
        move_and_slide()
        return

    _poll_input()

    match state:
        State.IDLE, State.WALK:
            _process_ground(delta)
        State.JUMP:
            _process_air(delta)
        State.ATTACK:
            _process_attack(delta)
        State.HURT:
            _process_hurt(delta)
        State.BLOCK:
            _process_block(delta)

    if state != State.ATTACK and state != State.KO:
        _face_opponent(delta)
    _update_model_pose(delta)

    move_and_slide()

    if state == State.JUMP and is_on_floor() and state_time > 0.1 and velocity.y <= 0.0:
        _set_state(State.IDLE)


# ----------------------------------------------------------------------------
# Entrada
# ----------------------------------------------------------------------------
func _poll_input() -> void:
    in_move = Vector2.ZERO
    in_jump = false
    in_light = false
    in_heavy = false
    in_block = false
    if not controls_enabled:
        return
    if ai != null:
        ai.tick(get_physics_process_delta_time())
        in_move = ai.move
        in_jump = ai.jump
        in_light = ai.light
        in_heavy = ai.heavy
        in_block = ai.block
    else:
        var p: String = "p%d_" % player_id
        in_move = Input.get_vector(p + "left", p + "right", p + "up", p + "down")
        in_jump = Input.is_action_just_pressed(p + "jump")
        in_light = Input.is_action_just_pressed(p + "light")
        in_heavy = Input.is_action_just_pressed(p + "heavy")
        in_block = Input.is_action_pressed(p + "block")


# ----------------------------------------------------------------------------
# Estados
# ----------------------------------------------------------------------------
func _process_ground(delta: float) -> void:
    if in_block:
        _set_state(State.BLOCK)
        return
    if in_light:
        _start_attack(AttackType.LIGHT)
        return
    if in_heavy:
        _start_attack(AttackType.HEAVY)
        return
    if in_jump and is_on_floor():
        velocity.y = jump_velocity
        _set_state(State.JUMP)
        return

    var dir := Vector3(in_move.x, 0.0, in_move.y)
    _accelerate(dir * move_speed, ground_acceleration, delta)
    var wanted: State = State.WALK if dir.length_squared() > 0.01 else State.IDLE
    if state != wanted:
        _set_state(wanted)


func _process_air(delta: float) -> void:
    var dir := Vector3(in_move.x, 0.0, in_move.y)
    _accelerate(dir * move_speed, air_acceleration, delta)


func _process_attack(delta: float) -> void:
    _apply_friction(delta)
    var startup: float = _current_attack["startup"]
    var active: float = _current_attack["active"]
    var recovery: float = _current_attack["recovery"]
    var in_window: bool = state_time >= startup and state_time < startup + active

    _set_hitbox_active(in_window)
    if in_window:
        if not _lunged:
            _lunged = true
            var fwd: Vector3 = -global_transform.basis.z
            var lunge: float = _current_attack["lunge"]
            velocity.x = fwd.x * lunge
            velocity.z = fwd.z * lunge
        if not _hit_done:
            _check_hits()
    elif state_time >= startup + active + recovery:
        _set_state(State.IDLE)


func _process_hurt(delta: float) -> void:
    _apply_friction(delta)
    if state_time >= _hitstun:
        _set_state(State.IDLE)


func _process_block(delta: float) -> void:
    _apply_friction(delta)
    if not in_block:
        _set_state(State.IDLE)


func _set_state(new_state: State) -> void:
    var old: State = state
    if old == State.ATTACK and new_state != State.ATTACK:
        _set_hitbox_active(false)
    state = new_state
    state_time = 0.0
    if old != new_state:
        state_changed.emit(old, new_state)
    _animate_state(new_state)


# ----------------------------------------------------------------------------
# Ataques
# ----------------------------------------------------------------------------
func _get_attack_data(type: AttackType) -> Dictionary:
    if type == AttackType.LIGHT:
        return {
            "name": &"light", "damage": light_damage, "knockback": light_knockback,
            "hitstun": light_hitstun, "startup": light_startup, "active": light_active,
            "recovery": light_recovery, "lunge": light_lunge, "size": light_hitbox_size,
        }
    return {
        "name": &"heavy", "damage": heavy_damage, "knockback": heavy_knockback,
        "hitstun": heavy_hitstun, "startup": heavy_startup, "active": heavy_active,
        "recovery": heavy_recovery, "lunge": heavy_lunge, "size": heavy_hitbox_size,
    }


func _start_attack(type: AttackType) -> void:
    _current_attack = _get_attack_data(type)
    _hit_done = false
    _lunged = false
    _face_opponent_instant()
    _set_state(State.ATTACK)
    var size: Vector3 = _current_attack["size"]
    (hitbox_shape.shape as BoxShape3D).size = size
    hitbox.position = Vector3(0.0, 1.1, -(0.4 + size.z * 0.5))
    attack_vfx.scale = size
    attack_started.emit(_current_attack["name"])
    if animator != null:
        var total: float = float(_current_attack["startup"]) + float(_current_attack["active"]) + float(_current_attack["recovery"])
        animator.play_fit(StringName(String(_current_attack["name"]) + "_attack"), total)


func _set_hitbox_active(value: bool) -> void:
    _hitbox_active = value
    attack_vfx.visible = value


func _check_hits() -> void:
    for area in hitbox.get_overlapping_areas():
        var target := area.get_parent() as Fighter3D
        if target == null or target == self:
            continue
        _hit_done = true
        var push := target.global_position - global_position
        push.y = 0.0
        push = push.normalized() if push.length_squared() > 0.0001 else -global_transform.basis.z
        var dealt: int = target.receive_hit(
            _current_attack["damage"], push, _current_attack["knockback"],
            _current_attack["hitstun"], self)
        hit_landed.emit(target, dealt)
        return


## Llamado por el atacante cuando su Hitbox toca nuestro Hurtbox. Devuelve el daño aplicado.
func receive_hit(damage: int, push_dir: Vector3, force: float, hitstun: float, attacker: Fighter3D) -> int:
    if state == State.KO:
        return 0
    var blocked: bool = state == State.BLOCK and _is_in_front(attacker)
    var dealt: int = damage
    if blocked:
        dealt = roundi(damage * block_damage_multiplier)
        velocity.x = push_dir.x * force * block_pushback_factor
        velocity.z = push_dir.z * force * block_pushback_factor
        _flash(Color(0.5, 0.8, 1.0))
    else:
        velocity.x = push_dir.x * force
        velocity.z = push_dir.z * force
        _flash(Color.WHITE)

    health = maxi(health - dealt, 0)
    health_changed.emit(health, max_health)
    hit_taken.emit(impact_point.global_position, blocked)

    if health <= 0:
        _die()
    elif not blocked:
        _hitstun = hitstun
        _set_state(State.HURT)
    return dealt


func _die() -> void:
    _set_state(State.KO)
    controls_enabled = false
    if animator == null or not animator.has_anim(&"ko"):
        _ko_tween = create_tween().set_parallel(true)
        _ko_tween.tween_property(model, "rotation:x", PI / 2.0, 0.4)
        _ko_tween.tween_property(model, "position:y", 0.4, 0.4)
    died.emit(self)


func _is_in_front(other: Fighter3D) -> bool:
    var to_other := other.global_position - global_position
    to_other.y = 0.0
    if to_other.length_squared() < 0.0001:
        return true
    var fwd: Vector3 = -global_transform.basis.z
    return fwd.dot(to_other.normalized()) > 0.2


# ----------------------------------------------------------------------------
# Física / orientación / visual
# ----------------------------------------------------------------------------
func _apply_gravity(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= gravity * delta


func _apply_friction(delta: float) -> void:
    velocity.x = move_toward(velocity.x, 0.0, friction * delta)
    velocity.z = move_toward(velocity.z, 0.0, friction * delta)


func _accelerate(target: Vector3, accel: float, delta: float) -> void:
    velocity.x = move_toward(velocity.x, target.x, accel * delta)
    velocity.z = move_toward(velocity.z, target.z, accel * delta)


func _yaw_to_opponent() -> float:
    if opponent == null:
        return rotation.y
    var d := opponent.global_position - global_position
    d.y = 0.0
    if d.length_squared() < 0.0001:
        return rotation.y
    return atan2(-d.x, -d.z)


func _face_opponent(delta: float) -> void:
    rotation.y = lerp_angle(rotation.y, _yaw_to_opponent(), clampf(turn_speed * delta, 0.0, 1.0))


func _face_opponent_instant() -> void:
    rotation.y = _yaw_to_opponent()


func _update_model_pose(delta: float) -> void:
    if animator != null and animator.has_clips:
        return  # con animaciones reales no hace falta la inclinación procedural
    var lean: float = 0.0
    if state == State.ATTACK and not _current_attack.is_empty():
        var startup: float = _current_attack["startup"]
        var active: float = _current_attack["active"]
        if state_time < startup:
            lean = 0.25   # se echa hacia atrás (wind-up)
        elif state_time < startup + active:
            lean = -0.45  # se lanza hacia adelante
    elif state == State.BLOCK:
        lean = 0.15
    model.rotation.x = lerpf(model.rotation.x, lean, clampf(20.0 * delta, 0.0, 1.0))


func _flash(color: Color) -> void:
    if _flash_tween != null and _flash_tween.is_valid():
        _flash_tween.kill()
    _flash_mat.albedo_color = Color(color.r, color.g, color.b, 0.6)
    _flash_tween = create_tween()
    _flash_tween.tween_property(_flash_mat, "albedo_color:a", 0.0, 0.2)


# ----------------------------------------------------------------------------
# Visual (modelo Mixamo) y animaciones
# ----------------------------------------------------------------------------
func _setup_visuals() -> void:
    # Overlay translúcido para el "flash" al recibir golpes (no toca los materiales del modelo).
    _flash_mat = StandardMaterial3D.new()
    _flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _flash_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
    for node in visual.find_children("*", "MeshInstance3D", true, false):
        (node as MeshInstance3D).material_overlay = _flash_mat

    # Aro de color bajo los pies para distinguir a cada jugador.
    var disc := CylinderMesh.new()
    disc.top_radius = 0.7
    disc.bottom_radius = 0.7
    disc.height = 0.02
    var ring_mat := StandardMaterial3D.new()
    ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ring_mat.albedo_color = body_color
    disc.material = ring_mat
    var ring := MeshInstance3D.new()
    ring.mesh = disc
    ring.position = Vector3(0.0, 0.03, 0.0)
    add_child(ring)

    animator = FighterAnimator.new()
    add_child(animator)
    animator.setup(visual, animation_files)
    _animate_state(state)


func _animate_state(s: State) -> void:
    if animator == null:
        return
    match s:
        State.IDLE:
            animator.play(&"idle")
        State.WALK:
            animator.play(&"walk")
        State.JUMP:
            animator.play(&"jump", 1.0, 0.08, true)
        State.BLOCK:
            animator.play(&"block")
        State.HURT:
            animator.play(&"hurt", 1.0, 0.05, true)
        State.KO:
            animator.play(&"ko", 1.0, 0.1, true)
        State.ATTACK:
            pass  # lo dispara _start_attack() para ajustar la velocidad al ataque
