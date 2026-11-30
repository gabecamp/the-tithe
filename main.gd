extends Control
# The Tithe. One scene, one script: simulation, UI and drawing.
# ponytail: split into nodes when animation or saving mid-run arrives.

const D = preload("res://data.gd")
const SCALE := 2                      # world renders at 960x540, shown at 2x in a 1080 window
const ORIGIN := Vector2(345, 248)     # raft centre in low-res pixels
const VIEW_SEA := Rect2(8, 8, 616, 420)   # the open sea, low-res: left of the side panel's frame, above the tray's
const SAVE := "user://tithe.cfg"
const DAY_LEN := 150.0
const NIGHT_LEN := 75.0
const RUN_SAVE := "user://run.json"
const KEYS_DEFAULT := {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "act": KEY_F, "strike": KEY_SPACE,
	"repel": KEY_E, "bestiary": KEY_J, "mute": KEY_M, "workshop": KEY_B}
const KEY_LABELS := {"up": "Walk up", "down": "Walk down", "left": "Walk left / port", "right": "Walk right / starboard",
	"act": "Grab / cast", "strike": "Strike", "repel": "Drive off / helm", "bestiary": "Bestiary", "mute": "Mute", "workshop": "Workshop"}
const SPOIL := 240.0                  # seconds before raw catch turns
# Same colours as art/tithe.px.js plus the lit and shadowed tones the lighting lands on.
const PAL := ["0a0f14", "0d2b33", "123c45", "1b5560", "4fd0d0", "a8f0e8", "2a1c18", "4a3026", "6e4a34",
	"96704a", "c8502a", "e89a3c", "f4d67a", "cfc8b0", "3a4654", "66788a", "5d3a6e", "3f7a45",
	"1a1530", "2d2148", "4a2f5e", "3a2a3a", "c84a7a", "e8552a", "b0603a", "d8a070",
	"8a8a3a", "c8c05a", "2a6a5a", "5f8a78", "8ab8a0", "7ae0b0", "f8f0c8"]
# What a structure throws: colour and reach in low-res pixels.
const LIGHT := {"lantern": [Color(1.0, 0.72, 0.30), 130.0], "grill": [Color(1.0, 0.40, 0.16), 80.0],
	"ward": [Color(0.25, 0.95, 0.85), 70.0], "boiler": [Color(1.0, 0.45, 0.15), 70.0],
	"smelter": [Color(1.0, 0.5, 0.2), 70.0], "choir": [Color(0.9, 0.25, 0.55), 100.0],
	"shockhull": [Color(0.3, 0.9, 1.0), 80.0], "battery": [Color(0.2, 0.7, 0.75), 40.0]}
const TILE_VARIANTS := {"junk": 3, "plank": 4, "hull": 2}
const EXTRA_SPRITES := ["player", "pirate_bald_player", "wood", "weed", "scrap", "bottle", "crate", "lighthouse"]

var world: Node2D
var tex := {}
var mat: ShaderMaterial
var sv: SubViewport
var title_font: Font
var tabs := {}             # dock section name ("Stock", "Hold", "To make") -> VBoxContainer
var stat_label: Label      # the Vitals block
var owed_num: Label        # the ledger head: "34 of 100", its bar, and the line under it
var owed_bar: ProgressBar
var owed_line: Label
var taken_l: Label         # the Taken list: what was taken on the left, what it cost on the right
var taken_r: Label
var taken := []            # the debt log: [{"l": label, "a": amount, "n": times}], newest last, 40 at most
var tray_tex: Texture2D = null
var tray_fx: Control        # the tray's frame art, drawn behind its buttons
var tray: HBoxContainer    # by-hand recipes, always on screen
var station = null         # Vector2i of the station whose pop-up is open, or null
var station_box: PanelContainer
var station_vb: VBoxContainer
var ws_cat := "Parts"      # Workshop: chosen category, chosen entry, and whether the tree view is up
var ws_sel := ""
var ws_tree := false
var log_box: PanelContainer     # the chat box above the tray: one line showing, the rest scrolls
var log_rtl: RichTextLabel
var modal: Control = null
var modal_box: VBoxContainer   # the text column of the open modal
var dirty := true
var meta := {"marks": 0, "unlocks": [], "bestiary": [], "guided": false, "music": true, "music_vol": 0.8, "sfx_vol": 0.8, "fullscreen": false, "autosave": true, "keys": {}}

var tiles := {}            # Vector2i -> {"hp": int, "s": String, "k": String, "v": int}
var pos := Vector2.ZERO    # player, in grid units
var res := {}
var hold := []             # [{"id": String, "age": float}]
var baits := {"chum": 0, "gland": 0}
var bait := ""
var cast_bait := ""
var hunger := 100.0
var thirst := 100.0
var sanity := 100.0
var health := 100.0
var debt := 0.0
var debt_rate := 0.0       # per minute, from machines
var water := 3
var rod := 1
var clock := 0.0
var run_t := 0.0
var day := 1
var was_night := false
var misses := []           # casts that missed: {"g": where the hook lands, "t": seconds so far, "cd": seconds in the air}
var debris := []           # {"p": Vector2, "k": String, "hook": bool, "ghost": bool}
var spawn_t := 1.0
var hook_cd := 0.0
var fish_state := 0        # 0 idle, 1 waiting, 2 bite
var fish_t := 0.0
var marker_t := 0.0
var bob := Vector2.ZERO
var zone := 0.5
var zone_w := 0.2
var pending := ""
var gnaw = null            # {"c": Vector2i, "t": float, "hits": int, "biting": bool}
var gnaw_t := 300.0         # seconds until the first visit from beneath (5 minutes): time to build a raft first
var build := ""
var helm := false          # at the rudder, steering; not saved (one per player once there are two)
var lines := PackedStringArray()
var new_entries := 0
var alive := true
# networks
var steam_sup := 0
var steam_dem := 0
var steam_ok := false
var pow_sup := 0.0
var pow_dem := 0
var power_ok := false
var charge := 0.0
var cap := 0.0
var fuel_t := 0.0
var weight := 0
var buoy := 0
var tm := {}               # per-machine timers, by build id
# sound
var sfx_streams := {}
var sfx_pool: Array[AudioStreamPlayer] = []
var amb := {}              # loop name -> AudioStreamPlayer
var creak_t := 4.0
var muted := false
var guide_box: VBoxContainer
var guide_head: Label
var guide_label: Label
var guide_step := 0
var heading := -2.356     # radians in grid space: the way the raft is travelling
var wander := 0.0         # how the current is turning the raft while it cannot steer
var wander_t := 0.0
var drift := Vector2(0.6, 0.6)   # how the sea moves past the raft, per second
var sea_off := Vector2.ZERO
var wpos := Vector2.ZERO    # where the raft is on the sea, in tiles
var light := Vector2(300, 0)   # where the lighthouse really is
var at_door := false         # alongside it last tick, so the shut door is said once
var wreck = null            # {"w": Vector2, "t": float} or null
var wreck_t := 60.0
var fogs := []              # [{"w": Vector2, "r": float}]
var fog_t := 100.0
var in_fog := false
var isle := {"w": Vector2.ZERO, "m": false, "lock": false, "lamp": Vector2i.ZERO, "read": 0}   # the Dead Lamp: where it is, moored, re-moor lock, its cell, lines found
var isle_wait := 0.0       # seconds before the next island line may show: the log shows one at a time
var land := {}              # Vector2i -> shade: island ground while moored. Never in tiles, so nothing is built or gnawed there
# the island is the Island B painting (art/gen/isle_b.png), which only faces one way: its dock runs down-left to the raft.
# Cells are relative to the dock's first one: the dock (0, 0) to (0, -9), then the rock either side of it.
const ISLE_CELLS := [Vector2i(0, 0), Vector2i(0, -1), Vector2i(0, -2), Vector2i(0, -3), Vector2i(0, -4), Vector2i(0, -5),
	Vector2i(0, -6), Vector2i(0, -7), Vector2i(0, -8), Vector2i(0, -9), Vector2i(-1, -4), Vector2i(-1, -5), Vector2i(1, -8), Vector2i(1, -9),
	Vector2i(1, -3), Vector2i(2, -3), Vector2i(3, -3), Vector2i(1, -5), Vector2i(1, -6),   # lower rocks
	Vector2i(-2, -4), Vector2i(-2, -5), Vector2i(2, -8), Vector2i(2, -9), Vector2i(3, -7), Vector2i(3, -8)]   # side and far rocks
const NET_SIDES := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT]
const NET_TIE := Vector2(1, 1)   # the end of the net art's line: what is tied to the raft
const NET_KNOT := Vector2(22, 21)   # where that line meets the mesh
const ISLE_END := Vector2i(0, -9)   # the Dead Lamp stands at the far end of the dock
const ISLE_AT := Vector2(45, 360)   # the painting's pixel under the first dock cell
# the lamp post and mooring posts on the near side of the dock, drawn again over anyone standing behind their foot
const ISLE_FRONT := [[Rect2(255, 231, 20, 24), 312.0], [Rect2(261, 255, 10, 57), 312.0], [Rect2(333, 198, 11, 49), 247.0],
	[Rect2(355, 197, 11, 41), 238.0], [Rect2(203, 283, 11, 44), 327.0], [Rect2(92, 342, 13, 29), 371.0]]   # [piece, its foot's y]
var view := Vector2.ZERO    # this machine's view shift in whole low-res pixels (iso and uniso both use it): moored, it frames the island
var view_f := Vector2.ZERO  # the same, eased and unrounded
var tithes := 0            # how many times the tithe has been paid this run
var at_title := false
var rebind := ""            # the action waiting for a key press in the Controls screen
var cast_t := 9.0         # seconds since the cast: drives the line's arc
var caustic_a: ImageTexture      # caustics: two Voronoi webs, built once (see _web)
var caustic_b: ImageTexture
var caustic_layer: Node2D        # the sea base and caustics, drawn behind the world
var caustic_mat: ShaderMaterial  # caustic.gdshader
var vial_row: Control            # the four vitals as glass vials, under the Owed line
var vial_tex: Texture2D = null
var border_fx: Control           # the dock's border: the frame art, with a lid over each big eye, drawn over the panel
var border_h_last := -1.0
var border_margin: MarginContainer  # the text margins, set from the frame's opening (see _fit_border)
var border_t := 0.0
var blink_left := 0.0            # seconds left in the current blink
var blink_next := 55.0           # seconds until the next blink (about a minute)
var border_tex: Texture2D = null # the frame art, loaded on first draw
var learned := []           # book ids written out this run (data.gd BOOKS)
var net_hauls := 0          # loot taken by nets this run (logged every fifth haul)
var walk_t := 0.0         # time spent walking (kept for the fishing hand)
var walk_phase := 0.0     # distance walked in steps: the gait follows speed, not the clock
var shot_walk := false   # --shot walk holds a pose instead of following the keys
var walk_amp := 0.0       # bob amplitude, eases in while walking and out after stopping
var draw_pos := Vector2.ZERO   # the sprite's smoothed screen position; rounded only when drawn
var facing := 1.0         # -1 when walking toward the left of the screen
var pops := []            # catches rising off the line: {id, t}
var guide_t := 0.0
var sfx_counts := {}         # how often each sound fired (read by the play-test bot)
# Two players on one raft (net.gd holds the peer). The host simulates and writes everything; a client sends what its
# player does and draws what the host sends. Each player's own state is the PV variables: the host keeps its own in the
# globals and a friend's in players, and swaps a friend's in (_as) to run the same single-player code for them.
const PROTO := 4               # the message version: bump it when the RPCs or the snapshot change; a mismatch is refused
const SNAP_DT := 0.1             # seconds between snapshots
const PV := ["pos", "facing", "walk_t", "walk_phase", "walk_amp", "fish_state", "fish_t", "marker_t", "bob", "zone", "zone_w",
	"pending", "bait", "cast_bait", "cast_t", "hook_cd", "build", "helm", "pops"]
const SNAP_PV := ["pos", "facing", "walk_phase", "walk_amp", "fish_state", "marker_t", "bob", "zone", "zone_w", "bait", "cast_t",
	"hook_cd", "helm", "pops"]   # what a snapshot carries per player
const SNAP_W := ["tiles", "debris", "res", "hold", "baits", "water", "rod", "hunger", "thirst", "sanity", "health", "debt",
	"debt_rate", "clock", "run_t", "day", "gnaw", "gnaw_t", "misses", "taken", "heading", "drift", "sea_off", "wpos", "light",
	"wreck", "fogs", "in_fog", "isle", "land", "steam_sup", "steam_dem", "steam_ok", "pow_sup", "pow_dem", "power_ok", "charge", "cap", "weight",
	"buoy", "tithes", "learned", "run_id"]   # the shared run, as a snapshot carries it
# What a friend may ask the host to do, and the kind of each argument. Anything else is refused (see _act_ok).
const ACTS := {"_drink": [], "_eat_ration": [], "_cycle_bait": [], "_craft_rod": [], "_craft_gland": [], "_craft_compass": [], "_grab": [],
	"_strike": ["mark"], "_repel": [], "_eat": ["fish"], "_offer": ["fish"], "_chum": ["fish"], "_render": ["fish"],
	"_make": ["recipe"], "_craft_book": ["book"], "_cast": ["at"], "_hook": ["at"], "_place_at": ["build", "cell"]}
var net: Node                    # net.gd
var net_role := ""               # "" alone, "host", or "client"
var joined := false              # client: the host has welcomed us
var players := {}                # peer id -> PV values. Host: each friend (plus "inp", their held keys). Client: the host.
var host_stash := {}             # host: its own PV values while a friend's are swapped into the globals
var cur := 1                     # whose PV values the globals hold now; 1 is the host, and the only player alone
var in_world := false            # inside the shared part of _tick: what it says and plays, everyone hears
var run_id := 0                  # new_run bumps it; a client that sees a new one starts the new run with the host
var snap_t := 0.0
var snap_seq := 0
var interp := {}                 # client: peer id -> [from, to, seconds]: positions glide between snapshots
var panel_key := 0               # client: hash of what the side panel shows; a snapshot rebuilds it only on a change
var rejected := 0                # host: a friend's messages refused (unknown action, bad arguments)
var ticks := 0                   # _tick calls (a client must make none)
var rebuilds := 0                # side-panel rebuilds (a snapshot that changes nothing it shows must not cause one)
var other_tex := ""              # the texture key the other player was last drawn with, and how often (net test)
var other_draws := 0
var left_msg := ""               # client: why it went back to the title


func _ready() -> void:
	_load()
	for n in EXTRA_SPRITES:
		tex[n] = load("res://art/out/sprites/%s.png" % n)
	for id in D.BUILD:
		var path := "res://art/out/sprites/%s.png" % id
		if ResourceLoader.exists(path):
			tex[id] = load(path)
	for k in TILE_VARIANTS:
		for i in TILE_VARIANTS[k]:
			tex["tile_%s_%d" % [k, i]] = load("res://art/out/sprites/tile_%s_%d.png" % [k, i])
	for i in 7:
		tex["clutter_%d" % i] = load("res://art/out/sprites/clutter_%d.png" % i)
	# Generated art (picked in the art picker) replaces the hand-drawn sprite of the same name,
	# and adds bestiary portraits (fish_<id>) and two illustrations (set_collector, set_beneath).
	var gd := DirAccess.open("res://art/gen")
	if gd:
		# an exported game lists "x.png.import" / "x.png.remap", not "x.png", so strip those first
		for f in gd.get_files():
			var png: String = f.trim_suffix(".import").trim_suffix(".remap")
			if png.ends_with(".png") and not tex.has("gen:" + png):
				tex["gen:" + png] = true
				tex[png.get_basename()] = load("res://art/gen/" + png)
	_theme()
	_audio_setup()

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.stretch_shrink = SCALE
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(svc)
	mat = ShaderMaterial.new()
	mat.shader = load("res://crt.gdshader")
	var pv := PackedVector3Array()
	for h in PAL:
		var pc := Color(h)
		pv.append(Vector3(pc.r, pc.g, pc.b))
	mat.set_shader_parameter("pal", pv)
	svc.material = mat
	sv = SubViewport.new()
	svc.add_child(sv)
	world = Node2D.new()
	sv.add_child(world)
	world.draw.connect(_draw_world)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -540
	add_child(panel)
	panel.theme = _small()
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())   # no dark box: the frame art sits straight on the sea
	var vb := VBoxContainer.new()
	# the frame art sets the panel's size and where the text may sit (see _fit_border)
	var margin := MarginContainer.new()
	border_margin = margin
	panel.add_child(margin)
	# the text sits in a control the size of the opening, which clips: long lines stop at the stone
	var clip := Control.new()
	clip.clip_contents = true
	margin.add_child(clip)
	clip.add_child(vb)
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	border_fx = Control.new()
	border_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	border_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(border_fx)
	panel.move_child(border_fx, 0)          # the frame sits behind the text
	border_fx.draw.connect(_draw_border)
	# Owed: the one total, always in view. Everything under it scrolls.
	var orow := HBoxContainer.new()
	vb.add_child(orow)
	_text(orow, "Owed", true, 36).autowrap_mode = TextServer.AUTOWRAP_OFF
	owed_num = Label.new()
	owed_num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	owed_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	owed_num.size_flags_vertical = Control.SIZE_SHRINK_END
	owed_num.add_theme_font_override("font", title_font)
	owed_num.add_theme_font_size_override("font_size", 26)
	owed_num.add_theme_color_override("font_color", Color("f4d67a"))
	orow.add_child(owed_num)
	owed_bar = ProgressBar.new()
	owed_bar.show_percentage = false
	owed_bar.custom_minimum_size.y = 16
	owed_bar.add_theme_stylebox_override("background", _flat("123c45", "1b5560", 0))
	owed_bar.add_theme_stylebox_override("fill", _flat("e89a3c", "", 0))
	vb.add_child(owed_bar)
	owed_line = Label.new()
	owed_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	owed_line.add_theme_color_override("font_color", Color("66788a"))
	vb.add_child(owed_line)
	# the four vitals as glass vials: the liquid's height is the value, its colour says how low it is
	vial_row = Control.new()
	vial_row.custom_minimum_size.y = 150.0
	vial_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(vial_row)
	vial_row.draw.connect(_draw_vials)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	_text(body, "Taken", true)
	var trow := HBoxContainer.new()
	body.add_child(trow)
	taken_l = Label.new()
	taken_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	taken_l.clip_text = true
	trow.add_child(taken_l)
	taken_r = Label.new()
	taken_r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	taken_r.custom_minimum_size.x = 48.0   # the value keeps its width; the item name gives way instead
	taken_r.add_theme_color_override("font_color", Color("e89a3c"))
	trow.add_child(taken_r)
	_text(body, "Vitals", true)
	stat_label = Label.new()
	stat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(stat_label)
	for n in ["Stock", "Hold", "To make"]:
		_text(body, n, true)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(v)
		tabs[n] = v

	guide_box = VBoxContainer.new()
	guide_box.position = Vector2(18, 14)
	guide_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guide_box)
	guide_head = Label.new()
	guide_head.add_theme_font_override("font", title_font)
	guide_head.add_theme_font_size_override("font_size", 36)
	guide_head.add_theme_color_override("font_color", Color("e89a3c"))
	guide_box.add_child(guide_head)
	guide_label = Label.new()
	guide_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide_label.custom_minimum_size.x = 560
	guide_label.add_theme_color_override("font_shadow_color", Color("0a0f14"))
	guide_label.add_theme_constant_override("shadow_offset_x", 2)
	guide_label.add_theme_constant_override("shadow_offset_y", 2)
	guide_box.add_child(guide_label)
	# the message log, as a small chat box: one line showing, the mouse wheel scrolls back through older ones
	log_box = PanelContainer.new()
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.04, 0.06, 0.08, 0.8)
	lsb.border_color = Color("1b5560")
	lsb.set_border_width_all(2)
	lsb.set_content_margin_all(6)
	log_box.add_theme_stylebox_override("panel", lsb)
	log_rtl = RichTextLabel.new()
	log_rtl.bbcode_enabled = false
	log_rtl.fit_content = false
	log_rtl.scroll_active = true
	log_rtl.selection_enabled = false
	log_rtl.mouse_filter = Control.MOUSE_FILTER_PASS
	log_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_rtl.custom_minimum_size = Vector2(1020.0, 31.0)   # about one line of the log's text
	log_rtl.add_theme_font_size_override("normal_font_size", 26)
	log_rtl.add_theme_color_override("default_color", Color("cfc8b0"))
	log_box.add_child(log_rtl)
	var tp := PanelContainer.new()
	tp.theme = _small()
	var tsb := StyleBoxEmpty.new()    # the frame art is the box; its margins hold the chat line and buttons inside the opening
	tsb.content_margin_left = TF_OPEN_L * TRAY_S
	tsb.content_margin_right = TF_OPEN_R * TRAY_S
	tsb.content_margin_top = TF_OPEN_T * TRAY_S
	tsb.content_margin_bottom = TF_OPEN_B * TRAY_S
	tp.add_theme_stylebox_override("panel", tsb)
	tp.custom_minimum_size.y = 2.0 * TF_CORNER_H * TRAY_S    # the two corners just meet
	tp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tp.position += Vector2(6, -4)
	add_child(tp)
	# a container lays its children inside its own margins, so the frame is a sibling that follows the tray's rect
	tray_fx = Control.new()
	tray_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tray_fx)
	move_child(tray_fx, tp.get_index())
	tray_fx.draw.connect(_draw_tray_frame)
	tp.item_rect_changed.connect(func():
		tray_fx.position = tp.position
		tray_fx.size = tp.size)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	tp.add_child(tvb)
	tvb.add_child(log_box)     # the chat line sits over the by-hand row, inside the same frame
	tray = HBoxContainer.new()
	tray.add_theme_constant_override("separation", 10)
	tvb.add_child(tray)
	station_box = PanelContainer.new()
	station_box.theme = _small()
	station_box.add_theme_stylebox_override("panel", _flat("0a0f14", "e89a3c"))
	station_box.visible = false
	add_child(station_box)
	station_vb = VBoxContainer.new()
	station_vb.custom_minimum_size.x = 560   # room for a recipe's name beside its slots and button
	station_box.add_child(station_vb)

	net = load("res://net.gd").new()
	net.name = "Net"
	add_child(net)
	multiplayer.peer_disconnected.connect(_friend_gone)
	multiplayer.connected_to_server.connect(func(): if net_role == "client": _s_hello.rpc_id(1, PROTO))
	multiplayer.server_disconnected.connect(func(): _leave.call_deferred("Your friend's game has closed. You are back on your own."))
	multiplayer.connection_failed.connect(func(): _leave.call_deferred(UNREACHABLE))
	new_run()
	if not _testing():
		_apply_window()
		_title()
	var args := OS.get_cmdline_user_args()
	if "--selfcheck" in args:
		_selfcheck()
	elif "--playtest" in args:
		var bot: Node = load("res://playtest.gd").new()
		add_child(bot)
	elif "--shot" in args:
		_shot(args[args.find("--shot") + 1])
	elif _net_mode():
		var nt: Node = load("res://nettest.gd").new()   # net test and by-hand modes, see nettest.gd
		nt.name = "NetTest"
		add_child(nt)


func new_run() -> void:
	tiles.clear()
	debris.clear()
	hold.clear()
	lines.clear()
	tm.clear()
	var n := 3 if has_unlock("pile") else 2
	for x in n:
		for y in n:
			_new_tile(Vector2i(x, y), "junk")
	if has_unlock("catcher"):
		tiles[Vector2i(n - 1, n - 1)].s = "catcher"
	pos = Vector2.ZERO
	res = {}
	for r in D.RES:
		res[r] = 0
	baits = {"chum": 3 if has_unlock("tin") else 0, "gland": 0}
	bait = ""
	hunger = 100.0
	thirst = 100.0
	sanity = 100.0
	health = 100.0
	debt = 0.0
	water = 3
	rod = 2 if has_unlock("line") else 0
	heading = randf_range(-PI, PI)
	wpos = Vector2.ZERO
	light = Vector2.from_angle(randf_range(-PI, PI)) * 420.0
	wreck = null
	wreck_t = 60.0
	fogs.clear()
	fog_t = 100.0
	isle = _new_isle(Vector2.ZERO)
	land.clear()
	tithes = 0
	taken.clear()
	station = null
	helm = false
	clock = 0.0
	run_t = 0.0
	day = 1
	was_night = false
	fish_state = 0
	net_hauls = 0
	learned = []
	gnaw = null
	gnaw_t = 300.0
	build = ""
	new_entries = 0
	charge = 0.0
	fuel_t = 0.0
	steam_ok = false
	power_ok = false
	alive = true
	dirty = true
	_carry_friends()
	say("You wake on a pile of rubbish. The current already has you.")
	say("Walk to the edge and press {act} to grab what drifts close. Everything you build is owed for.")


# ---------- helpers ----------

func iso(p: Vector2) -> Vector2:
	return ORIGIN + view + Vector2((p.x - p.y) * 48.0, (p.x + p.y) * 24.0)

func uniso(s: Vector2) -> Vector2:
	var a := (s.x - ORIGIN.x - view.x) / 48.0
	var b := (s.y - ORIGIN.y - view.y) / 24.0
	return Vector2((a + b) / 2.0, (b - a) / 2.0)

func cell(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.y))

func chash(c: Vector2i) -> int:
	return absi(c.x * 73856093 ^ c.y * 19349663)

func is_night() -> bool:
	return clock >= DAY_LEN

func has_unlock(id: String) -> bool:
	return id in meta.unlocks

func count_s(s: String) -> int:
	var n := 0
	for c in tiles:
		if tiles[c].s == s:
			n += 1
	return n

func running(id: String) -> bool:
	# A machine works if it is on the raft and its network is up.
	if count_s(id) == 0:
		return false
	var b: Dictionary = D.BUILD[id]
	if b.get("steam", 0) < 0 and not steam_ok:
		return false
	if b.get("pow", 0) < 0 and not power_ok:
		return false
	return true

func _new_tile(c: Vector2i, k: String) -> void:
	tiles[c] = {"hp": 4, "s": "", "k": k, "v": chash(c) % int(TILE_VARIANTS[k])}

func max_hp(c: Vector2i) -> int:
	return 8 if tiles[c].k == "hull" else 4

func afford(cost: Dictionary) -> bool:
	for k in cost:
		if res[k] < cost[k]:
			return false
	return true

func pay(cost: Dictionary) -> void:
	for k in cost:
		res[k] -= cost[k]
	dirty = true

