class_name FighterAI
extends Node
## IA simple: se acerca, y ya a distancia de golpe elige entre atacar, bloquear,
## retroceder o moverse de costado. Reacciona bloqueando si el rival ataca de cerca.
## Expone la misma "entrada" que el teclado (move/jump/light/heavy/block).

enum Decision { APPROACH, LIGHT, HEAVY, BLOCK, RETREAT, STRAFE, WAIT }

@export var attack_range: float = 1.7
@export var min_think_time: float = 0.25
@export var max_think_time: float = 0.6
@export_range(0.0, 1.0) var aggression: float = 0.5
@export_range(0.0, 1.0) var block_reaction: float = 0.6

var fighter: Fighter3D
var move: Vector2 = Vector2.ZERO
var jump: bool = false
var light: bool = false
var heavy: bool = false
var block: bool = false

var _decision: Decision = Decision.APPROACH
var _decision_time: float = 0.0
var _fired: bool = false
var _strafe_sign: float = 1.0


func tick(delta: float) -> void:
    jump = false
    light = false
    heavy = false
    block = false
    move = Vector2.ZERO

    var opp: Fighter3D = fighter.opponent
    if opp == null or opp.state == Fighter3D.State.KO:
        return

    var to_opp := opp.global_position - fighter.global_position
    to_opp.y = 0.0
    var dist: float = to_opp.length()
    var dir := Vector2(to_opp.x, to_opp.z).normalized()

    # Reacción defensiva ante un ataque cercano.
    if opp.state == Fighter3D.State.ATTACK and dist < attack_range + 0.6 and _decision != Decision.BLOCK:
        if randf() < block_reaction * delta * 6.0:
            _set_decision(Decision.BLOCK, randf_range(0.4, 0.7))

    _decision_time -= delta
    if _decision_time <= 0.0:
        _choose(dist)

    match _decision:
        Decision.APPROACH:
            if dist > attack_range * 0.85:
                move = dir
            else:
                _decision_time = 0.0
        Decision.LIGHT:
            if not _fired:
                _fired = true
                light = true
        Decision.HEAVY:
            if not _fired:
                _fired = true
                heavy = true
        Decision.BLOCK:
            block = true
        Decision.RETREAT:
            move = -dir
        Decision.STRAFE:
            move = Vector2(-dir.y, dir.x) * _strafe_sign
        Decision.WAIT:
            pass


func _choose(dist: float) -> void:
    if dist > attack_range:
        _set_decision(Decision.APPROACH, randf_range(min_think_time, max_think_time))
        return
    var roll: float = randf()
    var c: float = aggression * 0.5
    if roll < c:
        _set_decision(Decision.LIGHT, 0.5)
    elif roll < c + 0.15:
        _set_decision(Decision.HEAVY, 0.8)
    elif roll < c + 0.35:
        _set_decision(Decision.BLOCK, 0.5)
    elif roll < c + 0.45:
        _set_decision(Decision.RETREAT, 0.4)
    elif roll < c + 0.60:
        _set_decision(Decision.STRAFE, 0.5)
    else:
        _set_decision(Decision.WAIT, 0.3)


func _set_decision(decision: Decision, duration: float) -> void:
    _decision = decision
    _decision_time = duration
    _fired = false
    if decision == Decision.STRAFE:
        _strafe_sign = 1.0 if randf() < 0.5 else -1.0
