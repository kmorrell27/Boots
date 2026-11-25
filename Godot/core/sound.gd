extends Node

var playing: Dictionary = { }
var index: int = 0


func play(sound: AudioStream) -> int:
  var id: int = index
  index += 1
  var audio: AudioStreamPlayer = AudioStreamPlayer.new()
  audio.stream = sound
  audio.volume_db = -25
  audio.finished.connect(_on_finish.bind(id))
  add_child(audio)
  audio.play()
  playing[id] = audio
  return id


# Safe to call on a sound that has already finished.
func stop(id: int) -> void:
  if not playing.has(id):
    return
  var audio: AudioStreamPlayer = playing[id]
  audio.stop()
  _on_finish(id)


func _on_finish(id: int) -> void:
  var audio: AudioStreamPlayer = playing.get(id)
  playing.erase(id)
  if audio:
    audio.queue_free()
