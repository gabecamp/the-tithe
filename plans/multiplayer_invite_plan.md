# Plan: two-player shared raft with an invite code

## Goal and done

**User story.** As a player, I want to host a run and send a short invite code to one friend, so that we both build one shared raft and share one stock and one hold.

**Decided with the user:**
- Shared raft co-op (one world, one run).
- Direct IP. The invite code encodes the host's public IP and bound port. UPnP opens the port. A relay is out unless checkpoint 2 shows direct connection is impossible, and then only with the user's approval.
- Exactly two players per run.
- Shared stock and one shared hold. Only position and the avatar are per-player.
- Second player's avatar: `art/out/sprites/pirate_bald_player.png` (bald, no hat, eye patch, wooden peg leg).

**Also in scope:**
- Tray polish: the "By hand" label must not sit on the tentacle art, and corner crops must not show a visible straight cut through a tentacle tip.
- Temp file: `TheTithe.tmp5166783.tmp` is no longer in `TheTithe-build` or anywhere under `Downloads` (checked during review). Nothing to delete. Confirm once more at T0.

**Acceptance criteria**

- **AC1 Host and join.** The host presses Host and sees an invite code. A friend enters the code and joins the same run. Both see the same raft.
- **AC2 Direct connection.** The code encodes the host's public IP and the port actually bound, as 12 hex characters. UPnP opens the port. If UPnP fails, the host sees a message with manual port-forward steps. The code is not shown unless its IP is known (see Open decisions, D2).
- **AC3 One world.** Both players see the same tiles, debris, monster timer, debt, resources and stock. The host runs the simulation. The client sends inputs and renders snapshots.
- **AC4 Shared hold.** Items taken from the sea go into one hold. Either player can use it.
- **AC5 Second avatar.** Each client draws the other player with `pirate_bald_player.png`, at that player's position, facing and walk state. The local player keeps `player.png`.
- **AC6 Single player unchanged.** `--selfcheck` and `--playtest 300` produce the same output as the untouched code, recorded at T0 as the baseline. Saves load and save as before.
- **AC7 Tray polish.** A 1920×1080 screenshot, cropped to the tray, shows the "By hand" label clear of the tentacles, and no tentacle tip cut by a visible straight edge.
- **AC8 Nothing destroyed.** No file outside this project's own build outputs is deleted. A client never deletes or overwrites the host's run save.

## Read first

Line numbers are from the current `main.gd` (3,593 lines). Re-check them at T0, because checkpoint edits move them.

**Code**
- `main.gd` 1–125: shared state. `pos` (61) is the local player's position. `tiles` (60), `res` (62), `hold` (63), `baits` (64), `hunger`/`thirst`/`sanity`/`health`/`debt` (67–71), `rod` (74), `clock`/`run_t`/`day` (75–77), `debris` (80), `misses` (79), `hook_cd` (82), `build` (92), `gnaw` and `gnaw_t` (90–91), `alive` (95), `modal` (55), `station` (47). Per-player candidates: `facing` (~153), `walk_t`, `walk_phase`, `walk_amp` (148–151), `draw_pos` (152), `fish_state`, `build`.
- `main.gd` 6–11: `SCALE`, `SAVE`, `DAY_LEN`, `NIGHT_LEN`, `RUN_SAVE` (`user://run.json`).
- `main.gd` 29: `EXTRA_SPRITES`. Loaded in `_ready` 161–162. New sprites go here.
- `main.gd` 161–205: `_ready`. Its dispatch (around 348–356) picks `--selfcheck`, `--playtest` or `--shot`. New flags go here.
- `main.gd` 376–433: `new_run`.
- `main.gd` 580–631: `_process`. Line 583 `if alive and modal == null: _tick(dt)` is the pause gate.
- `main.gd` 632–823: `_tick`. Movement at 680–702 writes `pos`, `facing`, `walk_t`, `walk_phase`, `walk_amp`, and `fish_state` (691–692).
- `main.gd` 1065–1086: `_collect`. Writes `hold`, `res` and `taken`.
- `main.gd` 1143–1192: `_unhandled_input`.
- `main.gd` 1206–1242: `_click`. Sets `d.hook`, appends to `misses`, sets `hook_cd`.
- `main.gd` 1321–1385: `_cast`, `_strike`, `_repel`, `_take`.
- `main.gd` 1562–1572: `_end`. Line 1568 deletes `RUN_SAVE` on death unless `_testing()`.
- `main.gd` 1639–1641: `_testing()`. Recognises only `--selfcheck`, `--playtest`, `--shot`.
- `main.gd` 1644–1705: `_run_to_dict` and `_run_from_dict`.
- `main.gd` 1707–1730: `_save_run_file` (writes, skipped when `_testing()`) and `_load_run_file`.
- `main.gd` 1731–1760: `_menu` and `_title`. Line 1751 checks `RUN_SAVE` for Continue.
- `main.gd` 1766–1773: `_title_new` deletes `RUN_SAVE` at 1768–1769.
- `main.gd` 641: autosave at dawn, `_save_run_file()`.
- `main.gd` 1880–1890: `_save`. Settings file, not the run.
- `main.gd` 2438–2498: `_modal` and `_close_modal`. Builds buttons only. No text input.
- `main.gd` 2856–2915: `_draw_tray_frame` and `_tray_rail`.
- `main.gd` 2916–2941: `_draw_player`. Reads the global `walk_phase`, `walk_amp`, `facing`.
- `main.gd` 3000–3250: `_draw_world`. Local avatar drawn at 3072–3080 inside a loop that tests `c == pc`. One shared `draw_pos` (3079) smooths it.
- `main.gd` 3251–3452: `_selfcheck`. Save round-trip at 3414–3419. Final print at 3449: `print("SELFCHECK OK, died on day ", day)`.
- `main.gd` 3453–3495: `_shot`. The arg after `--shot` is the output path. The next arg is the screen name.
- `playtest.gd`: the bot drives `g`. Read lines 1–30 at least. It breaks if `pos` or `hold` change shape.
- `data.gd`: `BUILD`, `RECIPES`, `FISH`, `BOOKS`. Read-only here.
- `export_presets.cfg`: preset `Windows Desktop` (line 3), `export_path="../TheTithe-build/TheTithe.exe"` (line 11).

