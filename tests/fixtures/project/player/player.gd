class_name Player
extends CharacterBody2D

const Bullet := preload("bullet.tscn")

@export var speed_px_s: float = 200.0


func _physics_process(_delta: float) -> void:
	velocity = Input.get_vector("left", "right", "up", "down") * speed_px_s
	move_and_slide()
