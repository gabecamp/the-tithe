extends Node
# Net test modes, started by main.gd (the game is the parent node, g):
#   --net-selfcheck [--net-shots DIR]  parent: checks the invite code, runs a host and a client process over loopback,
#                              prints NETSELFCHECK OK or NETSELFCHECK FAIL: <first failed check>. With --net-shots the
#                              two children run in windows (no --headless) and each saves DIR/net_<role>.png
#   --net-selfcheck-host       child: hosts without UPnP, rigs the run for the client's turn, writes user://net_host.txt
#   --net-selfcheck-client C   child: joins code C, plays a scripted turn through the real input and buttons,
#                              writes user://net_client.txt
#   --host / --join C          by hand: a real two-player run (host with UPnP and print the code, or join a code)
#   --upnp-probe               the real router once: discover, map, read the address, delete the mapping

const HOST_FILE := "user://net_host.txt"
const CLIENT_FILE := "user://net_client.txt"
const PARENT_WAIT := 45000   # ms; longer than each child's report deadline
const REPORT_BY := 30000     # ms; a child reports by then whatever happened
const QUIT_AT := 60000       # ms; a child quits by itself even if nobody kills it
const SETTLE := 1500         # ms after the last action before the state is compared
const BAD_SENT := 9          # bad messages the client sends; the host must refuse every one

const Net := preload("res://net.gd")

var g                        # the game (main.gd)
var net: Net
var role := ""
var start := 0
var reported := false
var peer_t := -1
var res := {}
var shots := ""
# host: the rig for the client's turn
var fid := 0                 # the friend's peer id, once welcomed
var spawn := Vector2.ZERO
var scrap = null             # salvage kept in the friend's reach (and out of the host's) until they grab it
var scrap_last := Vector2.ZERO
var reeled := false
var reel_seen := false
var done_t := -1
var clock0 := 0.0
var menu_runs := false
var cap := {}                # the report, captured before the run is ended (AC3 is compared on it)
var post := 0                # host after the capture: end, cast off again, friend leaves, friend rejoins, host leaves
var post_t := 0
var line_d = null            # salvage on the friend's line when they leave: it must float free
var ticks_at_leave := 0
# client: the scripted turn
var step := 0
var step_t := 0
var join_t := -1
var pos0 := Vector2.ZERO
var moved := false
var rb0 := [0, 0]           # side-panel rebuilds and snapshots seen when the client goes idle


func _ready() -> void:
	start = Time.get_ticks_msec()
	g = get_parent()
	net = g.net
	var a := OS.get_cmdline_user_args()
	if "--net-shots" in a:
		shots = _arg(a, "--net-shots")
	if "--net-selfcheck" in a:
		_parent()
	elif "--net-selfcheck-host" in a:
		Engine.max_fps = 60
		role = "host"
		g.meta.unlocks = []   # the same start whatever this PC has unlocked (a test never saves meta)
		g.new_run()
		res = g.net_host(Net.PORT, false)   # loopback: the router is never touched
		res.code = net.code_for("127.0.0.1", res.port) if res.ok else ""
		_write(HOST_FILE, {"done": not res.ok, "ok": res.ok, "port": res.port, "code": res.code})
	elif "--net-selfcheck-client" in a:
		Engine.max_fps = 60
		role = "client"
		res = {"code": _arg(a, "--net-selfcheck-client")}
		res.ok = g.net_join(res.code)
	elif "--upnp-probe" in a:
		_probe()
	elif "--host" in a:
		net.upnp_done.connect(func(r): print("HOST ", r.message, ("\nHOST code " + r.code) if r.code != "" else ""))
		print("HOST ", g.net_host().message)
		multiplayer.peer_connected.connect(func(id): print("HOST friend joined (peer %d)" % id))
		multiplayer.peer_disconnected.connect(func(id): print("HOST friend left (peer %d)" % id))
	elif "--join" in a:
		print("JOIN connecting" if g.net_join(_arg(a, "--join")) else "JOIN bad code")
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
		_host_frame(t)
	else:
		_client_frame(t)


# ---------- host ----------