**Art**
- `art/out/sprites/player.png` (26×44): existing player, style reference.
- `art/out/sprites/pirate_bald_player.png` (26×44, 14 colours): second avatar. Its `.import` file is **missing** (checked). T3 creates it.
- `art/out/sprites/pirate_player.png`: hatted alternative. Not used.

**Tools**
- Godot console build: `C:\Users\Gabe\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe` (exists, checked). Use it for every headless command, so its output reaches the shell. The GUI build may not print to a PowerShell session.
- `--quit-after N` counts frames, not seconds.
- The self-check's `assert` calls only run in a debug build. Run checks with the debug build, not an export template.

## Tasks

Every task touches `main.gd`, so they cannot share a checkpoint without sharing a file. Tasks run in the order below. A task in the same checkpoint may run at the same time only if its line range does not overlap another's.

**T0 Baseline and backup (checkpoint 0, runs alone, before anything else).**
- The project is now a git repo on `main` (github.com/gabecamp/the-tithe, release v0.1.0). Create a branch `multiplayer` for this work. The baseline commit on `main` is the restore point. Do not commit to `main` during this plan.
- Run `--selfcheck` and `--playtest 300` on the untouched code. Save each output to `C:\Users\Gabe\AppData\Local\Temp\claude\47e33b8acb84346c\e4989b41-1368-4e6f-a96f-071d7e6ba3f8\scratchpad\baseline_*.txt`. These are the AC6 baseline.
- Check `TheTithe.tmp*` is absent from `TheTithe-build` and `Downloads`. Record the result.
- Proof: the backup folder exists, and both baseline files exist.

**T1 Tray polish (checkpoint 1).**
- File: `main.gd` 2856–2915.
- Change: move the "By hand" label clear of the left tentacles. Adjust the source crop or padding so no straight edge cuts a tentacle tip. Keep `TF_OPEN_*` unless the label moves. Changing `TF_OPEN_L` also moves the buttons.
- Proof: `--shot <full path>\tray.png salvage` (note: the screen name comes after the path). Crop the tray and view it.

**T2 Second avatar art registration (checkpoint 1).**
- File: `main.gd` 29.
- Change: add `"pirate_bald_player"` to `EXTRA_SPRITES`.
- Then run `Godot_console --headless --path . --import` once. This rescans the whole project and may rewrite other `.import` files. Diff the `.import` files against the T0 copy, and revert any unrelated change.
- Proof: `pirate_bald_player.png.import` exists, and the self-check line `assert(tex.has("pirate_bald_player"))` passes.

