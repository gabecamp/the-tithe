extends Node
# Net test modes, started by main.gd (the game is the parent node, g):
#   --net-selfcheck [--net-shots DIR]  parent: checks the invite code, runs a host and a client process over loopback,
#                              then a second pair through the title's lobby (T6) and the save guard (T7), and prints
#                              NETSELFCHECK OK or NETSELFCHECK FAIL: <first failed check>. With --net-shots the
#                              two children run in windows (no --headless) and each saves DIR/net_<role>.png
#   --net-selfcheck-host       child: hosts on 127.0.0.1, rigs the run for the client's turn, writes user://net_host.txt
#   --net-selfcheck-client C   child: joins code C, plays a scripted turn through the real input and buttons,
#                              writes user://net_client.txt
#   --net-lobby-host           child: Host on the title (this PC's Tailscale address, or 127.0.0.1 without one),
#                              waits on the code screen, then the pause menu's code and Stop hosting
#   --net-lobby-client C       child: Join on the title, types C into the field and presses Connect; then, aboard,
#                              New run, Save and Save and quit, which must leave the host's save as it was
#   --host / --join C          by hand: a real two-player run (host on Tailscale and print the code, or join a code)
# Every net mode saves the run to a scratch file (main.gd _run_path), never user://run.json.

const HOST_FILE := "user://net_host.txt"
const CLIENT_FILE := "user://net_client.txt"
const LHOST_FILE := "user://net_lobby_host.txt"
const LCLIENT_FILE := "user://net_lobby_client.txt"
const THIRD_FILE := "user://net_lobby_third.txt"
const PARENT_WAIT := 45000   # ms per pair; longer than each child's report deadline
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
		res = g.net_host(Net.PORT, "127.0.0.1")   # loopback
		_write(HOST_FILE, {"done": not res.ok, "ok": res.ok, "port": res.port, "code": res.code})
	elif "--net-selfcheck-client" in a:
		Engine.max_fps = 60
		role = "client"
		res = {"code": _arg(a, "--net-selfcheck-client")}
		res.ok = g.net_join(res.code)
	elif "--net-lobby-host" in a:
		Engine.max_fps = 60
		role = "lhost"
		g.meta.unlocks = []
		cap.ts = Net.tailscale_ip() != ""
		if not cap.ts:
			g.host_ip = "127.0.0.1"
		g._title()
		_press("Host")   # the title's button: carries on the saved run (the parent's scratch "host save")
		cap.merge({"hosting": g.net_role == "host", "lobby": _lobby("lobby"), "day": g.day, "code_shown": _shown(net.code),
			"host_btn_h": _min_btn_h()})
		res = {"ticks0": g.ticks}
		_write(LHOST_FILE, {"code": net.code, "ok": cap.hosting})
	elif "--net-lobby-client" in a:
		Engine.max_fps = 60
		role = "lclient"
		res = {"code": _arg(a, "--net-lobby-client")}
		g.connect_wait = 2.0   # the unreachable code below gives up sooner than a player's would
		g._title()
	elif "--net-lobby-third" in a:
		Engine.max_fps = 60
		role = "third"
		res = {"code": _arg(a, "--net-lobby-third")}
		g._title()
	elif "--host" in a:
		var r: Dictionary = g.net_host()
		print("HOST ", r.message, ("\nHOST code " + r.code.to_upper()) if r.ok else "")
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
	elif role == "client":
		_client_frame(t)
	elif role == "lhost":
		_lhost_frame(t)
	elif role == "third":
		_third_frame(t)
	else:
		_lclient_frame(t)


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
	var real := _real_hashes()   # the player's own save and settings: no part of this may change them
	var r := _pair(["--net-selfcheck-host"], "--net-selfcheck-client", HOST_FILE, CLIENT_FILE, shots != "")
	var h: Dictionary = r[0]
	var c: Dictionary = r[1]
	var hp: int = r[2]
	var cp: int = r[3]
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
	if _failed(checks):
		return
	# the lobby pair. The parent writes a "host save" to the scratch run file first (the host's Host carries it on);
	# pair one is over, so its host's death (which deletes the run file) cannot race this
	var scratch: String = g._run_path()
	if scratch == g.RUN_SAVE:
		_failed([["scratch_run_path", false]])
		return
	g.day = 3
	var wrote: bool = g._save_run_file()
	var sum0 := FileAccess.get_sha256(scratch)
	r = _pair(["--net-lobby-host"], "--net-lobby-client", LHOST_FILE, LCLIENT_FILE, false, "--net-lobby-third")
	var lh: Dictionary = r[0]
	var lc: Dictionary = r[1]
	var third := _read(THIRD_FILE)
	var sum1 := FileAccess.get_sha256(scratch)
	var ts: bool = lh.get("ts", false)
	for f in [LHOST_FILE, LCLIENT_FILE, THIRD_FILE, scratch]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))   # the host's file holds the code
	lh.erase("code")   # never printed: on Tailscale it holds this PC's address
	print("NETSELFCHECK lobby host ", lh)
	print("NETSELFCHECK lobby client ", lc)
	checks = [
		["lobby_host_started", r[2] > 0 and lh.get("done", false)],
		["lobby_client_started", r[3] > 0 and lc.get("done", false)],
		["t6_host_button_hosts", lh.get("hosting", false) and lh.get("lobby", false) and lh.get("code_shown", false)],
		["t6_host_carries_on_saved_run", wrote and int(lh.get("day", 0)) == 3],
		["t6_world_still_in_lobby_alone", int(lh.get("alone_ticks", -1)) == 0],
		["t6_join_screen_focused", lc.get("join_screen", false)],
		["t6_game_keys_typed_not_played", lc.get("keys_quiet", false) and lc.get("unfocused_bj_stay", false)],
		["t6_buttons_44px", float(lh.get("host_btn_h", 0)) >= 44.0 and float(lc.get("join_btn_h", 0)) >= 44.0
			and float(lc.get("title_btn_h", 0)) >= 44.0],
		["t6_bad_code_error", lc.get("bad_code_error", false)],
		["t6_esc_in_field_goes_back", lc.get("esc_in_field", false)],
		["t6_connecting_shown", lc.get("busy", false)],
		["t6_back_cancels_connecting", lc.get("back_cancels", false)],
		["t6_unreachable_error", lc.get("unreachable_error", false)],
		["ac1_typed_code_and_connect", lc.get("typed", false) and lc.get("joined", false) and lc.get("lobby_closed", false)],
		["ac1_client_gets_host_run", int(lc.get("day", 0)) == 3],
		["t6_full_game_error", third.get("full", false)],
		["t6_friend_closes_host_lobby", lh.get("lobby_closed_on_join", false) and lh.get("world_ran_with_friend", false)],
		["t6_menu_shows_code_again", lh.get("code_again", false) and lh.get("back_to_menu", false)],
		["t6_menu_stops_hosting", lh.get("stopped", false)],
		["t6_title_stops_hosting", lh.get("rehosted", false) and lh.get("esc_leaves", false)],
		["t7_client_never_loads_a_save", lc.get("client_load_refused", false)],
		["t7_client_leaves_host_save", sum0 != "" and sum1 == sum0 and lc.get("save_same", false)],
		["t7_own_save_loads_after_leaving", lc.get("loadable_after_leave", false)],
		["real_save_untouched", _real_hashes() == real],
	]
	if _failed(checks):
		return
	print("NETSELFCHECK tailscale join: ", "passed" if ts else "skipped (no Tailscale address on this PC)")
	print("NETSELFCHECK OK")
	get_tree().quit()