func cost_str(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in cost:
		parts.append("%d %s" % [cost[k], k])
	return ", ".join(parts)

func K(a: String) -> int:
	# The key bound to an action. Tests always use the defaults, whatever the player has set.
	if _testing():
		return KEYS_DEFAULT[a]
	return int(meta.keys.get(a, KEYS_DEFAULT[a]))

func kname(a: String) -> String:
	return OS.get_keycode_string(K(a))

func held(a: String) -> bool:
	return Input.is_physical_key_pressed(K(a))

func keymap() -> Dictionary:
	var m := {"walk": kname("up") + kname("left") + kname("down") + kname("right")}
	for a in KEYS_DEFAULT:
		m[a] = kname(a)
	return m

func say(t: String) -> void:
	# host: a friend's own messages go to them only, the world's go to everyone; sent before the key names are filled in,
	# so each machine names its own keys
	if net_role == "host" and not players.is_empty():
		if cur != 1:
			_c_say.rpc_id(cur, t)
			return
		if in_world:
			for id in players:
				_c_say.rpc_id(id, t)
	t = t.format(keymap())   # messages name keys as {act}, {strike} ... so rebinding keeps them true
	# the same message again bumps a counter instead of filling the log
	var last := lines[-1] if lines.size() > 0 else ""
	var base := last.get_slice("  (x", 0)
	if base == t:
		var n := last.get_slice("  (x", 1).trim_suffix(")").to_int() if "  (x" in last else 1
		lines[-1] = "%s  (x%d)" % [t, n + 1]
	else:
		lines.append(t)
	while lines.size() > 80:
		lines.remove_at(0)
	if log_rtl:
		# stay on the newest line, unless the player has scrolled back to read
		var bar := log_rtl.get_v_scroll_bar()
		var at_end := log_rtl.get_line_count() <= 2 or bar.value + bar.page >= bar.max_value - 4.0   # an unlaid-out bar reads max 100, so a short log counts as at the end
		log_rtl.text = "\n".join(lines)
		if at_end:
			_log_to_end()

func _log_to_end() -> void:
	# the chat box shows its newest line: wait for the text to lay out, then scroll to the bottom
	await get_tree().process_frame
	await get_tree().process_frame
	if log_rtl:
		log_rtl.scroll_to_line(maxi(0, log_rtl.get_line_count() - 1))


func add_debt(x: float, label := "Other", n := 1) -> void:
	# The total is the authority. Each change is also written into the Taken log under its label,
	# as the amount that actually landed (the total stops at 0 and at 100).
	var was := debt
	debt = clampf(debt + x, 0.0, 100.0)
	if debt != was:
		var e := {"l": label, "a": 0.0, "n": 0}
		for i in taken.size():
			if taken[i].l == label:
				e = taken[i]
				taken.remove_at(i)
				break
		e.a += debt - was
		e.n += n
		taken.append(e)   # newest last
		if taken.size() > 40:
			taken.remove_at(0)   # what falls off shows as "Earlier, not itemised"
	if debt >= 100.0 and alive and modal == null:
		_collector()

func every(id: String, period: float, dt: float) -> bool:
	# True once per period while called each tick.
	tm[id] = tm.get(id, 0.0) + dt
	if tm[id] >= period:
		tm[id] = 0.0
		return true
	return false

func hold_counts() -> Dictionary:
	var out := {}
	for f in hold:
		out[f.id] = out.get(f.id, 0) + 1
	return out


# ---------- simulation ----------

var _dt_draw := 0.0

func _process(dt: float) -> void:
	_dt_draw = dt
	_border_tick(dt)
	if net_role == "client":
		_client_frame(dt)
	elif alive and (modal == null or _net_live()):   # alone, a menu pauses the world; with a friend aboard it runs on
		_tick(dt)
	if net_role == "host":
		_send_snaps(dt)
	_audio_tick(dt)
	_guide_tick(dt)
	pops = pops.filter(func(pp): return pp.t < 1.6)
	if station != null and not tiles.has(cell(pos)):
		station = null   # walked ashore: a station's pop-up is worked only from the raft
		dirty = true
	# the view eases toward framing the island (and back after casting off), in whole pixels so the art stays crisp
	var vt := _view_target()
	view_f = view_f.lerp(vt, 1.0 - exp(-4.0 * dt))
	if view_f.distance_to(vt) < 0.5:
		view_f = vt
	view = view_f.round()
	if dirty:
		_rebuild()
	var b := "none"
	if bait != "":
		b = "%s (%d)" % [bait, baits[bait]]
	owed_num.text = "%d of 100" % debt
	owed_bar.value = debt
	owed_line.text = "Day %d, %s. It adds %.1f a minute for what stands." % [day, "night" if is_night() else "day", debt_rate]
	if vial_row != null:
		vial_row.queue_redraw()
	# Taken: the six newest lines; anything older, too small to show, or from before the log was kept, is one line
	var tl := PackedStringArray()
	var ta := PackedStringArray()
	var rest := debt
	for i in taken.size():
		var e: Dictionary = taken[i]
		if i >= taken.size() - 6 and absf(e.a) >= 0.05:
			rest -= e.a
			tl.append(e.l if e.n < 2 else "%s x%d" % [e.l, e.n])
			ta.append("%+.1f" % e.a)
	if absf(rest) >= 0.05:
		tl.insert(0, "Earlier, not itemised")
		ta.insert(0, "%+.1f" % rest)
	taken_l.text = "\n".join(tl) if tl.size() > 0 else "Nothing yet."
	taken_r.text = "\n".join(ta)
	stat_label.text = "%s   Bait: %s\nSteam %d of %d in use %s    Load %d of %d\nPower %d of %d in use %s   Battery %d of %d stored\n%s" % [
		("Rod %d" % rod) if rod > 0 else "No rod", b,
		steam_dem, steam_sup, "" if steam_dem == 0 else ("up" if steam_ok else "COLD"), weight, buoy,
		pow_dem, pow_sup, "" if pow_dem == 0 else ("up" if power_ok else "DARK"), charge, cap, _nav_line()]
	if station_box.visible:
		# the pop-up stands over its station, kept inside the sea view
		station_box.reset_size()
		var top := (iso(Vector2(station)) - Vector2(0, tex[tiles[station].s].get_height())) * SCALE
		station_box.position = Vector2(clampf(top.x - station_box.size.x / 2.0, 8.0, 1372.0 - station_box.size.x),
			maxf(8.0, top.y - station_box.size.y))
	_lights()
	world.queue_redraw()
	if caustic_layer != null:
		caustic_layer.queue_redraw()


func _tick(dt: float) -> void:
	# only the host (or a player alone) runs this; what the world says here, every player hears
	ticks += 1
	in_world = true
	_sim(dt)
	in_world = false


func _sim(dt: float) -> void:
	run_t += dt
	clock += dt
	if clock >= DAY_LEN + NIGHT_LEN:
		clock = 0.0
		day += 1
		sanity = minf(100.0, sanity + 10.0)
		say("Day %d. The current has not let go." % day)
		sfx("dawn")
		if meta.autosave and _save_run_file():
			say("Saved at dawn.")
	var night := is_night()
	if night and not was_night:
		say("Night. The lighthouse is back, and closer.")
		sfx("dusk")
	was_night = night

	hunger = maxf(0.0, hunger - dt * 100.0 / 900.0)   # 15 minutes from full to empty
	thirst = maxf(0.0, thirst - dt * 100.0 / 720.0)   # 12 minutes
	var sd := 0.3
	if night:
		sd = -0.5 * (0.5 if count_s("lantern") > 0 else 1.0)
	sd -= 0.05 * count_s("choir")
	if in_fog:
		sd -= 0.7
	sanity = clampf(sanity + sd * dt, 0.0, 100.0)
	if hunger <= 0.0 or thirst <= 0.0:
		health -= 2.0 * dt
	elif hunger > 50.0 and thirst > 50.0:
		health = minf(100.0, health + 0.5 * dt)
	if sanity <= 0.0:
		health -= 1.5 * dt
	if health <= 0.0:
		if thirst <= 0.0:
			_end("Water everywhere, and none of it would keep you. You ran out of flasks.")
		elif hunger <= 0.0:
			_end("The sea kept feeding you. You stopped being able to eat.")
		elif sanity <= 0.0:
			_end("You stopped telling the voices apart from your own. Then there was only theirs.")
		else:
			_end("The raft went under, and you with it.")
		return

	_networks(dt)
	_machines(dt)
	if not alive or (modal != null and not _net_live()):
		return

	# each player walks and steers from their own keys; one helmsman, so the turns just add up
	var turn := _each(func(m: int) -> float: return _walk(m, dt))
	_steer(dt, turn)
	_sea(dt)
	if not alive:
		return

	# salvage sits in the water; the raft travels through it, so it appears ahead and falls behind
	spawn_t -= dt * drift.length() / 0.85
	if spawn_t <= 0.0:
		spawn_t = randf_range(0.8, 1.8)
		var ahead := -drift.normalized()
		var r := randf()
		var rare := 3.0 if running("screw") else 1.0
		var k := "wood"
		if r < 0.02 * rare: k = "crate"
		elif r < 0.02 * rare + 0.05: k = "bottle"
		elif r < 0.30: k = "scrap"
		elif r < 0.58: k = "weed"
		debris.append({"p": ahead * 13.0 + ahead.orthogonal() * randf_range(-7.0, 7.0), "k": k, "hook": false,
			"ghost": sanity < 40.0 and randf() < 0.25})
	for m in misses:
		m.t += dt
		m.g += drift * dt
	misses = misses.filter(func(m): return m.t < m.cd + 0.5)
	var nets := []
	for c in tiles:
		if tiles[c].s == "net":
			nets.append(Vector2(c))
	for i in range(debris.size() - 1, -1, -1):
		var d = debris[i]
		if d.hook:
			# a cast hook is in the air for d.cd seconds (the debris drifts on meanwhile), then the line reels it in
			# to whoever hooked it. a bare-handed grab has no cd, so it comes straight in.
			d.ct = float(d.get("ct", 0.0)) + dt
			if d.ct < float(d.get("cd", 0.0)):
				d.p += drift * dt
				continue
			var own := _owner(d)
			var to: Vector2 = pos if own == cur else players[own].pos
			d.p = d.p.move_toward(to, 5.0 * dt)
			if d.p.distance_to(to) < 0.4:
				debris.remove_at(i)
				in_world = false
				_as(own, _collect.bind(d))   # what it turns out to be is news for whoever hooked it
				in_world = true
		else:
			d.p += drift * dt
			# a net hauls in anything drifting through its reach (4 tiles), before it can bump the raft
			var netted := false
			for np in nets:
				netted = netted or d.p.distance_to(np) < 4.0
			if netted:
				debris.remove_at(i)
				if not d.ghost:
					net_hauls += 1
					if net_hauls % 5 == 1:
						say("The net hauls in %s." % ("junk" if d.k == "wood" else d.k))
					sfx("salvage", 0.6)
					_collect(d)
			elif tiles.has(cell(d.p)):
				# it bumps the raft and slides along the edge; nothing comes aboard by itself
				var side := drift.normalized().orthogonal()
				d.p += side * (1.0 if d.p.dot(side) >= 0.0 else -1.0) * 2.0 * dt - drift * dt * 0.7
			elif d.p.length() > 17.0:
				debris.remove_at(i)

	_each(func(_m: int) -> float: return _fish(dt))

	# the thing beneath
	if gnaw == null:
		gnaw_t -= dt
		if gnaw_t <= 0.0:
			gnaw = {"c": tiles.keys().pick_random(), "t": 12.0 if running("sonar") else 6.0, "hits": 0, "biting": false}
			say("Something large settles under the raft. Stand by it and press {repel}.")
			sfx("beneath", 2.0)
	else:
		gnaw.t -= dt
		if gnaw.t <= 0.0:
			gnaw.t = 1.4
			gnaw.biting = true
			sfx("gnaw")
			var c: Vector2i = gnaw.c
			if tiles.has(c):
				tiles[c].hp -= 1
			if not tiles.has(c) or tiles[c].hp <= 0:
				gnaw = null
				gnaw_t = _gnaw_interval()
				_lose_tile(c)
			elif running("shockhull"):
				charge = maxf(0.0, charge - 15.0)
				_drive_off("The coil cracks. Something recoils into the dark.")
			elif count_s("spikes") > 0 and randf() < 0.25:
				_drive_off("It catches itself on the spikes and sinks away.")


func _each(f: Callable) -> float:
	# f(held keys) as each player in turn, the host first, outside the shared world; returns the sum of what f returns.
	# A machine whose menu is open stands its player still (alone the whole world waits instead, see _sim).
	in_world = false
	var sum: float = f.call(0 if modal != null else _keys_held())
	for id in players.keys():
		sum += _as(id, f.bind(int(players[id].inp)))
	in_world = true
	return sum


func _keys_held() -> int:
	# this machine's walk keys as a mask: 1 up, 2 down, 4 left, 8 right
	return int(held("up")) | int(held("down")) << 1 | int(held("left")) << 2 | int(held("right")) << 3


func _walk(m: int, dt: float) -> float:
	# the acting player's walk, kept on the raft, and the helm; returns how they steer (-1 port, 1 starboard)
	var v := Vector2.ZERO
	if m & 1: v += Vector2(-1, -1)
	if m & 2: v += Vector2(1, 1)
	if m & 4: v += Vector2(-0.5, 0.5)
	if m & 8: v += Vector2(0.5, -0.5)
	if helm:
		v = Vector2.ZERO   # at the helm A and D steer (below); the player stays put
	if v != Vector2.ZERO:
		walk_t += dt
		var sx: float = v.x - v.y   # screen-horizontal component of the walk
		if absf(sx) > 0.1:
			facing = signf(sx)
		if fish_state == 1:
			fish_state = 0
			say("You reel in.")
		var before := pos
		var step := v * 3.0 * dt
		var nx := Vector2(pos.x + step.x, pos.y)
		if _walkable(cell(nx)):
			pos = nx
		var ny := Vector2(pos.x, pos.y + step.y)
		if _walkable(cell(ny)):
			pos = ny
		walk_phase += pos.distance_to(before) / 0.5   # one step per half tile
	if not shot_walk:
		walk_amp = move_toward(walk_amp, 1.0 if v != Vector2.ZERO else 0.0, dt / (0.12 if v != Vector2.ZERO else 0.2))

	# the raft: adrift on a wandering current until it has a sail and a rudder
	# steered only from the helm
	if helm and not at_rudder():
		helm = false
		say("Nothing left to steer with. You let go of the helm.")
	var turn := 0.0
	if helm:
		if m & 4: turn -= 1.0
		if m & 8: turn += 1.0
	return turn


func _fish(dt: float) -> float:
	# the acting player's line: the hook's cooldown, the cast in the air, and the bite
	hook_cd -= dt
	cast_t += dt
	for pp in pops:
		pp.t += dt
	pops = pops.filter(func(pp): return pp.t < 1.6)
	if fish_state == 1:
		fish_t -= dt
		if fish_t <= 0.0:
			fish_state = 2
			fish_t = randf_range(1.0, 3.0)   # how long there is to strike
			marker_t = 0.0
			pending = _roll()
			zone_w = 0.35 if pending == "" else D.FISH[pending].w
			if running("winch"):
				zone_w = minf(0.6, zone_w * 1.5)
			zone = randf_range(zone_w / 2.0, 1.0 - zone_w / 2.0)
			if running("sonar"):
				say("Sonar: %s on the line. {strike}!" % ("junk" if pending == "" else D.FISH[pending].n))
			else:
				say("Something takes the line. {strike}!")
			sfx("bite")
	elif fish_state == 2:
		marker_t += dt
		fish_t -= dt
		if fish_t <= 0.0:
			fish_state = 0
			say("It lets go.")
	return 0.0


func _networks(dt: float) -> void:
	# One steam network and one electrical network for the whole raft: wiring is automatic.
	var was_steam := steam_ok
	var was_power := power_ok
	steam_dem = 0
	pow_dem = 0
	pow_sup = 0.0
	cap = 0.0
	debt_rate = 0.0
	weight = 0
	buoy = 0
	var boilers := 0
	var day_f := 1.0 - _night()
	for c in tiles:
		buoy += 6 if tiles[c].k == "hull" else 3
		var s: String = tiles[c].s
		if s == "":
			continue
		var b: Dictionary = D.BUILD[s]
		weight += int(b.get("w", 1))
		debt_rate += b.get("debt", 0.0)
		if b.get("steam", 0) < 0:
			steam_dem -= int(b.steam)
		if b.get("pow", 0) < 0:
			pow_dem -= int(b.pow)
		match s:
			"boiler": boilers += 1
			"battery": cap += 60.0
			"paddle": pow_sup += 2.0
			"solar": pow_sup += 3.0 * day_f
			"choir": pow_sup += 8.0
	steam_sup = 0
	if boilers > 0 and steam_dem > 0:
		if fuel_t <= 0.0:
			if res.oil > 0:
				res.oil -= 1
				fuel_t = 60.0
				dirty = true
			elif res.wood > 0:
				res.wood -= 1
				fuel_t = 20.0
				dirty = true
		if fuel_t > 0.0:
			fuel_t -= dt * boilers
			steam_sup = boilers * 6
	steam_ok = steam_dem > 0 and steam_sup >= steam_dem
	if steam_ok:
		pow_sup += 4.0 * count_s("dynamo")
	var net := pow_sup - pow_dem
	charge = clampf(charge + net * dt, 0.0, cap)
	power_ok = pow_dem > 0 and (net >= 0.0 or charge > 0.0)
	if was_steam and not steam_ok:
		say("The boiler goes cold. Everything on steam stops." if steam_sup == 0 else "Not enough steam to go round. It all stalls.")
	if was_power and not power_ok:
		say("The battery is flat. Everything electric goes dark.")
	if was_steam != steam_ok or was_power != power_ok:
		dirty = true
	add_debt(debt_rate / 60.0 * dt, "Machines standing", 0)


func _machines(dt: float) -> void:
	if count_s("catcher") > 0 and every("catcher", 30.0 / count_s("catcher"), dt):
		_add_water()
	if running("still") and every("still", 15.0, dt):
		_add_water()
	if running("sorter") and every("sorter", 8.0, dt):
		# keeps a little raw stock back: the boiler burns wood
		if res.wood >= 6: _make("plank")
		elif res.weed >= 4: _make("rope")
		elif res.scrap >= 6 and count_s("bench") > 0: _make("plate")
	if count_s("smoker") > 0 and every("smoker", 20.0, dt):
		for i in hold.size():
			if not D.FISH[hold[i].id].ab:
				hold.remove_at(i)
				res.ration += 1
				dirty = true
				break
	if count_s("crabpot") > 0 and every("crabpot", 50.0 / count_s("crabpot"), dt):
		say("The crab pot comes up heavy.")
		_land(["herring", "mackerel", "eel"].pick_random() if randf() > 0.3 else "")
	if count_s("tithenet") > 0 and every("tithenet", 60.0, dt):
		say("The tithe net has hauled something up. You did not ask it to.")
		_land(["twoface", "choir", "ledger", "hand"].pick_random())
	if running("radio") and every("radio", 90.0, dt):
		var r := randf()
		if r < 0.3:
			say("Radio: a raft answers and sets a crate adrift toward you.")
			debris.append({"p": Vector2(-7.0, -7.0), "k": "crate", "hook": false, "ghost": false})
		elif r < 0.5:
			sanity = maxf(0.0, sanity - 6.0)
			say("Radio: a voice says your name, slowly, the way you would learn a word.")
		else:
			say(D.RADIO.pick_random())
	# spoilage
	if not running("icebox"):
		for i in range(hold.size() - 1, -1, -1):
			hold[i].age += dt
			if hold[i].age >= SPOIL:
				var f = D.FISH[hold[i].id]
				hold.remove_at(i)
				dirty = true
				if count_s("chute") > 0 and count_s("altar") > 0:
					add_debt(-2.0, "Sent down the chute")
					say("A %s turns. The chute takes it." % f.n)
				else:
					baits.chum += 1
					say("A %s turns in the hold. Chum, now." % f.n)


func _add_water() -> void:
	if water < 8:
		water += 1
		dirty = true


func _make(id: String) -> void:
	# a button can be a frame stale (the boiler may just have burned the last wood), so check again here
	var r: Dictionary = D.RECIPES[id]
	if r.has("book") and not learned.has(r.book):
		say("Locked. Write %s first, in the Workshop ({workshop}) under Books; it costs %d health." % [D.BOOKS[r.book].n, D.BOOKS[r.book].health])
		return
	if not afford(r.cost) or not station_up(r.at):
		dirty = true
		return
	pay(r.cost)
	res[id] += int(r.out)
	sfx("craft")


func _drive_off(msg: String) -> void:
	sfx("repel")
	gnaw = null
	gnaw_t = _gnaw_interval()
	say(msg)


func can_steer() -> bool:
	return count_s("sail") > 0 and count_s("rudder") > 0


# ---------- the Dead Lamp ----------

func _new_isle(from: Vector2) -> Dictionary:
	# one island, 60 to 90 lengths out in any direction; it never moves or goes
	return {"w": from + Vector2.from_angle(randf_range(-PI, PI)) * randf_range(60.0, 90.0), "m": false, "lock": false,
		"lamp": Vector2i.ZERO, "read": 0}


func _walkable(c: Vector2i) -> bool:
	# raft or rock; the lamp stands on its own cell
	return tiles.has(c) or (land.has(c) and c != isle.lamp)


func _isle_touches() -> bool:
	for c in land:
		for n in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if tiles.has(c + n):
				return true
	return false


func _lay_isle() -> void:
	# the dock's first cell goes against the raft's topmost row (nearest its middle), so the whole painting lies
	# beyond that row and never under the raft. The painting faces one way, so the approach does not matter.
	land.clear()
	if tiles.is_empty():
		return
	var top: int = tiles.keys().map(func(c): return c.y).min()
	var cols: Array = tiles.keys().map(func(c): return c.x)
	cols.sort()
	var mid: int = cols[cols.size() / 2]
	var e := Vector2i(1 << 20, top)
	for c in tiles:
		if c.y == top and absi(c.x - mid) < absi(e.x - mid):
			e = c
	var c0 := e + Vector2i(0, -1)
	for o in ISLE_CELLS:
		land[c0 + o] = 0
	isle.lamp = c0 + ISLE_END


func _isle_rect() -> Rect2:
	# where the painting is drawn
	return Rect2((iso(Vector2(isle.lamp - ISLE_END)) - ISLE_AT).round(), tex.isle_b.get_size())


func _on_isle(c: Vector2i) -> bool:
	# walkable or not (boats, pools), this cell is taken by the island: nothing is built or fished there
	return land.has(c) or (isle.m and not land.is_empty() and c.y <= (isle.lamp - ISLE_END).y and _isle_rect().has_point(iso(Vector2(c))))


func _moor() -> void:
	isle.m = true
	_lay_isle()
	helm = false   # tied up: nobody steers until someone casts off
	for id in players:
		players[id].helm = false
	dirty = true
	if can_steer():
		say("The raft grinds against rock and holds: the Dead Lamp. Walk ashore. Take the helm to cast off.")
	else:
		say("The raft grinds against rock and holds: the Dead Lamp. Walk ashore. {repel} at the edge by the dock pushes off.")
	sfx("discover", 0.5)


func _read_isle(dt: float) -> void:
	# the next of the island's lines, once a run, when whoever is furthest along gets near enough the lamp
	isle_wait -= dt
	if isle_wait > 0.0 or not isle.m or isle.read >= D.ISLE_LINES.size():
		return
	for id in [1] + players.keys():
		var c := cell(pos if id == cur else (host_stash if id == 1 else players[id]).pos)
		if land.has(c) and Vector2(c).distance_to(isle.lamp) <= D.ISLE_LINES[isle.read][0]:
			_say_all(D.ISLE_LINES[isle.read][1].replace("{n}", str(tiles.size())))
			isle.read += 1
			isle_wait = 4.0
			return


func _all_aboard() -> bool:
	# every player on a raft tile (the acting player's pos is in the globals; the others are read as _helm_taken does)
	for id in [1] + players.keys():
		var p: Vector2 = pos if id == cur else (host_stash if id == 1 else players[id]).pos
		if not tiles.has(cell(p)):
			return false
	return true


func _by_shore() -> bool:
	# the acting player on a raft tile beside the rock
	if not tiles.has(cell(pos)):
		return false
	for c in land:
		if c != isle.lamp and Vector2(c).distance_to(pos) < 1.5:
			return true
	return false


func _cast_off() -> bool:
	if not _all_aboard():
		say("Someone is still ashore. Everyone aboard before you cast off.")
		return false
	isle.m = false
	isle.lock = true   # until the raft has stood more than 6 lengths off
	land.clear()
	dirty = true
	var t := "You cast off from the Dead Lamp."
	if cur == 1:
		_say_all(t)
	else:
		_as(1, _say_all.bind(t))   # the host hears a friend's cast-off too
	return true


func _ashore() -> bool:
	# the acting player stands on the island: fishing, building and stations wait until they are back aboard
	if tiles.has(cell(pos)):
		return false
	say("You are ashore. Step back onto the raft for that.")
	return true


func _to_ground() -> void:
	# the acting player, if what they stood on has gone: onto the nearest raft tile or rock
	if _walkable(cell(pos)) or tiles.is_empty():
		return
	var best: Vector2i = tiles.keys()[0]
	for k in tiles.keys() + land.keys():
		if _walkable(k) and Vector2(k).distance_to(pos) < Vector2(best).distance_to(pos):
			best = k
	pos = Vector2(best)


func _view_target() -> Vector2:
	# moored: the least shift that brings raft, rock and the lamp's sprite inside VIEW_SEA; along an axis where they
	# cannot fit (a very large raft), this machine's own player is centred instead. Not moored: no shift.
	if not isle.m or land.is_empty():
		return Vector2.ZERO
	var box := Rect2(iso(Vector2(land.keys()[0])) - view, Vector2.ZERO)
	for c in tiles.keys() + land.keys():
		var o := iso(Vector2(c)) - view
		box = box.expand(o + Vector2(-48, -24)).expand(o + Vector2(48, 39))   # the cell's top and its side face
	var pic := _isle_rect()
	box = box.merge(Rect2(pic.position - view, pic.size))
	var me := iso(pos) - view
	var t := Vector2.ZERO
	for a in 2:
		if box.size[a] <= VIEW_SEA.size[a]:
			t[a] = clampf(0.0, VIEW_SEA.position[a] - box.position[a], VIEW_SEA.end[a] - box.end[a])
		else:
			t[a] = VIEW_SEA.get_center()[a] - me[a]
	return t.round()


func _keep_ashore() -> void:
	# the raft lost tiles while moored: if the rock no longer touches it, lay it again against what is left
	if isle.m and not _isle_touches():
		_lay_isle()
	for id in [1] + players.keys():
		_as(id, _to_ground)


func _steer(dt: float, turn: float) -> void:
	if isle.m:
		drift = Vector2.ZERO   # tied up at the Dead Lamp: the sea stands still around the raft
		return
	if can_steer():
		heading += turn * 0.9 * dt
	else:
		wander_t -= dt
		if wander_t <= 0.0:
			wander_t = randf_range(4.0, 10.0)
			wander = randf_range(-0.3, 0.3)
		heading += wander * dt
	drift = -Vector2(cos(heading), sin(heading)) * 0.85 * (1.5 if count_s("sail") > 0 else 1.0)
	sea_off += drift * dt
	wpos -= drift * dt


func bearing(target: Vector2) -> String:
	var a := wrapf((target - wpos).angle() - heading, -PI, PI)
	if absf(a) < 0.45:
		return "dead ahead"
	if absf(a) > 2.7:
		return "astern"
	return "to starboard" if a > 0.0 else "to port"


func _sea(dt: float) -> void:
	# wrecks: off to one side, so reaching one takes a sail and a rudder
	wreck_t -= dt
	if wreck == null and wreck_t <= 0.0:
		wreck_t = randf_range(90.0, 150.0)
		var ang := heading + (1.0 if randf() < 0.5 else -1.0) * randf_range(0.5, 1.3)
		wreck = {"w": wpos + Vector2.from_angle(ang) * 22.0, "t": 150.0}
		say(("A wreck on the horizon, %s: the pale pip on the compass. It will not float long." % bearing(wreck.w)) if has_compass() else "A wreck on the horizon. It will not float long.")
		sfx("discover", 0.5)
	if wreck != null:
		wreck.t -= dt
		var rel: Vector2 = wreck.w - wpos
		if rel.length() < 4.0:
			for i in 11:
				var k: String = ["crate", "crate", "crate", "wood", "wood", "wood", "scrap", "scrap", "scrap", "bottle", "weed"][i]
				debris.append({"p": rel + Vector2(randf_range(-2.2, 2.2), randf_range(-2.2, 2.2)), "k": k, "hook": false, "ghost": false})
			say("The wreck breaks up as you come alongside. Take what you can before it drifts off.")
			sfx("tile_lost", 0.8)
			wreck = null
		elif wreck.t <= 0.0:
			say("The wreck goes under before you reach it.")
			wreck = null
	# fog: it forms ahead, so a raft that cannot steer goes through it
	fog_t -= dt
	if fog_t <= 0.0:
		fog_t = randf_range(110.0, 170.0)
		fogs.append({"w": wpos + Vector2.from_angle(heading + randf_range(-0.35, 0.35)) * 26.0, "r": randf_range(6.0, 8.5)})
		say("Fog ahead%s. Things stand in it that are not there." % (": the dark pip on the compass" if has_compass() else ""))
	var was_in := in_fog
	in_fog = false
	for i in range(fogs.size() - 1, -1, -1):
		var d: float = (fogs[i].w - wpos).length()
		if d < fogs[i].r:
			in_fog = true
		elif d > 45.0:
			fogs.remove_at(i)
	if in_fog and not was_in:
		say("The fog closes over the raft. Your thoughts go soft at the edges.")
		sfx("beneath", 0.6)
	# the lighthouse is a real place, and it can be reached
	# but its door stays shut until the tithe has been paid once
	var at_lamp := (light - wpos).length() < 3.0
	if at_lamp and tithes == 0 and not at_door:
		say("You come alongside the lighthouse. The door will not give. Your name is not in its ledger until you have paid the tithe once.")
	at_door = at_lamp
	# the Dead Lamp: within 4 lengths the raft ties up; once cast off, it must stand more than 6 off before it can again
	var di: float = (isle.w - wpos).length()
	if isle.lock and di > 6.0:
		isle.lock = false
	if not isle.m and not isle.lock and di < 4.0:
		_moor()
	_read_isle(dt)
	if at_lamp and tithes > 0:
		_end("You tie up at the lighthouse. The door is open. In the lamp room there is a ledger and a pen, and your name on the last line with the sum left blank. You write: paid. Nothing stops you.", 15)


func has_compass() -> bool:
	return learned.has("compass")   # kept with the books: saved, synced and reset like them


func _craft_compass() -> void:
	if has_compass() or not afford(D.COMPASS.cost) or not station_up("bench"):
		dirty = true
		return
	pay(D.COMPASS.cost)
	learned.append("compass")
	dirty = true
	say("The needle swings, then settles on something. You have a compass.")
	sfx("craft")


func _nav_line() -> String:
	# without a compass there are no bearings, only what you can tell by looking
	var t := PackedStringArray()
	if has_compass():
		t.append("Lighthouse %d lengths, %s" % [int((light - wpos).length()), bearing(light)])
		if wreck != null:
			t.append("Wreck %s" % bearing(wreck.w))
		if not isle.m:
			t.append("Dead Lamp %d lengths, %s" % [int((isle.w - wpos).length()), bearing(isle.w)])
	else:
		t.append("No compass: {workshop}, Tackle".format(keymap()))
	if isle.m:
		t.append("Moored at the Dead Lamp")
	if in_fog:
		t.append("IN FOG")
	return "     ".join(t)


func _gnaw_interval() -> float:
	# The bigger the raft and the deeper the debt, the sooner it returns.
	var t := clampf(75.0 - tiles.size() * 2.5 - debt * 0.2, 18.0, 75.0)
	return t * (2.0 if count_s("ward") > 0 else 1.0)


func _lose_tile(c: Vector2i) -> void:
	sfx("tile_lost", 2.0)
	if tiles[c].s != "":
		say("The %s goes down with it." % D.BUILD[tiles[c].s].n)
	tiles.erase(c)
	dirty = true
	say("A tile goes under. It was not hungry. It was collecting.")
	if tiles.is_empty():
		_end("The last plank went down, and you with it.")
		return
	for id in [1] + players.keys():
		_as(id, _step_off.bind(c))
	_keep_ashore()


func _step_off(c: Vector2i) -> void:
	# the acting player, if they stood on the tile that went: onto the nearest one, hurt
	if cell(pos) == c:
		var best: Vector2i = tiles.keys()[0]
		for k in tiles:
			if Vector2(k).distance_to(pos) < Vector2(best).distance_to(pos):
				best = k
		pos = Vector2(best)
		health -= 15.0


func _collect(d: Dictionary) -> void:
	dirty = true
	sfx("salvage")
	if d.ghost:
		sanity = maxf(0.0, sanity - 4.0)
		say("Your hook closes on nothing. It was never there.")
		return
	match d.k:
		"crate":
			res.plank += 2
			res.scrap += 2
			res.rope += 1
			res.glass += 1
			say("A wreck crate: planks, scrap, rope, a pane of glass.")
		"bottle":
			res.glass += 1
			if randf() < 0.6:
				say(D.NOTES.pick_random())
		_:
			res[d.k] += 1


func _roll() -> String:
	# Returns a fish id, or "" for junk.
	if cast_bait != "chum" and randf() < 0.2:
		return ""
	var night := is_night()
	var ids := []
	var ws := []
	var total := 0.0
	for id in D.FISH:
		var f = D.FISH[id]
		if f.tier > rod or (f.night and not night):
			continue
		var w := 2.0 if f.tier == rod else 1.0
		if f.ab:
			w = 0.25 * (3.0 if night else 1.0) * (2.0 if sanity < 40.0 else 1.0) * (4.0 if cast_bait == "gland" else 1.0)
		ids.append(id)
		ws.append(w)
		total += w
	if ids.is_empty():
		return ""   # no rod, nothing can take the line
	var r := randf() * total
	for i in ids.size():
		r -= ws[i]
		if r <= 0.0:
			return ids[i]
	return ids[-1]


func _land(id: String) -> void:
	dirty = true
	if id == "":
		var k: String = ["wood", "scrap", "weed", "glass"].pick_random()
		res[k] += 1
		say("Not a fish. A bit of %s, snagged." % k)
		return
	var f = D.FISH[id]
	hold.append({"id": id, "age": 0.0})
	sfx("catch")
	pops.append({"id": id, "t": 0.0})
	for k in f.drops:
		res[k] += f.drops[k]
	add_debt((3.0 if f.ab else 1.0) * (1.0 + 0.25 * tithes), f.n)   # it charges more once it has been paid
	if cur != 1:
		_c_caught.rpc_id(cur, id)   # the bestiary is each machine's own: the friend's game writes it down
	else:
		_caught(id)
	if f.ab:
		sanity = maxf(0.0, sanity - 3.0)


func _caught(id: String) -> void:
	# a catch into this machine's bestiary: news the first time
	var f = D.FISH[id]
	if not id in meta.bestiary:
		meta.bestiary.append(id)
		new_entries += 1
		_save()
		say("NEW: %s. %s" % [f.n, f.note])
		sfx("discover")
	else:
		say("Caught: %s." % f.n)


# ---------- player actions ----------

func _unhandled_input(e: InputEvent) -> void:
	var key_down: bool = e is InputEventKey and e.pressed and not e.echo
	# the Controls screen is waiting for a key: take it (ESC cancels)
	if rebind != "" and key_down:
		if e.physical_keycode != KEY_ESCAPE:
			meta.keys[rebind] = int(e.physical_keycode)
			_save()
		rebind = ""
		_controls()
		get_viewport().set_input_as_handled()
		return
	# ESC backs out of a modal that offers a way back (bestiary, menu, settings); choices like the tithe stay put
	# (on the join screen only ESC: B, and maybe a rebound key, are letters of a code)
	if modal != null and key_down and (e.physical_keycode == KEY_ESCAPE or (not modal.has_meta("join")
			and (e.physical_keycode == K("bestiary") or e.physical_keycode == K("workshop")))):
		for b in modal.find_children("*", "Button", true, false):
			if b.text == "Close" or b.text == "Resume":
				_close_modal()
				return
			if b.text == "Back":
				_back()
				return
			if b.text == "Back to settings":
				_settings()
				return
	if modal != null or not alive:
		return
	if helm and not (key_down and e.physical_keycode in [KEY_ESCAPE, K("repel"), K("mute")]):
		return   # at the helm: only the menu, mute, and the key that lets go
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_click(uniso(e.position / SCALE))
	elif key_down:
		var kc: int = e.physical_keycode
		if kc == KEY_ESCAPE:
			if station != null:
				station = null
				dirty = true
			elif build != "":
				build = ""
				dirty = true
			else:
				_menu()
		elif kc == K("workshop"): _workshop()
		elif kc == K("act"):
			if rod == 0:
				_act("_grab")
			else:
				_act("_cast", [uniso(get_viewport().get_mouse_position() / SCALE)])
		elif kc == K("strike"): _act("_strike", [marker_t])
		elif kc == K("repel"): _act("_repel")
		elif kc == K("bestiary"): _show_bestiary()
		elif kc == K("mute"): _toggle_mute()


func _grab() -> void:
	# No rod yet: lean out and take what has drifted within arm's reach. It comes in to whoever took it.
	if _ashore():
		return
	var best = null
	for d in debris:
		if not d.hook and d.p.distance_to(pos) < 1.9 and (best == null or d.p.distance_to(pos) < best.p.distance_to(pos)):
			best = d
	if best == null:
		say("Nothing within arm's reach. Walk to the edge and wait for it to drift close.")
		return
	best.hook = true
	best.own = cur
	sfx("hook")


func _hook_at(g: Vector2):
	# the salvage under a click, if any
	for d in debris:
		if not d.hook and d.p.distance_to(g) < 0.9:
			return d
	return null


func _click(g: Vector2) -> void:
	# placing and hooking change the shared run (they go through _act); a station's pop-up is this machine's own
	if _ashore():
		if station != null:
			station = null
			dirty = true
		return
	if build != "":
		_act("_place_at", [build, cell(g)])
		return
	# salvage first, so junk drifting behind a tall machine can still be hooked
	if rod > 0 and hook_cd <= 0.0 and _hook_at(g) != null:
		_act("_hook", [g])
		return
	# a station (bench, smelter, vat) opens its recipes; a click anywhere else puts them away
	var was = station
	station = _station_at(g)
	if station != was:
		dirty = true
		if station != null:
			sfx("ui_click", 0.6)
		return
	if rod == 0 and station == null:
		say("You have no line to throw. Walk to the edge and press {act} to grab what drifts close.")


func _hook(g: Vector2) -> void:
	# a click on salvage: the hook flies out to it, if the line is ready and it is in reach
	var d = _hook_at(g)
	if rod <= 0 or hook_cd > 0.0 or d == null or _ashore():
		return
	if debris.any(func(o): return o.hook and _owner(o) == cur) or misses.any(func(o): return o.own == cur):
		return   # one line each: it has to come back before it is thrown again
	if d.p.distance_to(pos) > 8.0:
		say("Too far for the hook.")
		return
	var air := clampf(0.22 + d.p.distance_to(pos) * 0.05, 0.25, 0.65)   # how long the hook is in the air
	facing = 1.0 if iso(d.p).x >= iso(pos).x else -1.0
	sfx("hook")
	if randf() < 0.1:
		# one cast in ten misses: the hook lands, finds nothing, and swings back empty
		misses.append({"g": d.p, "t": 0.0, "cd": air, "own": cur})
		say("The hook slips off.")
		hook_cd = 0.9
	else:
		d.hook = true
		d.own = cur
		d.ct = 0.0
		d.cd = air
		hook_cd = 0.5


func _place_at(id: String, c: Vector2i) -> void:
	# what the acting player is placing, put down at c
	build = id
	_place(c)


func _station_at(g: Vector2):
	# The cell of the station whose sprite is under this point of the sea view, or null.
	var p := iso(g)
	var best = null
	for c in tiles:
		var s: String = tiles[c].s
		if stations().has(s):
			var t: Texture2D = tex[s]
			if Rect2(iso(Vector2(c)) - Vector2(t.get_width() / 2.0, t.get_height() - 8), t.get_size()).has_point(p):
				if best == null or c.x + c.y > best.x + best.y:
					best = c   # the one drawn in front
	return best


func stations() -> Array:
	# every machine a recipe names as its station
	var out := []
	for id in D.RECIPES:
		if D.RECIPES[id].at != "" and not out.has(D.RECIPES[id].at):
			out.append(D.RECIPES[id].at)
	return out


func _place(c: Vector2i) -> void:
	var b: Dictionary = D.BUILD[build]
	var cost: Dictionary = b.cost
	if _ashore():
		return
	if _on_isle(c):
		say("Nothing is built on the island.")
		sfx("ui_deny")
		return
	if not afford(cost):
		say("Not enough: needs %s." % cost_str(cost))
		sfx("ui_deny")
		return
	match build:
		"tile":
			var adj := false
			for n in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				adj = adj or tiles.has(c + n)
			if tiles.has(c) or not adj:
				say("Tiles go on open water beside the raft.")
				return
			for n in NET_SIDES:
				var o: Vector2i = c + n
				if tiles.has(o) and tiles[o].s == "net" and _net_side(o) != Vector2i.ZERO and _net_side(o, c) == Vector2i.ZERO:
					say("A net hangs there. It needs open water.")
					return
			_new_tile(c, "plank")
			add_debt(0.5, "Raft tile laid")
		"hull":
			if not tiles.has(c) or tiles[c].k == "hull":
				say("Plate a tile that is not plated yet.")
				return
			tiles[c].k = "hull"
			tiles[c].v = chash(c) % 2
			tiles[c].hp = 8
		"repair":
			if not tiles.has(c) or tiles[c].hp >= max_hp(c):
				say("Nothing to mend there.")
				return
			tiles[c].hp = max_hp(c)
		"remove":
			if not tiles.has(c) or tiles[c].s == "":
				say("There is no machine there.")
				return
			var old: Dictionary = D.BUILD[tiles[c].s]
			for k in old.cost:
				res[k] += int(old.cost[k]) / 2
			say("You break down the %s for parts." % old.n)
			tiles[c].s = ""
		_:
			if not tiles.has(c) or tiles[c].s != "":
				say("That goes on an empty raft tile.")
				return
			if build == "net" and _net_side(c) == Vector2i.ZERO:
				say("A net goes on the edge of the raft, with open water beside it.")
				return
			if build == "chute" and count_s("altar") == 0:
				say("The chute needs an altar to feed.")
				return
			if weight + int(b.get("w", 1)) > buoy:
				say("The raft would founder: load %d of %d. Add tiles or plate them." % [weight, buoy])
				return
			tiles[c].s = build
	pay(cost)
	sfx("build")
	if build in ["sail", "rudder"] and can_steer():
		say("The raft answers the rudder. Stand by it and press {repel} to take the helm.")
	if build != "tile":
		if cur != 1:
			_c_placed.rpc_id(cur, build)   # the friend's game holds what it is placing
		build = ""
		dirty = true


func _net_side(c: Vector2i, taken = null) -> Vector2i:
	# the open water a net on c trails into (the two sides facing the viewer first); ZERO if c is not on an edge
	for n in NET_SIDES:
		if not tiles.has(c + n) and c + n != taken and not _on_isle(c + n):
			return n
	return Vector2i.ZERO


func _draw_net(c: Vector2i) -> void:
	var side := _net_side(c)
	var at := iso(Vector2(c) + Vector2(side) * 0.5).round()
	var bob := Vector2(0, roundf(sin(run_t * 1.7 + chash(c) % 100)))
	# the art trails down and to the right of its tie; the other sides are mirrors of it
	var flip := Vector2(-1.0 if side in [Vector2i.DOWN, Vector2i.LEFT] else 1.0, -1.0 if side in [Vector2i.UP, Vector2i.LEFT] else 1.0)
	world.draw_set_transform(at + bob, 0.0, flip)
	world.draw_texture(tex.net, -NET_TIE)
	world.draw_line(Vector2.ZERO, NET_KNOT - NET_TIE, Color("0a0f14"), 3.0)   # the art's own line is lost in dark water
	world.draw_line(Vector2.ZERO, NET_KNOT - NET_TIE, Color("d8a070"), 1.0)
	world.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_nets(back: bool) -> void:
	# the far sides are drawn before the deck, which hides what lies behind it; the near sides after, with their post
	for c in tiles:
		if tiles[c].s != "net":
			continue
		var side := _net_side(c)
		if back != (side in [Vector2i.UP, Vector2i.LEFT]):
			continue
		_draw_net(c)
		if not back:
			world.draw_rect(Rect2(iso(Vector2(c) + Vector2(side) * 0.5).round() - Vector2(3, 4), Vector2(5, 5)), Color("6e4a34"))


func _cast(aim = null) -> void:
	# aim: where the player points, in grid units (a friend's comes with the action); by default this mouse
	if fish_state != 0 or _ashore():
		return
	var dir: Vector2 = (aim if aim != null else uniso(get_viewport().get_mouse_position() / SCALE)) - pos
	bob = pos + dir.limit_length(3.0)
	if dir.length() < 0.5 or tiles.has(cell(bob)) or _on_isle(cell(bob)):
		if dir.length() > 3.0:
			say("Your line only reaches three tiles. Walk to the edge of the raft to fish.")
		else:
			say("Aim the cursor at open water, then press {act}.")
		return
	if bait != "" and baits[bait] <= 0:
		bait = ""   # the choice is each player's own, the count is shared: the friend used the last of it
		dirty = true
	cast_bait = bait
	if bait != "":
		baits[bait] -= 1
		if baits[bait] <= 0:
			bait = ""
		dirty = true
		if cast_bait == "gland":
			sanity = maxf(0.0, sanity - 5.0)
			say("The gland glows on the hook. You should not have done that.")
	fish_state = 1
	cast_t = 0.0
	var sdx := iso(bob).x - iso(pos).x
	if absf(sdx) > 4.0:
		facing = signf(sdx)
	sfx("cast")
	fish_t = randf_range(3.0, 8.0) * (0.5 if cast_bait == "chum" else 1.0) * (0.6 if running("winch") else 1.0)


func _strike(seen := -1.0) -> void:
	# seen: the marker as the striking player's screen showed it. A friend's screen is a snapshot or more behind the
	# host, so the strike is judged where they saw the marker (at most half a second back), not where it is by now
	if fish_state != 2 or _ashore():
		return
	fish_state = 0
	var mt :=clampf(seen, marker_t - 0.5, marker_t) if seen >= 0.0 else marker_t
	if absf(pingpong(mt * 1.6, 1.0) - zone) <= zone_w / 2.0:
		_land(pending)
	else:
		say("Mistimed. The line goes slack.")
		sfx("miss")


func _repel() -> void:
	# the repel key: drive off what is gnawing within reach first; otherwise take or leave the helm
	if gnaw != null and pos.distance_to(Vector2(gnaw.c)) <= 1.8:
		gnaw.hits += 1
		sfx("repel", 0.6)
		if gnaw.hits >= 3:
			_drive_off("It sinks away. It will remember the raft.")
	elif helm:
		helm = false
		say("You let go of the helm.")
	elif at_rudder() and _helm_taken():
		say("Your friend has the helm.")
	elif at_rudder():
		if isle.m and not _cast_off():
			return   # moored: taking the helm casts off, and only with everyone aboard
		helm = true
		if cur == 1:
			station = null   # this machine's pop-up; a friend's game closes its own (see _c_snap)
		build = ""
		if fish_state != 0:
			fish_state = 0
			say("You reel in.")
		dirty = true
		say("You take the helm. {left} steers to port, {right} to starboard. {repel} lets go.")
	elif isle.m and not can_steer() and _by_shore():
		_cast_off()   # no sail and rudder: shove off from the edge by the rock, so nobody is stranded
	elif gnaw != null:
		say("Get closer to where it is chewing.")
	elif can_steer():
		say("Stand by the rudder and press {repel} to take the helm.")


func at_rudder() -> bool:
	# the helm: a sail up, and a rudder on your tile or one of the eight around it
	if can_steer():
		for c in tiles:
			if tiles[c].s == "rudder" and pos.distance_to(Vector2(c)) < 1.5:
				return true
	return false


func _take(id: String) -> bool:
	# Oldest first. False if it is gone (spoiled since the button was drawn).
	var best := -1
	for i in hold.size():
		if hold[i].id == id and (best < 0 or hold[i].age > hold[best].age):
			best = i
	dirty = true
	if best < 0:
		return false
	hold.remove_at(best)
	return true


func _eat(id: String) -> void:
	var f = D.FISH[id]
	if not _take(id):
		return
	hunger = minf(100.0, hunger + f.food * (1.5 if count_s("grill") > 0 else 1.0))
	sfx("eat")
	if f.ab:
		sanity = maxf(0.0, sanity - f.san * (0.5 if has_unlock("stomach") else 1.0))
		say("You eat the %s. It keeps you alive. It is not quiet about it." % f.n)


func _eat_ration() -> void:
	if res.ration < 1:
		dirty = true
		return
	res.ration -= 1
	sfx("eat")
	hunger = minf(100.0, hunger + 30.0)
	dirty = true


func _offer(id: String) -> void:
	var f = D.FISH[id]
	if not _take(id):
		return
	if f.ab:
		add_debt(-14.0, "Offered back")
		say("You give the %s back. Something below is satisfied, for now." % f.n)
	else:
		add_debt(-5.0, "Offered back")
		sanity = minf(100.0, sanity + 4.0)
		say("You give the %s back. A little is forgiven." % f.n)


func _chum(id: String) -> void:
	if not _take(id):
		return
	baits.chum += 2


func _render(id: String) -> void:
	var f = D.FISH[id]
	if not _take(id):
		return
	res.fat += 1 if f.tier == 1 else 2
	if f.ab:
		sanity = maxf(0.0, sanity - 4.0)
		say("The %s renders down. The fat is the wrong colour and it works better." % f.n)
		res.fat += 1


func _drink() -> void:
	if water < 1:
		dirty = true
		return
	water -= 1
	thirst = minf(100.0, thirst + 35.0)
	sfx("drink", 0.5)
	dirty = true


func _cycle_bait() -> void:
	var order := [""]
	for k in baits:
		if baits[k] > 0:
			order.append(k)
	bait = order[(order.find(bait) + 1) % order.size()]
	dirty = true


func _craft_rod() -> void:
	if not D.ROD.has(rod + 1) or not afford(D.ROD[rod + 1].cost):
		dirty = true
		return
	pay(D.ROD[rod + 1].cost)
	rod += 1
	say("A hook and a line. Click salvage to hook it in; aim at open water and press {act} to fish." if rod == 1 else "A longer line. Things further down can reach it now.")


func _craft_book(id: String) -> void:
	var b: Dictionary = D.BOOKS[id]
	if learned.has(id):
		say("You already know this one.")
		return
	if not afford(b.cost):
		dirty = true
		say("Not enough: needs %s." % cost_str(b.cost))
		return
	if health <= b.health:
		say("Making that book would finish you. Eat and drink first.")
		return
	pay(b.cost)
	health -= b.health
	learned.append(id)
	dirty = true
	say("You write it out, slowly. Your hand aches. %s is known now." % b.n)
	sfx("craft")


func _craft_gland() -> void:
	if res.gland < 1:
		dirty = true
		return
	pay({"gland": 1})
	baits.gland += 1


func _pick(id: String) -> void:
	build = "" if build == id else id
	dirty = true


func station_up(at: String) -> bool:
	if at == "":
		return true
	return running(at)


# ---------- endings ----------

func tithe_price() -> int:
	# aberrant catch it wants: three the first time, two more each time after
	return 3 + 2 * tithes


func _collector() -> void:
	sfx("tithe", 2.5)
	if net_role == "host":
		for id in players:   # the host chooses; the friend is told
			_c_say.rpc_id(id, "The tithe is due. Your friend is choosing how it is paid.")
	var ab := 0
	for f in hold:
		if D.FISH[f.id].ab:
			ab += 1
	var again := "" if tithes == 0 else "\n\nIt has been paid %d time%s before. It wants more now." % [tithes, "" if tithes == 1 else "s"]
	_modal("The tithe is due",
		"The water under the raft goes flat and dark, wider than the raft, wider than the light.\n\nIt has fed you every day. It let you build, plank by plank, machine by machine. Everything you took is written down, and it has come to be paid." + again,
		[["Pay in catch (%d aberrant; you hold %d). It leaves, for now." % [tithe_price(), ab], _pay_catch, ab < tithe_price()],
		["Pay in timber (lose half the raft and what stands on it)", _pay_timber, tiles.size() < 2],
		["Pay in person (the run ends)", _pay_self, false]], "set_collector")


func _pay_catch() -> void:
	# it takes what it asked for, oldest first, and the run goes on: only the lighthouse ends this
	var need := tithe_price()
	var ab := 0
	for f in hold:
		ab += 1 if D.FISH[f.id].ab else 0
	if ab < need:
		_collector()   # with a friend aboard the hold can change under the open choice: ask again, as it is now
		return
	for i in range(hold.size() - 1, -1, -1):
		if need > 0 and D.FISH[hold[i].id].ab:
			hold.remove_at(i)
			need -= 1
	tithes += 1
	debt = 0.0
	taken.clear()
	gnaw = null
	gnaw_t = _gnaw_interval()
	dirty = true
	_close_modal()
	_say_all("The dark water closes over what you gave it and the current eases. It will be back, and it will want %d." % tithe_price())


func _pay_timber() -> void:
	var keys := tiles.keys()
	keys.sort_custom(func(a, b): return Vector2(a).distance_to(pos) > Vector2(b).distance_to(pos))
	var stood := [cell(pos)]   # nobody's own tile goes
	for id in players:
		stood.append(cell(players[id].pos))
	for i in keys.size() / 2:
		if not keys[i] in stood:
			tiles.erase(keys[i])
	_keep_ashore()
	debt = 40.0
	taken = [{"l": "Left owing after the timber", "a": 40.0, "n": 0}]
	tithes += 1
	gnaw = null
	dirty = true
	_close_modal()
	_say_all("Half the raft goes down without a sound. The ledger is not clear. It is patient.")


func _say_all(t: String) -> void:
	# a message every player hears, from outside the world's tick
	var w := in_world
	in_world = true
	say(t)
	in_world = w


func _pay_self() -> void:
	_close_modal()
	_end("You step off the edge. The raft drifts on, empty, toward whoever wakes on it next.", 5)


func _end(reason: String, bonus := 0) -> void:
	# both machines show the end and earn their own marks; only the host's game may delete the run
	if net_role == "host":
		for id in players:
			players[id].helm = false
			_c_end.rpc_id(id, reason, bonus)
	alive = false
	helm = false
	_play("death", 1.5)
	var earned := day * 2 + new_entries * 3 + tithes * 5 + bonus
	meta.marks += earned
	_save()
	_drop_run_file()   # a run you died in is gone (the host's; a friend's game keeps its own save)
	_end_screen("%s\n\nDays: %d   New bestiary entries: %d   Marks earned: %d" % [reason, day, new_entries, earned])


func _end_screen(body: String) -> void:
	var b := []
	for id in D.UNLOCKS:
		var u = D.UNLOCKS[id]
		if has_unlock(id):
			b.append([u.n + " (owned)", Callable(), true])
		else:
			b.append(["%s, %d marks: %s" % [u.n, u.cost, u.d], _buy.bind(id, body), meta.marks < u.cost])
	if net_role == "client":
		b.append(["Your friend casts off again", Callable(), true])   # the host starts the next run, and takes you along
	else:
		b.append(["Cast off again", _restart, false])
	_modal("The run is over", "%s\n\nMarks to spend: %d" % [body, meta.marks], b, "set_beneath")


func _buy(id: String, body: String) -> void:
	meta.marks -= D.UNLOCKS[id].cost
	meta.unlocks.append(id)
	_save()
	_end_screen(body)


func _restart() -> void:
	_close_modal()
	new_run()


func _show_bestiary() -> void:
	_modal("Bestiary  %d / %d" % [meta.bestiary.size(), D.FISH.size()], "", [["Close", _close_modal, false]])
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1240, 780)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modal_box.add_child(scroll)
	modal_box.move_child(scroll, 1)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for id in D.FISH:
		var f = D.FISH[id]
		var known: bool = id in meta.bestiary
		var cell_box := VBoxContainer.new()
		cell_box.custom_minimum_size.x = 290
		grid.add_child(cell_box)
		var key: String = "fish_" + str(id)
		if tex.has(key):
			var tr := TextureRect.new()
			tr.texture = tex[key]
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(256, 160)
			# what you have not caught yet is a silhouette
			tr.modulate = Color.WHITE if known else Color(0.05, 0.1, 0.12)
			cell_box.add_child(tr)
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 290
		l.text = ("%s (depth %d%s)\n%s" % [f.n, f.tier, ", aberrant" if f.ab else "", f.note]) if known else ("???  (depth %d)" % f.tier)
		cell_box.add_child(l)


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE) == OK:
		for k in meta:
			meta[k] = c.get_value("meta", k, meta[k])