**T3 Networking transport (checkpoint 2).**
- New file: `net.gd`, a `Node` created by `_ready`. It owns the peer, the UPnP mapping, the invite code and the connection state.
- Functions: `host(preferred_port) -> Dictionary` (returns `{ok, port, code, upnp_ok, message}`), `join(code) -> bool`, `close()`, `code_for(ip: String, port: int) -> String` (12 hex chars), `decode(code: String) -> Dictionary` (returns `{ok: bool, ip: String, port: int}`; validates IPv4 format and port range).
- Port: try 7777, then the next free port. Encode the port actually bound.
- UPnP: `discover()` and `add_port_mapping()` block. Run them on a `Thread` (or `WorkerThreadPool`). Return to the main thread with `call_deferred`. Show "Opening the port…" while it runs.
- If UPnP fails: return `upnp_ok = false` with the manual port-forward message. The code's IP comes from the public IP lookup (D2), and that lookup is not built until the user approves it.
- Proof: two console Godot processes on this PC. Host with `--host`, client with `--join <code>`. Each writes its result to a file in `user://` (see T8). The parent test reads both files.

**T4 Authoritative state split (checkpoint 3, the hard task).**
- Files: `main.gd` 580–631 (`_process`), 632–823 (`_tick`), 1065–1086 (`_collect`), 1206–1242 (`_click`), 1321–1385 (cast, strike, repel, take).
- The host runs `_tick` and every write. The client sends an input dictionary by RPC each physics frame: `{move: Vector2, click: Vector2 or null, act: String or ""}`. The host applies it to that peer's state.
- The host sends a snapshot every 0.1 s: `tiles`, `debris`, `res`, `hold`, `hunger`, `thirst`, `sanity`, `health`, `debt`, `clock`, `day`, `gnaw_t`, `gnaw`, `misses`, and each peer's `pos`, `facing`, `walk_phase`, `walk_amp`, `fish_state`, `build`.
- Per-peer state, kept in dictionaries keyed by peer id: `pos`, `facing`, `walk_t`, `walk_phase`, `walk_amp`, `draw_pos`, `fish_state`, `build`. Shared state: everything else, including `hold`, `res`, `tiles`, `debris`, `gnaw`, the clocks and the meters.
- Pause (decided: D1 = keep running for the friend). In a networked run, a menu blocks only that machine's own input. The host's `_tick` keeps running while the host's modal is open. Change line 583 so the gate is `alive and (modal == null or not networked)`. Single-player keeps the pause exactly as it is now, so AC6 holds. Line 1732 ("The game is paused while this is open") must read differently in a networked run. Decide the wording in T4 and check it on screen.
- Host-side input gate: while the host's modal is open, `_unhandled_input` (1143–1192) already returns early at line 1166. Keep that, so the host cannot act while a menu is up. Only the world's clock runs.
- The client does not run `_tick`. It draws from the last snapshot and interpolates positions.
- Local `pos` stays as the local view of this machine's own player, so `_selfcheck` and the single-player path keep working.
- Proof: a two-process test (T8). Both processes' `tiles.size()`, `res`, `debt`, `hold` match at 2 seconds. Single-player `--selfcheck` must match the T0 baseline.

**T5 Second avatar drawing (checkpoint 3, after T4).**
- File: `main.gd` 2916–2941 (`_draw_player`) and 3000–3250 (`_draw_world`, avatar at 3072–3080).
- Change: `_draw_player` takes its `facing`, `walk_phase` and `walk_amp` as arguments, not from globals. Draw each non-local peer with its own call and its own `draw_pos_by_peer` and `facing_by_peer`, placed in the same sort order as the local avatar.
- Proof: a screenshot from each console process shows both avatars: the local `player.png` and the other `pirate_bald_player.png`.

**T6 Lobby screen (checkpoint 4, after T3 and T4).**
- File: `main.gd` 1731–1760 (`_menu`, `_title`). New lobby built as a custom `Control` (not `_modal`, which has no text input). It contains a `LineEdit` limited to 12 hex characters, plus Host, Connect and Back buttons.
- Host shows the code and "waiting for a friend". Join shows an error for a bad or unreachable code.
- Host and Join sit beside Continue and New run on the title screen. They do not replace them.
- Proof: a screenshot of the lobby with a code, and a bad-code screenshot.

