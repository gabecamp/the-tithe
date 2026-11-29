extends Node
# Automated play-tester. Started with:  godot --path . -- --playtest [game-seconds] [--shots dir]
# It plays through the real input path: key presses and mouse clicks go through Input.parse_input_event
# (placed in window pixels, as a real cursor is), UI choices press the actual Button nodes. It crafts the way
# a player does: plank and rope in the by-hand tray, the rest in the pop-up a click on the station opens, and
# rods and everything built through the Workshop (B: category, entry, then its button).
# Godot applies injected input on the next frame, so every effect is checked one tick later.
# Problems print as "ISSUE [...]" once each; a summary prints at the end.
# --net-playtest (nettest.gd) runs one of these bots in a host's game and one in a friend's, on one shared raft.

var g                      # the game (main.gd)
var t := 0.0
var limit := 600.0
var shots := ""
var next_shot := 5.0
var think := 0.0
var issues := {}
var stats := {"runs": 0, "ends": [], "catches": 0, "misses": 0, "tiles_max": 0, "built": {}, "crafted": {}, "max_day": 0,
	"hook_clicks": 0, "hooked": 0, "casts": 0, "cast_fail": 0, "strikes": 0, "repels": 0, "grabs": 0, "tithes": 0, "unlocks": 0,
	"debt_peak": 0.0, "hook_why": {}, "low_food": 0, "low_water": 0, "made": {}}
var held := {}
var stuck_t := 0.0
var last_pos := Vector2.ZERO
var plan := ["tile", "catcher", "tile", "bench", "tile", "grill", "vat", "tile", "boiler", "still", "tile", "smelter",
	"altar", "tile", "net", "paddle", "battery", "lantern", "tile", "hull", "winch", "smoker", "crabpot", "solar", "spikes", "ward", "sail", "rudder"]
var plan_i := 0
var ended_seen := false
var ws_goal := ""          # what the bot opened the Workshop for: a build id or "rod1".."rod3"
var tree_seen := false     # it looks at the tree view once
var station_miss := {}     # station cell -> clicks that did not open it
var checks := []
# --net-playtest (nettest.gd starts one bot in each game): "host" or "client". A client's bot waits for the host's word
# (two snapshots) after each move, as a player waits to see what they did; it never quits the game itself.
var net := ""
var wait_seq := 0
var issue_lines := []


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--playtest")
	if i + 1 < a.size() and a[i + 1].is_valid_float():
		limit = float(a[i + 1])
	if "--shots" in a:
		shots = a[a.find("--shots") + 1]
	Engine.time_scale = 4.0
	g = get_parent()


func issue(kind: String, msg: String) -> void:
	if not issues.has(kind):
		issues[kind] = 0
		issue_lines.append("ISSUE [%s] t=%.0f day %d: %s" % [kind, t, g.day, msg])
		print(issue_lines[-1])
	issues[kind] += 1


func last_line() -> String:
	return g.lines[-1] if g.lines.size() > 0 else ""


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	if down:
		held[code] = true
	else:
		held.erase(code)


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func win(world_low: Vector2) -> Vector2:
	# game pixels -> window pixels, the way a real cursor is placed (the window may be scaled)
	return g.get_viewport().get_final_transform() * (world_low * g.SCALE)