const NET_FLAGS := ["--host", "--join"]   # by hand; every --net-* flag (--net-selfcheck, a future --net-playtest) counts too

func _net_mode() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(f): return f in NET_FLAGS or f.begins_with("--net-"))

func _testing() -> bool:
	var a := OS.get_cmdline_user_args()
	return "--selfcheck" in a or "--playtest" in a or "--shot" in a or _net_mode()


# ---------- two players ----------

func _net_live() -> bool:
	# a networked run with both players in it: a menu no longer pauses the world
	return net_role == "client" or (net_role == "host" and not players.is_empty())

func _me() -> int:
	return multiplayer.get_unique_id() if net_role == "client" else 1

func net_host(port := 7777, ip := "") -> Dictionary:
	# ip "" is this PC's Tailscale address; a test names 127.0.0.1
	var r: Dictionary = net.host(port, ip)
	if r.ok:
		net_role = "host"
	return r

func net_join(code: String) -> bool:
	if not net.join(code):
		return false
	net_role = "client"
	joined = false
	snap_seq = 0   # no word from this host yet (see _c_snap)
	players.clear()
	interp.clear()
	return true


func net_stop() -> void:
	# leave the two-player run: a host plays on alone (its friend sees the game close), a client goes to the title
	if net_role == "client":
		_leave("You left your friend's raft.")
		return
	for id in players.keys():
		_friend_gone(id)
	net.close()
	net_role = ""
	host_stash = {}


