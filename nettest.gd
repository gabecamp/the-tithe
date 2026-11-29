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
#   --net-acts-host / --net-acts-client C   the third pair of --net-selfcheck: the client's every other action (a wrong
#                              message version on the Join screen first), the helm both ways, the tithe with a friend
#                              aboard, and a silent drop and rejoin
#   --net-playtest             parent: a host and a client process over loopback, each with a playtest.gd bot for
#                              PT_SECS game-seconds; then the host stops the world and both report their stock.
#                              Prints the bots' ISSUE lines, both stocks, and NETPLAYTEST OK or NETPLAYTEST FAIL: <check>
#   --net-playtest-host / --net-playtest-client C   its children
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
const PT_HOST_FILE := "user://net_pt_host.txt"
const PT_CLIENT_FILE := "user://net_pt_client.txt"
const PT_SECS := 120.0       # game-seconds each bot plays (at the bot's time scale of 4: about 30 s)
const PT_REPORT := 75000     # ms; the host stops the world by then even if the client's bot has not finished
const PT_WAIT := 100000      # ms the parent waits for the pair
const PT_OK_KINDS := ["station-button", "station-click"]   # the single-player baseline's ISSUE kinds
const AHOST_FILE := "user://net_acts_host.txt"
const ACLIENT_FILE := "user://net_acts_client.txt"
const ACTS_WAIT := 120000    # ms the parent waits for the third pair
const STEP_WAIT := 5000      # ms a step of the client's turn may take before it counts as failed
# the third pair's client turn, in order (see _do, _until, _value); each name without a leading _ is a check
const A_ORDER := ["_title", "version_mismatch_shown", "joined_after_mismatch", "welcome_kept", "_rigged", "drink", "eat",
	"offer", "chum", "bait_cycle", "render", "book", "station_opens", "station_make", "_ws_open", "_ws_tackle", "_ws_rod1",
	"ws_rod", "_ws_gland", "ws_gland", "_ws_close", "cast_aim", "strike_as_seen", "hook_click", "helm_take", "_helm_hold",
	"helm_steer", "helm_release", "helm_refused", "tithe_told", "tithe_paid_seen", "crash_rejoin", "isle_walk"]
const BENCH := Vector2i(1, 0)
const AIM := Vector2(3.0, 3.6)   # open water below the rudder tile, where the friend stands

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
var quit_at := QUIT_AT
# net play test
var bot: Node = null
var seen := []               # host: salvage seen on a line (hooked by a click), each counted once
var hooks := {}              # host: peer id -> salvage they hooked by a click
# third pair
var si := -1                 # the step under way (A_ORDER on the client, H_ORDER on the host)
var v0 = null                # a value a step noted before it acted
var bit := false             # host: the friend's rigged bite is out
var hello_saved := []        # client: the game's own hello, while a wrong-version one stands in
var bad_hello := Callable()
var old_peer = null          # client: the connection that "crashed", kept so it never closes cleanly


func _ready() -> void:
	start = Time.get_ticks_msec()
	g = get_parent()
	net = g.net
	var a := OS.get_cmdline_user_args()
	if "--net-shots" in a:
		shots = _arg(a, "--net-shots")
	if "--net-selfcheck" in a:
		_parent()
	elif "--net-acts-host" in a:
		Engine.max_fps = 60
		role = "ahost"
		quit_at = ACTS_WAIT
		g.meta.unlocks = []
		g.new_run()
		res = g.net_host(Net.PORT, "127.0.0.1")
		_write(AHOST_FILE, {"done": not res.ok, "ok": res.ok, "code": res.code})
	elif "--net-acts-client" in a:
		Engine.max_fps = 60
		role = "aclient"
		quit_at = ACTS_WAIT
		res = {"code": _arg(a, "--net-acts-client")}
		g._title()
	elif "--net-playtest" in a:
		_pt_parent()
	elif "--net-playtest-host" in a:
		Engine.max_fps = 60
		role = "pthost"
		quit_at = PT_WAIT
		g.meta.unlocks = []
		g.new_run()
		res = g.net_host(Net.PORT, "127.0.0.1")
		_write(PT_HOST_FILE, {"done": not res.ok, "ok": res.ok, "code": res.code})
	elif "--net-playtest-client" in a:
		Engine.max_fps = 60
		role = "ptclient"
		quit_at = PT_WAIT
		res = {"code": _arg(a, "--net-playtest-client")}
		res.ok = g.net_join(res.code)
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
	if t > quit_at:
		get_tree().quit()
	if reported:
		return
	if role == "host":
		_host_frame(t)
	elif role == "ahost":
		_ahost_frame(t)
	elif role == "aclient":
		_run_steps(t, A_ORDER, ACLIENT_FILE)
	elif role == "pthost":
		_pthost_frame(t)
	elif role == "ptclient":
		_ptclient_frame(t)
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
	if _failed(checks) or not _acts_pair(real):
		return
	print("NETSELFCHECK tailscale join: ", "passed" if ts else "skipped (no Tailscale address on this PC)")
	print("NETSELFCHECK OK")
	get_tree().quit()


