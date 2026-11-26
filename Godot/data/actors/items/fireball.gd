extends "res://data/actors/items/rok.gd"
## A fireball, spat by the spitter. It works like the Octorok's rock (popping
## off what it hits, turned back by a shield), but it's aimed straight at
## the player rather than along its user's facing, and it flies over walls.

## Seconds per frame of its flicker.
const FLICKER_TIME: float = 0.1


func _process(_delta: float) -> void:
  sprite.frame = int(Time.get_ticks_msec() / (FLICKER_TIME * 1000)) % sprite.hframes


func activate(u: Actor) -> void:
  super.activate(u)
  var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
  if player:
    var aim: Vector2 = player.global_position - user.global_position
    if aim != Vector2.ZERO:
      velocity = aim.normalized() * speed


func _aim_at_other_side() -> void:
  super._aim_at_other_side()
  set_collision_mask_value(1, false)