func _leave(msg: String) -> void:
	# a client cut off from the host (or refused, or leaving): back on its own, at the title. One that never got
	# aboard (unreachable, full, another version) stays on the join screen with the reason instead.
	if net_role != "client":
		return
	var aboard := joined
	net.close()
	net_role = ""
	joined = false
	players.clear()
	interp.clear()
	left_msg = msg
	if not aboard:
		if modal != null and modal.has_meta("join"):
			_lobby_join(msg)
		return
	new_run()
	say(msg)
	if not _testing():
		_title(msg)


func _carry_friends() -> void:
	# a new or loaded run: every friend aboard starts it with the host (a client sees run_id change)
	run_id += 1
	if net_role == "host":
		for id in players:
			players[id] = _fresh_player()


func _fresh_player() -> Dictionary:
	# a friend comes aboard on the tile farthest from the host, standing idle (with no raft left, where it was)
	var spot: Vector2i = tiles.keys()[0] if not tiles.is_empty() else Vector2i.ZERO
	for c in tiles:
		if Vector2(c).distance_to(pos) > Vector2(spot).distance_to(pos):
			spot = c
	return {"pos": Vector2(spot), "facing": -1.0, "walk_t": 0.0, "walk_phase": 0.0, "walk_amp": 0.0, "fish_state": 0,
		"fish_t": 0.0, "marker_t": 0.0, "bob": Vector2.ZERO, "zone": 0.5, "zone_w": 0.2, "pending": "", "bait": "",
		"cast_bait": "", "cast_t": 9.0, "hook_cd": 0.0, "build": "", "helm": false, "pops": [], "inp": 0}


func _as(id: int, f: Callable):
	# runs f as player id: their PV values are swapped into the globals, so the single-player code serves either player.
	# Alone (and for the host itself) nothing is swapped.
	if id == cur:
		return f.call()
	var prev := cur
	var a: Dictionary = host_stash if prev == 1 else players[prev]
	var b: Dictionary = host_stash if id == 1 else players[id]
	for k in PV:
		a[k] = get(k)
		set(k, b[k])
	cur = id
	var r = f.call()
	for k in PV:
		b[k] = get(k)
		set(k, a[k])
	cur = prev
	return r


func _helm_taken() -> bool:
	# one helmsman at a time: does anyone but the acting player hold it?
	for id in [1] + players.keys():
		if id != cur and (host_stash if id == 1 else players[id]).get("helm", false):
			return true
	return false


func _owner(d: Dictionary) -> int:
	# who hooked this salvage: it reels in to them (a friend who has gone leaves it to the host)
	var o: int = d.get("own", 1)
	return o if players.has(o) else 1


func _friend_gone(id: int) -> void:
	# host: the friend left or dropped. The run goes on; what they had on the line floats free, the helm is let go.
	if net_role != "host" or not players.has(id):
		return
	players.erase(id)
	for d in debris:
		if d.get("own", 1) == id:
			d.hook = false
			for k in ["own", "ct", "cd"]:
				d.erase(k)
	misses = misses.filter(func(m): return m.get("own", 1) != id)
	say("Your friend has gone. The raft is yours again.")


func _act(n: String, args := []) -> void:
	# every player action that changes the shared run comes through here: a client sends it to the host, which
	# runs it as that player (_s_act); alone, or on the host, it simply runs
	if net_role == "client":
		_s_act.rpc_id(1, n, args)
	else:
		callv(n, args)


func _act_ok(n, args, p: Dictionary) -> bool:
	# a friend's action is untrusted: a known name, the right number and kind of arguments, and what its button checks
	if not n is String or not ACTS.has(n) or not args is Array or args.size() != ACTS[n].size():
		return false
	if p.helm and n != "_repel":
		return false   # at the helm only the key that lets go works
	for i in args.size():
		if not _arg_ok(ACTS[n][i], args[i]):
			return false
	if (n == "_offer" and count_s("altar") == 0) or (n == "_render" and count_s("vat") == 0):
		return false
	if (n == "_cast" and rod <= 0) or (n == "_grab" and rod > 0):
		return false   # the act key casts with a rod and grabs without one; never the other way round
	return true


func _arg_ok(kind: String, a) -> bool:
	match kind:
		"fish": return a is String and D.FISH.has(a)
		"recipe": return a is String and D.RECIPES.has(a)
		"book": return a is String and D.BOOKS.has(a)
		"build": return a is String and D.BUILD.has(a) and tier_lock(tier_of(a)) == ""
		"at": return a is Vector2 and a.is_finite() and absf(a.x) <= 64.0 and absf(a.y) <= 64.0
		"mark": return a is float and is_finite(a)
		"cell": return a is Vector2i and absi(a.x) <= 64 and absi(a.y) <= 64
	return false


# client -> host. The sender is always get_remote_sender_id(), never something in the message.

@rpc("any_peer", "call_remote", "reliable")
func _s_hello(v) -> void:
	var id := multiplayer.get_remote_sender_id()
	if net_role != "host" or players.has(id):
		return
	if not players.is_empty():
		_c_refuse.rpc_id(id, "Your friend's game already has two players.")
		get_tree().create_timer(1.0).timeout.connect(func():
			if net.peer and multiplayer.get_peers().has(id):
				net.peer.disconnect_peer(id))
		return
	if not v is int or v != PROTO:
		_c_refuse.rpc_id(id, "Your friend's game is a different version (messages v%d, yours v%s). You both need the same build of The Tithe." % [PROTO, str(v) if v is int else "?"])
		get_tree().create_timer(1.0).timeout.connect(func():
			if net.peer and multiplayer.get_peers().has(id):
				net.peer.disconnect_peer(id))   # the refused game has usually gone by itself already
		return
	players[id] = _fresh_player()
	_c_welcome.rpc_id(id, PROTO)
	_send_snaps(0.0, id)   # a friend joining mid-run gets the run as it is
	if modal != null and modal.has_meta("lobby"):
		_lobby_start()   # the host was waiting on the code screen: the wait is over, and the world runs now anyway
	say("Your friend is aboard.")


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _s_move(m) -> void:
	var id := multiplayer.get_remote_sender_id()
	if net_role != "host" or not players.has(id):
		return
	if m is int:
		players[id].inp = m & 15
	else:
		rejected += 1


@rpc("any_peer", "call_remote", "reliable")
func _s_act(n, args) -> void:
	var id := multiplayer.get_remote_sender_id()
	if net_role != "host" or not players.has(id):
		return
	if not _act_ok(n, args, players[id]):
		rejected += 1
		return
	if alive:
		_as(id, func(): callv(n, args))


# host -> client

@rpc("authority", "call_remote", "reliable")
func _c_welcome(v) -> void:
	if net_role != "client":
		return
	if not v is int or v != PROTO:
		_leave("Your friend's game is a different version (messages v%s, yours v%d). You both need the same build of The Tithe." % [str(v), PROTO])
		return
	joined = true
	at_title = false
	_close_modal()
	lines.clear()
	say("You climb aboard your friend's raft. What you catch and build is shared, and so is what it costs.")


@rpc("authority", "call_remote", "reliable")
func _c_refuse(msg) -> void:
	_leave.call_deferred(str(msg))


@rpc("authority", "call_remote", "reliable")
func _c_say(t) -> void:
	if t is String:
		say(t)


@rpc("authority", "call_remote", "reliable")
func _c_sfx(n, gain) -> void:
	if n is String and (gain is float or gain is int):
		_play(n, float(gain))


@rpc("authority", "call_remote", "reliable")
func _c_placed(id) -> void:
	if net_role == "client" and id is String and build == id:
		build = ""
		dirty = true


@rpc("authority", "call_remote", "reliable")
func _c_caught(id) -> void:
	if id is String and D.FISH.has(id):
		_caught(id)


@rpc("authority", "call_remote", "reliable")
func _c_end(reason, bonus) -> void:
	if net_role == "client" and alive and reason is String and bonus is int:
		_end(reason, bonus)


func _send_snaps(dt: float, only := 0) -> void:
	# host: the shared run and every player, ten times a second (and at once to a friend who has just come aboard)
	if players.is_empty():
		return
	snap_t += dt
	if only == 0 and snap_t < SNAP_DT:
		return
	snap_t = 0.0
	snap_seq += 1
	var s := {"seq": snap_seq}
	for k in SNAP_W:
		s[k] = get(k)
	var pl := {1: {}}
	for k in SNAP_PV:
		pl[1][k] = get(k)
	for id in players:
		pl[id] = {}
		for k in SNAP_PV:
			pl[id][k] = players[id][k]
	s.pl = pl
	for id in players:
		if only == 0 or id == only:
			_c_snap.rpc_id(id, s)


# reliable: a snapshot is already past ENet's MTU on a four-tile raft, and an unreliable one that size is lost whole
# ponytail: the whole run every time; send only what changed if a big raft makes this too heavy
@rpc("authority", "call_remote", "reliable")
func _c_snap(s) -> void:
	# client: take the host's word for the run. This machine's own UI (an open menu, the Workshop's page, a station's
	# pop-up, what it is placing) is left alone; the side panel is rebuilt only if something it shows changed.
	if net_role != "client" or not joined or not s is Dictionary or not s.get("pl") is Dictionary:
		return
	var was_run := run_id if snap_seq > 0 else -1   # the first word from this host is no "cast off again"
	var was_helm := helm
	for k in SNAP_W:
		if s.has(k):
			set(k, s[k])
	snap_seq = s.get("seq", 0)
	var me := _me()
	var pl: Dictionary = s.pl
	for id in pl:
		var p: Dictionary = pl[id]
		var to := {"pos": p.pos, "walk_phase": p.walk_phase, "walk_amp": p.walk_amp}
		var from := to
		if id == me:
			for k in SNAP_PV:
				if not to.has(k):
					set(k, p[k])
			if interp.has(id):
				from = {"pos": pos, "walk_phase": walk_phase, "walk_amp": walk_amp}
		else:
			if players.has(id):
				from = {"pos": players[id].pos, "walk_phase": players[id].walk_phase, "walk_amp": players[id].walk_amp}
				p.dp = players[id].get("dp", Vector2.ZERO)
			players[id] = p
			for k in from:
				p[k] = from[k]
		interp[id] = [from, to, 0.0]
	for id in players.keys():
		if not pl.has(id):
			players.erase(id)
			interp.erase(id)
	if helm and not was_helm:   # took the helm: as on the host, nothing else is in hand
		station = null
		build = ""
	if run_id != was_run and was_run >= 0:   # the host cast off again: this machine starts the new run with it
		if not alive:
			_close_modal()   # the end screen
		alive = true
		station = null
		build = ""
		new_entries = 0
		lines.clear()
		say("You wake on a pile of rubbish again, and your friend with you. The current already has you both.")
	var key := _panel_hash()
	if key != panel_key:
		panel_key = key
		dirty = true
		if modal != null and modal.has_meta("ws"):
			_workshop()   # the Workshop open over a stale stock: draw it again on the same page


func _panel_hash() -> int:
	# what the side panel and the station pop-up read: a snapshot that leaves these alone does not rebuild them
	var books := []
	for b in D.BOOKS:
		books.append(health <= D.BOOKS[b].health)
	var ts := []
	for c in tiles:
		ts.append([c, tiles[c].s])
	return hash([res, water, bait, baits, hold_counts(), learned, rod, ts, steam_ok, power_ok, books])


func _client_frame(dt: float) -> void:
	# a client never simulates: it sends its walk keys and moves what it shows on toward the host's next word
	if not joined:
		return
	_s_move.rpc_id(1, 0 if modal != null or not alive else _keys_held())
	run_t += dt
	cast_t += dt
	for pp in pops:
		pp.t += dt
	for m in misses:
		m.t += dt
		m.g += drift * dt
	for d in debris:
		if not d.hook:
			d.p += drift * dt
	for id in players:
		players[id].cast_t += dt
	var me := _me()
	for id in interp:
		var e: Array = interp[id]
		e[2] += dt
		var f := clampf(e[2] / SNAP_DT, 0.0, 1.0)
		for k in e[1]:
			var v = lerp(e[0][k], e[1][k], f)
			if id == me:
				set(k, v)
			elif players.has(id):
				players[id][k] = v


func _run_to_dict() -> Dictionary:
	var t := {}
	for c in tiles:
		t["%d,%d" % [c.x, c.y]] = tiles[c]
	var ld := {}
	for c in land:
		ld["%d,%d" % [c.x, c.y]] = land[c]
	return {"isle": {"w": [isle.w.x, isle.w.y], "m": isle.m, "lock": isle.lock, "lamp": [isle.lamp.x, isle.lamp.y], "read": isle.read}, "land": ld,
		"tiles": t, "pos": [pos.x, pos.y], "res": res, "hold": hold, "baits": baits, "bait": bait,
		"hunger": hunger, "thirst": thirst, "sanity": sanity, "health": health, "debt": debt, "water": water,
		"rod": rod, "clock": clock, "run_t": run_t, "day": day, "gnaw_t": gnaw_t, "new_entries": new_entries,
		"charge": charge, "fuel_t": fuel_t, "tm": tm, "heading": heading, "guide_step": guide_step, "learned": learned,
		"wpos": [wpos.x, wpos.y], "light": [light.x, light.y], "tithes": tithes, "taken": taken}


func _run_from_dict(d: Dictionary) -> void:
	# JSON turns every number into a float, so whole numbers are put back by hand
	tiles.clear()
	for k in d.tiles:
		var xy: PackedStringArray = k.split(",")
		var t: Dictionary = d.tiles[k]
		tiles[Vector2i(int(xy[0]), int(xy[1]))] = {"hp": int(t.hp), "s": str(t.s), "k": str(t.k), "v": int(t.v)}
	pos = Vector2(d.pos[0], d.pos[1])
	for k in res:
		res[k] = int(d.res.get(k, 0))
	hold.clear()
	for f in d.hold:
		hold.append({"id": str(f.id), "age": float(f.age)})
	baits = {"chum": int(d.baits.chum), "gland": int(d.baits.gland)}
	bait = str(d.bait)
	hunger = d.hunger
	thirst = d.thirst
	sanity = d.sanity
	health = d.health
	debt = d.debt
	water = int(d.water)
	rod = int(d.rod)
	clock = d.clock
	run_t = d.run_t
	day = int(d.day)
	gnaw_t = d.gnaw_t
	new_entries = int(d.new_entries)
	charge = d.charge
	fuel_t = d.fuel_t
	tm = d.tm
	heading = d.heading
	guide_step = int(d.guide_step)
	learned = d.get("learned", [])
	tithes = int(d.get("tithes", 0))
	taken.clear()   # a save from before the log has none: its debt shows as "Earlier, not itemised"
	for e in d.get("taken", []):
		taken.append({"l": str(e.l), "a": float(e.a), "n": int(e.n)})
	station = null
	if d.has("wpos"):
		wpos = Vector2(d.wpos[0], d.wpos[1])
		light = Vector2(d.light[0], d.light[1])
	land.clear()
	if d.get("isle") is Dictionary:
		var i: Dictionary = d.isle
		isle = {"w": Vector2(i.w[0], i.w[1]), "m": bool(i.m), "lock": bool(i.lock), "lamp": Vector2i(int(i.lamp[0]), int(i.lamp[1])), "read": int(i.get("read", 0))}
		for k in d.get("land", {}):
			var xy: PackedStringArray = k.split(",")
			land[Vector2i(int(xy[0]), int(xy[1]))] = int(d.land[k])
	else:
		isle = _new_isle(wpos)   # a save from before the islands: one is out there now
	if isle.m and land.size() != ISLE_CELLS.size():
		_lay_isle()   # a save from the square-rock island
	_to_ground()
	wreck = null
	fogs.clear()
	debris.clear()
	gnaw = null
	fish_state = 0
	build = ""
	helm = false
	was_night = is_night()
	alive = true
	dirty = true
	_carry_friends()


func _run_path() -> String:
	# the run save. Net test modes play against a scratch file, so their checks exercise the role guard itself
	# and never the player's own save
	return "user://run_nettest.json" if _net_mode() else RUN_SAVE


func _run_file_allowed(path := "") -> bool:
	# the one gate on writing, deleting or loading the run save. A friend's game never touches it: the run it plays is
	# the host's, and the save on its own PC is its own run, kept for when it is alone again. The single-player checks
	# never touch the real save.
	if net_role == "client":
		return false
	return (path if path != "" else _run_path()) != RUN_SAVE or not _testing()


func _drop_run_file() -> void:
	# deletes the run save (a death, New run); the guard is checked here, whoever calls
	if _run_file_allowed() and FileAccess.file_exists(_run_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_run_path()))


func _save_run_file(path := "") -> bool:
	path = path if path != "" else _run_path()
	if not _run_file_allowed(path):
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_run_to_dict()))
	return true


func _load_run_file(path := "") -> bool:
	path = path if path != "" else _run_path()
	if not _run_file_allowed(path) or not FileAccess.file_exists(path):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or not d.has("tiles") or d.tiles.is_empty():
		return false
	_run_from_dict(d)
	lines.clear()
	say("You come to on the raft. Nothing was forgiven while you slept.")
	return true


# ---------- pause menu and settings ----------

func _menu() -> void:
	if net_role == "client":   # the run is the host's to save
		_modal("Adrift", "Day %d. Debt %d of 100.\n%s" % [day, debt, _pause_note()],
			[["Resume", _close_modal, false], ["Settings", _settings, false],
			["Leave your friend's raft", _leave.bind("You left your friend's raft."), false], ["Quit", get_tree().quit, false]])
		return
	var b := [["Resume", _close_modal, false], ["Save", _menu_save, false]]
	if net_role == "host":
		b += [["Invite code", _lobby_code, false], ["Stop hosting", _stop_hosting, false]]
	b += [["Settings", _settings, false], ["Save and quit", _save_quit, false], ["Quit without saving", get_tree().quit, false]]
	_modal("Adrift", "Day %d. Debt %d of 100.\n%s" % [day, debt, _pause_note()], b)


func _stop_hosting() -> void:
	net_stop()   # the friend's game closes; this one plays on alone
	_menu()


func _pause_note() -> String:
	if _net_live():
		return "The raft drifts on while this is open: your friend is still out there."
	return "The game is paused while this is open."


func _menu_save() -> void:
	var ok := _save_run_file()
	_close_modal()
	say("Saved. Dying still ends the run for good." if ok else "Could not write the save file.")


func _save_quit() -> void:
	_save_run_file()
	get_tree().quit()


func _title(note := "") -> void:
	if net_role == "host":
		net_stop()   # back at the title, nobody is hosting (a client has already left: _leave brings it here)
	at_title = true
	var b := []
	if FileAccess.file_exists(_run_path()):
		b.append(["Continue", _title_continue, false])
	b.append(["New run", _title_new, false])
	b.append(["Host", _lobby_host, false])
	b.append(["Join", _lobby_join, false])
	b.append(["Settings", _settings, false])
	b.append(["Quit", get_tree().quit, false])
	_modal("The Tithe", ("" if note == "" else note + "\n\n") + "You wake on a pile of rubbish, and the sea feeds you.\n\nEverything it gives you is written down.", b, "set_collector")


func _title_continue() -> void:
	at_title = false
	_close_modal()
	if not _load_run_file():
		say("The saved run could not be read. This is a new one.")


func _title_new() -> void:
	at_title = false
	_drop_run_file()
	_close_modal()
	new_run()


func _back() -> void:
	# Settings and the lobby are reached from the title and from the pause menu; go back to whichever it was.
	# A join still under way is dropped; the title stops hosting by itself.
	if net_role == "client" and not joined:
		net.close()
		net_role = ""
	if at_title:
		_title()
	else:
		_menu()


# ---------- lobby: Host and Join on the title ----------
# Its own screen (the join screen needs a text field), framed like the other menus and held in `modal`: so the world
# waits (until a friend is aboard), the game keys stay off, and a friend's welcome closes it.

const UNREACHABLE := "Could not reach your friend's game. Check the code against their screen, that their game is still hosting, and that Tailscale is running on both PCs."
var host_ip := ""            # "" hosts on this PC's Tailscale address; tests and screenshots use 127.0.0.1
var connect_wait := 10.0     # seconds a join may take before the join screen gives up (ENet's own wait is longer)
var join_try := 0
var lobby_code := ""         # what is typed in the join screen's field, kept while the screen is drawn again
var lobby_err := ""          # the join screen's last error (read by the net test)


func _lobby_host() -> void:
	# Host on the title: carry on the saved run if there is one, else a new one (never deleting a save); then the code
	var r := net_host(net.PORT, host_ip)
	if r.ok and not _load_run_file():
		new_run()
	_lobby_code(r)


func _lobby_code(r := {}) -> void:
	# the code screen: from Host on the title (r is its result), or again from the pause menu while hosting
	if r.is_empty():
		r = {"ok": net_role == "host", "code": net.code, "message": "You are not hosting."}
	if not r.ok:
		_lobby_frame("Host", r.message, [["Try again", _lobby_host, false], ["Back", _back, false]])
		return
	var b := [["Copy", _lobby_copy.bind(r.code.to_upper()), false]]
	if at_title:
		b.append(["Start playing", _lobby_start, false])
	b.append(["Back", _back, false])
	_lobby_frame("Host", ("Waiting for a friend. Give them this code." if players.is_empty() else "Your friend is aboard. This is the code, if they need it again.")
		+ "\nYour friend needs Tailscale, and this PC shared with them in Tailscale.", b, "lobby")
	var l := _text(modal_box, r.code.to_upper(), false, 36, "f4d67a")
	l.add_theme_font_size_override("font_size", 120)
	modal_box.move_child(l, 1)


func _lobby_frame(title: String, body: String, buttons: Array, kind := "") -> void:
	# the lobby's screen, framed as the menus are: the sea dimmed, a panel, the title, a line or two, then the buttons
	_close_modal()
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.7)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if kind != "":
		modal.set_meta(kind, true)
	add_child(modal)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(cc)
	var p := PanelContainer.new()
	cc.add_child(p)
	modal_box = VBoxContainer.new()
	p.add_child(modal_box)
	_text(modal_box, title, true, 72)
	_text(modal_box, body).custom_minimum_size.x = 930
	for b in buttons:
		_btn(modal_box, b[0], b[1], b[2]).custom_minimum_size.y = 44.0   # tap targets of 44 px at least


func _lobby_copy(c: String) -> void:
	DisplayServer.clipboard_set(c)
	for b in modal.find_children("*", "Button", true, false):
		if b.text == "Copy":
			b.text = "Copied"


func _lobby_start() -> void:
	at_title = false
	_close_modal()


func _lobby_join(err := "") -> void:
	# the join screen: a field for the code, Connect and Back. While a join is under way the field and Connect wait,
	# and Back gives up on it.
	lobby_err = err
	var busy := net_role == "client"
	_lobby_frame("Join", "Connecting to your friend's game." if busy else "Type the code your friend's game shows.\nYou need Tailscale running, and your friend's PC shared with you in Tailscale.",
		[["Connect", _lobby_connect, busy], ["Back", _back, false]], "join")
	var le := LineEdit.new()
	le.name = "code"
	le.text = lobby_code
	le.editable = not busy
	le.custom_minimum_size.x = 640
	le.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	le.add_theme_font_size_override("font_size", 72)
	le.add_theme_color_override("font_color", Color("f4d67a"))
	le.add_theme_color_override("font_uneditable_color", Color("66788a"))
	le.add_theme_color_override("caret_color", Color("e89a3c"))
	le.add_theme_color_override("selection_color", Color("1b5560"))
	le.add_theme_stylebox_override("normal", _flat("0a0f14", "1b5560", 12))
	le.add_theme_stylebox_override("read_only", _flat("0d2b33", "1b5560", 12))
	var fsb := _flat("0a0f14", "e89a3c", 12)
	fsb.draw_center = false   # the focus box is drawn over the normal one
	le.add_theme_stylebox_override("focus", fsb)
	le.text_changed.connect(_lobby_typed.bind(le))
	le.text_submitted.connect(func(_t): _lobby_connect())
	le.gui_input.connect(func(e: InputEvent):
		# ESC in the field goes back at once (a LineEdit would otherwise only stop editing)
		if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
			le.accept_event()
			_back.call_deferred())
	modal_box.add_child(le)
	modal_box.move_child(le, 2)
	if err != "":
		var l := _text(modal_box, err, false, 36, "e8552a")
		l.custom_minimum_size.x = 930
		modal_box.move_child(l, 3)
	if busy:
		get_viewport().gui_release_focus()   # the keys go to the screen (ESC, Back), not to a field that waits
	else:
		le.grab_focus()
		le.caret_column = le.text.length()


