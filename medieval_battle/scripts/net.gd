extends Node
# Автозагрузка "Net": режим игры, настройки матча и сетевые вызовы (RPC).

const PORT := 24567

var mode: String = "solo"   # solo / host / client
var my_team: int = 0        # 0 = левая сторона (хост), 1 = правая (гость)
var map_id: int = 0
var campaign := false
var custom_city:=PackedByteArray()
var sandbox_limit:=0
var sandbox_engines:=4
var scenario := 0
var map_seed: int = 1
var difficulty: int = 1     # 0 лёгкий, 1 средний, 2 сложный
var battle: Node = null

signal client_joined
signal joined
signal join_failed


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_gone)
	multiplayer.connected_to_server.connect(func(): joined.emit())
	multiplayer.connection_failed.connect(func(): join_failed.emit())
	multiplayer.server_disconnected.connect(func(): _on_peer_gone(1))


func host_game() -> int:
	close()
	var p := ENetMultiplayerPeer.new()
	var err: int = p.create_server(PORT, 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	mode = "host"
	my_team = 0
	return OK


func join_game(ip: String) -> int:
	close()
	var p := ENetMultiplayerPeer.new()
	var err: int = p.create_client(ip, PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	mode = "client"
	my_team = 1
	return OK


func close() -> void:
	campaign=false
	custom_city.clear()
	scenario=0
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	mode = "solo"
	my_team = 0


func send_cmd(cmd: Dictionary) -> void:
	if mode == "client":
		r_cmd.rpc_id(1, cmd)


func _on_peer_connected(_id: int) -> void:
	if mode == "host":
		client_joined.emit()


func _on_peer_gone(_id: int) -> void:
	if battle != null and is_instance_valid(battle):
		battle.on_disconnect()


@rpc("authority", "call_remote", "reliable")
func r_start(m: int, s: int, d: int, match_mode:int, cells:PackedByteArray, limit:int, engines:int) -> void:
	scenario=match_mode
	custom_city=cells
	sandbox_limit=limit
	sandbox_engines=engines
	map_id = m
	map_seed = s
	difficulty = d
	mode = "client"
	my_team = 1
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


@rpc("any_peer", "call_remote", "reliable")
func r_cmd(cmd: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if battle != null and is_instance_valid(battle):
		battle.on_remote_cmd(cmd)


@rpc("authority", "call_remote", "unreliable")
func r_snap(data: PackedFloat32Array,owner: int,camp: Vector2,broken: bool,captured: int,lost: int, city_state:Dictionary) -> void:
	if battle != null and is_instance_valid(battle):
		battle.on_snapshot(data,owner,camp,broken,captured,lost,city_state)


@rpc("authority", "call_remote", "reliable")
func r_phase(phase: int, winner: int) -> void:
	if battle != null and is_instance_valid(battle):
		battle.on_phase(phase, winner)


@rpc("authority", "call_remote", "unreliable")
func r_fx(kind: int, a: Vector2, b: Vector2) -> void:
	if battle != null and is_instance_valid(battle):
		battle.on_fx(kind, a, b)
