extends Node
# Net test modes, started by main.gd:
#   --net-selfcheck            parent: checks the invite code, runs a host and a client process over loopback,
#                              prints NETSELFCHECK OK or NETSELFCHECK FAIL: <first failed assertion>
#   --net-selfcheck-host       child: hosts without UPnP, writes user://net_host.txt
#   --net-selfcheck-client C   child: joins code C, writes user://net_client.txt
#   --host / --join C          by hand: host with UPnP and print the code, or join a code
#   --upnp-probe               the real router once: discover, map, read the address, delete the mapping

const HOST_FILE := "user://net_host.txt"
const CLIENT_FILE := "user://net_client.txt"
const PARENT_WAIT := 20000   # ms; longer than each child's report deadline
const QUIT_AT := 30000       # ms; a child quits by itself even if nobody kills it

const Net := preload("res://net.gd")

var net: Net
var role := ""
var start := 0
var reported := false
var peer_t := -1
var res := {}


func _ready() -> void:
	start = Time.get_ticks_msec()
	net = Net.new()
	add_child(net)
	var a := OS.get_cmdline_user_args()
	if "--net-selfcheck" in a:
		_parent()
	elif "--net-selfcheck-host" in a:
		Engine.max_fps = 60
		role = "host"
		res = net.host(Net.PORT, false)   # loopback: the router is never touched
		res.code = net.code_for("127.0.0.1", res.port) if res.ok else ""
		_write(HOST_FILE, {"done": not res.ok, "ok": res.ok, "port": res.port, "code": res.code})
	elif "--net-selfcheck-client" in a:
		Engine.max_fps = 60
		role = "client"
		res = {"code": _arg(a, "--net-selfcheck-client")}
		res.ok = net.join(res.code)
	elif "--upnp-probe" in a:
		_probe()
	elif "--host" in a:
		net.upnp_done.connect(func(r): print("HOST ", r.message, ("\nHOST code " + r.code) if r.code != "" else ""))
		print("HOST ", net.host().message)
		multiplayer.peer_connected.connect(func(id): print("HOST friend joined (peer %d)" % id))
		multiplayer.peer_disconnected.connect(func(id): print("HOST friend left (peer %d)" % id))
	elif "--join" in a:
		print("JOIN connecting" if net.join(_arg(a, "--join")) else "JOIN bad code")
		multiplayer.connected_to_server.connect(func(): print("JOIN connected"))
		multiplayer.connection_failed.connect(func(): print("JOIN could not reach the host"))
		multiplayer.server_disconnected.connect(func(): print("JOIN host closed the game"))


func _process(_dt: float) -> void:
	if role == "":
		return
	var t := Time.get_ticks_msec() - start
	if t > QUIT_AT:
		get_tree().quit()
	if reported:
		return
	if role == "host":
		if net.connected() and peer_t < 0:
			peer_t = t
		if (peer_t >= 0 and t - peer_t > 1000) or t > 10000:
			reported = true
			_write(HOST_FILE, {"done": true, "ok": res.ok, "port": res.port, "code": res.code,
				"connected": net.connected(), "peers": multiplayer.get_peers().size()})
	elif net.state in ["connected", "failed"] or not res.ok or t > 8000:
		reported = true   # stays connected afterwards, so the host still counts it; the parent kills both
		_write(CLIENT_FILE, {"done": true, "ok": res.ok, "code": res.code, "port": net.port,
			"connected": net.connected(), "state": net.state})