func _lobby_typed(t: String, le: LineEdit) -> void:
	# hex only, upper case, 12 at most: anything else typed or pasted simply does not appear
	var c := ""
	for ch in t.to_upper():
		if ch in "0123456789ABCDEF":
			c += ch
	c = c.substr(0, 12)
	if c != t:
		var at := le.caret_column - (t.length() - c.length())
		le.text = c
		le.caret_column = clampi(at, 0, c.length())
	lobby_code = c


func _lobby_connect() -> void:
	var le = modal.find_child("code", true, false) if modal != null else null
	if le:
		_lobby_typed(le.text, le)   # a LineEdit reports typing at the end of the frame: take the field as it is now
	if lobby_code.length() != 12:
		_lobby_join("A code is 12 characters, 0 to 9 and A to F. This one has %d." % lobby_code.length())
		return
	if not net_join(lobby_code):
		_lobby_join("That is not a code a game could have made. Check it against your friend's screen.")
		return
	join_try += 1
	var t := join_try
	get_tree().create_timer(connect_wait).timeout.connect(func():
		if t == join_try and net_role == "client" and not joined:
			_leave(UNREACHABLE))
	_lobby_join()


func _settings() -> void:
	_modal("Settings", "", [["Back", _back, false]])
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 700
	box.add_theme_constant_override("separation", 14)
	modal_box.add_child(box)
	modal_box.move_child(box, 1)
	var music := CheckButton.new()
	music.text = "Music (the drone under the sea, the night tone)"
	music.button_pressed = meta.music
	music.focus_mode = Control.FOCUS_NONE
	music.toggled.connect(func(on: bool):
		meta.music = on
		_save())
	box.add_child(music)
	for row in [["Music volume", "music_vol"], ["Sound volume (sea, raft, effects)", "sfx_vol"]]:
		var l := Label.new()
		l.text = row[0]
		box.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = meta[row[1]]
		sl.custom_minimum_size = Vector2(700, 36)
		var key: String = row[1]
		sl.value_changed.connect(func(v: float): meta[key] = v)
		sl.drag_ended.connect(func(_changed: bool):
			_save()
			sfx("catch"))   # a sound to judge the new level by
		box.add_child(sl)
	for row in [["Fullscreen", "fullscreen"], ["Save the run by itself at each dawn", "autosave"]]:
		var cb := CheckButton.new()
		cb.text = row[0]
		cb.button_pressed = meta[row[1]]
		cb.focus_mode = Control.FOCUS_NONE
		var mk: String = row[1]
		cb.toggled.connect(func(on: bool):
			meta[mk] = on
			_save()
			if mk == "fullscreen":
				_apply_window())
		box.add_child(cb)
	_btn(box, "Controls: change the keys", _controls)
	_btn(box, "Replay the guide", _replay_guide)
	var note := Label.new()
	note.text = "%s mutes everything at any time." % kname("mute")
	box.add_child(note)


func _apply_window() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if meta.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func _replay_guide() -> void:
	meta.guided = false
	guide_step = 0
	guide_t = 0.0
	for k in ["salvage", "craft", "catch", "build"]:
		sfx_counts.erase(k)
	_save()
	_close_modal()
	say("The guide is back, top left. Steps you have already done will tick themselves off.")


func _controls() -> void:
	_modal("Controls", "Click an action, then press the key you want for it. ESC cancels, and ESC is always the menu.",
		[["Reset to defaults", _keys_reset, false], ["Back to settings", _settings, false]])
	var grid := GridContainer.new()
	grid.columns = 4   # two actions per row, so eleven fit on the screen
	grid.add_theme_constant_override("h_separation", 24)
	modal_box.add_child(grid)
	modal_box.move_child(grid, 2)
	var used := {}
	for a in KEY_LABELS:
		used[K(a)] = used.get(K(a), 0) + 1
	for a in KEY_LABELS:
		var l := Label.new()
		l.text = KEY_LABELS[a]
		l.custom_minimum_size.x = 330
		grid.add_child(l)
		var txt := "press a key..." if rebind == a else kname(a) + ("   (also used elsewhere)" if used[K(a)] > 1 else "")
		_btn(grid, txt, _rebind_start.bind(a), false, "", false)


func _rebind_start(a: String) -> void:
	rebind = a
	_controls()


func _keys_reset() -> void:
	meta.keys = {}
	rebind = ""
	_save()
	_controls()
	dirty = true


func _save() -> void:
	if _testing():
		return   # the check must not write into the real save
	var c := ConfigFile.new()
	for k in meta:
		c.set_value("meta", k, meta[k])
	c.save(SAVE)


# ---------- UI ----------

func _flat(col: String, border := "", margin := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col)
	sb.set_content_margin_all(margin)
	if border != "":
		sb.border_color = Color(border)
		sb.set_border_width_all(2)
	return sb


func _theme() -> void:
	title_font = load("res://fonts/Jacquard12-Regular.ttf")
	var th := Theme.new()
	var body: FontFile = load("res://fonts/Jersey10-Regular.ttf")
	body.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	th.default_font = body
	th.default_font_size = 30
	th.set_color("font_color", "Label", Color("cfc8b0"))
	th.set_stylebox("panel", "PanelContainer", _flat("0a0f14", "1b5560"))
	th.set_stylebox("panel", "TooltipPanel", _flat("0a0f14", "e89a3c"))
	th.set_stylebox("normal", "Button", _flat("123c45"))
	th.set_stylebox("hover", "Button", _flat("1b5560"))
	th.set_stylebox("pressed", "Button", _flat("1b5560", "e89a3c"))
	th.set_stylebox("disabled", "Button", _flat("0d2b33"))
	th.set_color("font_color", "Button", Color("cfc8b0"))
	th.set_color("font_hover_color", "Button", Color("f4d67a"))
	th.set_color("font_pressed_color", "Button", Color("f4d67a"))
	th.set_color("font_disabled_color", "Button", Color("3a4654"))
	theme = th


func _small() -> Theme:
	# The dock, the tray and the station pop-up carry many lines, so their body text is 26, not 30.
	# Everything else still comes from the main theme.
	var th := Theme.new()
	th.default_font_size = 24   # 24 is the smallest: the dock is 353 px of text at 1080p
	return th


func _btn(parent: Node, text: String, cb: Callable, disabled := false, tip := "", wrap := true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE   # so SPACE strikes instead of re-pressing a button
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if wrap:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if cb.is_valid():
		# at the helm only a modal's buttons (menu, settings, the tithe) work
		b.pressed.connect(func(): if not helm or modal != null: _press(cb))
	b.pressed.connect(sfx.bind("ui_click", 0.6))
	parent.add_child(b)
	return b

func _press(cb: Callable) -> void:
	# every button comes through here. A client's button that changes the shared run (an ACTS name) asks the host;
	# the rest (menus, settings, the Workshop's pages, the bestiary) are this machine's own and run here.
	var n := String(cb.get_method())
	if net_role == "client" and cb.get_object() == self and ACTS.has(n):
		_act(n, cb.get_bound_arguments())
	else:
		cb.call()

func _text(parent: Node, t: String, head := false, size := 36, col := "") -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if head:
		l.add_theme_font_override("font", title_font)
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", Color("e89a3c"))
	if col != "":
		l.add_theme_color_override("font_color", Color(col))
	parent.add_child(l)
	return l

func _word(parent: Node, t: String, col := "cfc8b0") -> Label:
	# A short label inside a row: it never wraps, and sits on the row's centre line.
	var l := _text(parent, t, false, 26, col)   # 26, not 36: a row of these must fit the dock's opening
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _clear(n: Node) -> void:
	# Taken out at once, not only queued, so a rebuilt child can carry the name of the one it replaces.
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


# ---------- slots and recipes ----------
# Resources have no icons. A slot is a colour swatch carrying the resource's two-letter code (data.gd CODE, SW)
# with a number under it; hover it for the full name.

func _slot(parent: Node, r: String, text: String, col := "cfc8b0", full := false) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat("0d2b33", "1b5560", 4))
	p.custom_minimum_size.x = 104 if full else 52
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.tooltip_text = r
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var sw := Color(D.SW[r])
	var code := _word(v, r.capitalize() if full else D.CODE[r], "0a0f14" if sw.get_luminance() > 0.43 else "cfc8b0")
	code.add_theme_stylebox_override("normal", _flat(D.SW[r], "", 0))
	var num := _word(v, text, col)
	for l in [code, num]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 26)
	parent.add_child(p)


func _recipe_slots(parent: Node, cost: Dictionary, out := "", out_n := 1) -> void:
	# What goes in, each as have/need (red while short), then "to" and what comes out.
	for k in cost:
		_slot(parent, k, "%d/%d" % [res[k], cost[k]], "7ae0b0" if res[k] >= cost[k] else "c8502a", true)
	if out != "":
		_word(parent, "to", "66788a")
		_slot(parent, out, "x%d" % out_n, "cfc8b0", true)


func _short(cost: Dictionary) -> String:
	# What this cost is short of, and who makes it, read from RECIPES:
	# "Short 1 plate. The sorting bench makes one from 2 scrap."
	var out := PackedStringArray()
	for k in cost:
		var n: int = cost[k] - res[k]
		if n <= 0:
			continue
		var t := "Short %d %s." % [n, k]
		if D.RECIPES.has(k):
			var r: Dictionary = D.RECIPES[k]
			var many := "one" if r.out == 1 else str(r.out)
			if r.at == "":
				t += " You make %s by hand from %s." % [many, cost_str(r.cost)]
			else:
				t += " The %s makes %s from %s." % [D.BUILD[r.at].n.to_lower(), many, cost_str(r.cost)]
		out.append(t)
	return " ".join(out)


func _station_word(at: String) -> String:
	# "" while the station works; otherwise why it does not
	if station_up(at):
		return ""
	return ("needs a %s" if count_s(at) == 0 else "the %s is cold") % D.BUILD[at].n.to_lower()


func _recipe_row(parent: Node, id: String, make: bool) -> void:
	# One recipe as a row: slots in, "to", slot out; its name and where it is made; a Make button where
	# asked for; and under it, while something is missing, what and who makes that.
	var r: Dictionary = D.RECIPES[id]
	var down := _station_word(r.at)
	var locked: bool = r.has("book") and not learned.has(r.book)
	var ok := down == "" and afford(r.cost) and not locked
	var row := HBoxContainer.new()
	parent.add_child(row)
	row.tooltip_text = r.get("d", "")
	_recipe_slots(row, r.cost, id, r.out)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	var where := "by hand" if r.at == "" else "at the %s" % D.BUILD[r.at].n.to_lower()
	var name_l := _word(v, r.n, "cfc8b0" if ok else "66788a")
	var state_t := "%s: %s" % [where, "ready" if ok else "short"]
	if locked:
		state_t = "locked: write %s in the Workshop" % D.BOOKS[r.book].n
	elif down != "":
		state_t = down
	var state_l := _word(v, state_t, "7ae0b0" if ok else "c8502a")
	for l in [name_l, state_l]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.clip_text = true
	if make:
		_btn(row, "Make", _make.bind(id), not ok, "", false).name = "make_" + id
	if down == "" and not ok and not locked:
		_text(parent, _short(r.cost), false, 36, "c8502a")


func _rebuild() -> void:
	dirty = false
	rebuilds += 1
	for n in tabs:
		_clear(tabs[n])

	# Stock: every resource in a grid of slots; what you have none of is dimmed
	var grid := GridContainer.new()
	grid.columns = 3   # the frame is 540 px wide now, so the text area is narrow: three cells fit
	tabs["Stock"].add_child(grid)
	for r in D.RES:
		_slot(grid, r, str(res[r]), "cfc8b0" if res[r] > 0 else "66788a", true)

	var h: Node = tabs["Hold"]
	_btn(h, "Drink (%d flasks)" % water, _drink, water <= 0)
	_btn(h, "Eat a ration (%d)" % res.ration, _eat_ration, res.ration <= 0)
	_btn(h, "Bait: %s  (chum %d, gland %d)" % [bait if bait != "" else "none", baits.chum, baits.gland],
		_cycle_bait, baits.chum + baits.gland == 0)
	_text(h, "Catch", true)
	var counts := hold_counts()
	if counts.is_empty():
		_text(h, "The hold is empty. Raw catch turns after four minutes.")
	for id in counts:
		_text(h, "%s x%d" % [D.FISH[id].n, counts[id]])
		var row := HBoxContainer.new()
		h.add_child(row)
		_btn(row, "Eat", _eat.bind(id), false, "", false)
		_btn(row, "Offer", _offer.bind(id), count_s("altar") == 0, "Needs an altar. Lowers the debt.", false)
		_btn(row, "Chum", _chum.bind(id), false, "Two chum bait.", false)
		_btn(row, "Render", _render.bind(id), count_s("vat") == 0, "Needs a rendering vat. Gives fat.", false)
	_btn(h, "Bestiary (J)", _show_bestiary)

	# To make: every recipe and whether it can be made now. Read-only: making happens in the tray and at stations.
	var mk: Node = tabs["To make"]
	_text(mk, "Books. Writing one out costs health and teaches the recipes it names.", true)
	for bid in D.BOOKS:
		if learned.has(bid):
			continue
		var bk: Dictionary = D.BOOKS[bid]
		_btn(mk, "%s  [%s]  costs %d health" % [bk.n, cost_str(bk.cost), bk.health], _craft_book.bind(bid),
			not afford(bk.cost) or health <= bk.health, bk.d, true)
	for id in D.RECIPES:
		_recipe_row(mk, id, false)
	_text(mk, "Plank and rope are made in the tray, bottom left. The rest are made at their station: click it on the raft. {workshop} opens the Workshop, where everything you can build is.".format(keymap()), false, 36, "66788a")
	_text(mk, "{walk} walk. No rod: {act} grabs salvage within reach. With a rod: click salvage to hook it, aim and press {act} to cast, {strike} to strike. {repel} drives off what is under the raft. With a sail and a rudder, {repel} by the rudder takes the helm: {left} steers to port, {right} to starboard, and you can do nothing else until {repel} lets go. A compass (Workshop, Tackle; made at the sorting bench) gives bearings. On the compass: bright pip the lighthouse, pale pip a wreck, dark pip fog, green pip the Dead Lamp. Come within reach of the Dead Lamp and the raft ties up: walk ashore, and take the helm to cast off (with no sail and rudder, {repel} at the edge by the dock). ESC for the menu.".format(keymap()))

	# the tray: what is made by hand, and what you are placing
	_clear(tray)
	var by_hand := _text(tray, "By hand", true)
	by_hand.autowrap_mode = TextServer.AUTOWRAP_OFF
	by_hand.custom_minimum_size.x = 170.0    # set right, clear of the left corner's tentacles
	by_hand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for id in D.RECIPES:
		var r: Dictionary = D.RECIPES[id]
		if r.at == "":
			_recipe_slots(tray, r.cost, id, r.out)
			_btn(tray, "Make %s" % r.n.to_lower(), _make.bind(id), not afford(r.cost), _short(r.cost), false).name = "make_" + id
	_btn(tray, "Workshop (%s)" % kname("workshop"), _workshop, false, "", false).name = "open_workshop"
	if build != "":
		_word(tray, "Placing: %s. Click the raft or the water. ESC stops." % D.BUILD[build].n, "f4d67a")

	# the station pop-up: the recipes one station runs. Gone if its station is (a tile can be bitten from under it).
	if station != null and not (tiles.has(station) and stations().has(tiles[station].s)):
		station = null
	station_box.visible = station != null
	_clear(station_vb)
	if station != null:
		var sid: String = tiles[station].s
		_text(station_vb, D.BUILD[sid].n, true, 36, "f4d67a")
		for id in D.RECIPES:
			if D.RECIPES[id].at == sid:
				_recipe_row(station_vb, id, true)


# ---------- the Workshop ----------
# One full-screen panel, opened with the Workshop key (B). Categories on the left; the chosen category's entries
# in the middle, grouped in tier bands; the chosen entry on the right with its cost as have/need slots.
# A second view, "What leads to what", draws every machine with lines from the station that makes a part
# to the machines that need it. The game is paused while it is open, like every other modal.

const JOBS := ["repair", "remove"]   # Hull entries that are work done on the raft, not things you then have

func tier_of(id: String) -> String:
	# Worked out from what the machine needs, so a new machine in data.gd lands in the right band by itself.
	var b: Dictionary = D.BUILD[id]
	if b.cat == "Wrong":
		return "Wrong"
	if b.has("pow") or b.cost.has("wire"):
		return "Electric"
	if b.has("steam") or b.cost.has("pipe"):
		return "Steam"
	return "Junk"


func tier_lock(t: String) -> String:
	# "" while the tier is open; otherwise how to open it. Run-scoped: it reads the raft and this run's tithes.
	if t == "Steam" and count_s("bench") == 0:
		return "Locked. Build a sorting bench to open the Steam tier."
	if t == "Electric" and count_s("smelter") == 0:
		return "Locked. Build a smelter to open the Electric tier."
	if t == "Wrong" and tithes == 0:
		return "Locked. Opens once you have paid the tithe once."
	return ""


func _ws_ids(cat: String) -> Array:
	# What a category lists: the recipes, the tackle, or the machines of a build category.
	if cat == "Parts":
		return D.RECIPES.keys()
	if cat == "Tackle":
		return ["rod1", "rod2", "rod3", "gland", "compass"]
	if cat == "Books":
		return D.BOOKS.keys()
	var out := []
	for id in D.BUILD:
		if D.BUILD[id].cat == cat:
			out.append(id)
	return out


func _ws_have(id: String) -> bool:
	# Is this one yours already: a part in stock, a rod in hand, a machine standing on the raft.
	if D.RECIPES.has(id):
		return res[id] > 0
	if id.begins_with("rod"):
		return rod >= id.to_int()
	if id == "gland":
		return baits.gland > 0
	if D.BOOKS.has(id):
		return learned.has(id)
	if id == "compass":
		return has_compass()
	if id == "tile" or id == "hull":
		for c in tiles:
			if tiles[c].k == ("plank" if id == "tile" else "hull"):
				return true
		return false
	return count_s(id) > 0


func _ws_info(id: String) -> Dictionary:
	# Name, text, cost and state of any Workshop entry, whichever table it comes from.
	# state is "ready" when its button would work; anything else says why not.
	var o := {"n": "", "d": "", "cost": {}, "state": "", "lock": "", "tags": ""}
	if D.RECIPES.has(id):
		var r: Dictionary = D.RECIPES[id]
		o.n = r.n
		o.cost = r.cost
		o.d = "Made by hand, anywhere: here, or in the tray at the bottom of the screen." if r.at == "" else "Made at the %s: click it on the raft." % D.BUILD[r.at].n.to_lower()
		if r.out > 1:
			o.d += " Makes %d at a time." % r.out
		o.state = _station_word(r.at)
		if r.has("book") and not learned.has(r.book):
			o.lock = "Locked. Write %s first: it is here in the Workshop, under Books." % D.BOOKS[r.book].n
			o.state = "locked"
	elif D.BOOKS.has(id):
		var bk: Dictionary = D.BOOKS[id]
		o.n = bk.n
		o.cost = bk.cost
		o.d = bk.d
		o.tags = "Writing it takes %d health." % bk.health
		if learned.has(id):
			o.state = "have"
		elif health <= bk.health:
			o.lock = "Writing it would finish you. Eat and drink first."
			o.state = "weak"
	elif id.begins_with("rod"):
		var n := id.to_int()
		o.n = D.ROD[n].n
		o.cost = D.ROD[n].cost
		o.d = "Reaches catch of depth %d." % n
		if rod >= n:
			o.state = "have"
		elif n > rod + 1:
			o.state = "later"
			o.lock = "Make the %s first." % D.ROD[n - 1].n
	elif id == "gland":
		o.n = "Gland bait"
		o.cost = {"gland": 1}
		o.d = "Draws aberrations. Costs sanity to use."
	elif id == "compass":
		o.n = D.COMPASS.n
		o.cost = D.COMPASS.cost
		o.d = D.COMPASS.d
		if has_compass():
			o.state = "have"
		else:
			o.state = _station_word("bench")
	else:
		var b: Dictionary = D.BUILD[id]
		o.n = b.n
		o.cost = b.cost
		o.d = b.d.format(keymap())   # descriptions may name keys, like say()
		var tags := PackedStringArray()
		if b.get("w", 1) > 1: tags.append("Weight %d (raft load %d of %d)" % [b.w, weight, buoy])
		if b.get("steam", 0) != 0: tags.append("Steam %+d" % b.steam)
		if b.get("pow", 0) != 0: tags.append("Power %+d" % b.pow)
		if b.get("debt", 0.0) > 0.0: tags.append("Debt %.2f a minute" % b.debt)
		o.tags = "    ".join(tags)
		o.lock = tier_lock(tier_of(id))
		if o.lock != "":
			o.state = "locked"
	if o.state == "":
		o.state = "ready" if afford(o.cost) else "short"
	return o


func _ws_go(cat: String, sel: String, tree: bool) -> void:
	ws_cat = cat
	ws_sel = sel
	ws_tree = tree
	_workshop()


func _ws_mark(b: Button, on: bool) -> void:
	# the chosen category, row or view wears an amber edge
	if on:
		for st in ["normal", "hover"]:
			b.add_theme_stylebox_override(st, _flat("1b5560", "e89a3c"))


func _workshop() -> void:
	station = null
	if not _ws_ids(ws_cat).has(ws_sel):
		ws_sel = _ws_ids(ws_cat)[0]
	_modal("Workshop", "", [["Close", _close_modal, false]])
	modal.set_meta("ws", true)   # a client re-renders it when a snapshot changes the stock (see _c_snap)
	var bar := HBoxContainer.new()
	modal_box.add_child(bar)
	modal_box.move_child(bar, 1)
	_ws_mark(_btn(bar, "Blueprints", _ws_go.bind(ws_cat, ws_sel, false), false, "", false), not ws_tree)
	var tb := _btn(bar, "What leads to what", _ws_go.bind(ws_cat, ws_sel, true), false, "", false)
	tb.name = "view_tree"
	_ws_mark(tb, ws_tree)
	_word(bar, "    %s or ESC closes. %s" % [kname("workshop"), _pause_note()], "66788a")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.custom_minimum_size = Vector2(1790, 770)
	modal_box.add_child(row)
	modal_box.move_child(row, 2)
	if ws_tree:
		_ws_graph(row)
	else:
		_ws_list(row)
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", _flat("0d2b33", "1b5560", 16))
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(dp)
	_ws_detail(dp, ws_sel, not ws_tree)


func _ws_list(row: Node) -> void:
	var cats := VBoxContainer.new()
	cats.custom_minimum_size.x = 330
	row.add_child(cats)
	for cat in ["Parts", "Tackle", "Books"] + D.CATS:
		var ids: Array = _ws_ids(cat).filter(func(id): return not id in JOBS)
		var b := _btn(cats, cat, _ws_go.bind(cat, "", false), false, "", false)
		b.name = "cat_" + cat
		_ws_mark(b, cat == ws_cat)
		# how many of them you have, at the right edge of the button
		var n := _word(b, "%d/%d" % [ids.filter(_ws_have).size(), ids.size()], "66788a")
		n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		n.offset_right = -12
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var sc := ScrollContainer.new()
	sc.custom_minimum_size.x = 620
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(sc)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(mid)
	_text(mid, ws_cat, true, 48)
	var ids: Array = _ws_ids(ws_cat)
	# machines are grouped in tier bands; parts and tackle are one plain list
	for t in (D.TIERS if D.BUILD.has(ids[0]) else [""]):
		var band: Array = ids.filter(func(id): return t == "" or tier_of(id) == t)
		if band.is_empty():
			continue
		if t != "":
			var lock := tier_lock(t)
			var hd := HBoxContainer.new()
			mid.add_child(hd)
			var tl := _word(hd, "%s tier" % t, "e89a3c" if lock == "" else "66788a")
			tl.add_theme_font_override("font", title_font)
			tl.add_theme_font_size_override("font_size", 36)
			tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_word(hd, "open" if lock == "" else "locked", "7ae0b0" if lock == "" else "c8502a")
			if lock != "":
				_text(mid, lock, false, 36, "66788a")
		for id in band:
			var o := _ws_info(id)
			var r := HBoxContainer.new()
			mid.add_child(r)
			# hovering a row says why it is not ready: how its tier opens, or what is short and who makes it
			var b := _btn(r, o.n, _ws_go.bind(ws_cat, id, false), false, o.lock if o.lock != "" else _short(o.cost), false)
			b.name = "row_" + id
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if o.state != "ready":
				b.add_theme_color_override("font_color", Color("66788a"))   # greyed, but still there to read
			_ws_mark(b, id == ws_sel)
			_word(r, o.state, "7ae0b0" if o.state == "ready" else ("66788a" if o.state == "have" else "c8502a")).custom_minimum_size.x = 90


func _ws_detail(parent: Node, id: String, act: bool) -> void:
	# The chosen entry: what it is, what it costs against what you hold, what is missing and who makes it.
	var o := _ws_info(id)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	parent.add_child(v)
	_text(v, o.n, true, 48, "f4d67a")
	_text(v, o.d)
	if o.tags != "":
		_text(v, o.tags, false, 36, "66788a")
	_text(v, "Costs", true)
	if o.cost.is_empty():
		_text(v, "Nothing.")
	else:
		var cs := HBoxContainer.new()
		v.add_child(cs)
		_recipe_slots(cs, o.cost)
		_text(v, cost_str(o.cost), false, 36, "66788a")
	if not afford(o.cost):
		_text(v, _short(o.cost), false, 36, "c8502a")
	if o.lock != "":
		_text(v, o.lock, false, 36, "c8502a")
	elif o.state != "ready" and o.state != "short" and o.state != "have":
		_text(v, "It %s." % o.state if o.state.begins_with("needs") else "But %s." % o.state, false, 36, "c8502a")   # a station missing or cold
	var is_build: bool = D.BUILD.has(id)
	if is_build and not id in JOBS + ["tile", "hull"]:
		_text(v, "On the raft now: %d." % count_s(id), false, 36, "66788a")
	if not act:
		_text(v, "This view only shows what leads to what. Blueprints is where you pick it.", false, 36, "66788a")
		return
	if is_build:
		_btn(v, "Use on the raft" if id in JOBS + ["hull"] else "Place on the raft", _ws_place.bind(id), o.state != "ready").name = "ws_act"
		_text(v, "Then click the raft or the water. ESC stops.", false, 36, "66788a")
	elif not D.RECIPES.has(id) or D.RECIPES[id].at == "":
		_btn(v, "Make", _ws_make.bind(id), o.state != "ready").name = "ws_act"


func _ws_place(id: String) -> void:
	if build != id:
		_pick(id)
	_close_modal()


