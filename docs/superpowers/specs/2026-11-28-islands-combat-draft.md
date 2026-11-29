# The Tithe: islands, enemies, melee (approved 2026-11-28)

## Why
The ending is too short to reach and nothing on the sea is dangerous up close. Islands give a reason to steer, and risk once you arrive.

## Decided (2026-11-28)
- You walk ashore. Three lens pieces from the Dead Lamps open the lighthouse (replaces the paid-tithe gate).
- Dead Lamps is built and played first. Later: Last Raft, Orchard of Hands, the Well, the Coast.
- More risk on islands: enemies and melee weapons.
- Compass gate (2026-11-29): no compass and no bearings until one is made at the sorting bench (1 tin plate, 1 glass); kept for the run; the helm does not need it.

## Lore (2026-11-29)
- The Dead Lamp is you: a raft that paid up, stopped, and became the island. Never said outright; the player only finds things.
- Five lines in `data.gd` `ISLE_LINES`, found walking up to the lamp, once a run. Later keepers and the Wader should fit this.

## Today, from the code
- Walking is limited to raft tiles, so an island can be a second set of walkable tiles touching the raft.
- Health, food, water and sanity are one shared set for both players.
- Death ends the run for both.

## Dead Lamps loop
1. A dead lamp shows on the compass. Steer to it (sail and rudder needed).
2. Within reach the raft moors. Walk off the edge onto the island.
3. The lamp door is at the far side. Enemies stand between.
4. Take the lens piece. The island wakes: more enemies on the way back.
5. Step onto the raft to be safe. Take the helm to leave.

## Combat (proposal)
- One button: act (F) swings toward the mouse. No combos, no stamina, no durability.
- Every enemy telegraphs before it hits. Getting hit knocks you back.
- The raft is safe ground. Enemies stop at the shore.
- Killing is taking: each kill adds to Owed. Fighting everything brings the tithe sooner.

## Enemies (each has one rule)
| Enemy | Rule | What it teaches |
|---|---|---|
| Wader, a drowned keeper | Slow, heavy hit after a long wind-up | Timing |
| Skitter, a hand in a shell | Fast, weak, comes in threes, steals one resource and runs | Chase or let it go |
| Lamp moth | Goes for light; drains sanity nearby; one hit kills | Positioning |
| The Hush | Moves only while nobody faces it; cannot die, only be shoved | Watching your back; one watches while one works |

## Melee weapons
| Weapon | Feel | Cost (first guess) |
|---|---|---|
| Fists | Weak shove | none |
| Boat gaff | Medium reach, steady; the starter | 2 plank, 1 scrap |
| Flensing knife | Short, very fast | 1 plate, 1 plank (sorting bench) |
| Chain flail | Slow, wide arc, knocks back | 2 plate, 2 rope |
| Gland brand | Weak hit; scares moths, freezes the Hush | 1 gland, 2 plank |

All numbers are guesses until played.

## Approaches to combat
- **A. Real-time swing (recommended).** Fits the real-time game and reuses walking. Costs enemy movement, hit timing and co-op syncing.
- **B. Avoid only.** No weapons; sneak and flee. Much cheaper, but not what was asked.
- **C. Choice screens.** A fight is a card with options. Cheapest, no feeling of risk on foot.

## Decided on health and combat (2026-11-28)
- Real-time swing (approach A).
- Each player has their own health ashore; a downed player can be revived by the other.
- Kills add to Owed.

## Builder's calls (change any)
- Alone, going down is death. With two, both down ends the run.
- Food, water and sanity stay shared; only health splits, and only ashore.
- Revive: stand by the downed player and hold the act button for three seconds.

## Art chosen (2026-11-28)
Raw paintings are `raw/<id>/<id>_0N.png` in the local art folder (A=00, B=01, C=02), game-size cuts in `px/<id>/`.

| Thing | Pick | id |
|---|---|---|
| Island look | B | isl_ground_01 |
| Dead Lamp | B | isl_deadlamp_01 |
| Lens piece | A | isl_lens_00 |
| Wader | B | en_wader_01 |
| Skitter | A | en_skitter_00 |
| Lamp moth | B | en_moth_01 |
| Hush | B | en_hush_01 |
| Boat gaff | A | w_gaff_00 |
| Flensing knife | C | w_knife_02 |
| Chain flail | C | w_flail_02 |
| Gland brand | B | w_brand_01 |

Notes: walkable ground is built as tiles in the style of Island B, not the single painting. The Dead Lamp is darkened in game. Gaff A, Knife C and Flail C are dim at game size and may need brightening.

## Build order (after approval)
1. Land and leave: island tiles, mooring, walking.
   - 2026-11-29: the island is the Island B painting itself, not ground tiles. Walkable: a 10-cell dock plus rock either side (25 cells, widened the same day). It always lies up-right of the raft. The dock is one cell wide, so step 2 combat has to work around that.
2. Gaff and Wader alone.
3. Lens pieces and the lighthouse door.
4. Remaining enemies and weapons, one at a time.
