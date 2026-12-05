# Fighter3D Prototype (Godot 4.3+)

1. Abrí Godot 4.3 o superior -> Import -> seleccioná `project.godot`.
2. La primera vez Godot registra los `class_name`; si ves errores de "class not found", cerrá y reabrí el proyecto.
3. F5 para jugar (la escena principal es `scenes/Arena3D.tscn`).

Controles: ver el texto en pantalla. R reinicia, F2 alterna bot / 2 jugadores.

Capas de colisión 3D: 1 World, 2 FighterBody, 3 Hurtbox, 4 Hitbox.

## Modelo (The_Boss.fbx, Mixamo)
- Copiá la carpeta de texturas `The_Boss.fbm/` (Boss_diffuse.png, Boss_normal.png, Boss_specular.png) al lado de `models/The_Boss.fbx`.
- Animaciones: ver `models/anims/LEEME.txt`.
- Si el personaje mira para atrás, cambiá la rotación Y de `Model/Visual` en Fighter3D.tscn (0° <-> 180°).
