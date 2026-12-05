class_name FighterAnimator
extends Node
## Carga animaciones de Mixamo (FBX "Without Skin") y las reproduce según el estado
## del luchador. Si no hay archivos de animación, no hace nada (el modelo queda en T-pose
## y Fighter3D usa su inclinación procedural como respaldo).

const LIBRARY: StringName = &"fight"
const LOOPING: Array[String] = ["idle", "walk", "block"]

var player: AnimationPlayer
var has_clips: bool = false


func setup(visual: Node3D, files: Dictionary) -> void:
    player = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
    if player == null:
        player = AnimationPlayer.new()
        visual.add_child(player)
    player.stop()  # el FBX trae un clip de T-pose: que no se reproduzca solo

    var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
    var library := AnimationLibrary.new()
    for key: String in files:
        var path: String = files[key]
        if not ResourceLoader.exists(path):
            continue
        var anim := _load_animation(path)
        if anim == null:
            push_warning("FighterAnimator: no hay animación dentro de %s" % path)
            continue
        _retarget(anim, skeleton)
        anim.loop_mode = Animation.LOOP_LINEAR if key in LOOPING else Animation.LOOP_NONE
        library.add_animation(key, anim)

    has_clips = library.get_animation_list().size() > 0
    if has_clips:
        player.add_animation_library(LIBRARY, library)


func has_anim(clip: StringName) -> bool:
    return has_clips and player.has_animation("%s/%s" % [LIBRARY, clip])


func play(clip: StringName, speed: float = 1.0, blend: float = 0.12, restart: bool = false) -> void:
    if not has_anim(clip):
        return
    if restart:
        player.stop()
    player.play("%s/%s" % [LIBRARY, clip], blend, speed)


## Reproduce el clip ajustando la velocidad para que dure `duration` segundos.
func play_fit(clip: StringName, duration: float) -> void:
    if not has_anim(clip):
        return
    var anim := player.get_animation("%s/%s" % [LIBRARY, clip])
    var speed: float = clampf(anim.length / maxf(duration, 0.05), 0.5, 4.0)
    play(clip, speed, 0.05, true)


func _load_animation(path: String) -> Animation:
    var packed := load(path) as PackedScene
    if packed == null:
        return null
    var inst: Node = packed.instantiate()
    var result: Animation = null
    var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
    if ap != null:
        for anim_name in ap.get_animation_list():
            if anim_name != "RESET":
                result = ap.get_animation(anim_name).duplicate() as Animation
                break
    inst.free()
    return result


## Reapunta los tracks de huesos al Skeleton3D de ESTE personaje (las rutas del FBX
## de animación pueden diferir de las del modelo).
func _retarget(anim: Animation, skeleton: Skeleton3D) -> void:
    if skeleton == null:
        return
    var root: Node = player.get_node(player.root_node)
    var skel_path: NodePath = root.get_path_to(skeleton)
    for i in anim.get_track_count():
        var t: int = anim.track_get_type(i)
        if t == Animation.TYPE_POSITION_3D or t == Animation.TYPE_ROTATION_3D or t == Animation.TYPE_SCALE_3D:
            var bone: String = anim.track_get_path(i).get_concatenated_subnames()
            if bone != "":
                anim.track_set_path(i, NodePath("%s:%s" % [skel_path, bone]))