func _parent() -> void:
	var fail := _pure_checks()
	if fail != "":
		print("NETSELFCHECK FAIL: ", fail)
		get_tree().quit()
		return
	for f in [HOST_FILE, CLIENT_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var exe := OS.get_executable_path()
	var base := ["--headless"]
	if OS.has_feature("editor"):
		base += ["--path", ProjectSettings.globalize_path("res://")]
	base.append("--")
	var hp := OS.create_process(exe, base + ["--net-selfcheck-host"])
	var cp := -1
	var h := {}
	var c := {}
	# blocking on purpose: no frames pass, so --quit-after cannot end the wait early
	while Time.get_ticks_msec() - start < PARENT_WAIT and hp > 0:
		h = _read(HOST_FILE)
		c = _read(CLIENT_FILE)
		if cp == -1 and h.get("code", "") != "":
			cp = OS.create_process(exe, base + ["--net-selfcheck-client", h.code])
			if cp <= 0:
				break
		if h.get("done", false) and c.get("done", false):
			break
		OS.delay_msec(100)
	for pid in [hp, cp]:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	print("NETSELFCHECK host ", h, " client ", c)
	var checks := [
		["host_started", hp > 0],
		["host_ready", h.get("code", "") != ""],
		["client_started", cp > 0],
		["client_reported", c.get("done", false)],
		["client_code_valid", c.get("ok", false)],
		["client_connected", c.get("connected", false)],
		["host_reported", h.get("done", false)],
		["host_connected", h.get("connected", false)],
		["host_one_peer", int(h.get("peers", 0)) == 1],
	]
	for k in checks:
		if not k[1]:
			print("NETSELFCHECK FAIL: ", k[0])
			get_tree().quit()
			return
	print("NETSELFCHECK OK")
	get_tree().quit()


func _pure_checks() -> String:
	for v in [["127.0.0.1", 7777], ["203.0.113.9", 65535], ["8.8.4.4", 1], ["255.255.255.254", 7786]]:
		var code: String = net.code_for(v[0], v[1])
		var d: Dictionary = net.decode(code)
		if code.length() != 12 or not d.ok or d.ip != v[0] or d.port != v[1]:
			return "code_roundtrip %s:%d" % v
		if not net.decode(code.to_upper()).ok:
			return "code_upper_case"
	for bad in ["", "7f0000011e6", "7f0000011e610", "7f00000g1e61", "+7f000011e61", "0x7f00001e61", "7f0000010000", "000000001e61"]:
		if net.decode(bad).ok:
			return "bad_code_rejected '%s'" % bad
	var cls := {"10.1.2.3": "private", "172.16.0.1": "private", "172.31.9.9": "private", "172.32.0.1": "",
		"192.168.1.1": "private", "100.64.0.1": "CGNAT", "100.127.255.1": "CGNAT", "100.128.0.1": "", "203.0.113.9": ""}
	for ip in cls:
		if Net.ip_class(ip) != cls[ip]:
			return "ip_class " + ip
	if Net.mask("203.0.113.9") != "203.x.x.x" or Net.mask("2001:db8::1") != "(hidden)":
		return "mask"
	return ""


func _probe() -> void:
	var r: Dictionary = net.upnp_open(Net.PORT)
	for s in r.steps:
		print("UPNP ", s[0], ": ", s[1], " ", Net.upnp_name(s[1]))
	if r.mapped:
		print("UPNP query_external_address (no result code): ", Net.mask(r.external))
		var e: int = r.upnp.delete_port_mapping(r.mapped, "UDP")
		print("UPNP delete_port_mapping UDP %d: %d %s" % [r.mapped, e, Net.upnp_name(e)])
		if e != UPNP.UPNP_RESULT_SUCCESS:
			print("UPNP PROBE FAILED: could not remove the mapping, UDP port %d is still open on the router" % r.mapped)
			get_tree().quit()
			return
	if r.ok:
		print("UPNP PROBE OK: port %d UDP opened and closed again, external %s" % [Net.PORT, Net.mask(r.external)])
	elif "CGNAT" in r.why:
		print("UPNP PROBE CGNAT: ", r.why)
	else:
		print("UPNP PROBE FAILED: ", r.why)
	get_tree().quit()


func _arg(a: PackedStringArray, flag: String) -> String:
	var i := a.find(flag) + 1
	return a[i] if i < a.size() else ""


func _write(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}