func _ws_make(id: String) -> void:
	if D.RECIPES.has(id):
		_act("_make", [id])
	elif id == "gland":
		_act("_craft_gland")
	elif D.BOOKS.has(id):
		_act("_craft_book", [id])
	elif id == "compass":
		_act("_craft_compass")
	else:
		_act("_craft_rod")
	_workshop()


func _ws_graph(row: Node) -> void:
	# What leads to what. Each tier is a column of machines; a line runs from the station that makes a part
	# to every machine whose cost names that part. Read-only: a click shows the machine on the right.
	var g := Control.new()
	g.custom_minimum_size = Vector2(1270, 770)
	row.add_child(g)
	var at := {}   # machine id -> the centre of its node
	var x := 0.0
	for t in D.TIERS:
		var ids := []
		for id in D.BUILD:
			if tier_of(id) == t and not id in JOBS:
				ids.append(id)
		var cols := 2 if ids.size() > 8 else 1
		var hd := _text(g, t, true, 48, "" if tier_lock(t) == "" else "66788a")
		hd.autowrap_mode = TextServer.AUTOWRAP_OFF
		hd.position = Vector2(x, 0)
		for i in ids.size():
			var id: String = ids[i]
			var o := _ws_info(id)
			var b := _btn(g, o.n, _ws_go.bind(D.BUILD[id].cat, id, true), false, o.lock)
			b.name = "node_" + id
			b.add_theme_font_size_override("font_size", 24)
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.position = Vector2(x + (i % cols) * 180, 64 + (i / cols) * 74)
			b.size = Vector2(140, 60)
			# amber edge: you have it. teal edge: you could build it now. dim: locked or short.
			var edge := "e89a3c" if _ws_have(id) else ("4fd0d0" if o.state == "ready" else "123c45")
			for st in ["normal", "hover"]:
				b.add_theme_stylebox_override(st, _flat("1b5560" if id == ws_sel else ("0d2b33" if o.state == "ready" else "0a0f14"), edge, 6))
			if o.state != "ready" and not _ws_have(id):
				b.add_theme_color_override("font_color", Color("66788a"))
			at[id] = b.position + b.size / 2.0
		x += cols * 180 + 50
	var edges := []
	for id in at:
		for k in D.BUILD[id].cost:
			var m: String = D.RECIPES[k].at if D.RECIPES.has(k) else ""
			if m != "" and m != id and at.has(m) and not edges.has([m, id]):
				edges.append([m, id])
	g.draw.connect(func():
		for hot in [false, true]:   # the chosen machine's lines last, so they lie on top
			for e in edges:
				if (ws_sel in e) == hot:
					g.draw_line(at[e[0]], at[e[1]], Color("e89a3c") if hot else Color("1b5560"), 3.0 if hot else 2.0))
	var key := _text(g, "Lines run from the station that makes a part to the machines that need it; the chosen machine's lines are amber. Amber edge: you have it. Bright edge: you can build it now. Dim: locked, or short of something.", false, 36, "66788a")
	key.position = Vector2(0, 672)
	key.custom_minimum_size.x = 1270


func _modal(title: String, body: String, buttons: Array, art := "") -> void:
	_close_modal()
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.7)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(modal)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(cc)
	var p := PanelContainer.new()
	cc.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	p.add_child(row)
	if art != "" and tex.has(art):
		var tr := TextureRect.new()
		tr.texture = tex[art]
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(640, 480)   # the 320x240 illustration at 2x
		row.add_child(tr)
	var vb := VBoxContainer.new()
	row.add_child(vb)
	modal_box = vb
	var h := Label.new()
	h.text = title
	h.add_theme_font_override("font", title_font)
	h.add_theme_font_size_override("font_size", 72)
	h.add_theme_color_override("font_color", Color("e89a3c"))
	vb.add_child(h)
	if body != "":
		var l := Label.new()
		l.text = body
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 930 if art == "" else 620
		vb.add_child(l)
	for b in buttons:
		_btn(vb, b[0], b[1], b[2])

func _close_modal() -> void:
	dirty = true   # key names in the side panel may have changed
	if modal != null:
		modal.queue_free()
		modal = null


# ---------- first-run guide ----------
# A checklist that advances as you do each thing. Shown until it has been finished once.
# Steps read the event counts that sfx() keeps, so a step completes on the real action, not a button.

const GUIDE := [
	["Salvage", "You have no line yet. Walk to the raft's edge ({walk}) and press {act} when junk drifts within arm's reach. ({n}/3)"],
	["Parts", "The tray at the bottom left makes parts by hand. Turn 2 wood into a plank and 2 weed into a rope."],
	["A rod", "Press {workshop} for the Workshop. Under Tackle, make a fishing rod from 1 plank and 2 rope. Keep grabbing salvage until you can."],
	["Fishing", "Now you can click salvage to hook it from a distance. To fish, point at open water and press {act}; when something bites, press {strike} as the bright marker crosses the band."],
	["The raft", "Press {workshop}, pick Raft tile under Hull and place it, then click open water beside the raft. A bigger raft holds more, and draws more attention."],
	["Water", "Your flasks will not last. Build a rain catcher (Workshop, Food and water) before they run out."],
	["The debt", "Everything you take is written down: every catch, every plank, every machine. Watch what is Owed, top right. At 100, the tithe comes due."],
]

func _guide_tick(dt: float) -> void:
	if meta.guided or not alive:
		guide_box.visible = false
		return
	var done := false
	match guide_step:
		0: done = sfx_counts.get("salvage", 0) >= 3
		1: done = sfx_counts.get("craft", 0) >= 2 or rod > 0
		2: done = rod > 0
		3: done = sfx_counts.get("catch", 0) >= 1
		4: done = sfx_counts.get("build", 0) >= 1
		5: done = count_s("catcher") > 0
		6:
			guide_t += dt
			done = guide_t > 25.0 or debt >= 25.0
	if done:
		guide_step += 1
		guide_t = 0.0
		sfx("discover", 0.4)
		if guide_step >= GUIDE.size():
			meta.guided = true
			_save()
			say("You know enough to drown slowly. The rest you will learn.")
			return
	guide_box.visible = modal == null
	guide_head.text = "%s  (%d of %d)" % [GUIDE[guide_step][0], guide_step + 1, GUIDE.size()]
	var txt: String = GUIDE[guide_step][1]
	var km := keymap()
	km["n"] = mini(sfx_counts.get("salvage", 0), 3)
	guide_label.text = txt.format(km)


# ---------- sound ----------
# Every sound is synthesized by audio/make_sounds.py. Three loops play under the game: the sea always,
# a drone that rises with the debt, and a thin night tone. Effects play on a small pool of players.

const LOOPS := {"sea_loop": -8.0, "drone_loop": -60.0, "night_loop": -60.0}

