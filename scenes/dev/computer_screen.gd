extends Node
## Binds a live 2D viewport to one imported display mesh.

@export var screen: MeshInstance3D
@export var picture: SubViewport


func _ready() -> void:
	bind_screen()


func bind_screen() -> void:
	if screen == null or picture == null:
		return

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = picture.get_texture()
	screen.set_surface_override_material(0, material)