**T7 Save and delete guards (checkpoint 4, before T6 merges).**
- Files: `main.gd` 641 (autosave), 1568–1569 (`_end` delete), 1707–1730 (`_save_run_file`, `_load_run_file`), 1751 (Continue), 1766–1773 (`_title_new` delete), 1737–1748 (`_menu_save`, `_save_quit`).
- Change: add a role check inside `_save_run_file`, and before both `DirAccess.remove_absolute` calls. A client never writes or deletes `RUN_SAVE`. The host may delete it only on its own death or New run.
- Add a single function `_run_file_allowed() -> bool` and call it from each of those places. Do not rely on the caller.
- Proof: a two-process test in which the client presses New run and Save and quit, and the host's `user://run.json` is unchanged afterward.

**T8 Test modes and dispatch (checkpoint 2, before T4 is tested).**
- Files: `main.gd` 1639–1641 (`_testing`), 161–205 (`_ready` dispatch).
- Change: add `--host`, `--join <code>`, `--net-selfcheck-host`, `--net-selfcheck-client` to `_testing()`, so no real run file is written or deleted during these runs. Add the matching dispatch branches.
- Each net process writes its results (ok flag, numbers it saw) to `user://net_<role>.txt`. The parent test runs both, waits for both files, and prints `NETSELFCHECK OK` or the first failed assertion. It asserts on the printed result line, not on the exit code.
- Proof: forcing a failure (see Proof below) makes the test print a named failure.

**T9 End-to-end play test (checkpoint 5).**
- File: `playtest.gd`. Add a `--net-playtest` mode: a host bot and a client bot each run 120 game-seconds. Both craft a plank and hook one piece of debris.
- Proof: both bots print no new ISSUE lines compared to the T0 baseline, and the final shared stock matches on both sides.

**T10 Final build and export (checkpoint 5).**
- Run the full build check (Proof). Export with the console build to `C:\Users\Gabe\Downloads\TheTithe-build\TheTithe.exe`. Confirm the export templates are installed first, because the export needs them.

## Checkpoints

Build one at a time. Run the check, commit on the `multiplayer` branch, write the result under Progress, then start the next. A failed checkpoint is undone with `git reset --hard` to the last checkpoint commit, but only after the user confirms that a destructive reset is wanted. Never reset without that confirmation.

**Checkpoint 0: baseline.** T0. Check: the backup and both baseline files exist.

**Checkpoint 1: art and tray.** T1, T2. Check: AC7 screenshot, `.import` file exists, the self-check still prints the baseline text.

**Checkpoint 2: transport and test modes.** T8, then T3. Check: two console processes connect with a code. Record UPnP's result on the user's router. If UPnP fails, record the exact message. If the router is behind carrier-grade NAT, direct connection cannot work: stop and tell the user. Do not build a relay without asking.

**Checkpoint 3: shared world.** T4, then T5. Check: AC3, AC4, AC5 through the two-process test. AC6 through the single-player self-check, matched to the T0 baseline. This is the highest-risk checkpoint. If the single-player check fails and one fix attempt does not clear it, restore from the checkpoint 2 copy and write the failure under Progress.

**Checkpoint 4: lobby and saves.** T7, then T6. Check: AC1, AC2 on screen, AC8 through the save-guard test.

**Checkpoint 5: play test and export.** T9, then T10. Check: the full build check.

## How to run it

**For the session that runs this plan. Follow these steps exactly.**

1. Read this whole file, then the code under Read first. Do not write code before that.
2. Before any checkpoint, check the open decisions (below). Do not build a task that depends on an open decision.
3. Start each checkpoint's tasks in the order listed. Tasks whose line ranges do not overlap may run at the same time through sub-agents. Each brief names the task number, the file and line range, and the bar to meet. Tell it not to run git.
4. You alone run the checkpoint's check and write the outcome under Progress. Read the actual diff and the actual check output yourself. Do not trust a sub-agent's report.
5. If something comes up that the plan does not cover, write it under Progress before building it.
6. Use the console Godot build for every headless command. Run it through PowerShell with a timeout. Self-check: `--headless --path . --quit-after 20000 -- --selfcheck`.
7. When the context window is half full, write the next checkpoint under Progress and stop. A fresh session continues from this file.

## Proof

**Per acceptance criterion**

