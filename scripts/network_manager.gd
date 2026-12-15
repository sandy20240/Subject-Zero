extends Node
## Basic ENet session management for Subject Zero.
## This is the networking foundation; player spawning and race synchronization
## will be added in the next multiplayer stage.

signal session_started(as_host: bool, local_peer_id: int)
signal session_ended
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal connection_failed(error_code: int)
signal server_disconnected
signal status_changed(message: String)

const DEFAULT_PORT: int = 2456
const DEFAULT_MAX_PLAYERS: int = 4
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535
const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = 8

var is_host: bool = false
var is_networked: bool = false
var local_peer_id: int = 1
var _peer: ENetMultiplayerPeer


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## Starts an ENet server. max_players includes the host.
func host_game(port: int = DEFAULT_PORT, max_players: int = DEFAULT_MAX_PLAYERS) -> Error:
	if is_networked:
		return ERR_ALREADY_IN_USE
	if port < MIN_PORT or port > MAX_PORT:
		return ERR_INVALID_PARAMETER
	if max_players < MIN_PLAYERS or max_players > MAX_PLAYERS:
		return ERR_INVALID_PARAMETER

	var new_peer := ENetMultiplayerPeer.new()
	var error: Error = new_peer.create_server(port, max_players - 1)
	if error != OK:
		status_changed.emit("Could not host session (error %d)." % error)
		return error

	_peer = new_peer
	multiplayer.multiplayer_peer = _peer
	is_host = true
	is_networked = true
	local_peer_id = multiplayer.get_unique_id()
	status_changed.emit("Hosting on port %d." % port)
	session_started.emit(true, local_peer_id)
	return OK


## Connects to a host using its IP address or hostname.
func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	if is_networked:
		return ERR_ALREADY_IN_USE
	var target_address := address.strip_edges()
	if target_address.is_empty() or port < MIN_PORT or port > MAX_PORT:
		return ERR_INVALID_PARAMETER

	var new_peer := ENetMultiplayerPeer.new()
	var error: Error = new_peer.create_client(target_address, port)
	if error != OK:
		status_changed.emit("Could not start connection (error %d)." % error)
		return error

	_peer = new_peer
	multiplayer.multiplayer_peer = _peer
	is_host = false
	is_networked = true
	status_changed.emit("Connecting to %s:%d..." % [target_address, port])
	return OK


func disconnect_session() -> void:
	if not is_networked:
		return
	if _peer != null:
		_peer.close()
	_reset_session()
	session_ended.emit()
	status_changed.emit("Disconnected.")


## Returns the local peer and all peers currently known to this client.
func get_session_peer_ids() -> Array[int]:
	if not is_networked:
		return []
	var peer_ids: Array[int] = [multiplayer.get_unique_id()]
	for peer_id in multiplayer.get_peers():
		if not peer_ids.has(peer_id):
			peer_ids.append(peer_id)
	peer_ids.sort()
	return peer_ids


func _on_peer_connected(peer_id: int) -> void:
	peer_joined.emit(peer_id)
	status_changed.emit("Peer %d connected." % peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	peer_left.emit(peer_id)
	status_changed.emit("Peer %d disconnected." % peer_id)


func _on_connected_to_server() -> void:
	local_peer_id = multiplayer.get_unique_id()
	status_changed.emit("Connected to host.")
	session_started.emit(false, local_peer_id)


func _on_connection_failed() -> void:
	_reset_session()
	connection_failed.emit(ERR_CONNECTION_ERROR)
	status_changed.emit("Connection failed.")


func _on_server_disconnected() -> void:
	_reset_session()
	server_disconnected.emit()
	status_changed.emit("Host disconnected.")


func _reset_session() -> void:
	_peer = null
	is_host = false
	is_networked = false
	local_peer_id = 1
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
