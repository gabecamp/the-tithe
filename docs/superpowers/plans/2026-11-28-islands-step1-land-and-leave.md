# Islands step 1: land and leave — Implementation Plan

> **For agentic workers:** one task, implemented by one agent, reviewed by the lead. No sub-agents.

**Goal:** a Dead Lamp island you can sail to, walk on, and sail away from, alone and in co-op. No enemies, weapons, lens pieces or per-player health yet.

**Architecture:** one island in world coordinates, like the wreck. Mooring stops the raft and opens a second set of walkable cells (`land`) that is separate from `tiles`, so building, weight, gnawing and tithe code never see island ground. The host simulates; the snapshot carries it.

**Tech:** Godot 4.7.2, GDScript, `main.gd`, `data.gd`.

**Spec:** `docs/superpowers/specs/2026-11-28-islands-combat-draft.md`

## Global constraints
- Do not commit, push, export or upload. Do not touch the real save in `user://` (test modes use scratch paths).
- Match the existing code style; smallest change that works.
- Old run saves (no island keys) must load and then have an island.
- `PROTO` becomes 3.
- No gradients, no emoji, no SVG. A missing asset is a plain flat placeholder in the game's palette.

## Rules
1. A new run places one Dead Lamp 60 to 90 lengths from the start, random direction. It never moves or disappears.
2. The compass shows it with its own pip, distinct from lighthouse, wreck and fog; the nav line names it; the To-make help text lists the pip.
3. When the raft comes within 4 lengths it moors: the raft stops drifting, a log line says so, and island cells appear touching the raft's edge on the side facing the island (about 6 x 6 cells, never overlapping `tiles`, including odd-shaped rafts).
4. While moored, players walk from raft to island and back. Fishing, building, placing and station clicks work only from raft tiles. Nothing can be built on island cells.
5. The Dead Lamp stands at the far side of the island and blocks its own cell. Art: the chosen cut `isl_deadlamp_01.png` copied to `art/gen/deadlamp.png`. Ground: flat placeholder tiles that read as rock, clearly different from planks.
6. Taking the helm (existing repel key at the rudder) while moored casts off, only if every player stands on a raft tile; otherwise a message says someone is still ashore. Casting off removes the island cells. A raft without a sail and rudder can cast off with the same key while standing on a raft tile at the raft's edge nearest the island, so nobody is stranded.
7. After casting off the raft cannot moor again until it has been more than 6 lengths from the island.
8. Island state (position, mooring, re-moor lock) is saved in the run save and carried in the snapshot. A friend joining while moored sees the island and can walk it.

## Review focus
- Raft tile under a player is destroyed or paid away (tithe timber) while moored or while someone is ashore: nobody is left standing on nothing.
- Autosave at dawn with a player ashore, then load: the player is on walkable ground.
- Friend leaves or disconnects while ashore: the host can still cast off.
- Joining or snapshot while moored: client draws and walks the same cells.
- Wreck, fog and lighthouse behaviour unchanged while not moored.

## Task 1: land and leave
**Files:** `main.gd`, `data.gd` (only if a value belongs there), `art/gen/deadlamp.png`, `nettest.gd` (co-op checks).

- [ ] Add self-check assertions first, run `--selfcheck`, see them fail:
  moor within 4 lengths; drift is zero while moored; a land cell is walkable and not in `tiles`; `_place` refuses a land cell; cast off refused with a player ashore; allowed aboard; no re-moor until beyond 6 lengths; run save round-trips the island; an old save dict without island keys loads with an island.
- [ ] Implement rules 1 to 8.
- [ ] Add a co-op check to `--net-selfcheck`: moored on the host, the client sees the same land cells and can walk onto one.
- [ ] Add `--shot <png> isle` (moored, lamp visible) and look at the picture.
- [ ] Run and report output: `--selfcheck` (OK), `--net-selfcheck` (OK), `--net-playtest` (OK), `--playtest 300` (no new ISSUE kinds beyond station-button, station-click).

Console build: `Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . -- --selfcheck`
(a script parse error can hang headless Godot: use a timeout.)