- **AC1 (host and join).** Test: `NETSELFCHECK` runs host and client as two processes; both files must show `connected: true` and the host sees one peer. Breaking change: in `join()`, use the wrong port. The test must print a named failure, not pass. Reverse the edit exactly.
- **AC2 (direct connection).** Test: `decode(code_for(ip, port))` returns the same ip and port. Breaking change: drop the port in `code_for`. Test must print a named failure.
- **AC3 (one world).** Test: after 2 seconds, both processes' `tiles.size()` and `debt` match. Breaking change: have the client call `_tick`. Test must fail.
- **AC4 (shared hold).** Test: an item the client collects appears in the host's `hold`. Breaking change: clear `hold` on snapshot receipt. Test must fail.
- **AC5 (second avatar).** Test: each process's draw call for the other peer runs and records its texture name in its result file. Breaking change: point it at `"player"`. Test must fail.
- **AC6 (single player).** Test: `--selfcheck` output matches the T0 baseline. Breaking change: remove the `alive` check in `_process`. The workshop-pause assert must fail.
- **AC7 (tray).** Test: visual check of the cropped screenshot. Breaking change: set `TF_OPEN_L` to 0. The label must overlap the tentacles in that screenshot.
- **AC8 (nothing destroyed).** Test: the client-side save guard test in T7. Breaking change: remove the guard in `_save_run_file`. The host's `run.json` must change, and the test must print a named failure.

**Whole build**
- `Godot_console --headless --path . --quit-after 20000 -- --selfcheck`: output matches the T0 baseline. The exact string is checked against the baseline file, because Godot joins `print` arguments with a space and the line in `main.gd` 3449 may print a double space. Check the real output, not the expected text.
- `Godot_console --headless --path . --quit-after 20000 -- --net-selfcheck`: prints `NETSELFCHECK OK`.
- `Godot_console --headless --path . --quit-after 60000 -- --playtest 300`: no new ISSUE lines versus the T0 baseline.
- Export, then run `TheTithe.exe` once through its real entry point: title screen, New run, craft a plank, Escape, close. Nothing crashes, and the tray and lobby buttons respond.
- Manual, with the user: one run over the internet through UPnP. If UPnP fails, record the exact message.

**Commit rule.** A checkpoint is done only when all its checks pass and the restore-point copy is made. Read the diff before copying.

## Open decisions

These need the user's answer before the tasks named. Ask them with the picker, one question each.

- **D1 Menu pause: ANSWERED. Keep the world running for the friend.** The host's menu blocks only the host's input. Single-player still pauses. See T4.
- **D2 Public IP when UPnP fails: ANSWERED. No lookup.** When UPnP fails, the host sees the manual port-forward message and no code. Nothing is sent to an outside website. T3's failure path follows this.

## Progress

### Rulings (made by the running session)

- **Restore point.** "Backup folder" and "restore-point copy" predate git. The checkpoint commit on `multiplayer` is the restore point.
- **AC6 comparator.** Runs are not byte-stable (leak counts and playtest timings differ). Selfcheck matches when the line `SELFCHECK OK, died on day 2` prints with no `SCRIPT ERROR` or `Assertion failed`. Playtest matches when every ISSUE *kind* is in the baseline set {`station-button`, `station-click`}.
- **Test saves.** Both net processes share this PC's `user://`, which holds the real `run.json`. Net test modes use a scratch run-save path; the AC8 breaking change must change the scratch file, not the real one. Stale `user://net_*.txt` are deleted before each run.
- **`--net-selfcheck`** is the parent mode that starts the host and client processes; it is part of `_testing()` too.
- **Loopback vs router.** The two-process test connects with `code_for("127.0.0.1", port)`. The router/UPnP probe is a separate one-off that removes its mapping.

### Added by the user, not in the original plan: the helm (2026-11-26)

- Steering only from the rudder: stand by it, press the repel key (E) to take the helm, press again to leave. A/D turn, W/S do nothing. While at the helm the player can do nothing else (menu and mute still work).
- User's picks (all yes): E drives off a gnawing creature first when it is within reach; A/D turn and W/S idle; arrow-key steering is removed; a sail is still required.
- Effect on the plan: single player changes on purpose here, so AC6 is judged with the helm included. In T4, helm state is per player.

### Checkpoint 0: PASS (2026-11-26)