func _host_frame(t: int) -> void:
	if net.connected() and peer_t < 0:
		peer_t = t
	if fid == 0 and not g.players.is_empty():
		fid = g.players.keys()[0]
		g.rod = 0                  # bare hands, so the client's act key grabs
		g.res.wood += 2            # stock for the client's plank
		g.res.plank += 1           # and for the raft tile it places
		g.res.rope += 1
		g.spawn_t = 1.0e9          # nothing else drifts in to be grabbed instead
		g.debris.clear()
		var p: Dictionary = g.players[fid]
		spawn = p.pos
		# a fish already on the client's line, the strike zone the whole bar: the client's strike lands it
		p.fish_state = 2
		p.fish_t = 99.0
		p.marker_t = 0.0
		p.zone = 0.5
		p.zone_w = 1.0
		p.pending = "herring"
		scrap = {"p": spawn + Vector2(1.2, 0.0), "k": "scrap", "hook": false, "ghost": false}
		g.debris.append(scrap)
	if fid != 0 and g.players.has(fid) and scrap != null:
		var there: bool = g.debris.any(func(d): return is_same(d, scrap))
		if there and not scrap.hook:
			scrap.p = g.players[fid].pos + Vector2(1.2, 0.0)   # in the client's reach (1.9), out of the host's
		if there:
			scrap_last = scrap.p
		elif not reel_seen:
			reel_seen = true
			reeled = scrap_last.distance_to(g.players[fid].pos) < 0.8   # it came in to the client, not the host
	var friend_moved: bool = fid != 0 and g.players.has(fid) and g.players[fid].pos.distance_to(spawn) > 0.2
	var placed: bool = g.tiles.has(Vector2i(2, 1))
	var all_seen: bool = fid != 0 and _ids(g.hold).has("herring") and g.res.scrap >= 1 and placed and g.res.plank >= 1 \
		and friend_moved and g.rejected >= BAD_SENT
	if done_t < 0 and (all_seen or t > REPORT_BY - 3000):
		done_t = t
		g._menu()                  # D1: with a friend aboard, the host's menu does not stop the world
		clock0 = g.clock
	if done_t >= 0 and g.modal != null and t > done_t + 1000:
		menu_runs = g.clock > clock0
		g._close_modal()
	if done_t >= 0 and t > done_t + SETTLE and cap.is_empty():
		cap = {"done": true, "ok": res.ok, "port": res.port, "code": res.code,
			"connected": net.connected(), "peers": multiplayer.get_peers().size(), "friend": fid != 0,
			"friend_moved": friend_moved, "placed": placed, "reeled": reeled, "rejected": g.rejected, "alive": g.alive, "ticks": g.ticks,
			"menu_runs": menu_runs, "note": g._pause_note()}.merged(_state())
		post_t = t
		_png()
	if not cap.is_empty():
		_host_post(t)
	if not reported and t > REPORT_BY:
		_finish(HOST_FILE, cap if not cap.is_empty() else {"done": true, "ok": res.ok, "code": res.code})


func _host_post(t: int) -> void:
	# after the capture: the run ends on both, the host casts off again with the friend, the friend leaves (the host
	# plays on, their line let go), joins again mid-run, and then the host leaves
	match post:
		0:
			if t > post_t + 500:
				g._end("The test is over.")
				_post(t)
		1:
			if t > post_t + 600:
				g._restart()
				var p: Dictionary = g.players.get(fid, {})
				cap.friend_after_restart = p.get("pos", Vector2.INF) == g._fresh_player().pos and p.get("fish_state", -1) == 0
				line_d = {"p": Vector2(-3, 0), "k": "wood", "hook": true, "own": fid, "ct": 0.0, "cd": 99.0, "ghost": false}
				g.debris.append(line_d)   # on the friend's line, in the air, when they go
				_post(t)
		2:
			if g.players.is_empty():
				ticks_at_leave = g.ticks
				_post(t)
		3:
			if t > post_t + 300:
				cap.friend_gone_ok = g.alive and not line_d.hook and not line_d.has("own") and g.ticks > ticks_at_leave
				_post(t)
		4:
			if not g.players.is_empty():
				_post(t)
		5:
			if t > post_t + 1000:
				cap.run_id = g.run_id
				cap.rejoined = true
				_post(t)
				_finish(HOST_FILE, cap)
				get_tree().create_timer(0.5).timeout.connect(g.net_stop)   # the host leaves


func _post(t: int) -> void:
	post += 1
	post_t = t


# ---------- client ----------

