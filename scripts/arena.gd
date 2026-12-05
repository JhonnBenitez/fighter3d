class_name Arena3D
extends Node3D
## Orquesta el combate: spawns, cámara dinámica, inicio/fin de ronda y reinicio.
## Teclas: R = reiniciar, F2 = alternar P2 humano / bot.

enum MatchState { INTRO, FIGHTING, OVER }

@export var player2_is_bot: bool = true
@export var intro_time: float = 1.5
@export var camera_height: float = 3.2
@export var camera_min_distance: float = 7.0
@export var camera_max_distance: float = 11.0
@export var camera_follow_speed: float = 5.0

@onready var fighter1: Fighter3D = $Fighter1
@onready var fighter2: Fighter3D = $Fighter2
@onready var camera: Camera3D = $Camera3D
@onready var hud: CombatHUD = $HUD

var match_state: MatchState = MatchState.INTRO
var _spawn1: Vector3
var _spawn2: Vector3
var _round_id: int = 0


func _ready() -> void:
    InputSetup.ensure_actions()
    fighter1.opponent = fighter2
    fighter2.opponent = fighter1
    _spawn1 = fighter1.global_position
    _spawn2 = fighter2.global_position

    fighter1.died.connect(_on_fighter_died)
    fighter2.died.connect(_on_fighter_died)
    fighter1.hit_taken.connect(_spawn_spark)
    fighter2.hit_taken.connect(_spawn_spark)

    hud.bind_fighters(fighter1, fighter2)
    _apply_mode()
    _start_round()


func _process(delta: float) -> void:
    _update_camera(delta)


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("restart"):
        _start_round()
    elif event.is_action_pressed("toggle_bot"):
        player2_is_bot = not player2_is_bot
        _apply_mode()
        _start_round()


func _apply_mode() -> void:
    fighter2.set_bot(player2_is_bot)
    fighter2.display_name = "BOT" if player2_is_bot else "JUGADOR 2"
    hud.refresh_names(fighter1, fighter2)


func _start_round() -> void:
    _round_id += 1
    var id: int = _round_id
    match_state = MatchState.INTRO
    fighter1.reset_fighter(_spawn1)
    fighter2.reset_fighter(_spawn2)
    hud.show_message("¡LISTOS!")
    await get_tree().create_timer(intro_time).timeout
    if id != _round_id:
        return  # se reinició mientras esperábamos
    match_state = MatchState.FIGHTING
    fighter1.controls_enabled = true
    fighter2.controls_enabled = true
    hud.show_message("¡PELEA!", 0.8)


func _on_fighter_died(loser: Fighter3D) -> void:
    if match_state == MatchState.OVER:
        return
    match_state = MatchState.OVER
    var winner: Fighter3D = fighter2 if loser == fighter1 else fighter1
    winner.controls_enabled = false
    hud.show_message("¡K.O.!\n%s gana\nPresiona R para reiniciar" % winner.display_name)


func _update_camera(delta: float) -> void:
    var mid: Vector3 = (fighter1.global_position + fighter2.global_position) * 0.5
    var dist: float = fighter1.global_position.distance_to(fighter2.global_position)
    var target_z: float = clampf(camera_min_distance + dist * 0.5, camera_min_distance, camera_max_distance)
    var target := Vector3(mid.x * 0.6, camera_height, target_z)
    camera.global_position = camera.global_position.lerp(target, 1.0 - exp(-camera_follow_speed * delta))
    camera.look_at(Vector3(mid.x * 0.6, 1.0, 0.0))


func _spawn_spark(pos: Vector3, blocked: bool) -> void:
    var spark := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.25
    mesh.height = 0.5
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = Color(0.5, 0.8, 1.0) if blocked else Color(1.0, 0.85, 0.2)
    spark.mesh = mesh
    spark.material_override = mat
    add_child(spark)
    spark.global_position = pos
    var tw := create_tween().set_parallel(true)
    tw.tween_property(spark, "scale", Vector3.ONE * 2.5, 0.2)
    tw.tween_property(spark, "transparency", 1.0, 0.2)
    tw.chain().tween_callback(spark.queue_free)