- Git: `the-tithe` is a repo. `main` at `0a110c0`, baseline `4036461`, was clean and tracking `origin/main`. (The "not a git repo" report was about the parent `Downloads` folder.) Branch `multiplayer` created from `0a110c0`.
- Baselines: `plans/baseline/selfcheck_{1,2,3}.txt` (all `SELFCHECK OK, died on day 2`, exit 0) and `playtest_{1,2}.txt` (`--playtest 300`; run 1 ISSUE kinds station-button, station-click; run 2 station-button).
- `TheTithe.tmp*`: absent from `TheTithe-build` and `Downloads`.
- User save backup: `C:\Users\Gabe\Downloads\the-tithe-userdata-backup-2026-11-26`. sha256 `run.json` `62d51c61b17486742a32e168d9f3e89f54ea2f8591ffd8ebc2415ec9b906833a`, `tithe.cfg` `22bfcda7d1ce1cfbcde613150aa55a45015fda73a8ddaab81fd7bbf1df5bb42c`. Unchanged after the baseline runs; re-check after every checkpoint.

### Checkpoint 1: PASS (2026-11-26)

- T1: "By hand" label right-aligned in a 170 px box, left corners drawn out to the tentacle tips with rails over them, ornament and tile windows moved off the tentacle slivers. `TF_OPEN_*` unchanged. Coded by an Opus sub-agent (Fable needs paid usage credits).
- AC7: checked on a 1920x1080 `--shot ... salvage` crop: label clear, no cut tip seen. Breaking change `TF_OPEN_L := 0` puts the label on the tentacles; reverted.
- Known leftover: on each side, where top and bottom corners meet, 168 rows of art are skipped and a faint flat join shows on tentacle bodies at 5x zoom (not on tips). Removing it needs a 276 px tray or an art edit; not done. The "Placing: ..." tray state was not rendered and may reach the right panel.
- T2: `pirate_bald_player` in `EXTRA_SPRITES`, assert added, `.import` created. `--import` also created an `.import` for the unused `pirate_player.png`; left untracked.
- Self-check: `SELFCHECK OK, died on day 2`, no script errors. Save hashes unchanged.

### Helm: PASS (2026-11-26)

- Built by an Opus sub-agent, diff reviewed and applied to `multiplayer`. `helm` is one plain variable (per player in T4); `at_rudder()` reach is under 1.5 tiles. Guards: `_unhandled_input` and `_btn`.
- The `port`/`starboard` key actions are gone; steering follows the walk-left/right bindings.
- Checks run by the lead: `SELFCHECK OK, died on day 2`, no script errors; removing the input guard fails the assert "acted from the helm"; `--playtest 300` ISSUE kinds station-button, station-click (baseline set). Save hashes unchanged.
- Not covered: the playtest bot never reaches the helm; nothing on the raft shows you are at it (log lines only); not tried by hand in the real window.

### Checkpoint 2: transport PASS; direct connection over the internet BLOCKED (2026-11-26)

- T8 + T3 by an Opus sub-agent (`net.gd`, `nettest.gd`, small dispatch in `main.gd`); diff read and checks rerun by the lead.
- `--net-selfcheck`: `NETSELFCHECK OK` (two processes over loopback). Join on the wrong port: `NETSELFCHECK FAIL: client_connected`. Port dropped from `code_for`: `NETSELFCHECK FAIL: code_roundtrip 127.0.0.1:7777`. `--selfcheck` unchanged. Save hashes unchanged.
- Direct connection with UPnP did not work on the host's network. No port mapping was made.
- Fixed: the manual-forward message named a virtual adapter's address.
- Plan flaw (D2): after a manual port forward the game still has no public IP, so it never shows a code.
- **STOP: the user decides how the friend connects before AC1/AC2 can be proven over the internet. No relay or outside lookup has been built.**

### User's decisions after checkpoint 2 (2026-11-26)

- **D3 Connectivity: Tailscale.** The invite code carries the host's Tailscale address (100.64.0.0/10) and the bound port. This replaces UPnP + public IP as the way to connect, and removes the D2 dead end. No relay, no outside lookup. The AC2 wording ("public IP", "UPnP opens the port") no longer applies to this path.
- To build (before or with T6): `net.host()` picks the Tailscale address for the code when there is one; with none, say that Tailscale is not running. Whether to keep the UPnP path as a fallback is the builder's call (default: delete it).
- **Pause before checkpoint 3.** The user wants to play the helm first. Do not start T4 until the user says so.

### Overnight run (2026-11-26): user said proceed with everything without them

