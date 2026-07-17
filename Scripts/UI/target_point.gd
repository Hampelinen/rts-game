extends Node3D

@onready var anim_player = $AnimationPlayer

func _ready() -> void:
	anim_player.play("show")
	anim_player.connect("animation_finished", Callable(self,"_on_animation_player_animation_finished"))

func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	queue_free()
