class_name Action
extends Area2D

# What a strike did: nothing (the target is on our side), a hit, or a hit
# turned away by the target's shield.
enum Contact { NONE, HIT, BLOCKED }

@export var damage: float = 0.5

# An explosion: hurts both sides, the user's included, and shields don't
# stop it.
var blast: bool = false

var user: Actor
var actor_type: String

# Actors already struck by strike_overlapping, so each is hit only once.
var _struck: Array[Actor] = []


func activate(_u: Actor) -> void:
  pass


func deactivate(_u: Actor) -> void:
  pass


# Hits actor unless it's on our side or its shield turns us away. An actor
# still reeling from its last hit isn't hurt again, but still counts as
# touched, so projectiles stop on it.
func strike(actor: Actor) -> Contact:
  if actor.actor_type == actor_type and not blast:
    return Contact.NONE
  if not blast and actor.blocks(self):
    return Contact.BLOCKED
  if actor.current_state != actor.state_hurt:
    actor.hit(damage, position)
  return Contact.HIT


# Strikes every actor this action overlaps that it hasn't struck yet. Called
# each physics frame, so actors are hit whether they walk in, stand still,
# or the shape moves onto them.
func strike_overlapping() -> void:
  for body: Node2D in get_overlapping_bodies():
    var actor: Actor = body as Actor
    if actor == null or actor in _struck:
      continue
    _struck.append(actor)
    strike(actor)