- Pause lifted. Not allowed without the user: push, merge to `main`, release upload, `git reset --hard`, relay, outside lookup.
- Save reference updated: the user played after trying the helm. `run.json` sha256 starts `ac9dc7fb6fc387d3`, `tithe.cfg` `22bfcda7d1ce1cfb`; copy in `the-tithe-userdata-backup-2026-11-26/before-overnight`.
- T4/T5 are built in a hand-made worktree `.claude/worktrees/mp3` and applied as a patch after the lead's checks.
- **Rulings for T4.** Client button presses go to the host through one allowlisted action dispatcher. Per player also: all fishing-minigame state, `helm`, `hook_cd`; hooked debris remembers its owner. One helmsman at a time. Choices the simulation itself opens (tithe collector) are decided on the host; the client is told in the log. Death or the lighthouse ending shows the end screen on both. Host gone: the client returns to the title with a message. Client gone: the host plays on. Snapshots must not reset the client's local UI state.
- **Rulings for T7.** Net test modes use a scratch run-save path; the role guard is what the test exercises.
- **Rulings for the exe check.** No New run against the live save: prove the exe through test modes and screenshots; the by-hand pass is the user's.
- **AC2 rewritten (D3):** the invite code holds the host's Tailscale address and bound port; with no Tailscale the host is told so and gets no code. A join across two machines stays unproven.

### Checkpoint 3: PASS (2026-11-26)

- T4 + T5 by an Opus sub-agent (`main.gd`, `nettest.gd`): host simulates; client sends keys and allowlisted actions; snapshots 10/s; host swaps a friend's per-player variables into the globals to reuse single-player code.
- Checks run by the lead: `NETSELFCHECK OK` (twice, and again after restoring); `SELFCHECK OK, died on day 2`; playtest ISSUE kinds station-button, station-click; save hashes unchanged.
- Breaking changes, each a named failure: client calls `_tick` -> `client_never_ticks` (AC3); client clears hold -> `ac4_client_sees_shared_hold`; other drawn with "player" -> `ac5_host_draws_other_bald`; process gate removed -> a script error in `--selfcheck` (AC6).
- AC5 also seen in two windowed screenshots: each side draws itself as `player.png` and the other as the bald pirate.
- Lead read the network handlers: sender id comes from the engine, actions are allowlisted with typed arguments, and each action re-checks affordability.
- Not exercised by any test: client cast with aim, hook by click, helm and one-helmsman refusal, station Make/eat/drink/bait/offer/chum/render/books/rod/gland, tithe collector with a friend aboard.
- Known limits: the whole run is sent reliably 10 times a second (a lost packet stalls the rest); no client-side prediction; host's Workshop does not refresh while open.
- Rule change for the friend only: offer needs an altar, render a vat, cast a rod.

### Checkpoint 4: PASS (2026-11-26)

- T7 + T6 + Tailscale by an Opus sub-agent. UPnP and `--upnp-probe` deleted. Host binds only the Tailscale address.
- Checks run by the lead: `NETSELFCHECK OK` with `NETSELFCHECK tailscale join: passed`; role guard removed from the write -> `t7_client_leaves_host_save` (AC8), restored; `SELFCHECK OK, died on day 2`; playtest ISSUE kinds in baseline; save hashes unchanged; no Tailscale address or real code in the repo.
- AC1 through the real lobby (typed code, Connect) in two processes; AC2 as rewritten under D3. Title, host-code and bad-code screenshots viewed.
- Choices to overrule if wanted: friend joining closes the host's code screen; on Join only ESC goes back (B is a hex digit); hosting continues the saved run if there is one.
- Not proven: a join between two real PCs (Windows Firewall may block the first one); version mismatch on the Join screen; Copy button; the no-Tailscale branch on a PC without it.

### Checkpoint 5: PASS (2026-11-27)

- T9: `--net-playtest` (two bots, 120 game-seconds each). Found and fixed four bugs: a friend's strike judged late (`PROTO` now 2); every join wiped the "You climb aboard" line; a join onto a raft with no tiles; a cast taking bait that was gone.
- Whole build, run by the lead from source: `SELFCHECK OK, died on day 2`; `NETSELFCHECK OK` with `tailscale join: passed`; `NETPLAYTEST OK`, stock identical on both sides; `--playtest 300` ISSUE kinds station-button, station-click.
- T10: exported to `TheTithe-build\TheTithe.exe`. The previous exe is kept as `TheTithe-before-multiplayer.exe`. On the exported exe: title and lobby screenshots rendered; `--net-selfcheck` printed `NETSELFCHECK OK`. Save hashes unchanged throughout.
- Judgement calls left as they are: after a silent drop a rejoin is refused for 5-9 s; a friend joining on the end screen sees a frozen raft; the friend's fishing marker updates 10 times a second; only the friend hears the tithe sound their own catch triggers.