func mouse_to(world_low: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = win(world_low)
	e.global_position = e.position
	Input.parse_input_event(e)


func click_world(world_low: Vector2) -> void:
	mouse_to(world_low)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = win(world_low)
		e.global_position = e.position
		Input.parse_input_event(e)


func buttons(root: Node) -> Array:
	var out := []
	for c in root.get_children():
		if c is Button:
			out.append(c)
		out.append_array(buttons(c))
	return out


func hit(root: Node, n: String) -> bool:
	# press a button the game has named (make_plank, cat_Hull, row_boiler, ws_act ...), if it is there and live
	var b = root.find_child(n, true, false)
	if b is Button and not b.disabled and b.is_visible_in_tree():
		b.emit_signal("pressed")
		return true
	return false


func press(root: Node, prefix: String) -> bool:
	for b in buttons(root):
		if b.text.begins_with(prefix) and not b.disabled and b.is_visible_in_tree():
			b.emit_signal("pressed")
			return true
	return false


func release_all() -> void:
	for k in held.keys():
		key(k, false)


func _process(dt: float) -> void:
	t += dt
	if t >= limit:
		finish()
		return
	if shots != "" and t >= next_shot:
		next_shot = t + 40.0
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png("%s/pt_%04d.png" % [shots, int(t)])
	check_invariants()
	think -= dt
	if think > 0.0:
		return
	if net == "client":
		if g.snap_seq < wait_seq:
			return
		wait_seq = g.snap_seq + 2
	think = 0.15
	var due := checks.duplicate()
	checks.clear()
	for c in due:
		c.call()
	if g.modal != null:
		release_all()
		handle_modal()
		return
	if g.dirty or not checks.is_empty():
		return   # wait until the last action has landed, as a player waits to see it
	play()


func check_invariants() -> void:
	for k in g.res:
		if g.res[k] < 0:
			issue("negative-" + k, "resource %s is %d" % [k, g.res[k]])
	if g.water < 0:
		issue("negative-water", "water %d" % g.water)
	if g.alive and g.modal == null and not g._walkable(g.cell(g.pos)):
		issue("off-raft", "player at %s is not on a tile or the island" % [g.pos])
	if g.alive and g.weight > g.buoy:
		issue("overloaded", "load %d over float %d" % [g.weight, g.buoy])
	for c in g.tiles:
		if g.tiles[c].hp > g.max_hp(c) or g.tiles[c].hp <= 0:
			issue("tile-hp", "tile %s hp %d" % [c, g.tiles[c].hp])
	if is_nan(g.hunger) or is_nan(g.health) or is_nan(g.debt):
		issue("nan", "a stat went NaN")
	if g.debris.size() > 200:
		issue("debris-leak", "%d debris alive" % g.debris.size())
	stats.tiles_max = maxi(stats.tiles_max, g.tiles.size())
	stats.max_day = maxi(stats.max_day, g.day)
	stats.debt_peak = maxf(stats.debt_peak, g.debt)
	if g.rod > 0 and not stats.has("rod_at"):
		stats["rod_at"] = int(g.run_t)


func handle_modal() -> void:
	var m: Node = g.modal
	var txt := ""
	for l in m.find_children("*", "Label", true, false):
		txt += l.text + "\n"
	if txt.begins_with("Workshop"):
		workshop(m)
	elif "tithe is due" in txt:
		stats.tithes += 1
		if not press(m, "Pay in catch") and not press(m, "Pay in timber"):
			press(m, "Pay in person")
	elif "run is over" in txt:
		if not ended_seen:
			ended_seen = true
			stats.runs += 1
			var parts := txt.split("\n")
			var reason: String = parts[1] if parts.size() > 1 else ""
			stats.ends.append("day %d, %d game-s: %s" % [g.day, int(g.run_t), reason.substr(0, 60)])
		for b in buttons(m):
			if "marks:" in b.text and not b.disabled:
				b.emit_signal("pressed")
				stats.unlocks += 1
				return
		ended_seen = false
		press(m, "Cast off again")
	elif "Bestiary" in txt:
		press(m, "Close")
	else:
		issue("unknown-modal", txt.substr(0, 80))


func workshop(m: Node) -> void:
	# Drive the Workshop as a player does: category on the left, entry in the middle, then its button.
	if not tree_seen:
		tree_seen = true
		if not hit(m, "view_tree"):
			issue("workshop-tree", "no button for the tree view")
		return
	if g.ws_tree:
		if m.find_child("node_boiler", true, false) == null:
			issue("workshop-tree", "the tree view has no boiler node")
		press(m, "Blueprints")
		return
	if ws_goal == "":
		press(m, "Close")
		return
	var cat: String = "Tackle" if ws_goal.begins_with("rod") else g.D.BUILD[ws_goal].cat
	if g.ws_cat != cat:
		if not hit(m, "cat_" + cat):
			issue("workshop-cat", "no category button for " + cat)
			ws_goal = ""
	elif g.ws_sel != ws_goal:
		if not hit(m, "row_" + ws_goal):
			issue("workshop-row", "no row for " + ws_goal)
			ws_goal = ""
	else:
		if net != "" and g._ws_info(ws_goal).state != "ready":
			ws_goal = ""   # the friend spent the stock (or made the rod) first: nothing wrong with the button
			return
		if not hit(m, "ws_act"):
			issue("build-button", "the Workshop has no working button for %s (%s)" % [ws_goal, g._ws_info(ws_goal).state])
			if not ws_goal.begins_with("rod"):
				plan_i += 1
		ws_goal = ""   # a build closes the Workshop by itself; after a Make the next pass presses Close


func craft(r: String) -> bool:
	# True if it did something. By hand: the tray. Otherwise click the station, then Make in its pop-up.
	var rec: Dictionary = g.D.RECIPES[r]
	if not g.afford(rec.cost) or not g.station_up(rec.at):
		return false
	if rec.at == "":
		var c0: int = g.sfx_counts.get("craft", 0)   # a make sounds once, and only to whoever made it
		if not hit(g.tray, "make_" + r):
			issue("tray-button", "no working tray button for " + r)
			return false
		stats.crafted[r] = stats.crafted.get(r, 0) + 1
		checks.append(func():
			if g.sfx_counts.get("craft", 0) > c0:
				stats.made[r] = stats.made.get(r, 0) + 1)
		return true
	if g.station != null:
		if g.tiles[g.station].s != rec.at:
			tap(KEY_ESCAPE)   # another station's pop-up is up: put it away first
		elif hit(g.station_box, "make_" + r):
			stats.crafted[r] = stats.crafted.get(r, 0) + 1
		else:
			issue("station-button", "the %s pop-up has no working button for %s" % [rec.at, r])
			return false
		return true
	for c in g.tiles:
		if g.tiles[c].s == rec.at and station_miss.get(c, 0) < 3:
			click_world(g.iso(Vector2(c)) + Vector2(0, -30))   # the body of the machine, where a player clicks
			checks.append(func():
				if g.station != c:
					station_miss[c] = station_miss.get(c, 0) + 1
					if station_miss[c] == 3:
						issue("station-click", "clicking the %s at %s does not open it; log: %s" % [rec.at, c, last_line()]))
			return true
	return false


func play() -> void:
	var h: Node = g.tabs["Hold"]
	if g.thirst < 30:
		stats.low_water += 1
	if g.hunger < 30:
		stats.low_food += 1
	# survive
	if g.thirst < 55 and g.water > 0:
		press(h, "Drink")
		return
	if g.hunger < 60:
		if press(h, "Eat a ration"):
			return
		for b in buttons(h):
			if b.text == "Eat" and not b.disabled:
				b.emit_signal("pressed")
				return
	if g.debt > 60 and g.count_s("altar") > 0:
		for b in buttons(h):
			if b.text == "Offer" and not b.disabled:
				b.emit_signal("pressed")
				return
	if net != "" and not stats.made.has("plank") and craft("plank"):
		return   # with a friend the stock is shared: each bot makes its own plank, whatever the other has made
	# the thing beneath: walk there and drive it off
	if g.gnaw != null:
		var target: Vector2 = Vector2(g.gnaw.c)
		if g.pos.distance_to(target) > 1.2:
			walk_to(target)
		else:
			release_all()
			tap(KEY_E)
			stats.repels += 1
		return
	release_all()
	# a bite: strike when the marker is inside the zone
	if g.fish_state == 2:
		var mk: float = pingpong(g.marker_t * 1.6, 1.0)
		if absf(mk - g.zone) <= g.zone_w / 2.0 * 0.7:
			tap(KEY_SPACE)
			stats.strikes += 1
			checks.append(func():
				var l := last_line()
				if l.begins_with("Mistimed"):
					stats.misses += 1
					issue("strike-miss", "struck with the marker inside the zone but it counted as a miss")
				elif g.fish_state == 0:
					stats.catches += 1)
		think = 0.0
		return
	if g.rod == 0:
		# no rod yet: make one as soon as the parts exist, and grab salvage by hand until then
		if g.afford(g.D.ROD[1].cost):
			ws_goal = "rod1"
			tap(KEY_B)
			return
		if g.res.plank < 1 and craft("plank"):
			return
		if g.res.rope < 2 and craft("rope"):
			return
		grab_by_hand()
		return
	if try_build():
		return
	for r in ["plank", "rope", "plate", "pipe", "wire", "glue", "oil"]:
		if g.res[r] < 4 and craft(r):
			return
	if g.D.ROD.has(g.rod + 1) and g.afford(g.D.ROD[g.rod + 1].cost):
		ws_goal = "rod%d" % (g.rod + 1)
		tap(KEY_B)
		return
	if g.station != null:
		tap(KEY_ESCAPE)   # done at the station: put its pop-up away before working the water
		return
	# hook salvage in reach
	if g.hook_cd <= 0.0:
		var best = null
		for d in g.debris:
			var sp: Vector2 = g.iso(d.p)
			if sp.x < 8 or sp.y < 8 or sp.x > 680 or sp.y > 530:
				continue   # not on screen yet: a player could not click it either
			if g.tray.get_parent().get_global_rect().has_point(sp * g.SCALE):
				continue   # under the by-hand tray: a player cannot click through that either
			if not d.hook and d.p.distance_to(g.pos) < 7.5 and (best == null or d.p.distance_to(g.pos) < best.p.distance_to(g.pos)):
				best = d
		if best != null:
			click_world(g.iso(best.p))
			stats.hook_clicks += 1
			var dd = best
			checks.append(func():
				if dd.hook or not g.debris.has(dd):
					stats.hooked += 1
				else:
					stats.hook_why[last_line().substr(0, 30)] = stats.hook_why.get(last_line().substr(0, 30), 0) + 1)
			return
	# otherwise fish over the edge
	if g.fish_state == 0:
		var edge: Vector2 = Vector2(-2.5, -0.5) + g.pos
		var found := false
		for k in range(1, 3):
			var cand: Vector2 = g.pos + Vector2(-k, 0)
			if not g.tiles.has(g.cell(cand)):
				edge = g.pos + Vector2(-k - 0.3, 0)
				found = true
				break
		if not found:
			walk_to(g.pos + Vector2(-2, 0), true)   # too far from the water: go to the edge, as a player would
			return
		mouse_to(g.iso(edge))
		checks.append(func():
			tap(KEY_F)
			stats.casts += 1
			checks.append(func():
				if g.fish_state == 0 and g.modal == null:
					stats.cast_fail += 1
					if stats.cast_fail > 20 and stats.cast_fail > stats.casts / 2:
						issue("cast-fail", "F does not cast: %s" % last_line())))


func try_build() -> bool:
	if plan_i >= plan.size():
		return false
	var id: String = plan[plan_i]
	var b: Dictionary = g.D.BUILD[id]
	if not g.afford(b.cost):
		return false
	var c = find_spot(id)
	if c == null or g.tier_lock(g.tier_of(id)) != "":
		plan_i += 1   # nowhere to put it, or its tier is shut (the station that opens it was lost): move on
		return false
	if g.build != id:
		# pick it in the Workshop first; the click on the raft follows once it is in hand
		ws_goal = id
		tap(KEY_B)
		return true
	var before: Dictionary = g.res.duplicate()
	checks.append(func():
		click_world(g.iso(Vector2(c)))
		checks.append(func():
			if g.res == before:
				issue("build-no-effect", "%s at %s did nothing; log: %s" % [id, c, last_line()])
			else:
				stats.built[id] = stats.built.get(id, 0) + 1
			tap(KEY_ESCAPE)
			checks.append(func(): pass)))
	plan_i += 1
	return true


func find_spot(id: String):
	var keys: Array = g.tiles.keys()
	keys.sort_custom(func(a, b): return Vector2(a).length() < Vector2(b).length())
	if id == "tile":
		for c in keys:
			for n in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				if not g.tiles.has(c + n):
					return c + n
		return null
	if id == "hull":
		for c in keys:
			if g.tiles[c].k != "hull":
				return c
		return null
	for c in keys:
		if g.tiles[c].s == "" and c != g.cell(g.pos):
			return c
	return null


func grab_by_hand() -> void:
	var best = null
	for d in g.debris:
		if not d.hook and (best == null or d.p.distance_to(g.pos) < best.p.distance_to(g.pos)):
			best = d
	if best == null:
		return
	if best.p.distance_to(g.pos) < 1.7:
		tap(KEY_F)
		stats.grabs += 1
	else:
		walk_to(best.p, true)   # as far as the raft allows


func walk_to(target: Vector2, quiet := false) -> void:
	var d: Vector2 = target - g.pos
	release_all()
	var s: float = (d.x + d.y) / 2.0
	var a: float = (d.y - d.x) / 2.0
	if s > 0.2: key(KEY_S, true)
	elif s < -0.2: key(KEY_W, true)
	if a > 0.2: key(KEY_A, true)
	elif a < -0.2: key(KEY_D, true)
	if g.pos.distance_to(last_pos) < 0.001:
		stuck_t += 0.15
		if stuck_t > 6.0 and not quiet:
			issue("stuck", "cannot walk from %s to %s" % [g.pos, target])
			stuck_t = 0.0
	else:
		stuck_t = 0.0
	last_pos = g.pos


func finish() -> void:
	set_process(false)
	release_all()
	print("PLAYTEST DONE  game-seconds %.0f" % t)
	print("runs ended %d, furthest day %d, max tiles %d, unlocks bought %d, tithes due %d, debt peak %.0f" % [stats.runs, stats.max_day, stats.tiles_max, stats.unlocks, stats.tithes, stats.debt_peak])
	print("hook clicks %d (took %d), casts %d (failed %d), strikes %d (catches %d, misses %d), repels %d" % [stats.hook_clicks, stats.hooked, stats.casts, stats.cast_fail, stats.strikes, stats.catches, stats.misses, stats.repels])
	print("hook misses by last log line %s" % [stats.hook_why])
	print("grabs by hand %d, rod at end %d, seconds to first rod %s" % [stats.grabs, g.rod, stats.get("rod_at", "never")])
	print("ticks starving %d, ticks parched %d" % [stats.low_food, stats.low_water])
	print("built %s" % [stats.built])
	print("crafted %s" % [stats.crafted])
	print("resources at end %s" % [g.res])
	for e in stats.ends:
		print("  ended ", e)
	print("tithes paid in the final run %d, next price %d" % [g.tithes, g.tithe_price()])
	print("guide reached step %d of %d (finished: %s)" % [g.guide_step, g.GUIDE.size(), g.meta.guided])
	print("sounds fired %s" % [g.sfx_counts])
	var never := []
	for n in g.sfx_streams:
		if not n.ends_with("_loop") and not g.sfx_counts.has(n) and not n.begins_with("creak"):
			never.append(n)
	print("sounds never fired %s; loops playing %s" % [never, g.amb.keys()])
	print("issues: %s" % [issues])
	if net == "":
		get_tree().quit()