func _audio_setup() -> void:
	var d := DirAccess.open("res://audio")
	if d == null:
		return
	for f in d.get_files():
		var wav: String = f.trim_suffix(".import").trim_suffix(".remap")
		if wav.ends_with(".wav") and not sfx_streams.has(wav.get_basename()):
			sfx_streams[wav.get_basename()] = load("res://audio/" + wav)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_pool.append(p)
	for n in LOOPS:
		var st: AudioStreamWAV = sfx_streams.get(n)
		if st == null:
			continue
		st = st.duplicate()
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = int(st.get_length() * st.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = st
		p.volume_db = LOOPS[n]
		add_child(p)
		p.play()
		amb[n] = p


func sfx(n: String, gain := 1.0) -> void:
	# routed like say(): a friend hears their own sounds and the world's
	if net_role == "host" and not players.is_empty():
		if cur != 1:
			_c_sfx.rpc_id(cur, n, gain)
			return
		if in_world:
			for id in players:
				_c_sfx.rpc_id(id, n, gain)
	_play(n, gain)


func _play(n: String, gain := 1.0) -> void:
	# this machine's speakers only
	sfx_counts[n] = sfx_counts.get(n, 0) + 1
	if muted or not sfx_streams.has(n) or meta.sfx_vol <= 0.0:
		return
	for p in sfx_pool:
		if not p.playing:
			p.stream = sfx_streams[n]
			p.volume_db = linear_to_db(gain * meta.sfx_vol) - 6.0
			p.pitch_scale = randf_range(0.94, 1.06)   # the same sound twice should not be identical
			p.play()
			return


func _audio_tick(dt: float) -> void:
	if amb.is_empty():
		return
	var target := {"sea_loop": -8.0,
		"drone_loop": lerpf(-42.0, -10.0, clampf(debt / 100.0, 0.0, 1.0)) if alive else -60.0,
		"night_loop": lerpf(-60.0, -18.0, _night())}
	for n in amb:
		var level: float = meta.sfx_vol if n == "sea_loop" else (meta.music_vol if meta.music else 0.0)
		var v: float = -80.0 if muted or level <= 0.0 else target[n] + linear_to_db(level)
		amb[n].volume_db = move_toward(amb[n].volume_db, v, dt * 20.0)
	# the raft creaks now and then, more often in a big raft
	creak_t -= dt
	if creak_t <= 0.0 and alive:
		creak_t = randf_range(5.0, 14.0) * clampf(12.0 / tiles.size(), 0.4, 1.5)
		sfx("creak_%d" % (randi() % 3), 0.5)


func _toggle_mute() -> void:
	muted = not muted
	say("Sound off. {mute} to turn it back on." if muted else "Sound on.")


# ---------- drawing ----------

func _box(c: Vector2, half: float, z0: float, z1: float, col: Color) -> void:
	var s := iso(c)
	var l := s + Vector2(-48.0 * half, 0)
	var r := s + Vector2(48.0 * half, 0)
	var b := s + Vector2(0, 24.0 * half)
	var t := s + Vector2(0, -24.0 * half)
	var u0 := Vector2(0, -z0)
	var u1 := Vector2(0, -z1)
	world.draw_colored_polygon(PackedVector2Array([l + u1, b + u1, b + u0, l + u0]), col.darkened(0.25))
	world.draw_colored_polygon(PackedVector2Array([b + u1, r + u1, r + u0, b + u0]), col.darkened(0.45))
	world.draw_colored_polygon(PackedVector2Array([t + u1, r + u1, b + u1, l + u1]), col)

func _outline(c: Vector2, col: Color) -> void:
	var s := iso(c)
	world.draw_polyline(PackedVector2Array([s + Vector2(0, -24), s + Vector2(48, 0), s + Vector2(0, 24),
		s + Vector2(-48, 0), s + Vector2(0, -24)]), col, 1.0)

func _walking() -> bool:
	return alive and modal == null and (held("up") or held("left") or held("down") or held("right"))


func _machine(c: Vector2i) -> void:
	# Machines are single sprites, so they move as wholes: cloth sways, engines shake while they run,
	# and each kind throws off something of its own (smoke, spray, sparks, a blinking lamp).
	var id: String = tiles[c].s
	var t: Texture2D = tex[id]
	var base := iso(Vector2(c))
	var ph := float(chash(c) % 100)
	var foot := Vector2(t.get_width() / 2.0, t.get_height() - 8)
	var on := running(id) or (id == "boiler" and steam_sup > 0)
	if id in ["sail", "tithenet"]:
		# sway about the foot; the sail leans with the wind of travel
		var lean := sin(run_t * 1.3 + ph) * 0.035 + (0.03 if id == "sail" else 0.0)
		world.draw_set_transform(base.round(), lean, Vector2(1.0 + sin(run_t * 2.1 + ph) * 0.02, 1.0))
		world.draw_texture(t, -foot.round())
		world.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var shake := Vector2.ZERO
		if on and id in ["boiler", "smelter", "dynamo", "winch", "sorter", "screw", "still", "paddle"]:
			shake = Vector2(0, roundf(sin(run_t * 16.0 + ph)))   # one pixel of chug
		world.draw_texture(t, (base - foot).round() + shake)
	var top := base + Vector2(0, -t.get_height() + 12)
	match id:
		"boiler", "smelter", "smoker", "still", "screw":
			if on or id == "smoker":
				for k in 6:   # smoke: grey puffs that rise, spread, and trail behind the way you travel
					var life := fposmod(run_t * 0.35 + k / 6.0 + ph, 1.0)
					var sp := top + Vector2(sin(k * 2.1 + ph) * 4.0, -life * 46.0) + Vector2(drift.x - drift.y, (drift.x + drift.y) * 0.5) * life * 26.0
					var sz := 2.0 + life * 5.0
					world.draw_rect(Rect2((sp - Vector2(sz, sz) / 2.0).round(), Vector2(sz, sz)), Color(0.4, 0.47, 0.54, 0.5 * (1.0 - life)))
		"paddle":
			for k in 5:   # spray thrown up where the wheel bites
				var life := fposmod(run_t * 1.4 + k * 0.2, 1.0)
				var sp := base + Vector2(-14.0 + k * 7.0, 2.0 - sin(life * PI) * 12.0)
				world.draw_rect(Rect2(sp.round(), Vector2(2, 2)), Color(0.66, 0.94, 0.91, 1.0 - life))
		"shockhull":
			if on:
				for k in 3:
					var a := hash(int(run_t * 12.0) * 7 + k + int(ph)) % 628 / 100.0
					var sp := top + Vector2(0, 8) + Vector2.from_angle(a) * (6.0 + k * 4.0)
					world.draw_line(top + Vector2(0, 8), sp, Color("a8f0e8"), 1.0)
		"radio", "sonar", "sorter", "icebox":
			if on and fmod(run_t + ph, 1.2) < 0.6:   # a lamp that blinks while it has power
				world.draw_rect(Rect2((base + Vector2(8, -18)).round(), Vector2(2, 2)), Color("7ae0b0"))
		"solar":
			if _night() < 0.5:   # a glint that crosses the glass by day
				var gx := fposmod(run_t * 14.0 + ph, 90.0) - 20.0
				if gx < 30.0:
					world.draw_line(top + Vector2(gx - 14.0, 14), top + Vector2(gx - 8.0, 26), Color("a8f0e8"), 1.0)
		"catcher":
			if fmod(run_t + ph, 2.4) < 0.2:   # a drip
				world.draw_rect(Rect2((base + Vector2(0, -t.get_height() * 0.45)).round(), Vector2(1, 3)), Color("a8f0e8"))
		"choir":
			var pr := 5.0 + sin(run_t * 3.0) * 2.0   # it breathes
			world.draw_arc(base + Vector2(0, -t.get_height() * 0.5), pr + 16.0, 0.0, TAU, 20, Color(0.78, 0.29, 0.48, 0.5), 1.0)


func _spr(n: String, gp: Vector2, mod := Color.WHITE) -> void:
	# Sprites stand on the ground point: bottom centre, sunk 8px into the tile.
	var t: Texture2D = tex[n]
	world.draw_texture(t, (iso(gp) - Vector2(t.get_width() / 2.0, t.get_height() - 8)).round(), mod)

func _night() -> float:
	return clampf((clock - DAY_LEN + 10.0) / 10.0, 0.0, 1.0) * clampf((DAY_LEN + NIGHT_LEN - clock) / 10.0, 0.0, 1.0)

func _lit(s: String) -> bool:
	# Is this structure throwing light right now?
	match s:
		"boiler": return steam_sup > 0
		"smelter": return steam_ok
		"shockhull": return power_ok
		"battery": return charge > 0.0
	return LIGHT.has(s)


func _lights() -> void:
	var ls := PackedVector3Array()
	var cs := PackedVector3Array()
	var p := iso(pos) + Vector2(0, -21)
	ls.append(Vector3(p.x, p.y, 80.0))
	cs.append(Vector3(0.9, 0.75, 0.5))
	for id in players:   # the other player carries the same light
		var op := iso(players[id].pos) + Vector2(0, -21)
		ls.append(Vector3(op.x, op.y, 80.0))
		cs.append(Vector3(0.9, 0.75, 0.5))
	if gnaw != null:
		# it lights the water from underneath
		var g := iso(Vector2(gnaw.c) + Vector2(0.3, 0.3)) + Vector2(0, 21)
		ls.append(Vector3(g.x, g.y, 165.0))
		cs.append(Vector3(0.15, 0.85, 0.8) * (0.7 + 0.3 * sin(run_t * 2.0)))
	for pp in pops:
		# a fresh catch carries its own cold light up off the line
		var pq := iso(bob) + Vector2(0, -40.0 - pp.t / 1.6 * 40.0)
		ls.append(Vector3(pq.x, pq.y, 70.0))
		cs.append(Vector3(0.5, 0.95, 0.9) * clampf(1.6 - pp.t, 0.0, 1.0))
	ls.append(Vector3(657.0, 21.0, 66.0))   # the lighthouse lamp
	cs.append(Vector3(1.0, 0.9, 0.5) * _night())
	for c in tiles:
		var s: String = tiles[c].s
		if LIGHT.has(s) and _lit(s) and ls.size() < 8:
			var q := iso(Vector2(c)) + Vector2(0, -21)
			var col: Color = LIGHT[s][0]
			var flick := 1.0 + 0.06 * sin(run_t * 9.0 + c.x * 5.0)
			ls.append(Vector3(q.x, q.y, LIGHT[s][1] * 1.5 * flick))
			cs.append(Vector3(col.r, col.g, col.b))
	var n := mini(ls.size(), 8)
	ls.resize(8)
	cs.resize(8)
	mat.set_shader_parameter("lights", ls)
	mat.set_shader_parameter("light_cols", cs)
	mat.set_shader_parameter("light_count", n)
	mat.set_shader_parameter("night", _night())
	mat.set_shader_parameter("madness", clampf((40.0 - sanity) / 40.0, 0.0, 1.0))
	mat.set_shader_parameter("res", Vector2(sv.size))


func _runs(kind: String) -> Array:
	# Cells of every machine on a network, in a stable order, so each links to the one before.
	var out := []
	for c in tiles:
		var s: String = tiles[c].s
		if s != "" and (D.BUILD[s].get(kind, 0) != 0 or (kind == "pow" and s == "battery")):
			out.append(c)
	out.sort_custom(func(a, b): return a.x * 100 + a.y < b.x * 100 + b.y)
	return out


const BORDER_W := 576.0             # the frame art, in its own pixels
const BORDER_H := 938.0
const BORDER_OPEN_L := 99.0         # the stone's inner edge: where the text may start and stop
const BORDER_OPEN_R := 108.0
const BORDER_OPEN_T := 117.0
const BORDER_OPEN_B := 114.0
const BORDER_EYES := [Vector2(62.0, 60.0), Vector2(503.0, 870.0)]   # the two big eyes, in the art
const BORDER_EYE_R := 24.0
const BORDER_LID := Color("2b1520")
const BORDER_SCREEN := 938.0        # the frame at full size: its art height equals the screen height


func _draw_vials() -> void:
	# the glass sits over a liquid rectangle; the rectangle's height is the vital's value (0..100)
	if vial_tex == null:
		vial_tex = load("res://art/out/sprites/vial_r05.png")
	var vals := [health, hunger, thirst, sanity]
	var sc := 0.5
	var vw := 82.0 * sc
	var n := vals.size()
	var gap := (vial_row.size.x - n * vw) / float(n + 1)
	var font := get_theme_default_font()
	for i in n:
		var v: float = clampf(float(vals[i]), 0.0, 100.0)
		var dx := gap + float(i) * (vw + gap)
		var dy := 26.0
		var top := dy + 23.0 * sc
		var bot := dy + 154.0 * sc
		var fill_top := bot - (bot - top) * v / 100.0
		var c := Color("7ae0b0") if v >= 60.0 else (Color("e89a3c") if v >= 30.0 else Color("c8502a"))
		vial_row.draw_rect(Rect2(dx + 22.0 * sc, fill_top, (60.0 - 22.0) * sc, bot - fill_top), c)
		vial_row.draw_texture_rect(vial_tex, Rect2(dx, dy, vw, 192.0 * sc), false)
		var t := "%d" % int(round(v))
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		vial_row.draw_string(font, Vector2(dx + vw * 0.5 - tw * 0.5, dy - 4.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("f4d67a"))
		var name_s: String = ["Health", "Food", "Water", "Sanity"][i]
		var nw := font.get_string_size(name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		vial_row.draw_string(font, Vector2(dx + vw * 0.5 - nw * 0.5, dy + 192.0 * sc + 20.0), name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("cfc8b0"))


func _border_tick(dt: float) -> void:
	border_t += dt
	blink_next -= dt
	if blink_next <= 0.0:
		blink_left = 0.2
		blink_next = randf_range(45.0, 75.0)
	blink_left = maxf(0.0, blink_left - dt)
	_fit_border()
	if border_fx != null:
		border_fx.queue_redraw()
	if tray_fx != null:
		tray_fx.queue_redraw()


func _fit_border() -> void:
	# The frame keeps its proportions and is 540 px wide on a 1080 screen; it scales with the height. It is
	# centred top to bottom, and the dock's own background fills the bands above and below it.
	var h := get_viewport().get_visible_rect().size.y
	if h == border_h_last or border_fx == null:
		return
	border_h_last = h
	var s := h / BORDER_SCREEN
	var top := (h - BORDER_H * s) * 0.5
	var panel := border_fx.get_parent() as Control
	panel.offset_left = -BORDER_W * s
	border_margin.add_theme_constant_override("margin_left", int(BORDER_OPEN_L * s))
	border_margin.add_theme_constant_override("margin_right", int(BORDER_OPEN_R * s))
	border_margin.add_theme_constant_override("margin_top", int(top + BORDER_OPEN_T * s))
	border_margin.add_theme_constant_override("margin_bottom", int(top + BORDER_OPEN_B * s))


func _draw_border() -> void:
	# The frame art, as drawn: nothing in it moves except the blink. A lid comes down over each big eye from
	# the top, shuts at the peak of the blink, and goes back up.
	if border_tex == null:
		border_tex = load("res://art/out/frame/dock_frame.png")
	var sz := border_fx.size
	var s := sz.x / BORDER_W
	var top := (sz.y - BORDER_H * s) * 0.5
	border_fx.draw_texture_rect(border_tex, Rect2(0.0, top, BORDER_W * s, BORDER_H * s), false)
	var k := 0.0 if blink_left <= 0.0 else sin(PI * (1.0 - blink_left / 0.2))   # 0 open, 1 shut
	if k <= 0.0:
		return
	for eye in BORDER_EYES:
		var c := Vector2(eye.x * s, top + eye.y * s)
		var r := BORDER_EYE_R * s
		var lid_y := c.y - r + 2.0 * r * k
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * float(i) / 24.0
			pts.append(Vector2(c.x + r * cos(a), minf(c.y + r * sin(a), lid_y)))
		border_fx.draw_colored_polygon(pts, BORDER_LID)


const TRAY_S := 0.36    # the tray frame's scale: 1376 x 768 art cut into corners, plain rail and one centre ornament
const TF_W := 1376.0
const TF_H := 768.0
const TF_CORNER_W := 440.0  # the right corners
const TF_CORNER_H := 300.0
const TF_TL := Vector2(535.0, 570.0)   # the left corners: x where their rail starts, y how far their tentacle tips reach
const TF_BL := Vector2(500.0, 520.0)   # (the rail is drawn over the stone in between, so the tips are not cut)
const TF_OPEN_L := 160.0
const TF_OPEN_R := 150.0
const TF_OPEN_T := 150.0
const TF_OPEN_B := 138.0
const TF_ORN := Rect2(540.0, 31.0, 340.0, 121.0)     # the top rail's centre ornament, in the art: only the rail's rows, clear of the top-left tips
const TF_ORN_B := Rect2(518.0, 468.0, 352.0, 300.0)  # the bottom rail's, clear of the bottom-left tip
const TF_EYES := [Vector2(1285.0, 92.0), Vector2(92.0, 672.0)]   # the two big eyes that blink: top right, bottom left
const TF_EYE_R := 31.0


func _draw_tray_frame() -> void:
	# The four corners are drawn as painted. Between them each rail is a plain stretch of stone, tiled, with the one
	# ornament in the middle of it. The same kind of lid comes down over two big eyes as on the dock.
	if tray_tex == null:
		tray_tex = load("res://art/out/frame/tray_frame.png")
	var sz := tray_fx.size
	var s := TRAY_S
	var t := tray_tex
	var cw := TF_CORNER_W
	var ch := TF_CORNER_H
	var cws := cw * s
	var chs := ch * s
	# corners first, then the rails over them
	tray_fx.draw_texture_rect_region(t, Rect2(0, 0, TF_TL.y * s, chs), Rect2(0, 0, TF_TL.y, ch))
	tray_fx.draw_texture_rect_region(t, Rect2(sz.x - cws, 0, cws, chs), Rect2(TF_W - cw, 0, cw, ch))
	tray_fx.draw_texture_rect_region(t, Rect2(0, sz.y - chs, TF_BL.y * s, chs), Rect2(0, TF_H - ch, TF_BL.y, ch))
	tray_fx.draw_texture_rect_region(t, Rect2(sz.x - cws, sz.y - chs, cws, chs), Rect2(TF_W - cw, TF_H - ch, cw, ch))
	var gap := sz.y - 2.0 * chs
	if gap > 0.0:    # taller than the two corners: stretch their last rows across the difference
		tray_fx.draw_texture_rect_region(t, Rect2(0, chs, cws, gap), Rect2(0, ch - 4.0, cw, 4.0))
		tray_fx.draw_texture_rect_region(t, Rect2(sz.x - cws, chs, cws, gap), Rect2(TF_W - cw, ch - 4.0, cw, 4.0))
	if sz.x - cws - TF_TL.x * s > 0.0:
		_tray_rail(t, TF_TL.x * s, 0.0, sz.x - cws - TF_TL.x * s, chs, 0.0, TF_ORN, 868.0, 76.0)
		_tray_rail(t, TF_BL.x * s, sz.y - chs, sz.x - cws - TF_BL.x * s, chs, TF_H - ch, TF_ORN_B, 862.0, 78.0)
	var k := 0.0 if blink_left <= 0.0 else sin(PI * (1.0 - blink_left / 0.2))
	if k <= 0.0:
		return
	var eyes := [Vector2(sz.x - (TF_W - TF_EYES[0].x) * s, TF_EYES[0].y * s), Vector2(TF_EYES[1].x * s, sz.y - (TF_H - TF_EYES[1].y) * s)]
	for c in eyes:
		var r := TF_EYE_R * s
		var lid_y: float = c.y - r + 2.0 * r * k
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * float(i) / 24.0
			pts.append(Vector2(c.x + r * cos(a), minf(c.y + r * sin(a), lid_y)))
		tray_fx.draw_colored_polygon(pts, BORDER_LID)


func _tray_rail(t: Texture2D, x: float, y: float, w: float, h: float, src_y: float, orn: Rect2, tile_x: float, tile_w: float) -> void:
	# one rail: a centre ornament when there is room for it, plain stone tiles out to both sides
	var s := TRAY_S
	var ow := orn.size.x * s
	var has_orn := w >= ow + 2.0 * tile_w * s
	var left_end := x + w * 0.5 - (ow * 0.5 if has_orn else 0.0)
	var right_start := x + w * 0.5 + (ow * 0.5 if has_orn else 0.0)
	if has_orn:
		tray_fx.draw_texture_rect_region(t, Rect2(left_end, y + (orn.position.y - src_y) * s, ow, orn.size.y * s), orn)
	var tw := tile_w * s
	var px := x
	while px < left_end - 0.5:
		var dw := minf(tw, left_end - px)
		tray_fx.draw_texture_rect_region(t, Rect2(px, y, dw, h), Rect2(tile_x, src_y, dw / s, TF_CORNER_H))
		px += tw
	px = right_start
	while px < x + w - 0.5:
		var dw := minf(tw, x + w - px)
		tray_fx.draw_texture_rect_region(t, Rect2(px, y, dw, h), Rect2(tile_x, src_y, dw / s, TF_CORNER_H))
		px += tw


func _draw_player(at: Vector2, pt: Texture2D, fc: float, phase: float, amp: float) -> void:
	# A walk cycle for a single painting: it is cut at the coat hem into the body and the two boots, and the
	# pieces move in turn. One cycle is two steps (phase counts steps; amp eases the stride in and out; fc is
	# -1 facing left). Standing still, the cut pieces sit exactly where the whole sprite would, so nothing shows.
	var w := pt.get_width()
	var h := pt.get_height()
	var cut := int(h * 0.85)    # where the boots part (the coat hem above stays with the body)
	var gap := int(w * 0.643)    # first column right of the gap between the boots
	var ph := phase * PI
	var swing := sin(ph) * amp                     # +1: left boot furthest forward, -1: right
	var lift_l := maxf(0.0, cos(ph)) * amp         # a boot lifts while it swings forward
	var lift_r := maxf(0.0, -cos(ph)) * amp
	var rise := cos(ph) * cos(ph) * 2.0 * amp      # the body is highest as the legs pass, lowest at full stride
	var top := roundf(at.y - (h - 8) - rise)
	var cx := -w / 2.0
	world.draw_set_transform(Vector2(roundf(at.x), 0.0), 0.0, Vector2(fc, 1.0))
	# the body leans into the step and counter-swings against the front boot
	world.draw_texture_rect_region(pt, Rect2(cx + roundf(swing * 1.0), top, w, cut), Rect2(0, 0, w, cut))
	var rows := float(h - cut)
	world.draw_texture_rect_region(pt, Rect2(cx + roundf(swing * 4.0), top + cut - roundf(lift_l * 4.0), gap, rows),
		Rect2(0, cut, gap, rows))
	world.draw_texture_rect_region(pt, Rect2(cx + gap - roundf(swing * 4.0), top + cut - roundf(lift_r * 4.0), w - gap, rows),
		Rect2(gap, cut, w - gap, rows))
	world.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _rod_at(id: int) -> Array:
	# [hand, rod tip] of player id, from where they stand and which way they face
	var p := pos
	var f := facing
	if id != _me() and players.has(id):
		p = players[id].pos
		f = players[id].facing
	var hand := iso(p) + Vector2(8 * f, -28)
	return [hand, hand + Vector2(16 * f, -24)]


func _draw_cast(id: int, fstate: int, ct: float, b: Vector2) -> Vector2:
	# a player's rod, line and float. The cast: the float flies out in a high arc, then the line hangs slack from the
	# rod tip; when something pulls, it snaps taut and trembles. Returns where the float is drawn.
	var r := _rod_at(id)
	var hand: Vector2 = r[0]
	var tip: Vector2 = r[1]
	world.draw_line(hand, tip, Color("6e4a34"), 2.0)   # the rod
	var fly := clampf(ct / 0.5, 0.0, 1.0)
	var bob_at := tip.lerp(iso(b), fly) + Vector2(0, -sin(fly * PI) * 50.0)
	if fly >= 1.0 and fstate == 1:
		bob_at.y += roundf(sin(run_t * 3.0))
	var sag := 18.0 if fstate == 1 else 3.0 + sin(run_t * 45.0) * 2.0
	var ctrl := (tip + bob_at) / 2.0 + Vector2(0, lerpf(-26.0, sag, fly))
	var pts := PackedVector2Array()
	for k in 15:
		var f := k / 14.0
		pts.append((tip.lerp(ctrl, f).lerp(ctrl.lerp(bob_at, f), f)).round())
	world.draw_polyline(pts, Color("cfc8b0"), 1.0)
	world.draw_rect(Rect2(bob_at.round() - Vector2(1, 3), Vector2(3, 3)), Color("c8502a"))
	world.draw_rect(Rect2(bob_at.round() - Vector2(1, 4), Vector2(3, 1)), Color("cfc8b0"))
	return bob_at


func _make_caustic_layer() -> void:
	caustic_a = _web(7)
	caustic_b = _web(11)
	caustic_mat = ShaderMaterial.new()
	caustic_mat.shader = load("res://caustic.gdshader")
	caustic_mat.set_shader_parameter("web_a", caustic_a)
	caustic_mat.set_shader_parameter("web_b", caustic_b)
	caustic_layer = Node2D.new()
	caustic_layer.z_index = -1
	caustic_layer.material = caustic_mat
	world.add_child(caustic_layer)
	caustic_layer.draw.connect(_draw_caustic)


func _draw_caustic() -> void:
	# the shader does the water; here we only hand it this frame's offsets and the lighthouse shore
	caustic_mat.set_shader_parameter("t", run_t)
	caustic_mat.set_shader_parameter("off_a", Vector2(fposmod(run_t * 9.0, 128.0), fposmod(run_t * 4.0, 128.0)))
	caustic_mat.set_shader_parameter("off_b", Vector2(fposmod(-run_t * 6.0, 128.0), fposmod(run_t * 7.0, 128.0)))
	var lrel := light - wpos
	caustic_mat.set_shader_parameter("shore_on", 1.0 if lrel.length() < 16.0 else 0.0)
	caustic_mat.set_shader_parameter("shore", iso(lrel).round())
	caustic_layer.draw_rect(Rect2(0, 0, 990, 560), Color.WHITE)


func _web(seed_v: int) -> ImageTexture:
	# A 128 px tile of soft Voronoi edges, as in the reel: 14 random dots, and a pixel is bright where its nearest
	# and second-nearest dot are almost the same distance. Wraps at the tile edge so it repeats without a seam.
	# Built once, so the cost is paid once.
	const N := 128
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var dots := PackedVector2Array()
	for i in 14:
		dots.append(Vector2(rng.randf() * N, rng.randf() * N))
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in N:
		for x in N:
			var d1 := INF
			var d2 := INF
			for d in dots:
				var dx := absf(x - d.x)
				dx = minf(dx, N - dx)
				var dy := absf(y - d.y)
				dy = minf(dy, N - dy)
				var dist := Vector2(dx, dy).length()
				if dist < d1:
					d2 = d1
					d1 = dist
				elif dist < d2:
					d2 = dist
			var e := clampf(1.0 - (d2 - d1) / 2.2, 0.0, 1.0)
			if e > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, e))
	return ImageTexture.create_from_image(img)


func _isle_front(feet: Vector2) -> void:
	var at := _isle_rect().position
	for f in ISLE_FRONT:
		var r: Rect2 = f[0]
		if feet.y < at.y + f[1]:
			world.draw_texture_rect_region(tex.isle_b, Rect2(at + r.position, r.size), r)


func _draw_lamp(c: Vector2i) -> void:
	# the Dead Lamp, darkened; without its art, a plain dark post
	var o := iso(Vector2(c)).round()
	if tex.has("deadlamp"):
		var lt: Texture2D = tex.deadlamp
		world.draw_texture(lt, (o - Vector2(lt.get_width() / 2.0, lt.get_height() - 8)).round(), Color(0.62, 0.62, 0.7))
	else:
		world.draw_rect(Rect2(o + Vector2(-8, -72), Vector2(16, 72)), Color("0a0f14"))


func _draw_world() -> void:
	for i in 220:
		var p := Vector2(fmod(i * 7.31, 30.0), fmod(i * 3.77, 30.0)) + sea_off
		var s := iso(Vector2(fposmod(p.x, 30.0) - 15.0, fposmod(p.y, 30.0) - 15.0)).round()
		world.draw_line(s, s + Vector2(4 + i % 9, 0), Color("123c45") if i % 3 else Color("1b5560"), 1.0)
	if caustic_layer == null:
		_make_caustic_layer()
	# haze lying on the water, drifting
	for i in 6:
		var fx := fposmod(i * 260.0 + run_t * (6.0 + i), 1500.0) - 450.0
		for k in 4:   # stacked, shrinking strips so a bank of haze has no hard edge
			world.draw_rect(Rect2(fx + k * 42.0, 30.0 + i * 87.0 + k * 3.0, 450.0 - k * 84.0, 18.0 + i * 4.0 - k * 6.0),
				Color(0.37, 0.54, 0.47, 0.035))
	# lights lie on the water as broken streaks below whatever throws them
	for c in tiles:
		var ts: String = tiles[c].s
		if LIGHT.has(ts) and _lit(ts):
			var base := iso(Vector2(c)).round()
			for j in 16:
				var w := 18.0 - j * 0.9
				var wob := roundf(sin(run_t * 3.0 + j * 1.3) * 2.0)
				world.draw_rect(Rect2(base.x - w / 2.0 + wob, base.y + 45 + j * 6, w, 1),
					Color(LIGHT[ts][0], 0.95 - j * 0.05))

	if gnaw != null:
		# a shape wider than the tile, and it is looking up
		var g := Vector2(gnaw.c) + Vector2(0.3, 0.3)
		var rise := clampf(1.0 - gnaw.t / 1.4, 0.0, 1.0) if gnaw.biting or gnaw.t < 1.4 else 0.0

	for d in debris:
		var t: Texture2D = tex[d.k]
		var bobble := Vector2(0, roundf(sin(run_t * 2.0 + d.p.x * 3.0)))
		world.draw_texture(t, (iso(d.p) - t.get_size() / 2.0).round() + bobble,
			Color(0.8, 0.5, 1.0) if d.ghost else Color.WHITE)

	if gnaw != null and tex.has("beneath"):
		# the thing beneath: drawn over the planks it is biting, sunk, so only its eyes and arms show at the edges
		var gb := Vector2(gnaw.c) + Vector2(0.3, 0.3)
		var rise2 := clampf(1.0 - gnaw.t / 1.4, 0.0, 1.0) if gnaw.biting or gnaw.t < 1.4 else 0.0
		var bt: Texture2D = tex.beneath
		var sc2 := 0.6 + rise2 * 0.12
		var bs2 := bt.get_size() * sc2
		var at2 := (iso(gb) - Vector2(bs2.x / 2.0, bs2.y * 0.55 - rise2 * 10.0)).round()
		world.draw_texture_rect(bt, Rect2(at2, bs2), false, Color(0.7, 0.85, 0.9, 0.9))
	_draw_nets(true)
	# deck first (it is flat, so nothing on it can be hidden by a later tile), then what stands on it
	if not land.is_empty():
		world.draw_texture(tex.isle_b, _isle_rect().position)
	var keys := tiles.keys() + land.keys()   # the island is walked on too, so its cells join the same depth order
	keys.sort_custom(func(a, b): return a.x + a.y < b.x + b.y)
	for c in keys:
		if land.has(c):
			continue
		var t = tiles[c]
		var mod := Color.WHITE.darkened((max_hp(c) - t.hp) * (0.7 / max_hp(c)))
		if gnaw != null and gnaw.c == c and gnaw.biting and fmod(run_t, 0.4) < 0.2:
			mod = Color(1.5, 0.45, 0.3)
		world.draw_texture(tex["tile_%s_%d" % [t.k, t.v]], iso(Vector2(c)) + Vector2(-48, -24), mod)
	for c in keys:
		# clutter collects on bare tiles: about one in three, always the same one
		var hsh := chash(c)
		if tiles.has(c) and tiles[c].s == "" and hsh % 3 == 0:
			var ct: Texture2D = tex["clutter_%d" % (hsh / 3 % 7)]
			var off := Vector2(float(hsh / 21 % 31) - 15.0, float(hsh / 441 % 13) - 6.0)
			world.draw_texture(ct, (iso(Vector2(c)) + off - ct.get_size() / 2.0).round())

	_draw_nets(false)

	# steam pipes run along the deck between everything on steam
	var sr := _runs("steam")
	for i in range(1, sr.size()):
		var a := Vector2(sr[i - 1])
		var b := Vector2(sr[i])
		for seg in [[a, Vector2(b.x, a.y)], [Vector2(b.x, a.y), b]]:
			if seg[0] != seg[1]:
				world.draw_line(iso(seg[0]) + Vector2(0, 8), iso(seg[1]) + Vector2(0, 8), Color("0a0f14"), 5.0)
				world.draw_line(iso(seg[0]) + Vector2(0, 7), iso(seg[1]) + Vector2(0, 7), Color("66788a") if steam_ok else Color("3a4654"), 3.0)
				world.draw_line(iso(seg[0]) + Vector2(0, 6), iso(seg[1]) + Vector2(0, 6), Color("cfc8b0") if steam_ok else Color("66788a"), 1.0)

	var pc := cell(pos)
	for c in keys:
		if tiles.has(c) and tiles[c].s != "" and tiles[c].s != "net":
			_machine(c)
		if c == isle.lamp and land.has(c):
			_draw_lamp(c)
		if c == pc:
			var pt: Texture2D = tex.player
			# smoothed position: the sprite glides between tiles instead of stepping a pixel at a time
			draw_pos = draw_pos.lerp(iso(pos), clampf(_dt_draw * 20.0, 0.0, 1.0)) if draw_pos != Vector2.ZERO else iso(pos)
			_draw_player(draw_pos, pt, facing, walk_phase, walk_amp)
			if land.has(c):
				_isle_front(draw_pos)
		for id in players:
			# the other player: the second avatar, in the same depth order, smoothed the same way
			var o: Dictionary = players[id]
			if cell(o.pos) == c:
				var okey := "pirate_bald_player"
				var dp: Vector2 = o.get("dp", Vector2.ZERO)
				o.dp = dp.lerp(iso(o.pos), clampf(_dt_draw * 20.0, 0.0, 1.0)) if dp != Vector2.ZERO else iso(o.pos)
				_draw_player(o.dp, tex[okey], o.facing, o.walk_phase, o.walk_amp)
				if land.has(c):
					_isle_front(o.dp)
				other_tex = okey
				other_draws += 1

	# wires sag between everything electrical
	var er := _runs("pow")
	for i in range(1, er.size()):
		var a := iso(Vector2(er[i - 1])) + Vector2(0, -46)
		var b := iso(Vector2(er[i])) + Vector2(0, -46)
		var pts := PackedVector2Array()
		for k in 13:
			var f := k / 12.0
			pts.append((a.lerp(b, f) + Vector2(0, sin(f * PI) * 14.0)).round())
		world.draw_polyline(pts, Color("0a0f14"), 1.0)
		if power_ok and fmod(run_t + i * 0.4, 1.6) < 0.12:
			world.draw_rect(Rect2(pts[6] - Vector2(1, 1), Vector2(3, 3)), Color("a8f0e8"))

	# embers and smoke off anything burning
	for c in tiles:
		var bs: String = tiles[c].s
		if bs == "grill" or ((bs == "boiler" or bs == "smelter") and steam_sup > 0):
			for k in 5:
				var life := fposmod(run_t * 0.7 + k * 0.21, 1.0)
				var ep := iso(Vector2(c)) + Vector2(sin(run_t * 2.0 + k * 2.4) * 7.0 + k - 2.0, -36.0 - life * 52.0)
				world.draw_rect(Rect2(ep.round(), Vector2(1, 1)), Color("f4d67a") if life < 0.5 else Color("e8552a"))

	# salvage on the line: the rod, and a line that flies out in an arc to the debris, then holds it and reels in.
	# each line comes from the rod of the player who threw it.
	for d in debris:
		var cdv: float = float(d.get("cd", 0.0))
		if not d.hook or cdv <= 0.0:
			continue
		var rod2 := _rod_at(d.get("own", 1))
		var sal_hand: Vector2 = rod2[0]
		var sal_tip: Vector2 = rod2[1]
		world.draw_line(sal_hand, sal_tip, Color("6e4a34"), 2.0)   # the rod
		var target := iso(d.p) + Vector2(0, roundf(sin(run_t * 2.0 + d.p.x * 3.0)))
		var fly := clampf(float(d.get("ct", 0.0)) / cdv, 0.0, 1.0)
		var hp := sal_tip.lerp(target, fly) + Vector2(0, -sin(fly * PI) * 34.0)
		var sag2 := lerpf(-20.0, 4.0, fly)
		var ctrl2 := (sal_tip + hp) / 2.0 + Vector2(0, sag2)
		var pts2 := PackedVector2Array()
		for k in 15:
			var f2 := k / 14.0
			pts2.append((sal_tip.lerp(ctrl2, f2).lerp(ctrl2.lerp(hp, f2), f2)).round())
		world.draw_polyline(pts2, Color("cfc8b0"), 1.0)
		world.draw_rect(Rect2(hp.round() - Vector2(1, 1), Vector2(3, 3)), Color("0a0f14"))   # the hook
		world.draw_rect(Rect2(hp.round(), Vector2(1, 1)), Color("cfc8b0"))
	for m in misses:
		var rod3 := _rod_at(m.get("own", 1))
		var sal_hand: Vector2 = rod3[0]
		var sal_tip: Vector2 = rod3[1]
		var land := iso(m.g)
		var hp3: Vector2
		if m.t < m.cd:
			var fl: float = m.t / m.cd
			hp3 = sal_tip.lerp(land, fl) + Vector2(0, -sin(fl * PI) * 34.0)
		else:
			hp3 = land.lerp(sal_tip, clampf((m.t - m.cd) / 0.45, 0.0, 1.0))
		world.draw_line(sal_hand, sal_tip, Color("6e4a34"), 2.0)   # the rod
		var ctrl3 := (sal_tip + hp3) / 2.0 + Vector2(0, 6.0)
		var pts3 := PackedVector2Array()
		for k in 15:
			var f3 := k / 14.0
			pts3.append((sal_tip.lerp(ctrl3, f3).lerp(ctrl3.lerp(hp3, f3), f3)).round())
		world.draw_polyline(pts3, Color("cfc8b0"), 1.0)
		world.draw_rect(Rect2(hp3.round() - Vector2(1, 1), Vector2(3, 3)), Color("0a0f14"))
		world.draw_rect(Rect2(hp3.round(), Vector2(1, 1)), Color("cfc8b0"))
	for id in players:   # the other player's float and line
		var o: Dictionary = players[id]
		if o.fish_state != 0:
			_draw_cast(id, o.fish_state, o.cast_t, o.bob)
	var bob_at := iso(bob)   # where the bobber is drawn; catches rise from here
	if fish_state != 0:
		bob_at = _draw_cast(_me(), fish_state, cast_t, bob)
	if fish_state == 2:
		var o := (iso(pos) + Vector2(-54, -80)).round()
		world.draw_rect(Rect2(o - Vector2(2, 2), Vector2(112, 14)), Color("cfc8b0"))
		world.draw_rect(Rect2(o, Vector2(108, 10)), Color("0a0f14"))
		world.draw_rect(Rect2(o + Vector2(roundf((zone - zone_w / 2.0) * 108.0), 0), Vector2(roundf(zone_w * 108.0), 10)), Color("4fd0d0"))
		world.draw_rect(Rect2(o + Vector2(roundf(pingpong(marker_t * 1.6, 1.0) * 105.0), -3), Vector2(3, 16)), Color("f4d67a"))

	for pp in pops:
		var key: String = "fish_" + str(pp.id)
		if tex.has(key):
			var ft: Texture2D = tex[key]
			var k: float = pp.t / 1.6
			var sz := ft.get_size() * 0.5
			var at := (bob_at - Vector2(sz.x / 2.0, sz.y + 10.0 + k * 40.0)).round()
			world.draw_texture_rect(ft, Rect2(at, sz), false, Color(1, 1, 1, clampf(1.6 - k * 1.6, 0.0, 1.0)))

	if build != "":
		_outline(Vector2(cell(uniso(get_viewport().get_mouse_position() / SCALE))), Color("e89a3c"))

	# a wreck, low in the water, until you come alongside
	if wreck != null:
		var wp := iso(wreck.w - wpos).round()
		var wr: Texture2D = tex.wreck
		var sink := clampf(wreck.t / 40.0, 0.25, 1.0)   # it settles lower as its time runs out
		world.draw_texture_rect(wr, Rect2((wp - Vector2(wr.get_width() / 2.0, wr.get_height() * (0.85 - 0.15 * sink))).round(), wr.get_size()), false,
			Color(1, 1, 1, clampf(wreck.t / 8.0, 0.0, 1.0)))
	# the real lighthouse, once it is close enough to see
	var lrel := light - wpos
	if lrel.length() < 16.0:
		var lbase := iso(lrel).round()
		for ring in 3:
			var rx: float = [44.0, 34.0, 24.0][ring]
			var ry: float = [17.0, 13.0, 9.0][ring]
			var col: Color = [Color("1b5560"), Color("66788a"), Color("3f7a45")][ring]
			var pts := PackedVector2Array()
			for k in 28:
				var ang := k / 28.0 * TAU
				var wob := sin(ang * 3.0 + run_t * 0.7 + ring) * 2.0
				pts.append(lbase + Vector2(cos(ang) * (rx + wob), sin(ang) * (ry + wob * 0.5)))
			world.draw_colored_polygon(pts, col)
		for k in 26:
			var ang2 := k / 26.0 * TAU
			var f := fposmod(run_t * 0.45 + k * 0.071, 1.0)
			var rr := 46.0 + f * 18.0
			var sp := lbase + Vector2(cos(ang2) * rr, sin(ang2) * rr * 0.42)
			world.draw_rect(Rect2(sp.round(), Vector2(4, 1)), Color(0.66, 0.94, 0.91, 0.75 * (1.0 - f)))
		var lt: Texture2D = tex.lighthouse
		world.draw_texture(lt, (lbase - Vector2(lt.get_width() / 2.0, lt.get_height() - 8)).round())
	# fog banks: stacked pale strips the shader dithers into haze; they hide what is in them
	for fg in fogs:
		var fc := iso(fg.w - wpos)
		var fr: float = fg.r * 48.0
		# an ellipse built from thin rows, each three nested strips, so the edge fades instead of stepping
		var rows := 28
		var rh := fr * 0.95 / rows
		for j in rows:
			var yy := (j + 0.5) / rows * 2.0 - 1.0
			var half := sqrt(1.0 - yy * yy) * fr
			var wob := sin(run_t * 0.25 + j * 0.9) * 10.0
			for n in 3:
				var w := half * (1.0 - n * 0.28)
				world.draw_rect(Rect2(fc.x - w + wob, fc.y + yy * fr * 0.475 - rh / 2.0, w * 2.0, rh + 1.0), Color(0.62, 0.70, 0.66, 0.085))
	if in_fog:
		world.draw_rect(Rect2(0, 0, 990, 560), Color(0.62, 0.70, 0.66, 0.22))

	# compass: which way the raft is going; amber once you can steer it. Nothing until one is made.
	if has_compass():
		var cc := Vector2(46, 150)
		var pips := [[light, Color("f4d67a")]]
		if wreck != null:
			pips.append([wreck.w, Color("cfc8b0")])
		for fg in fogs:
			pips.append([fg.w, Color("5d3a6e")])
		pips.append([isle.w, Color("7ae0b0")])   # the Dead Lamp
		for pp2 in pips:
			var dv: Vector2 = (pp2[0] - wpos).normalized()
			var sdir := Vector2(dv.x - dv.y, (dv.x + dv.y) * 0.5).normalized()
			world.draw_rect(Rect2((cc + sdir * 23.0 - Vector2(2, 2)).round(), Vector2(5, 5)), pp2[1])
		var way := Vector2(cos(heading) - sin(heading), (cos(heading) + sin(heading)) * 0.5).normalized()
		var ccol := Color("e89a3c") if can_steer() else Color("66788a")
		world.draw_arc(cc, 18.0, 0.0, TAU, 24, Color("1b5560"), 1.0)
		world.draw_line(cc - way * 8.0, cc + way * 15.0, ccol, 2.0)
		world.draw_line(cc + way * 15.0, cc + way * 9.0 + way.orthogonal() * 5.0, ccol, 2.0)
		world.draw_line(cc + way * 15.0, cc + way * 9.0 - way.orthogonal() * 5.0, ccol, 2.0)

	if _night() > 0.0 and lrel.length() >= 16.0:
		var lh: Texture2D = tex.lighthouse
		world.draw_texture(lh, Vector2(657 - lh.get_width() / 2, 6), Color(1, 1, 1, _night()))


# ---------- checks ----------

func _check_playtest() -> void:
	new_run()
	tiles.clear()
	for x in 3:
		for y in 3:
			_new_tile(Vector2i(x, y), "plank")
	for k in res:
		res[k] = 40
	buoy = 99
	build = "net"
	_place(Vector2i(1, 1))
	assert(tiles[Vector2i(1, 1)].s == "" and build == "net", "a net was placed inland")
	_place(Vector2i(2, 1))
	assert(tiles[Vector2i(2, 1)].s == "net" and build == "", "placing did not close")
	assert(_net_side(Vector2i(2, 1)) == Vector2i.RIGHT)
	build = "tile"
	_place(Vector2i(3, 1))
	assert(not tiles.has(Vector2i(3, 1)), "a tile closed a net in")
	_place(Vector2i(-1, 1))
	assert(tiles.has(Vector2i(-1, 1)) and build == "tile", "tiles should keep placing")
	build = ""
	rod = 1
	pos = Vector2(1, 1)
	debris.clear()
	misses.clear()
	for p in [Vector2(5, 1), Vector2(1, 5)]:
		debris.append({"p": p, "k": "wood", "hook": false, "ghost": false})
	for d in debris.duplicate():
		hook_cd = 0.0
		_hook(d.p)
	assert(debris.filter(func(d): return d.hook).size() + misses.size() == 1, "two salvage lines out at once")
	for i in 30:
		fish_state = 1
		fish_t = 0.0
		_fish(0.01)
		assert(fish_state == 2 and fish_t >= 1.0 and fish_t <= 3.0, "strike window out of 1 to 3 seconds")
	new_run()


func _selfcheck() -> void:
	_check_playtest()
	# the workshop pauses the game: a long frame with it open moves no clock, meter or timer
	_workshop()
	var t_run := run_t
	var t_clock := clock
	var t_hunger := hunger
	var t_gnaw := gnaw_t
	_process(5.0)
	assert(run_t == t_run and clock == t_clock and hunger == t_hunger and gnaw_t == t_gnaw, "the game ran while the workshop was open")
	_close_modal()
	assert(tex.has("gen:boiler.png"), "generated art did not load")
	assert(tex.has("pirate_bald_player"), "second avatar did not load")
	assert(tex.get("deadlamp") is Texture2D, "the Dead Lamp art did not load")
	assert(tex.get("isle_b") is Texture2D, "the island painting did not load")
	assert(uniso(iso(Vector2(3, -2))).is_equal_approx(Vector2(3, -2)))
	for id in D.BUILD:
		assert(D.BUILD[id].cat in D.CATS)
		assert(id in ["tile", "hull", "repair", "remove"] or tex.has(id), "no sprite for " + id)
		for k in D.BUILD[id].cost:
			assert(k in D.RES, "unknown resource " + k)
	for r in [1, 2, 3]:
		rod = r
		for i in 300:
			var id := _roll()
			assert(id == "" or D.FISH[id].tier <= r)
	rod = 1
	# crafting and building
	res.wood = 2
	res.weed = 2
	_make("plank")
	_make("rope")
	build = "tile"
	_place(Vector2i(-1, 0))
	assert(tiles.has(Vector2i(-1, 0)) and res.plank == 0)
	# the catch, and its debt
	_land("twoface")
	assert(hold.size() == 1 and debt == 3.5)
	# the ledger: one line per thing taken, and the lines add up to the total
	assert(taken.size() == 2 and taken[0].l == "Raft tile laid" and taken[1].l == D.FISH.twoface.n and taken[1].a == 3.0)
	_land("twoface")
	assert(taken.size() == 2 and taken[1].n == 2 and is_equal_approx(taken[0].a + taken[1].a, debt))
	_take("twoface")
	for i in 50:
		add_debt(0.01, "line %d" % i)
	assert(taken.size() == 40, "the debt log is capped at 40 lines")
	debt = 3.5
	taken = [{"l": "Raft tile laid", "a": 0.5, "n": 1}, {"l": D.FISH.twoface.n, "a": 3.0, "n": 1}]
	# tiers: steam opens with a bench, electric with a smelter, wrong with a paid tithe
	assert(tier_of("boiler") == "Steam" and tier_of("paddle") == "Electric" and tier_of("choir") == "Wrong" and tier_of("vat") == "Junk")
	assert(tier_lock("Steam") != "" and tier_lock("Electric") != "" and tier_lock("Wrong") != "" and tier_lock("Junk") == "")
	tiles[Vector2i(0, 0)].s = "bench"
	assert(tier_lock("Steam") == "" and _ws_info("boiler").state == "short" and _ws_info("paddle").state == "locked")
	# what is missing and who makes it comes from the recipe table
	res.plate = 3
	assert(_short(D.BUILD.boiler.cost).begins_with("Short 1 plate. The sorting bench makes one from 2 scrap."), _short(D.BUILD.boiler.cost))
	res.plate = 0
	# a click on a station opens its recipes; the Workshop opens, shows both views, and closes
	build = ""
	_click(Vector2(0, 0))
	_rebuild()
	assert(station == Vector2i(0, 0) and station_box.visible and station_vb.find_child("make_plate", true, false) != null)
	_click(Vector2(1, 1))
	assert(station == null)
	for cat in ["Parts", "Tackle", "Books"] + D.CATS:
		_ws_go(cat, "", false)
		assert(modal != null and modal.find_child("ws_act", true, false) != null or D.RECIPES.get(ws_sel, {}).get("at", "") != "", "no action for " + ws_sel)
	# a book is written from the Workshop, and until then what it teaches reads as locked
	assert(_ws_info("pipe").state == "locked")
	res.ink = 1
	res.bone = 2
	res.plank = 1
	var hp := health
	_ws_go("Books", "smelting", false)
	modal.find_child("ws_act", true, false).pressed.emit()
	assert(learned == ["smelting"] and health < hp and _ws_info("smelting").state == "have" and _ws_info("pipe").state != "locked")
	learned = []
	health = hp
	# no compass, no bearings; it is made once, at the sorting bench
	assert(not has_compass() and not _nav_line().contains("lengths") and _ws_info("compass").state != "ready")
	var bench_c: Vector2i = tiles.keys()[0]
	var bench_was: String = tiles[bench_c].s
	tiles[bench_c].s = "bench"
	res.plate = 1
	res.glass = 1
	_ws_go("Tackle", "compass", false)
	modal.find_child("ws_act", true, false).pressed.emit()
	assert(has_compass() and res.plate == 0 and res.glass == 0 and _ws_info("compass").state == "have" and _nav_line().contains("lengths"))
	tiles[bench_c].s = bench_was
	learned = []
	_ws_go("Steam", "boiler", true)
	assert(modal.find_child("node_boiler", true, false) != null and modal.find_child("ws_act", true, false) == null)
	ws_tree = false
	_close_modal()
	tiles[Vector2i(0, 0)].s = ""
	_eat("twoface")
	assert(hold.is_empty() and sanity < 100.0)
	# steam: a boiler with fuel runs a still; without fuel it goes cold
	for id in ["boiler", "still"]:
		for k in D.BUILD[id].cost:
			res[k] += int(D.BUILD[id].cost[k])
	_networks(0.1)
	build = "boiler"
	_place(Vector2i(0, 0))
	_networks(0.1)
	build = "still"
	_place(Vector2i(1, 0))
	assert(tiles[Vector2i(1, 0)].s == "still", "still was not placed: load %d of %d" % [weight, buoy])
	res.wood = 1
	_networks(0.1)
	assert(steam_ok and running("still"))
	fuel_t = 0.0
	res.wood = 0
	_networks(0.1)
	assert(not steam_ok and not running("still"))
	# electricity: a paddle wheel charges a battery, which then carries a radio
	tiles[Vector2i(0, 1)].s = "paddle"
	tiles[Vector2i(1, 1)].s = "battery"
	for i in 50:
		_networks(0.1)
	assert(charge > 9.0 and not power_ok)   # nothing asks for power yet
	tiles[Vector2i(-1, 0)].s = "shockhull"
	tiles[Vector2i(0, 1)].s = ""
	_networks(0.1)
	assert(power_ok and pow_sup == 0.0)     # running off the battery alone
	charge = 0.0
	_networks(0.1)
	assert(not power_ok)
	assert(debt_rate > 0.0)
	build = ""
	# no rod: clicking does nothing, F takes what is within reach
	rod = 0
	debris.clear()
	debris.append({"p": pos + Vector2(-1.2, 0.0), "k": "wood", "hook": false, "ghost": false})
	_click(debris[0].p)
	assert(not debris[0].hook)
	_grab()
	assert(debris[0].hook)
	debris.clear()
	rod = 1
	# the tithe: paying in catch takes exactly the price, clears the debt, and raises the next price
	tithes = 0
	hold.clear()
	for i in 4:
		hold.append({"id": "twoface", "age": 0.0})
	hold.append({"id": "herring", "age": 0.0})
	debt = 100.0
	_pay_catch()
	assert(hold.size() == 2 and debt == 0.0 and tithes == 1 and tithe_price() == 5 and alive)
	assert(taken.is_empty() and tier_lock("Wrong") == "")
	hold.clear()
	tithes = 0
	# keys: defaults in test mode, and messages name them
	assert(K("act") == KEY_F and "{act}".format(keymap()) == "F")
	# the sea: a wreck breaks into salvage alongside, fog eats sanity
	debris.clear()
	wreck = {"w": wpos + Vector2(2, 0), "t": 50.0}
	_sea(0.1)
	assert(wreck == null and debris.size() >= 10)
	debris.clear()
	fogs = [{"w": wpos, "r": 6.0}]
	_sea(0.1)
	assert(in_fog)
	fogs.clear()
	_sea(0.1)
	assert(not in_fog)
	# steering needs both sail and rudder
	var h0 := heading
	wander = 0.0
	wander_t = 99.0
	_steer(1.0, 1.0)
	assert(is_equal_approx(heading, h0), "steered without a sail and rudder")
	tiles[Vector2i(0, 0)].s = "sail"
	tiles[Vector2i(0, 1)].s = "rudder"
	_steer(1.0, 1.0)
	assert(heading > h0 + 0.5 and drift.length() > 1.2)
	# the helm: the repel key by the rudder takes it; there A and D steer and nothing else works
	var press := func(k: Key, down: bool):
		var ke := InputEventKey.new()
		ke.physical_keycode = k
		ke.pressed = down
		Input.parse_input_event(ke)
		Input.flush_buffered_events()   # held() reads the real key state
	gnaw = null
	pos = Vector2(0, 4)
	_repel()
	assert(not helm, "took the helm from across the raft")
	pos = Vector2(0, 0)   # beside the rudder at (0, 1)
	fish_state = 1
	build = "tile"
	press.call(K("repel"), true)
	press.call(K("repel"), false)
	assert(helm and fish_state == 0 and build == "", "the repel key by the rudder did not take the helm")
	h0 = heading
	press.call(K("up"), true)
	press.call(K("right"), true)
	_tick(0.5)
	press.call(K("up"), false)
	press.call(K("right"), false)
	assert(pos == Vector2(0, 0) and heading > h0 + 0.3, "at the helm W walked or D did not steer")
	res.wood = 2
	_rebuild()
	tray.find_child("make_plank", true, false).emit_signal("pressed")
	press.call(K("workshop"), true)
	press.call(K("workshop"), false)
	assert(res.wood == 2 and modal == null, "acted from the helm")
	gnaw = {"c": Vector2i(0, 0), "t": 0.0, "hits": 0, "biting": false}
	_repel()
	assert(helm and gnaw.hits == 1, "the repel key at the helm did not drive off the gnawing first")
	gnaw = null
	_repel()
	assert(not helm, "the repel key did not leave the helm")
	_repel()
	assert(helm)
	tiles[Vector2i(0, 1)].s = ""
	_tick(0.01)
	assert(not helm, "kept the helm with no rudder")
	res.wood = 0
	taken.clear()   # the ticks above charged for the machines
	tiles[Vector2i(0, 0)].s = ""
	# the Dead Lamp: one island 60 to 90 lengths out; within 4 the raft moors, stops, and has rock beside its edge
	assert(not isle.m and land.is_empty() and isle.w.length() >= 60.0 and isle.w.length() <= 90.0, "no Dead Lamp out there")
	var tiles0 := tiles.duplicate(true)   # put back afterwards: the checks below lose and pay away tiles
	tiles[Vector2i(0, 0)].s = "sail"
	tiles[Vector2i(0, 1)].s = "rudder"
	gnaw = null
	isle.w = wpos + Vector2(4.5, 1.0)
	_sea(0.1)
	assert(not isle.m, "moored from more than 4 lengths")
	isle.w = wpos + Vector2(3.0, 1.0)
	helm = true
	_sea(0.1)
	assert(isle.m and land.size() == ISLE_CELLS.size() and land.has(isle.lamp) and not helm, "did not moor within 4 lengths")
	assert(land.keys().all(func(c): return not tiles.has(c)) and _isle_touches(), "the island overlaps or misses the raft")
	var beside: Vector2i = isle.lamp - ISLE_END + Vector2i(-1, -2)   # painted, but not walkable
	assert(not _walkable(beside) and _on_isle(beside) and not _on_isle(Vector2i(0, 0)), "the boats and pools are open water")
	var reach := {isle.lamp - ISLE_END: true}
	for i in ISLE_CELLS.size():
		for c in reach.keys():
			for n in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if land.has(c + n):
					reach[c + n] = true
	assert(reach.size() == land.size(), "part of the island cannot be walked to")
	var w0 := wpos
	_steer(1.0, 1.0)
	assert(drift == Vector2.ZERO and wpos == w0, "drifted while moored")
	var dirs4 := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var shore: Vector2i = land.keys().filter(func(c): return c != isle.lamp and dirs4.any(func(n): return tiles.has(c + n)))[0]
	var edge: Vector2i = shore - dirs4.filter(func(n): return tiles.has(shore - n))[0]
	assert(_walkable(shore) and not tiles.has(shore) and not _walkable(isle.lamp), "the rock is not walkable, or the lamp is")
	# walk from the raft's edge onto the rock and back (the keys for each grid step: down+right is +x, and so on)
	var step_keys := {Vector2i(1, 0): 10, Vector2i(-1, 0): 5, Vector2i(0, 1): 6, Vector2i(0, -1): 9}
	pos = Vector2(edge)
	for i in 3:
		_walk(step_keys[shore - edge], 0.1)
	assert(cell(pos) == shore, "could not walk ashore")
	for i in 3:
		_walk(step_keys[edge - shore], 0.1)
	assert(cell(pos) == edge, "could not walk back aboard")
	# nothing is built on the rock, and ashore nobody fishes, builds or works a station
	res.plank = 5
	res.rope = 5
	build = "tile"
	_place(shore)
	assert(not tiles.has(shore), "a raft tile was laid on the island")
	pos = Vector2(shore)
	var open_c := Vector2i(-2, 0)   # open water beside the raft's (-1, 0), well away from the rock
	_place(open_c)
	assert(not tiles.has(open_c), "built from ashore")
	build = ""
	rod = 1
	fish_state = 0
	_cast(pos + Vector2(0.0, -3.0))
	assert(fish_state == 0, "cast from ashore")
	var keep_s: String = tiles[Vector2i(1, 1)].s
	tiles[Vector2i(1, 1)].s = "bench"
	station = null
	_click(Vector2(1, 1))
	assert(station == null, "a station opened from ashore")
	tiles[Vector2i(1, 1)].s = keep_s
	# the island's lines: nothing from the raft, then one at a time up the dock, each once
	pos = Vector2(0, 0)
	_read_isle(10.0)
	assert(isle.read == 0, "an island line was read from the raft")
	for d in 9:
		pos = Vector2(isle.lamp - ISLE_END + Vector2i(0, -d))
		_read_isle(10.0)
		var got: int = isle.read
		_read_isle(1.0)
		assert(isle.read == got, "two island lines inside the gap")
	_read_isle(10.0)
	assert(isle.read == D.ISLE_LINES.size() and "counts to %d," % tiles.size() in lines[-1], "walking the dock did not find every line")
	var said := lines.size()
	_read_isle(10.0)
	assert(lines.size() == said, "an island line was said twice")
	pos = Vector2(shore)
	# casting off: taking the helm, and only with everyone aboard; a friend ashore holds the raft until they drop
	players[7] = _fresh_player()
	players[7].pos = Vector2(shore)
	pos = Vector2(0, 0)   # beside the rudder at (0, 1)
	_repel()
	assert(isle.m and not helm and "ashore" in lines[-1], "cast off with a friend ashore")
	net_role = "host"
	_friend_gone(7)
	net_role = ""
	_repel()
	assert(not isle.m and helm and land.is_empty() and isle.lock, "taking the helm did not cast off")
	helm = false
	# no mooring again until the raft has been more than 6 lengths away
	_sea(0.1)
	assert(not isle.m, "moored again at once")
	isle.w = wpos + Vector2(5.5, 1.0)
	_sea(0.1)
	assert(isle.lock and not isle.m)
	isle.w = wpos + Vector2(6.5, 0.0)
	_sea(0.1)
	assert(not isle.lock and not isle.m, "the re-moor lock did not lift beyond 6 lengths")
	isle.w = wpos + Vector2(3.0, 1.0)
	_sea(0.1)
	assert(isle.m, "did not moor again after standing off")
	# a friend at the rudder casts off as the host does: refused while the host is ashore
	players[7] = _fresh_player()
	players[7].pos = Vector2(0, 0)
	pos = Vector2(shore)
	_as(7, _repel)
	assert(isle.m and not players[7].helm, "a friend cast off with the host ashore")
	pos = Vector2(-1, 0)
	_as(7, _repel)
	assert(not isle.m and players[7].helm and not helm and pos == Vector2(-1, 0), "a friend taking the helm did not cast off")
	players.erase(7)
	isle.lock = false
	_sea(0.1)
	assert(isle.m)
	# no sail and rudder: push off from the raft's edge by the dock, not from further along the raft
	tiles[Vector2i(0, 0)].s = ""
	pos = Vector2(tiles.keys().filter(func(c): return land.keys().all(func(l): return Vector2(l).distance_to(Vector2(c)) >= 1.5))[0])
	_repel()
	assert(isle.m, "pushed off from away from the rock")
	pos = Vector2(edge)
	_repel()
	assert(not isle.m and not helm and land.is_empty(), "could not push off from the edge by the rock")
	# the raft under the island goes (gnawed, then paid away) with a player ashore: nobody is left on nothing
	isle.lock = false
	_sea(0.1)
	assert(isle.m)
	pos = Vector2(shore)
	var m_out: int = tiles.keys().map(func(c): return c.x).max()
	for c in tiles.keys():
		if c.x == m_out:
			_lose_tile(c)
	assert(_isle_touches() and _walkable(cell(pos)), "stranded ashore after the tiles by the rock went")
	pos = Vector2(land.keys().filter(func(c): return c != isle.lamp)[0])
	_pay_timber()
	assert(_isle_touches() and _walkable(cell(pos)), "stranded ashore after paying in timber")
	# the run save keeps the island, moored, with the player ashore; a save from before islands loads with one
	var dsave = JSON.parse_string(JSON.stringify(_run_to_dict()))
	var n_land := land.size()
	var ashore_at := cell(pos)
	land.clear()
	isle.m = false
	_run_from_dict(dsave)
	assert(isle.m and land.size() == n_land and cell(pos) == ashore_at and _walkable(ashore_at) and land.keys()[0] is Vector2i
		and isle.lamp is Vector2i and land.has(isle.lamp), "the save lost the island")
	dsave.erase("isle")
	dsave.erase("land")
	_run_from_dict(dsave)
	assert(not isle.m and land.is_empty() and isle.w.distance_to(wpos) >= 60.0 and isle.w.distance_to(wpos) <= 90.0
		and _walkable(cell(pos)), "an old save has no island, or stands the player on water")
	# moored, the view frames the island: a starting raft fits whole (every rock cell and the lamp's top inside the
	# open sea), a large one follows the player ashore; either way a click maps back to the cell under it
	var shifted := false
	for n in [2, 3, 9]:   # the starting raft, with the pile unlock, and a large one
		tiles.clear()
		for x in n:
			for y in n:
				_new_tile(Vector2i(x, y), "junk")
		for d in [Vector2(3, 0.5), Vector2(-3, 0.5), Vector2(0.5, 3), Vector2(0.5, -3)]:
			isle.m = false
			isle.lock = false
			view = Vector2.ZERO
			isle.w = wpos + d
			_sea(0.1)
			pos = Vector2(land.keys().filter(func(c): return c != isle.lamp and not dirs4.any(func(q): return tiles.has(c + q)))[-1])
			view = _view_target()
			shifted = shifted or view != Vector2.ZERO
			# the painting and a raft do not fit together, so the view follows the player
			assert(VIEW_SEA.has_point(iso(pos)), "the view lost the player ashore, raft %d toward %s" % [n, d])
			assert(uniso(iso(Vector2(2.3, -1.7))).is_equal_approx(Vector2(2.3, -1.7)), "clicks map wrong while the view is shifted")
	assert(shifted, "the view never moved for the island")
	isle.m = false
	land.clear()
	assert(_view_target() == Vector2.ZERO, "the view stays shifted after casting off")
	view = Vector2.ZERO
	view_f = Vector2.ZERO
	tiles = tiles0
	pos = Vector2(0, 0)
	debt = 0.0
	tithes = 0
	taken.clear()
	# a saved run comes back the same after a trip through JSON
	hold.append({"id": "eel", "age": 12.0})
	add_debt(2.0, "Kelp Eel")
	var snap := JSON.stringify(_run_to_dict())
	var n_tiles := tiles.size()
	var plank_was: int = res.plank
	tiles.clear()
	res.plank = 99
	taken.clear()
	_run_from_dict(JSON.parse_string(snap))
	assert(tiles.size() == n_tiles and res.plank == plank_was and hold[-1].id == "eel" and typeof(tiles.values()[0].hp) == TYPE_INT)
	assert(taken.size() == 1 and taken[0].l == "Kelp Eel" and taken[0].a == 2.0 and typeof(taken[0].n) == TYPE_INT)
	# and through a real file on disk (a scratch file, never the player's save)
	var scratch := "user://run_selfcheck.json"
	assert(_save_run_file(scratch))
	assert(not _run_file_allowed())   # the checks never touch the player's own save
	tiles.clear()
	assert(_load_run_file(scratch) and tiles.size() == n_tiles and res.plank == plank_was)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	hold.clear()
	# the four sounds a good player rarely hears: a miss, a refused build, a bite into the raft, a lost tile
	fish_state = 2
	marker_t = 0.0      # marker at 0, zone at the far end: a sure miss
	zone = 0.9
	zone_w = 0.1
	_strike()
	build = "boiler"
	for k in res:
		res[k] = 0
	_place(Vector2i(1, 1))
	build = ""
	var victim: Vector2i = tiles.keys()[0]
	tiles[victim].hp = 1
	gnaw = {"c": victim, "t": 0.0, "hits": 0, "biting": false}
	_tick(0.01)
	for snd in ["miss", "ui_deny", "gnaw", "tile_lost"]:
		assert(sfx_counts.has(snd), "sound never fired: " + snd)
	for i in 8000:
		if not alive:
			break
		_tick(0.1)
	assert(not alive)   # nobody fed them, so the run must end
	# reaching the lighthouse is the other ending
	_close_modal()
	alive = true
	light = wpos + Vector2(1, 0)
	tithes = 0
	_sea(0.1)
	assert(alive and at_door, "the lighthouse door opened with no tithe paid")
	tithes = 1
	_sea(0.1)
	assert(not alive)
	print("SELFCHECK OK, died on day ", day)
	get_tree().quit()


func _shot(path: String) -> void:
	# asserts are stripped from release builds, so report this one in plain text
	var n := 0
	for k in tex:
		if str(k).begins_with("gen:"):
			n += 1
	print("generated sprites loaded: ", n)
	# Renders a busy frame to a PNG so the drawing code can be eyeballed.
	for x in range(-1, 4):
		for y in range(-1, 3):
			if not tiles.has(Vector2i(x, y)):
				_new_tile(Vector2i(x, y), "plank")
	var put := {Vector2i(-1, -1): "boiler", Vector2i(1, -1): "smelter", Vector2i(3, -1): "still",
		Vector2i(3, 0): "solar", Vector2i(3, 2): "battery", Vector2i(1, 2): "paddle", Vector2i(-1, 2): "net",
		Vector2i(2, 1): "lantern", Vector2i(-1, 0): "bench", Vector2i(0, 2): "radio", Vector2i(2, -1): "sail"}
	for c in put:
		tiles[c].s = put[c]
	tiles[Vector2i(2, 0)].k = "hull"
	tiles[Vector2i(2, 0)].v = 0
	tiles[Vector2i(1, 1)].k = "hull"
	tiles[Vector2i(1, 1)].v = 1
	res.wood = 9
	res.oil = 2
	res.plate = 3
	pos = Vector2(1, 0)
	for i in 6:
		debris.append({"p": Vector2(-5 + i * 1.6, -5 + i * 0.3), "k": ["wood", "weed", "scrap", "bottle", "crate"][i % 5], "hook": false, "ghost": false})
	hold.append({"id": "herring", "age": 0.0})
	add_debt(2.0, "Grey Herring", 2)
	add_debt(3.0, "Herring With Two Faces")
	add_debt(1.0, "Raft tile laid", 2)
	bob = Vector2(-2.6, 0.4)
	fish_state = 1
	pops.append({"id": "lampjaw", "t": 0.45})
	facing = -1.0
	clock = DAY_LEN + 2.0
	dirty = true
	var args := OS.get_cmdline_user_args()
	var screen: String = args[args.find("--shot") + 2] if args.find("--shot") + 2 < args.size() else ""
	for i in 30:
		await get_tree().process_frame
	match screen:
		"bestiary":
			meta.bestiary = D.FISH.keys().slice(0, 9)
			_show_bestiary()
		"tithe":
			_collector()
		"menu":
			_menu()
		"title":
			_title()
		"lobby_host":
			# a placeholder code (127.0.0.1, port 7777), and no port is opened
			_title()
			_lobby_code({"ok": true, "code": net.code_for("127.0.0.1", net.PORT)})
		"lobby_notailscale":
			_title()
			_lobby_code({"ok": false, "message": net.NO_TAILSCALE})
		"lobby_join":
			_title()
			lobby_code = "7F00"
			_lobby_join()
		"lobby_join_bad":
			_title()
			lobby_code = "7F0000011E"
			_lobby_join()
			_lobby_connect()
		"bare":
			# a clean engine frame for mockups: no panel, log or guide
			meta.guided = true
			for c in get_children():
				if c is Control and not c is SubViewportContainer:
					c.visible = false
		"gnaw":
			gnaw = {"c": tiles.keys()[0], "t": 0.6, "hits": 0, "biting": false}
			clock = 20.0
		"controls":
			_controls()
		"sea":
			clock = 30.0
			rod = 1
			wreck = {"w": wpos + Vector2(-2.0, 5.5), "t": 99.0}
			fogs = [{"w": wpos + Vector2(-1.0, -7.5), "r": 5.0}]
			light = wpos + Vector2(-6.0, -1.0)
		"settings":
			_settings()
		"isle", "isle_big":
			# moored at the Dead Lamp, by day, with the player ashore: a starting 2 x 2 raft at the centre (the view
			# shifts to frame raft, rock and lamp), or a 7 x 6 raft too big to frame (the view follows the player)
			clock = 20.0
			tiles.clear()
			var big := screen == "isle_big"
			for x in (7 if big else 2):
				for y in (6 if big else 2):
					_new_tile(Vector2i(x, y), "plank")
			tiles[Vector2i(0, 0)].s = "sail"
			tiles[Vector2i(0, 1)].s = "rudder"
			debris.clear()
			fish_state = 0
			pops.clear()
			learned = ["compass"]   # so the shot shows the pips
			isle.w = wpos + Vector2(3.0, 0.6)
			_sea(0.1)
			pos = Vector2(isle.lamp - ISLE_END + Vector2i(0, -4))   # ashore, halfway along the dock
			view_f = _view_target()   # settled, as it is a second after mooring
			view = view_f
			draw_pos = Vector2.ZERO
			dirty = true
		"walk":
			# eight poses of the walk cycle, saved as <path>_0 .. _7
			shot_walk = true
			walk_amp = 1.0
			pos = Vector2(0, 0)   # a clear tile, so nothing stands in front
			draw_pos = Vector2.ZERO
			clock = 20.0
			for i in 8:
				walk_phase = i * 0.25
				for j in 4:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % i))
		"workshop":
			_ws_go("Steam", "boiler", false)
		"tree":
			_ws_go("Steam", "boiler", true)
		"tackle", "books", "hull", "refining", "power", "wrong", "parts":
			_ws_go(screen.capitalize(), "", false)   # any one-word Workshop category
		"station":
			clock = 20.0
			station = Vector2i(-1, 0)   # the bench
			dirty = true
		"place":
			clock = 20.0
			build = "boiler"
			dirty = true
		"cast":
			cast_t = 0.12
			clock = 20.0
		"chat":
			# the chat box scrolled back: three lines saved as <path>_0 (newest), _1 (one back), _2 (two back)
			clock = 20.0
			for i in 12:
				await get_tree().process_frame
			var last: int = log_rtl.get_line_count() - 1
			for i in 3:
				log_rtl.scroll_to_line(maxi(0, last - i))
				for j in 4:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % i))
		"miss":
			# a missed cast: the hook lands on the debris, finds nothing, and swings back empty. Six frames, <path>_0 .. _5
			clock = 20.0
			rod = 1
			debris.clear()
			debris.append({"p": pos + Vector2(2.6, -2.2), "k": "wood", "hook": false, "ghost": false})
			misses.append({"g": debris[0].p, "t": 0.0, "cd": 0.35})
			for i in 6:
				for j in 9:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % i))
		"salvage":
			# the hook flying out to salvage and reeling it in, six frames saved as <path>_0 .. _5
			clock = 20.0
			rod = 1
			debris.clear()
			debris.append({"p": pos + Vector2(2.6, -2.2), "k": "wood", "hook": false, "ghost": false})
			_click(debris[0].p)
			for i in 6:
				for j in 9:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % i))
		"end":
			_end_screen("Water everywhere, and none of it would keep you. You ran out of flasks.

Days: 4   New bestiary entries: 6   Marks earned: 26")
	for i in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()

