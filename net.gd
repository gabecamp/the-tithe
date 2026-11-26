extends Node
# Two-player transport: the ENet peer, the invite code and the connection state.
# Both players run Tailscale (user decision D3). An invite code is 12 hex characters: the host's Tailscale IPv4 (8)
# and the port it bound (4). Nothing here asks the router or any outside service for anything.

const PORT := 7777
const PORT_TRIES := 10
const HEX := "0123456789abcdef"
const NO_TAILSCALE := "Tailscale is not running on this PC, so there is no address to give your friend. Start Tailscale, sign in, and share this PC with your friend in Tailscale; then press Host again."

var peer: ENetMultiplayerPeer
var state := "idle"        # idle, hosting, connecting, connected, failed
var port := 0              # the port bound (host) or dialled (client)
var code := ""             # the invite code while hosting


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


# "private", "CGNAT" (100.64.0.0/10, the range Tailscale hands out) or "" for any other address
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


# This PC's Tailscale IPv4: from the adapter named Tailscale first, else any address in Tailscale's range. "" if none.
# ifaces is IP.get_local_interfaces() unless a test hands in its own list.
static func tailscale_ip(ifaces = null) -> String:
	var found := ""
	for i in (IP.get_local_interfaces() if ifaces == null else ifaces):
		var named := "tailscale" in (str(i.friendly) + str(i.name)).to_lower()
		for a in i.addresses:
			if a.is_valid_ip_address() and ip_class(a) == "CGNAT":
				if named:
					return a
				if found == "":
					found = a
	return found


# Binds 7777 or the next free port on ip (this PC's Tailscale address unless a test names one) and builds the code.
# With no Tailscale address nothing is bound and there is no code.
func host(preferred_port := PORT, ip := "") -> Dictionary:
	close()
	if ip == "":
		ip = tailscale_ip()
	if ip == "":
		return {"ok": false, "port": 0, "code": "", "message": NO_TAILSCALE}
	for p in range(preferred_port, preferred_port + PORT_TRIES):
		var e := ENetMultiplayerPeer.new()
		e.set_bind_ip(ip)   # only that address: on Tailscale, only the tailnet can knock
		if e.create_server(p, 2) == OK:   # the friend, plus room for a third to be told the game is full
			peer = e
			port = p
			break
	if peer == null:
		state = "failed"
		return {"ok": false, "port": 0, "code": "",
			"message": "Could not open a port (%d to %d are all in use)." % [preferred_port, preferred_port + PORT_TRIES - 1]}
	multiplayer.multiplayer_peer = peer
	state = "hosting"
	code = code_for(ip, port)
	return {"ok": true, "port": port, "code": code, "message": "Hosting on port %d." % port}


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
	if peer:
		peer.close()
		if multiplayer.multiplayer_peer == peer:
			multiplayer.multiplayer_peer = null
	peer = null
	state = "idle"
	port = 0
	code = ""
