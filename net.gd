extends Node
# Two-player transport: the ENet peer, the UPnP mapping, the invite code and the connection state.
# An invite code is 12 hex characters: the host's public IPv4 (8) and the port it bound (4).
# UPnP blocks, so it runs on a thread and comes back with call_deferred; upnp_done carries the final host result.

signal upnp_done(result: Dictionary)   # {ok, port, code, upnp_ok, message}

const PORT := 7777
const PORT_TRIES := 10
const HEX := "0123456789abcdef"

var peer: ENetMultiplayerPeer
var state := "idle"        # idle, hosting, connecting, connected, failed
var port := 0              # the port bound (host) or dialled (client)
var code := ""             # the invite code, once the public address is known
var _thread: Thread
var _upnp: UPNP            # kept only while our mapping exists
var _mapped := 0           # the port we mapped, 0 when none


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peers)
	multiplayer.peer_disconnected.connect(_on_peers)
	multiplayer.connected_to_server.connect(func(): state = "connected")
	multiplayer.connection_failed.connect(func(): state = "failed")
	multiplayer.server_disconnected.connect(func(): state = "failed")


func _on_peers(_id: int) -> void:
	if is_host():
		state = "connected" if multiplayer.get_peers().size() > 0 else "hosting"


func _exit_tree() -> void:
	close()


func is_host() -> bool:
	return peer != null and multiplayer.multiplayer_peer == peer and multiplayer.is_server()


func connected() -> bool:
	return state == "connected"


func code_for(ip: String, p: int) -> String:
	var o := ip.split(".")
	return "%02x%02x%02x%02x%04x" % [int(o[0]), int(o[1]), int(o[2]), int(o[3]), p]


func decode(c: String) -> Dictionary:
	var bad := {"ok": false, "ip": "", "port": 0}
	c = c.strip_edges().to_lower()
	if c.length() != 12:
		return bad
	for ch in c:
		if not ch in HEX:
			return bad
	var p := c.substr(8, 4).hex_to_int()
	if p < 1 or p > 65535:
		return bad
	var o := []
	for i in 4:
		o.append(c.substr(i * 2, 2).hex_to_int())
	if o[0] == 0:
		return bad   # 0.x.x.x is not a host anyone can reach
	return {"ok": true, "ip": "%d.%d.%d.%d" % o, "port": p}


# "private", "CGNAT" or "" for an address the internet can reach
static func ip_class(ip: String) -> String:
	var o := ip.split(".")
	if o.size() != 4:
		return "invalid"
	var a := int(o[0])
	var b := int(o[1])
	if a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168):
		return "private"
	if a == 100 and b >= 64 and b <= 127:
		return "CGNAT"
	if a == 0 or a == 127 or (a == 169 and b == 254):
		return "invalid"
	return ""


static func mask(ip: String) -> String:
	if ip == "":
		return "(none)"
	return ip.get_slice(".", 0) + ".x.x.x" if ip.is_valid_ip_address() and ip.split(".").size() == 4 else "(hidden)"


static func upnp_name(r: int) -> String:
	for n in ClassDB.class_get_enum_constants("UPNP", "UPNPResult"):
		if ClassDB.class_get_integer_constant("UPNP", n) == r:
			return n
	return str(r)


# Binds 7777 or the next free port. With use_upnp the result is pending: upnp_done follows with the code.
func host(preferred_port := PORT, use_upnp := true) -> Dictionary:
	close()
	for p in range(preferred_port, preferred_port + PORT_TRIES):
		var e := ENetMultiplayerPeer.new()
		if e.create_server(p, 1) == OK:   # one client: two players
			peer = e
			port = p
			break
	if peer == null:
		state = "failed"
		return {"ok": false, "port": 0, "code": "", "upnp_ok": false, "pending": false,
			"message": "Could not open a port (%d to %d are all in use)." % [preferred_port, preferred_port + PORT_TRIES - 1]}
	multiplayer.multiplayer_peer = peer
	state = "hosting"
	if not use_upnp:
		return {"ok": true, "port": port, "code": "", "upnp_ok": false, "pending": false, "message": "Hosting without UPnP."}
	_thread = Thread.new()
	_thread.start(upnp_open.bind(port, _thread))
	return {"ok": true, "port": port, "code": "", "upnp_ok": false, "pending": true, "message": "Opening the port…"}


