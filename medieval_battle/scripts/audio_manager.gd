extends Node

const BATTLE_TRACK := "res://audio/battle_theme.ogg"
const FRONT_TRACK := "res://audio/loading_theme.ogg"

var battle_player: AudioStreamPlayer
var front_player: AudioStreamPlayer
var enabled := true
var clashes: Array[AudioStreamPlayer2D] = []
var clash_cursor := 0


func _ready() -> void:
	battle_player = _make_player(BATTLE_TRACK, -5.0, true)
	front_player = _make_player(FRONT_TRACK, -9.0, true)
	for i in 4:
		var effect := AudioStreamPlayer2D.new()
		effect.stream = load("res://audio/clash_%d.ogg" % i)
		effect.max_distance = 760.0
		effect.attenuation = 1.75
		effect.panning_strength = 0.65
		add_child(effect)
		clashes.append(effect)


func _make_player(path: String, volume: float, loop: bool) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var track := load(path) as AudioStreamOggVorbis
	track.loop = loop
	player.stream = track
	player.volume_db = volume
	add_child(player)
	return player


func set_music(on: bool) -> void:
	enabled = on
	if on:
		start_front_music()
	else:
		stop_front_music()
		stop_battle()


func start_front_music() -> void:
	if enabled and not front_player.playing:
		front_player.play()


func stop_front_music() -> void:
	if is_instance_valid(front_player):
		front_player.stop()


func start_battle() -> void:
	stop_front_music()
	if enabled and not battle_player.playing:
		battle_player.play()


func play_clash(where: Vector2, zoom_level: float) -> void:
	if not enabled or not battle_player.playing:
		return
	var effect: AudioStreamPlayer2D = clashes[clash_cursor]
	clash_cursor = (clash_cursor + 1) % clashes.size()
	effect.position = where
	effect.volume_db = -13.0 + clampf(inverse_lerp(0.52, 1.25, zoom_level), 0.0, 1.0) * 7.0
	effect.play()


func stop_battle() -> void:
	for effect in clashes:
		effect.stop()
	if is_instance_valid(battle_player):
		battle_player.stop()