func _client_frame(t: int) -> void:
	if join_t < 0 and not g.joined:   # never got aboard
		if (not res.ok or net.state == "failed" or t > 10000):
			_finish(CLIENT_FILE, {"done": true, "ok": res.ok, "code": res.code, "port": net.port,
				"connected": net.connected(), "state": net.state, "joined": false, "left": g.left_msg})
		return
	if join_t < 0:
		join_t = t
		step_t = t
	match step:
		0:   # strike: the rigged fish takes the strike key
			if g.snap_seq > 0 and g.fish_state == 2:
				_key(g.K("strike"))
				_next(t)
		1:   # the catch is in the shared hold; then grab with bare hands
			if _ids(g.hold).has("herring") and g.rod == 0:
				_key(g.K("act"))
				_next(t)
		2:   # the salvage came in; now pick a raft tile in the Workshop and click open water beside the raft
			if g.res.scrap >= 1 and g.res.plank >= 1 and g.res.rope >= 1:
				g._ws_place("tile")
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = true
				e.position = g.iso(Vector2(2, 1)) * g.SCALE
				g._unhandled_input(e)
				_next(t)
		3:   # the tile is down; now a button: make a plank in the tray
			if g.tiles.has(Vector2i(2, 1)) and g.res.wood >= 2:
				_key(KEY_ESCAPE)   # stop placing
				g._rebuild()
				g.tray.find_child("make_plank", true, false).emit_signal("pressed")
				_next(t)
		4:   # the plank was made; now walk down for 0.4 s (away from the host, so both avatars show)
			if g.res.plank >= 1:
				pos0 = g.pos
				_hold(g.K("down"), true)
				_next(t)
		5:
			if t > step_t + 400:
				_hold(g.K("down"), false)
				_next(t)
		6:   # the host's word on where we are; then bad messages, which the host must refuse
			if t > step_t + 500:
				moved = g.pos.distance_to(pos0) > 0.2
				g._s_act.rpc_id(1, "_pay_self", [])            # not on the list: would end the run
				g._s_act.rpc_id(1, "_make", ["gold"])           # no such recipe
				g._s_act.rpc_id(1, "_make", [7])                # wrong type
				g._s_act.rpc_id(1, "_make", ["plank", "plank"]) # wrong count
				g._s_act.rpc_id(1, "_cast", [Vector2(INF, 0.0)])
				g._s_act.rpc_id(1, "_cast", [Vector2(3.0, 0.0)])   # good aim, but no rod: a bite would be free stock
				g._s_act.rpc_id(1, "_place_at", ["tile", Vector2i(100000, 0)])
				g._s_act.rpc_id(1, 42, "x")
				g._s_move.rpc_id(1, "fast")
				rb0 = [g.rebuilds, g.snap_seq]   # from here on nothing the side panel shows changes
				_next(t)
		7:   # the state AC3 compares, taken before the host ends the run
			if t > step_t + SETTLE and t > join_t + 2000:
				cap = {"done": true, "ok": res.ok, "code": res.code, "port": net.port, "connected": net.connected(),
					"state": net.state, "joined": g.joined, "step": step, "ticks": g.ticks, "moved": moved,
					"seq": g.snap_seq, "note": g._pause_note(), "idle_rebuilds": g.rebuilds - rb0[0],
					"idle_snaps": g.snap_seq - rb0[1]}.merged(_state())
				_png()
				_next(t)
		8:   # the host's run ends: the end screen here too
			if not g.alive and g.modal != null:
				cap.saw_end = true
				_next(t)
		9:   # the host casts off again: this machine goes with it; then it leaves
			if g.alive and g.modal == null:
				cap.saw_new_run = true
				g._leave("The test leaves.")
				_next(t)
		10:   # and joins again, mid-run
			if t > step_t + 800:
				g.left_msg = ""
				g.net_join(res.code)
				_next(t)
		11:
			if g.joined and g.snap_seq > 0 and t > step_t + 500:
				cap.rejoin_run = g.run_id   # the host's counter, not this machine's own
				cap.rejoin_tiles = g.tiles.size()
				_next(t)
		12:  # the host leaves: back to the title, with a message
			if g.left_msg != "":
				cap.host_gone = g.left_msg
				cap.role_after = g.net_role
				_finish(CLIENT_FILE, cap)
	if not reported and t > REPORT_BY:
		_finish(CLIENT_FILE, cap if not cap.is_empty() else {"done": true, "ok": res.ok, "code": res.code, "port": net.port,
			"connected": net.connected(), "state": net.state, "joined": g.joined, "step": step, "ticks": g.ticks}.merged(_state()))


func _next(t: int) -> void:
	step += 1
	step_t = t


func _key(k: int) -> void:
	# a key press through the game's own input handler, as a player's would arrive
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.pressed = true
	g._unhandled_input(e)


func _hold(k: int, down: bool) -> void:
	# a held walk key: the game reads the real key state
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


# ---------- both ----------

func _state() -> Dictionary:
	# what AC3 compares, plus what this machine drew the other player with
	return {"tiles": g.tiles.size(), "res": g.res, "debt": g.debt, "hold": _ids(g.hold),
		"other_tex": g.other_tex, "other_draws": g.other_draws}


func _ids(h: Array) -> Array:
	return h.map(func(f): return f.id)