func join(c: String) -> bool:
	close()
	var d := decode(c)
	if not d.ok:
		return false
	peer = ENetMultiplayerPeer.new()
	if peer.create_client(d.ip, d.port) != OK:
		peer = null
		state = "failed"
		return false
	port = d.port
	multiplayer.multiplayer_peer = peer
	state = "connecting"
	return true


func close() -> void:
	if _thread and _thread.is_started():
		_keep(_thread.wait_to_finish())   # the deferred finish that follows sees no thread and does nothing
	_thread = null
	if _mapped:
		_upnp.delete_port_mapping(_mapped, "UDP")
	_mapped = 0
	_upnp = null
	if peer:
		peer.close()
		if multiplayer.multiplayer_peer == peer:
			multiplayer.multiplayer_peer = null
	peer = null
	state = "idle"
	port = 0
	code = ""


# Runs on the worker thread (and straight from --upnp-probe). Discovers, maps UDP p, reads the external address.
# Returns every step's UPnP result code. A mapping made for an unusable address is removed by _keep (or the probe).
func upnp_open(p: int, worker: Thread = null) -> Dictionary:
	var r := {"ok": false, "upnp": null, "mapped": 0, "external": "", "lan": "", "why": "", "steps": []}
	var u := UPNP.new()
	var e := u.discover(2000, 2, "InternetGatewayDevice")
	r.steps.append(["discover", e])
	var gw: UPNPDevice = u.get_gateway()
	if gw:
		r.lan = gw.igd_our_addr
	if e != UPNP.UPNP_RESULT_SUCCESS or gw == null or not gw.is_valid_gateway():
		r.why = "no usable UPnP router was found (%s)" % upnp_name(e if e != UPNP.UPNP_RESULT_SUCCESS else UPNP.UPNP_RESULT_INVALID_GATEWAY)
	else:
		e = u.add_port_mapping(p, p, "The Tithe", "UDP", 0)
		r.steps.append(["add_port_mapping UDP %d" % p, e])
		if e != UPNP.UPNP_RESULT_SUCCESS:
			r.why = "the router refused to open the port (%s)" % upnp_name(e)
		else:
			r.upnp = u
			r.mapped = p
			r.external = u.query_external_address()   # returns only a string, no result code
			var k := ip_class(r.external) if r.external.is_valid_ip_address() else "invalid"
			if k == "private":
				r.why = "the router's own public address is private (%s): there is a second router in front of it (double NAT)" % mask(r.external)
			elif k == "CGNAT":
				r.why = "the internet provider uses carrier-grade NAT (CGNAT, %s): a direct connection cannot reach this PC" % mask(r.external)
			elif k != "":
				r.why = "the router gave no usable public address"
			else:
				r.ok = true
	if worker:
		_upnp_finished.call_deferred(worker)
	return r


func _upnp_finished(worker: Thread) -> void:
	if worker != _thread:
		return   # close() already joined it, or a newer host() replaced it
	var r: Dictionary = _thread.wait_to_finish()
	_thread = null
	_keep(r)
	if r.ok:
		code = code_for(r.external, port)
		upnp_done.emit({"ok": true, "port": port, "code": code, "upnp_ok": true,
			"message": "Port %d is open. Give your friend the code." % port})
		return
	var lan: String = r.lan if r.lan != "" else _lan_ip()
	upnp_done.emit({"ok": true, "port": port, "code": "", "upnp_ok": false, "message":
		("UPnP could not open the port: %s.\nTo let a friend in, open your router's settings and forward UDP port %d "
		+ "to this PC (%s). Without UPnP the game cannot learn your public address, so it shows no invite code.") % [r.why, port, lan]})


# Keeps the mapping a finished worker made, or removes it if the address was unusable.
func _keep(r: Dictionary) -> void:
	if r.mapped and r.ok:
		_upnp = r.upnp
		_mapped = r.mapped
	elif r.mapped:
		r.upnp.delete_port_mapping(r.mapped, "UDP")


static func _lan_ip() -> String:
	# virtual adapters (WSL, Hyper-V, VirtualBox) hold private addresses too: skip them, home ranges first
	var found := []
	for i in IP.get_local_interfaces():
		var n: String = i.friendly.to_lower()
		if "vethernet" in n or "virtual" in n or "vmware" in n:
			continue
		for a in i.addresses:
			if not ":" in a and ip_class(a) == "private":
				found.append(a)
	for prefix in ["192.168.", "10.", "172."]:
		for a in found:
			if a.begins_with(prefix):
				return a
	return "this PC's local address"
