class_name InputSetup
extends RefCounted
## Registra las acciones de entrada por código (no hace falta tocar Project Settings).
## Usa teclas físicas, así que funciona igual con teclado español/latino.

static func ensure_actions() -> void:
    var keys: Dictionary = {
        # Jugador 1
        "p1_left": KEY_A, "p1_right": KEY_D, "p1_up": KEY_W, "p1_down": KEY_S,
        "p1_jump": KEY_SPACE, "p1_light": KEY_J, "p1_heavy": KEY_K, "p1_block": KEY_L,
        # Jugador 2
        "p2_left": KEY_LEFT, "p2_right": KEY_RIGHT, "p2_up": KEY_UP, "p2_down": KEY_DOWN,
        "p2_jump": KEY_ENTER, "p2_light": KEY_COMMA, "p2_heavy": KEY_PERIOD, "p2_block": KEY_SLASH,
        # Globales
        "restart": KEY_R, "toggle_bot": KEY_F2,
    }
    for action: String in keys:
        if InputMap.has_action(action):
            continue
        InputMap.add_action(action, 0.5)
        var ev := InputEventKey.new()
        ev.physical_keycode = keys[action] as Key
        InputMap.action_add_event(action, ev)