func _finish(path: String, d: Dictionary) -> void:
	reported = true
	_write(path, d)


func _png() -> void:
	# with --net-shots: this window as it is, both players aboard (and the client's menu, to read its wording)
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	g.get_viewport().get_texture().get_image().save_png(shots.path_join("net_%s.png" % role))
	if role == "client":
		g._menu()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		g.get_viewport().get_texture().get_image().save_png(shots.path_join("net_client_menu.png"))
		if g.alive:
			g._close_modal()   # the menu (not an end screen that has come in meanwhile)


# ---------- parent ----------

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
	var base := ["--headless"] if shots == "" else ["--audio-driver", "Dummy", "--resolution", "1280x720"]
	if OS.has_feature("editor"):
		base += ["--path", ProjectSettings.globalize_path("res://")]
	base.append("--")
	var extra := [] if shots == "" else ["--net-shots", shots]
	var hp := OS.create_process(exe, base + ["--net-selfcheck-host"] + extra)
	var cp := -1
	var h := {}
	var c := {}
	# blocking on purpose: no frames pass, so --quit-after cannot end the wait early
	while Time.get_ticks_msec() - start < PARENT_WAIT and hp > 0:
		h = _read(HOST_FILE)
		c = _read(CLIENT_FILE)
		if cp == -1 and h.get("code", "") != "":
			cp = OS.create_process(exe, base + ["--net-selfcheck-client", h.code] + extra)
			if cp <= 0:
				break
		if h.get("done", false) and c.get("done", false):
			break
		OS.delay_msec(100)
	for pid in [hp, cp]:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	print("NETSELFCHECK host ", h)
	print("NETSELFCHECK client ", c)
	var solo := "The game is paused while this is open."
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
		["host_welcomed_friend", h.get("friend", false)],
		["client_welcomed", c.get("joined", false)],
		["client_never_ticks", int(c.get("ticks", -1)) == 0],
		["host_ticks", int(h.get("ticks", 0)) > 0],
		["ac4_host_hold_has_client_catch", h.get("hold", []).has("herring")],
		["ac4_client_sees_shared_hold", c.get("hold", []).has("herring")],
		["client_grab_collects", int(h.get("res", {}).get("scrap", 0)) >= 1],
		["client_grab_reels_to_client", h.get("reeled", false)],
		["client_click_places_tile", h.get("placed", false)],
		["client_button_makes_plank", int(h.get("res", {}).get("plank", 0)) >= 1],
		["client_moves_on_host", h.get("friend_moved", false)],
		["client_sees_own_move", c.get("moved", false)],
		["client_panel_quiet_on_snapshots", int(c.get("idle_snaps", 0)) >= 5 and int(c.get("idle_rebuilds", -1)) == 0],
		["bad_messages_refused", int(h.get("rejected", 0)) >= BAD_SENT and h.get("alive", false)
			and int(h.get("res", {}).get("plank", 0)) == 1],
		["ac3_tiles_match", _same(h, c, "tiles")],
		["ac3_res_match", _same(h, c, "res")],
		["ac3_debt_match", _same(h, c, "debt")],
		["ac3_hold_match", _same(h, c, "hold")],
		["ac5_host_draws_other_bald", h.get("other_tex", "") == "pirate_bald_player" and int(h.get("other_draws", 0)) > 0],
		["ac5_client_draws_other_bald", c.get("other_tex", "") == "pirate_bald_player" and int(c.get("other_draws", 0)) > 0],
		["d1_world_runs_with_host_menu", h.get("menu_runs", false)],
		["d1_menu_wording", h.get("note", solo) != solo and c.get("note", solo) != solo],
		["end_screen_on_client", c.get("saw_end", false)],
		["new_run_carries_friend", c.get("saw_new_run", false) and h.get("friend_after_restart", false)],
		["client_gone_host_plays_on", h.get("friend_gone_ok", false)],
		["rejoin_mid_run_gets_state", h.get("rejoined", false) and c.get("rejoin_run", -1) == h.get("run_id", -2)],
		["host_gone_client_to_title", "closed" in str(c.get("host_gone", "")) and c.get("role_after", "x") == ""],
	]
	for k in checks:
		if not k[1]:
			print("NETSELFCHECK FAIL: ", k[0])
			get_tree().quit()
			return
	print("NETSELFCHECK OK")
	get_tree().quit()


func _same(h: Dictionary, c: Dictionary, k: String) -> bool:
	# both reported k, with the same value (as JSON read it back on both sides)
	return h.has(k) and c.has(k) and JSON.stringify(h[k]) == JSON.stringify(c[k])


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
