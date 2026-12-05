class_name CombatHUD
extends CanvasLayer
## Barras de vida (ProgressBar) conectadas por señales + mensajes centrales.

@onready var p1_bar: ProgressBar = $Root/P1Bar
@onready var p2_bar: ProgressBar = $Root/P2Bar
@onready var p1_label: Label = $Root/P1Label
@onready var p2_label: Label = $Root/P2Label
@onready var message_label: Label = $Root/MessageLabel

var _msg_tween: Tween


func _ready() -> void:
    _style_bar(p1_bar, Color(0.9, 0.25, 0.25))
    _style_bar(p2_bar, Color(0.25, 0.5, 0.95))
    message_label.hide()


func bind_fighters(f1: Fighter3D, f2: Fighter3D) -> void:
    f1.health_changed.connect(_on_health_changed.bind(p1_bar))
    f2.health_changed.connect(_on_health_changed.bind(p2_bar))
    refresh_names(f1, f2)


func refresh_names(f1: Fighter3D, f2: Fighter3D) -> void:
    p1_label.text = f1.display_name
    p2_label.text = f2.display_name


func show_message(text: String, duration: float = 0.0) -> void:
    message_label.text = text
    message_label.show()
    if _msg_tween != null and _msg_tween.is_valid():
        _msg_tween.kill()
    if duration > 0.0:
        _msg_tween = create_tween()
        _msg_tween.tween_interval(duration)
        _msg_tween.tween_callback(message_label.hide)


func _on_health_changed(current: int, maximum: int, bar: ProgressBar) -> void:
    bar.max_value = maximum
    var old: Variant = bar.get_meta("tw", null)
    if old is Tween and (old as Tween).is_valid():
        (old as Tween).kill()
    var tween := create_tween()
    tween.tween_property(bar, "value", float(current), 0.15)
    bar.set_meta("tw", tween)


func _style_bar(bar: ProgressBar, color: Color) -> void:
    var fill := StyleBoxFlat.new()
    fill.bg_color = color
    var back := StyleBoxFlat.new()
    back.bg_color = Color(0.1, 0.1, 0.12, 0.85)
    bar.add_theme_stylebox_override("fill", fill)
    bar.add_theme_stylebox_override("background", back)