func _acts_pair(real: Array) -> bool:
	# the third pair: everything else a friend does, each through the real keys, clicks or buttons (T9)
	var r := _pair(["--net-acts-host"], "--net-acts-client", AHOST_FILE, ACLIENT_FILE, false, "", ACTS_WAIT)
	var ah: Dictionary = r[0]
	var ac: Dictionary = r[1]
	for f in [AHOST_FILE, ACLIENT_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	print("NETSELFCHECK acts host ", ah)
	print("NETSELFCHECK acts client ", ac)
	var checks := [["acts_host_started", r[2] > 0 and ah.get("done", false)], ["acts_client_reported", ac.get("done", false)]]
	for s in A_ORDER:
		if not s.begins_with("_"):
			checks.append(["client_" + s, ac.get(s, false)])
	checks += [
		["client_hook_on_host", int(ah.get("hooks_friend", 0)) >= 1],
		["helm_refused_host", ah.get("host_refused", false)],
		["helm_host_takes_and_leaves", ah.get("host_took", false) and ah.get("host_left", false)],
		["tithe_with_friend_world_runs", ah.get("collector_up", false) and ah.get("collector_runs", false)],
		["tithe_with_friend_paid", ah.get("collector_paid", false)],
		["isle_host_moored", ah.get("h_moor", false)],
		["isle_same_land_both", ah.has("isle_land") and JSON.stringify(ah.isle_land) == JSON.stringify(ac.get("isle_land"))],
		["isle_friend_ashore_on_host", ah.get("isle_host", false)],
		["real_save_untouched_acts", _real_hashes() == real],
	]
	return not _failed(checks)


func _failed(checks: Array) -> bool:
	for k in checks:
		if not k[1]:
			print("NETSELFCHECK FAIL: ", k[0])
			get_tree().quit()
			return true
	return false


func _real_hashes() -> Array:
	return ["user://run.json", "user://tithe.cfg"].map(func(f): return FileAccess.get_sha256(f))


func _pair(host_args: Array, client_flag: String, hf: String, cf: String, windowed: bool, third_flag := "", wait := PARENT_WAIT) -> Array:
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
	while Time.get_ticks_msec() - t0 < wait and hp > 0:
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
	# a friend joins while the host looks at the end of a run whose last tile went under
	var keep: Dictionary = g.tiles.duplicate()
	g.tiles.clear()
	var fresh = g._fresh_player()
	g.tiles = keep
	if not fresh is Dictionary or not fresh.has("pos"):
		return "fresh_player_no_tiles"
	# the chosen bait is each player's own, the count is shared: the friend has cast the last chum, this player's
	# choice still says chum. A cast must not take chum that is not there
	g.rod = 1
	g.baits.chum = 0
	g.bait = "chum"
	g._cast(Vector2(-2.0, 0.0))
	var ok: bool = g.fish_state == 1 and g.baits.chum == 0 and g.cast_bait == ""
	g.new_run()
	if not ok:
		return "cast_without_shared_bait"
	return ""


# ---------- net play test (T9) ----------

func _pt_parent() -> void:
	var real := _real_hashes()
	var r := _pair(["--net-playtest-host"], "--net-playtest-client", PT_HOST_FILE, PT_CLIENT_FILE, false, "", PT_WAIT)
	var h: Dictionary = r[0]
	var c: Dictionary = r[1]
	for f in [PT_HOST_FILE, PT_CLIENT_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var kinds := []
	for side in [["host", h], ["client", c]]:
		var b: Dictionary = side[1].get("bot", {})
		for l in b.get("issues", []):
			print(l, "  (%s bot)" % side[0])
			kinds.append(l.get_slice("[", 1).get_slice("]", 0))
		b.erase("issues")
		print("NETPLAYTEST %s bot " % side[0], b)
		print("NETPLAYTEST %s stock " % side[0], side[1].get("stock", {}))
	print("NETPLAYTEST salvage hooked by a click: host %d, client %d" % [h.get("hooks_host", 0), h.get("hooks_friend", 0)])
	var hb: Dictionary = h.get("bot", {})
	var cb: Dictionary = c.get("bot", {})
	var checks := [
		["pt_host_started", r[2] > 0 and h.get("ok", false)],
		["pt_client_joined", c.get("joined", false)],
		["pt_host_bot_played", float(hb.get("t", 0)) >= PT_SECS],
		["pt_client_bot_played", float(cb.get("t", 0)) >= PT_SECS],
		["pt_client_never_ticks", int(c.get("ticks", -1)) == 0],
		["pt_host_made_plank", int(hb.get("made", {}).get("plank", 0)) >= 1],
		["pt_client_made_plank", int(cb.get("made", {}).get("plank", 0)) >= 1],
		["pt_host_hooked", int(h.get("hooks_host", 0)) >= 1],
		["pt_client_hooked", int(h.get("hooks_friend", 0)) >= 1],
		["pt_issue_kinds", kinds.all(func(k): return k in PT_OK_KINDS)],
		["pt_world_stopped", h.get("frozen", false) and c.get("frozen", false)],
		["pt_stock_match", h.has("stock") and _same(h, c, "stock")],
		["pt_real_save_untouched", _real_hashes() == real],
	]
	for k in checks:
		if not k[1]:
			print("NETPLAYTEST FAIL: ", k[0])
			get_tree().quit()
			return
	print("NETPLAYTEST OK")
	get_tree().quit()


func _bot(kind: String) -> Node:
	var b: Node = load("res://playtest.gd").new()
	b.net = kind
	b.limit = PT_SECS
	g.add_child(b)
	return b


func _bot_report() -> Dictionary:
	var s: Dictionary = bot.stats
	return {"t": bot.t, "issues": bot.issue_lines, "made": s.made, "crafted": s.crafted, "hook_clicks": s.hook_clicks, "casts": s.casts,
		"strikes": s.strikes, "catches": s.catches, "misses": s.misses, "grabs": s.grabs, "rod": g.rod, "rod_at": s.get("rod_at", -1),
		"built": s.built, "log": g.lines.slice(-4)}


func _stock() -> Dictionary:
	# the shared run as this machine has it; compared only once the host's world has stopped
	return {"res": g.res, "hold": _ids(g.hold), "water": g.water, "baits": g.baits, "rod": g.rod, "tiles": g.tiles.size(),
		"debt": g.debt, "day": g.day}


func _pthost_frame(t: int) -> void:
	if bot == null:
		if not g.players.is_empty():
			fid = g.players.keys()[0]
			# a plank for each bot, and the parts of the first rod: from bare hands, salvage alone often does not reach a
			# rod in 120 s, and the hook needs one. Each bot still makes its own plank, and the rod, through the game
			g.res.wood += 6
			g.res.weed += 4
			g.dirty = true
			bot = _bot("host")
		elif t > 15000:
			_finish(PT_HOST_FILE, {"done": true, "ok": res.ok})
		return
	for d in g.debris:   # on a line by a click (a hook has a flight time; a grab by hand has none): whose line
		if d.hook and d.has("cd") and not seen.any(func(x): return is_same(x, d)):
			seen.append(d)
			hooks[d.own] = hooks.get(d.own, 0) + 1
	if bot.is_processing() or (not _read(PT_CLIENT_FILE).get("bot_done", false) and t < PT_REPORT):
		return
	# both bots are done: the world stops (no more ticks; a late action from the friend is refused); every snapshot
	# after this one carries exactly this run
	var played: bool = g.alive
	g._end("The play test is over.")
	_finish(PT_HOST_FILE, {"done": true, "ok": res.ok, "frozen": played, "frozen_seq": g.snap_seq, "stock": _stock(),
		"bot": _bot_report(), "hooks_host": hooks.get(1, 0), "hooks_friend": hooks.get(fid, 0), "ticks": g.ticks})


func _ptclient_frame(t: int) -> void:
	if bot == null:
		if g.joined and g.snap_seq > 0:
			bot = _bot("client")
		elif not res.ok or t > 15000:
			_finish(PT_CLIENT_FILE, {"done": true, "joined": false})
		return
	if bot.is_processing() and t < PT_REPORT:
		return
	if not cap.has("bot_done"):
		cap.bot_done = true
		if bot.is_processing():
			bot.finish()
		_write(PT_CLIENT_FILE, {"bot_done": true})
	var fz: int = int(_read(PT_HOST_FILE).get("frozen_seq", -1))
	if (fz >= 0 and g.snap_seq >= fz + 2) or t > PT_REPORT + 10000:
		_finish(PT_CLIENT_FILE, {"done": true, "joined": true, "frozen": fz >= 0 and g.snap_seq >= fz + 2,
			"stock": _stock(), "bot": _bot_report(), "ticks": g.ticks, "seq": g.snap_seq})


# ---------- third pair: a friend's every action (T9) ----------
# The client plays a scripted turn of named steps; each acts once through the real keys, clicks or buttons, then waits
# for the host's word (a snapshot) that it worked. The host rigs the run, takes its own turns at the helm and the tithe.

const H_ORDER := ["h_friend_helm", "host_refused", "h_friend_left_helm", "host_took", "h_hold", "host_left", "h_pause",
	"collector_up", "collector_runs", "collector_paid", "h_moor", "h_report", "isle_host"]


func _run_steps(t: int, order: Array, file: String) -> void:
	if si >= 0 and si < order.size():
		var n: String = order[si]
		var ok := _until(n)
		if not ok and t < step_t + (60000 if n.begins_with("h_") else 20000 if n in ["crash_rejoin", "strike_as_seen", "isle_walk"] else STEP_WAIT):
			return
		cap[n] = ok and _value(n)
	si += 1
	step_t = t
	if si < order.size():
		_do(order[si])
	elif file != "":
		_finish(file, cap.merged({"done": true}))


func _since() -> int:
	return Time.get_ticks_msec() - start - step_t


func _line(v: String) -> bool:
	# a line of this machine's log says this
	for l in g.lines:
		if v in l:
			return true
	return false


func _do(n: String) -> void:
	match n:
		"version_mismatch_shown":   # this machine's hello claims another message version
			_press("Join")
			_type(res.code)
			for cn in multiplayer.connected_to_server.get_connections():
				if cn.callable.get_object() == g:
					hello_saved.append(cn.callable)
					multiplayer.connected_to_server.disconnect(cn.callable)
			bad_hello = func(): g._s_hello.rpc_id(1, g.PROTO + 1)
			multiplayer.connected_to_server.connect(bad_hello)
			_press("Connect")
		"joined_after_mismatch":
			multiplayer.connected_to_server.disconnect(bad_hello)
			for c in hello_saved:
				multiplayer.connected_to_server.connect(c)
			_press("Connect")   # the field kept the code
		"drink":
			v0 = g.water
			_tab_btn("Hold", "Drink")
		"eat":
			v0 = [_n("herring"), g.hunger]
			_fish_btn("herring", "Eat")
		"offer":
			v0 = [_n("herring"), g.debt]
			_fish_btn("herring", "Offer")
		"chum":
			v0 = [_n("herring"), g.baits.chum]
			_fish_btn("herring", "Chum")
		"bait_cycle":
			_tab_btn("Hold", "Bait:")
		"render":
			v0 = [_n("herring"), g.res.fat]
			_fish_btn("herring", "Render")
		"book":
			_tab_btn("To make", g.D.BOOKS.smelting.n)
		"station_opens":   # a click on the bench's body, as a player clicks it
			_mouse(g.iso(Vector2(BENCH)) + Vector2(0, -30), true)
		"station_make":
			v0 = g.res.plate
			var mk = g.station_vb.find_child("make_plate", true, false)
			if mk is Button and not mk.disabled:
				mk.pressed.emit()
		"_ws_open":
			_key(KEY_ESCAPE)   # the bench's pop-up away first
			_key(g.K("workshop"))
		"_ws_tackle": _hit("cat_Tackle")
		"_ws_rod1": _hit("row_rod1")
		"ws_rod": _hit("ws_act")
		"_ws_gland": _hit("row_gland")
		"ws_gland":
			v0 = g.baits.gland
			_hit("ws_act")
		"_ws_close": _key(KEY_ESCAPE)
		"cast_aim":   # the cursor on open water, then the act key
			_mouse(g.iso(AIM), false)
			_key(g.K("act"))
		"strike_as_seen":
			v0 = [_n("herring"), false, -1, 0]   # catch before, struck, the snapshot seen, when it came
		"hook_click":
			v0 = [g.res.scrap, -10000]
		"helm_take", "helm_release", "host_refused", "host_took", "host_left":
			if n == "helm_release":
				_hold(g.K("left"), false)
			_key(g.K("repel"))
		"helm_steer":
			v0 = g.heading
			_hold(g.K("left"), true)
		"helm_refused":
			v0 = false
		"crash_rejoin":   # this game goes silent, as a crashed one would (no goodbye), and joins again at once
			old_peer = net.peer
			multiplayer.multiplayer_peer = null
			net.peer = null
			net.state = "idle"
			g.net_role = ""
			g.joined = false
			g.players.clear()
			g.left_msg = ""
			g.net_join(res.code)
		"collector_up":   # the debt reaches 100 while the friend is aboard
			v0 = g.ticks
			g.debt = 99.5
			g.add_debt(1.0, "Test")
		"collector_paid":
			var pay := _btn_prefix("Pay in catch")
			if pay:
				pay.pressed.emit()
		"h_moor":   # the Dead Lamp just off the raft's right side: the host's next tick moors, while the friend rejoins
			g.isle.lock = false
			g.isle.w = g.wpos + Vector2(3.0, 0.6)


func _until(n: String) -> bool:
	match n:
		"_title": return _since() > 300
		"version_mismatch_shown": return g.lobby_err != ""
		"joined_after_mismatch": return g.joined and g.snap_seq > 0
		"_rigged": return g.tiles.size() >= 12 and g.hold.size() >= 7
		"drink": return g.water == v0 - 1
		"eat": return _n("herring") == v0[0] - 1 and g.hunger > v0[1] + 5.0
		"offer": return _n("herring") == v0[0] - 1 and g.debt < v0[1] - 4.0
		"chum": return _n("herring") == v0[0] - 1 and g.baits.chum == v0[1] + 2
		"bait_cycle": return g.bait == "chum"
		"render": return _n("herring") == v0[0] - 1 and g.res.fat > v0[1]
		"book": return g.learned.has("smelting")
		"station_opens": return g.station == BENCH and g.station_box.visible
		"station_make": return g.res.plate == v0 + 1
		"_ws_open": return g.modal != null and g.modal.has_meta("ws")
		"_ws_tackle": return g.ws_cat == "Tackle"
		"_ws_rod1": return g.ws_sel == "rod1"
		"ws_rod": return g.rod == 1
		"_ws_gland": return g.ws_sel == "gland"
		"ws_gland": return g.baits.gland == v0 + 1
		"_ws_close": return g.modal == null
		"cast_aim": return g.fish_state >= 1 and g.bob.distance_to(AIM) < 0.3
		"strike_as_seen":   # the host rigs a narrow zone (0.05); strike while the marker this machine shows is in it, once
			# that snapshot is 40 ms old (a player's reaction). By then the host's own marker has moved on 0.064 or more:
			# judged there, always a miss; judged where the player saw it, a catch.
			if g.snap_seq != v0[2]:
				v0[2] = g.snap_seq
				v0[3] = _now()
			if g.fish_state == 2 and not v0[1] and _now() - v0[3] >= 40 and absf(pingpong(g.marker_t * 1.6, 1.0) - g.zone) <= g.zone_w / 2.0:
				_key(g.K("strike"))
				v0[1] = true
			return _n("herring") > v0[0]
		"hook_click":   # click the salvage this machine shows; a hook can slip (one in ten): click again
			if g.hook_cd <= 0.0 and _now() > v0[1] + 600:
				for d in g.debris:
					if d.k == "scrap" and not d.hook:
						_mouse(g.iso(d.p), true)
						v0[1] = _now()
						break
			return g.res.scrap > v0[0] or g.debris.any(func(d): return d.hook and d.get("own", 0) == multiplayer.get_unique_id())
		"helm_take": return g.helm
		"_helm_hold": return _since() > 1500   # the host tries the helm meanwhile, and is refused
		"helm_steer": return _since() > 700
		"helm_release": return not g.helm
		"helm_refused":   # the host has taken the helm: this machine's repel key must not take it
			if not v0 and g.players.has(1) and g.players[1].get("helm", false):
				_key(g.K("repel"))
				v0 = true
			return v0 and _line("Your friend has the helm.")
		"tithe_told": return _line("The tithe is due. Your friend is choosing")
		"tithe_paid_seen": return g.debt < 1.0 and g.tithes == 1
		"crash_rejoin":
			if g.net_role == "" and g.left_msg != "":   # refused (or dropped): note why, and try again
				cap.crash_refused = g.left_msg
				g.left_msg = ""
				g.net_join(res.code)
			cap.rejoin_ms = _since()
			return g.joined
		"isle_walk":   # joined while moored: the island is here too; walk from the raft onto its rock
			if not g.isle.m or g.land.is_empty():
				return false
			var here: Vector2i = g.cell(g.pos)
			if g.land.has(here) and here != g.isle.lamp:
				for k in ["up", "down", "left", "right"]:
					_hold(g.K(k), false)
				return true
			var to := Vector2.INF
			for c in g.land:
				if c != g.isle.lamp and Vector2(c).distance_to(g.pos) < to.distance_to(g.pos):
					to = Vector2(c)
			_walk_toward(to)
			return false
		# host
		"h_friend_helm": return g.players.has(fid) and g.players[fid].helm
		"host_refused", "collector_up": return true
		"h_friend_left_helm": return g.players.has(fid) and not g.players[fid].helm
		"host_took": return g.helm
		"h_hold": return _since() > 2500
		"host_left": return not g.helm
		"h_pause": return _since() > 500
		"collector_runs": return _since() > 1000
		"collector_paid": return g.debt < 1.0 and g.tithes == 1 and g.modal == null
		"h_moor": return g.isle.m and not g.land.is_empty()
		"h_report": return _read(ACLIENT_FILE).get("done", false)
	return true


func _walk_toward(to: Vector2) -> void:
	# hold the walk keys whose step points most nearly at a grid point (up -1,-1; down 1,1; left -0.5,0.5; right 0.5,-0.5)
	var d: Vector2 = (to - g.pos).normalized()
	var best := 0
	var bd := -INF
	for m in [1, 2, 4, 8, 5, 9, 6, 10]:
		var v := Vector2.ZERO
		if m & 1: v += Vector2(-1, -1)
		if m & 2: v += Vector2(1, 1)
		if m & 4: v += Vector2(-0.5, 0.5)
		if m & 8: v += Vector2(0.5, -0.5)
		if v.normalized().dot(d) > bd:
			bd = v.normalized().dot(d)
			best = m
	for i in 4:
		_hold(g.K(["up", "down", "left", "right"][i]), best & (1 << i) != 0)


func _land_ids() -> Array:
	# the island's cells as text, sorted, with the lamp's: what both machines must agree on
	var a: Array = g.land.keys().map(func(c): return "%d,%d" % [c.x, c.y])
	a.sort()
	return a + ["lamp %d,%d" % [g.isle.lamp.x, g.isle.lamp.y]]


func _value(n: String) -> bool:
	match n:
		"version_mismatch_shown":
			return "different version" in g.lobby_err and _lobby("join") and _shown(g.lobby_err) and g.net_role == ""
		"welcome_kept":   # the first snapshot after joining is not taken for the host casting off again
			return _line("You climb aboard your friend's raft") and not _line("your friend with you")
		"strike_as_seen": return not _line("Mistimed")
		"helm_steer": return g.heading < v0 - 0.1
		"helm_refused": return not g.helm
		"host_refused": return not g.helm and _line("Your friend has the helm.")
		"collector_up": return g.modal != null and _btn_prefix("Pay in catch") != null
		"collector_runs": return g.ticks > v0 and g.modal != null
		"isle_walk":
			cap.isle_land = _land_ids()
			return true
		"isle_host":   # the friend the client walked ashore, as the host simulates them, and the host's island
			cap.isle_land = _land_ids()
			return g.players.values().any(func(p): return g.land.has(g.cell(p.pos)) and g.cell(p.pos) != g.isle.lamp)
	return true


func _ahost_rig() -> void:
	# a raft of 4 x 3 with a bench, an altar, a vat, a sail and a rudder; the friend by the rudder, the host in reach of it;
	# catch, stock and a gland for every button; salvage held beside the friend; nothing else drifts in or rises
	g.spawn_t = 1.0e9
	g.gnaw_t = 1.0e9
	g.debris.clear()
	for x in 4:
		for y in 3:
			if not g.tiles.has(Vector2i(x, y)):
				g._new_tile(Vector2i(x, y), "junk")
	for s in [["bench", BENCH], ["altar", Vector2i(2, 0)], ["vat", Vector2i(0, 2)], ["sail", Vector2i(1, 2)], ["rudder", Vector2i(3, 2)]]:
		g.tiles[s[1]].s = s[0]
	g.pos = Vector2(2, 1)
	g.players[fid].pos = Vector2(3, 2)
	g.hold.clear()
	for id in ["herring", "herring", "herring", "herring", "twoface", "twoface", "twoface"]:
		g.hold.append({"id": id, "age": 0.0})
	g.hunger = 50.0
	g.debt = 50.0
	g.res.merge({"plank": 2, "rope": 2, "scrap": 2, "ink": 1, "bone": 2, "gland": 1}, true)
	scrap = {"p": Vector2(5, 2), "k": "scrap", "hook": false, "ghost": false}
	g.debris.append(scrap)
	g.dirty = true


func _ahost_frame(t: int) -> void:
	if fid == 0:
		if not g.players.is_empty():
			fid = g.players.keys()[0]
			_ahost_rig()
		elif t > 20000:
			_finish(AHOST_FILE, {"done": true, "ok": res.ok, "friend": false})
		return
	if g.players.has(fid):
		var p: Dictionary = g.players[fid]
		if not scrap.hook and g.debris.any(func(d): return is_same(d, scrap)):
			scrap.p = p.pos + Vector2(2.0, 0.0)
		if not bit and p.fish_state == 1:   # the friend's cast is out: a bite at once, with a narrow zone
			bit = true
			p.fish_state = 2
			p.fish_t = 99.0
			p.marker_t = 0.0
			p.zone = 0.5
			p.zone_w = 0.05
			p.pending = "herring"
	for d in g.debris:
		if d.hook and d.has("cd") and not seen.any(func(x): return is_same(x, d)):
			seen.append(d)
			hooks[d.own] = hooks.get(d.own, 0) + 1
	cap.hooks_friend = hooks.get(fid, 0)
	_run_steps(t, H_ORDER, AHOST_FILE)


func _now() -> int:
	return Time.get_ticks_msec() - start


func _n(id: String) -> int:
	return g.hold.filter(func(f): return f.id == id).size()


func _mouse(at: Vector2, click: bool) -> void:
	# the cursor to a point of the sea view (game pixels), as a real one is placed in the window; and a click there
	var w: Vector2 = g.get_viewport().get_final_transform() * (at * g.SCALE)
	var evs: Array = [InputEventMouseMotion.new()]
	if click:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			evs.append(e)
	for e in evs:
		e.position = w
		e.global_position = w
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tab_btn(tab: String, prefix: String) -> void:
	for b in g.tabs[tab].find_children("*", "Button", true, false):
		if b.text.begins_with(prefix) and not b.disabled:
			b.pressed.emit()
			return
	cap["missing_" + prefix.to_snake_case()] = true


func _fish_btn(id: String, text: String) -> void:
	# the button on that catch's row of the Hold tab
	var kids: Array = g.tabs["Hold"].get_children()
	for i in kids.size() - 1:
		if kids[i] is Label and kids[i].text.begins_with(g.D.FISH[id].n + " x"):
			for b in kids[i + 1].get_children():
				if b is Button and b.text == text and not b.disabled:
					b.pressed.emit()
					return
	cap["missing_" + text.to_lower()] = true


func _hit(n: String) -> void:
	var b = g.modal.find_child(n, true, false) if g.modal != null else null
	if b is Button and not b.disabled:
		b.pressed.emit()
	else:
		cap["missing_" + n] = true


func _btn_prefix(prefix: String) -> Button:
	if g.modal != null:
		for b in g.modal.find_children("*", "Button", true, false):
			if b.text.begins_with(prefix):
				return b
	return null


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
	var s := FileAccess.get_file_as_string(path)
	if s == "":
		return {}   # the other process has just opened it to write
	var d = JSON.parse_string(s)
	return d if d is Dictionary else {}