### Acceptance criteria

| AC | State |
|----|-------|
| AC1 host and join | Proven on one PC, two processes, through the lobby |
| AC2 direct connection | **Rewritten under D3** (Tailscale address in the code) and proven by a join to this PC's own address. The original public-IP/UPnP wording is not met |
| AC3 one world, AC4 shared hold, AC5 second avatar | Proven, with breaking changes |
| AC6 single player | Self-check and playtest match the baseline. Single player did change on purpose: the helm (user's request) |
| AC7 tray | Proven (checkpoint 1) |
| AC8 nothing destroyed | Proven (save-guard test) |

### Left for the user

1. Set up the connection with the friend.
2. Allow the game in Windows Firewall when asked, then one real join between two PCs.
3. Upload the new exe to the GitHub release (the friend's copy must be the same build). Not done: publishing needs a yes.
4. By hand: title, New run (only if the current save can go), craft a plank, Escape, close; try the helm and the lobby.
5. Not pushed, not merged into `main`. Worktrees `.claude/worktrees/{helm-0a110c0,mp3,mp4,mp5}` hold only applied copies and can be removed.

Final launch checks (2026-11-27): plain start from source and of the exported exe (no test flags) with no script errors and save hashes unchanged; the old save's keys all still load; no Windows Firewall rule exists yet for the game, so the first real join needs Allow.

## Plan review (findings from a fresh reviewer, and what was done with each)

Reviewer findings are numbered as the reviewer reported them. Disposition:

1. **Test flags and run-save deletion.** Accepted. `_testing()` now covers the net modes (T8), and the save guard covers `_end`, `_title_new`, autosave and both writes (T7). AC8 added.
2. **No git.** Accepted. Verified: no `.git` in the project. T0 makes a backup copy, and each checkpoint ends with a restore copy.
3. **No baseline.** Accepted. T0 records baseline output of `--selfcheck` and `--playtest 300`.
4. **Temp file already gone.** Accepted. Verified: `TheTithe.tmp*` is not in `TheTithe-build` or `Downloads`. T2 from the earlier draft is removed; T0 re-checks it.
5. **UPnP blocks the window.** Accepted. T3 runs discovery on a thread with `call_deferred`.
6. **Public IP when UPnP fails.** Accepted. It needs a third-party lookup, so it is open decision D2. The port encoded is the one actually bound.
7. **`decode` return type.** Accepted. It now returns `{ok, ip, port}`.
8. **Dispatch missing for net modes.** Accepted. T8 adds them to `_testing()` and `_ready`.
9. **One process cannot hold two games.** Accepted. Verified in the code: state is global (`main.gd` 60–63). The net test is two console processes (T8).
10. **Menu pause conflict.** Accepted. Verified: `_process` line 583 blocks `_tick` while a modal is open. The plan no longer assumes otherwise. Decision D1.
11. **Per-player state undecided.** Accepted. The per-peer and shared lists are in T4.
12. **Second avatar draw.** Accepted. T5 passes facing and walk state as arguments and gives each peer its own `draw_pos` and `facing`.
13. **`--shot` argument order.** Accepted. The screen name comes after the output path (`main.gd` 3453–3495).
14. **Missing `.import` for the bald sprite.** Accepted. Verified it is missing. T2 runs `--import` and checks the diff for unrelated changes.
15. **Self-check print spacing.** Accepted as a risk. `main.gd` 3449 prints with a comma. The baseline file is the reference, not the expected string.
16. **Godot console build and frame count.** Accepted. Verified the console build exists. Every headless command uses it. Note that `--quit-after` counts frames.
17. **Lobby needs a text field.** Accepted. T6 uses a custom `Control` with a `LineEdit`.
18. **Other save and delete paths.** Accepted. T7 lists each path and guards it in one shared function.
19. **Line ranges.** Accepted. The read-first list uses the reviewer's corrected ranges.
20. **Net check exit code.** Accepted. T8 asserts on the printed result line and named failures.

## Assumptions made while planning

- **Port.** Try 7777, then the next free port. Reason: UPnP needs a known port.
- **Lobby.** Host and Join sit beside Continue and New run. Reason: no other entry point exists.
- **Client saves.** A client never writes or deletes the run save. Reason: it would destroy the host's run.
- **Pause.** The safe default is that a host menu pauses the shared world. This is open decision D1.