func _failed(checks: Array) -> bool:
	for k in checks:
		if not k[1]:
			print("NETSELFCHECK FAIL: ", k[0])
			get_tree().quit()
			return true
	return false


func _real_hashes() -> Array:
	return ["user://run.json", "user://tithe.cfg"].map(func(f): return FileAccess.get_sha256(f))


func _pair(host_args: Array, client_flag: String, hf: String, cf: String, windowed: bool, third_flag := "") -> Array:
	# a host process, then a client given the host's code; each writes its report to a file. Returns [h, c, hpid, cpid].
	# With third_flag, a third process gets the code once the client says it is aboard.
	for f in [hf, cf, THIRD_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var exe := OS.get_executable_path()
	var base := ["--audio-driver", "Dummy", "--resolution", "1280x720"] if windowed else ["--headless"]
	if OS.has_feature("editor"):
		base += ["--path", ProjectSettings.globalize_path("res://")]
	base.append("--")
	var extra := ["--net-shots", shots] if windowed else []
	var t0 := Time.get_ticks_msec()
	var hp := OS.create_process(exe, base + host_args + extra)
	var cp := -1
	var tp := -1
	var h := {}
	var c := {}
	# blocking on purpose: no frames pass, so --quit-after cannot end the wait early
	while Time.get_ticks_msec() - t0 < PARENT_WAIT and hp > 0:
		h = _read(hf)
		c = _read(cf)
		if cp == -1 and h.get("code", "") != "":
			cp = OS.create_process(exe, base + [client_flag, h.code] + extra)
			if cp <= 0:
				break
		if tp == -1 and third_flag != "" and c.get("aboard", false):
			tp = OS.create_process(exe, base + [third_flag, h.code])
		if h.get("done", false) and c.get("done", false):
			break
		OS.delay_msec(100)
	for pid in [hp, cp, tp]:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	return [h, c, hp, cp]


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
	var ts := Net.tailscale_ip()
	if ts != "" and Net.ip_class(ts) != "CGNAT":
		return "tailscale_ip_in_range"
	var lan := {"name": "eth0", "friendly": "Ethernet", "addresses": ["192.168.1.5", "fe80::1"]}
	var other := {"name": "x", "friendly": "Other VPN", "addresses": ["100.100.1.1"]}
	var tsif := {"name": "y", "friendly": "Tailscale", "addresses": ["fd7a:115c::1", "100.70.2.3"]}
	if Net.tailscale_ip([]) != "" or Net.tailscale_ip([lan]) != "" or Net.tailscale_ip([lan, other, tsif]) != "100.70.2.3" \
			or Net.tailscale_ip([lan, other]) != "100.100.1.1":
		return "tailscale_ip_choice"
	return ""


# ---------- lobby pair (T6, T7) ----------

func _lhost_frame(t: int) -> void:
	match step:
		0:   # on the code screen, alone: the world stands still; a friend coming aboard closes the screen
			if g.players.is_empty():
				cap.alone_ticks = g.ticks - res.ticks0
				if t > REPORT_BY:
					_finish(LHOST_FILE, cap.merged({"done": true}))
			else:
				cap.lobby_closed_on_join = g.modal == null and not g.at_title
				res.ticks1 = g.ticks
				_next(t)
		1:   # the friend leaves (Save and quit on their side); then the pause menu's code, Stop hosting, and the title
			if g.players.is_empty() and t > step_t + 300:
				cap.world_ran_with_friend = g.ticks > res.ticks1
				g._menu()
				_press("Invite code")
				cap.code_again = _shown(net.code)
				_press("Back")
				cap.back_to_menu = _button("Stop hosting") != null
				_press("Stop hosting")
				cap.stopped = g.net_role == "" and net.state == "idle" and _button("Stop hosting") == null and _button("Resume") != null
				g._title()
				_press("Host")
				cap.rehosted = g.net_role == "host" and _lobby("lobby")
				_push_key(KEY_ESCAPE)   # ESC on the code screen: Back, to the title, which stops hosting
				cap.esc_leaves = g.net_role == "" and net.state == "idle" and g.at_title and _button("Host") != null
				_finish(LHOST_FILE, cap.merged({"done": true}))
			elif t > REPORT_BY:
				_finish(LHOST_FILE, cap.merged({"done": true}))


func _lclient_frame(t: int) -> void:
	if t > REPORT_BY and not reported:
		_finish(LCLIENT_FILE, cap.merged({"done": true, "step": step}))
		return
	match step:
		0:   # Join on the title; type a short code with game keys among it
			if t > 300:
				cap.title_btn_h = _min_btn_h()
				_press("Join")
				cap.join_btn_h = _min_btn_h()
				var le = _field()
				cap.join_screen = le != null and g.get_viewport().gui_get_focus_owner() == le
				res.muted0 = g.muted
				_type("7f00wjmseb")   # W, J, M, S are not hex; E and B are hex, and game keys too
				_next(t)
		1:   # (a LineEdit reports typing a frame later) no game key acted; Enter: an error; ESC in the field: back
			cap.keys_quiet = _field() != null and _field().text == "7F00EB" and g.muted == res.muted0 and _lobby("join")
			g.get_viewport().gui_release_focus()   # a field the player has clicked away from: B and J are not Back here
			_push_key(KEY_B, 98)
			_push_key(KEY_J, 106)
			cap.unfocused_bj_stay = _lobby("join")
			_field().grab_focus()
			_push_key(KEY_ENTER)
			cap.bad_code_error = _lobby("join") and "12 characters" in g.lobby_err and _shown(g.lobby_err)
			_push_key(KEY_ESCAPE)   # in the field: back to the title (on the next frame)
			_next(t)
		2:   # a code nobody answers: Connect shows the wait, and ESC gives up on it
			cap.esc_in_field = g.at_title and _button("Join") != null and not _lobby("join")
			_press("Join")
			_clear()
			_type(net.code_for("127.0.0.1", 9))
			_press("Connect")
			cap.busy = g.net_role == "client" and _lobby("join") and _button("Connect") != null and _button("Connect").disabled
			_push_key(KEY_ESCAPE)
			cap.back_cancels = g.net_role == "" and net.state == "idle" and g.at_title and _button("Join") != null
			_press("Join")
			_press("Connect")   # the field kept the code: this time wait it out
			_next(t)
		3:
			if g.lobby_err != "" or t > step_t + 8000:
				cap.unreachable_error = g.lobby_err == g.UNREACHABLE and _lobby("join") and g.net_role == "" and _shown(g.lobby_err)
				_clear()
				_type(res.code.to_lower() + "w")   # the host's code, typed; the field shows it in capitals
				_next(t)
		4:
			cap.typed = _field() != null and _field().text == res.code.to_upper()
			_press("Connect")
			_next(t)
		5:
			if g.joined and g.snap_seq > 0:
				cap.joined = true
				cap.lobby_closed = g.modal == null and not g.at_title
				cap.day = g.day
				_write(LCLIENT_FILE, {"aboard": true})   # the parent now sends a third player, who must be told it is full
				_next(t)
		6:   # T7: aboard a friend's run, New run, Save, a death and Save and quit leave the host's save as it was
			if FileAccess.file_exists(THIRD_FILE) or t > step_t + 8000:
				var f: String = g._run_path()
				var h0 := FileAccess.get_sha256(f)
				cap.client_load_refused = not g._load_run_file()
				g._title_new()
				g._menu_save()
				g._end("The test is over.")
				g._save_quit()   # quits when this frame ends: everything below runs first
				cap.save_same = h0 != "" and FileAccess.get_sha256(f) == h0
				g._leave("The test leaves.")
				cap.loadable_after_leave = g._load_run_file() and g.day == 3   # alone again, its own save loads
				_finish(LCLIENT_FILE, cap.merged({"done": true}))


func _third_frame(t: int) -> void:
	# a third player: Join with the code while two are aboard; the join screen must say the game is full
	if step == 0 and t > 300:
		_press("Join")
		_type(res.code)
		_press("Connect")
		_next(t)
	elif step == 1 and (g.lobby_err != "" or t > step_t + 8000):
		_finish(THIRD_FILE, {"done": true, "full": g.lobby_err == "Your friend's game already has two players."
			and _lobby("join") and _shown(g.lobby_err) and g.net_role == ""})
		get_tree().quit()


func _press(text: String) -> void:
	# a button of the open screen, pressed as a click would
	var b := _button(text)
	if b:
		b.pressed.emit()
	else:
		cap["missing_" + text.to_snake_case()] = true


func _button(text: String) -> Button:
	if g.modal == null:
		return null
	for b in g.modal.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _min_btn_h() -> float:
	# the shortest button on the open screen, as its theme lays it out
	var h := 9999.0
	if g.modal != null:
		for b in g.modal.find_children("*", "Button", true, false):
			h = minf(h, b.get_combined_minimum_size().y)
	return h


func _field() -> LineEdit:
	return g.modal.find_child("code", true, false) if g.modal != null else null


func _lobby(kind: String) -> bool:
	return g.modal != null and g.modal.has_meta(kind)


func _shown(text: String) -> bool:
	# a label on the open screen says exactly this (the code is shown in capitals)
	if g.modal == null or text == "":
		return false
	return g.modal.find_children("*", "Label", true, false).any(func(l): return l.text == text or l.text == text.to_upper())


func _push_key(k: int, uni := 0) -> void:
	# a key press and release through the window's input: the focused field takes it first, else the game does
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k as Key
		e.physical_keycode = k as Key
		e.unicode = uni if down else 0
		e.pressed = down
		g.get_viewport().push_input(e)


func _type(s: String) -> void:
	for ch in s:
		_push_key(OS.find_keycode_from_string(ch.to_upper()), ch.unicode_at(0))


func _clear() -> void:
	for i in 14:
		_push_key(KEY_BACKSPACE)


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
