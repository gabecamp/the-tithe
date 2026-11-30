extends RefCounted
# All tunable content lives here: fish, resources, recipes, machines, unlocks, text.

# tier = rod level needed. ab = aberrant. w = strike-zone width (smaller is harder).
const FISH := {
	"herring": {"n": "Grey Herring", "tier": 1, "ab": false, "night": false, "food": 18, "san": 0, "w": 0.32, "drops": {},
		"note": "Ordinary. You are grateful for ordinary."},
	"mackerel": {"n": "Tin Mackerel", "tier": 1, "ab": false, "night": false, "food": 22, "san": 0, "w": 0.28, "drops": {"scrap": 1},
		"note": "Scales like stamped metal. It tastes of coins."},
	"eel": {"n": "Kelp Eel", "tier": 1, "ab": false, "night": false, "food": 15, "san": 0, "w": 0.28, "drops": {"weed": 2},
		"note": "Half animal, half rope. Useful either way."},
	"twoface": {"n": "Herring With Two Faces", "tier": 1, "ab": true, "night": false, "food": 25, "san": 12, "w": 0.22, "drops": {"bone": 1},
		"note": "Both mouths were open. Only one was breathing."},
	"lampjaw": {"n": "Lampjaw", "tier": 2, "ab": false, "night": true, "food": 25, "san": 0, "w": 0.22, "drops": {"gland": 1},
		"note": "Its light stays on in the bucket. It stays on in the dark."},
	"perch": {"n": "Bone Perch", "tier": 2, "ab": false, "night": false, "food": 20, "san": 0, "w": 0.24, "drops": {"bone": 2},
		"note": "More skeleton than fish. The skeleton is the wrong shape."},
	"squid": {"n": "Parson Squid", "tier": 2, "ab": false, "night": false, "food": 20, "san": 0, "w": 0.22, "drops": {"ink": 2},
		"note": "It wrote something on the deck before it stopped moving."},
	"choir": {"n": "Choir Cod", "tier": 2, "ab": true, "night": false, "food": 30, "san": 18, "w": 0.18, "drops": {"gland": 1, "bone": 1},
		"note": "Seven throats. In the hold at night, they harmonise."},
	"hermit": {"n": "Hermit of the Trench", "tier": 3, "ab": false, "night": false, "food": 28, "san": 0, "w": 0.18, "drops": {"chitin": 2},
		"note": "It wears a diving helmet. There is no one else in it. Now."},
	"ray": {"n": "Watchful Ray", "tier": 3, "ab": false, "night": true, "food": 30, "san": 0, "w": 0.16, "drops": {"ink": 1, "gland": 1},
		"note": "The eyespots are not spots."},
	"ledger": {"n": "The Ledger Fish", "tier": 3, "ab": true, "night": false, "food": 40, "san": 25, "w": 0.14, "drops": {"chitin": 2, "gland": 2},
		"note": "Its scales are tally marks. Some of them are yours."},
	"hand": {"n": "Drowned Hand", "tier": 3, "ab": true, "night": false, "food": 35, "san": 30, "w": 0.12, "drops": {"bone": 3},
		"note": "It let go of the hook when it was ready."},
}

# Raw junk, what the catch gives up, then parts made from both.
const RES := ["wood", "weed", "scrap", "glass", "bone", "ink", "gland", "chitin", "fat",
	"plank", "rope", "plate", "pipe", "wire", "oil", "glue", "ration"]

# at = the station that must be on the raft (and running) to make it.
const RECIPES := {
	"plank": {"n": "Plank", "cost": {"wood": 2}, "out": 1, "at": "", "d": "Wood squared and lashed. The base of almost everything."},
	"rope": {"n": "Rope", "cost": {"weed": 2}, "out": 1, "at": "", "d": "Weed twisted into cord. Ties machines and tiles down."},
	"plate": {"n": "Tin plate", "cost": {"scrap": 2}, "out": 1, "at": "bench", "d": "Scrap beaten flat at the sorting bench. Boilers and cells need it."},
	"pipe": {"n": "Pipe", "cost": {"plate": 1, "scrap": 1}, "out": 1, "at": "smelter", "book": "smelting", "d": "Drawn tube for steam. Carries it from the boiler to winches and stills."},
	"wire": {"n": "Wire", "cost": {"scrap": 1}, "out": 2, "at": "smelter", "book": "smelting", "d": "Drawn wire, two from one scrap. Carries power to electric machines."},
	"glue": {"n": "Bone glue", "cost": {"bone": 2}, "out": 1, "at": "vat", "book": "rendering", "d": "Bone boiled down to glue. Holds tin and glass to frames."},
	"oil": {"n": "Fish oil", "cost": {"fat": 2}, "out": 1, "at": "vat", "book": "rendering", "d": "Rendered fat. Burns longer than wood in the boiler."},
}

# Books are crafted by hand, cost health to write out, and teach the recipes that name them.
const BOOKS := {
	"smelting": {"n": "Book: Smelting", "cost": {"ink": 1, "bone": 2, "plank": 1}, "health": 15, "d": "How scrap is drawn into pipe and wire in the smelter. Making it costs health."},
	"rendering": {"n": "Book: Rendering", "cost": {"ink": 1, "fat": 1, "plank": 1}, "health": 15, "d": "How bone and fat are boiled down at the vat. Making it costs health."},
}

# Made once at the sorting bench and kept for the run. Without it there are no bearings.
const COMPASS := {"n": "Compass", "cost": {"plate": 1, "glass": 1}, "d": "A needle under glass, made at the sorting bench. Shows the compass and gives directions."}

# Resources have no icons: each is a colour swatch carrying a two-letter code.
const CODE := {"wood": "Wd", "weed": "We", "scrap": "Sc", "glass": "Gl", "bone": "Bo", "ink": "In", "gland": "Gd", "chitin": "Ch",
	"fat": "Ft", "plank": "Pl", "rope": "Rp", "plate": "Pt", "pipe": "Pi", "wire": "Wi", "oil": "Oi", "glue": "Gu", "ration": "Ra"}
const SW := {"wood": "6e4a34", "weed": "3f7a45", "scrap": "66788a", "glass": "8ab8a0", "bone": "cfc8b0", "ink": "4a2f5e",
	"gland": "c84a7a", "chitin": "5f8a78", "fat": "d8a070", "plank": "96704a", "rope": "b0603a", "plate": "3a4654",
	"pipe": "5f6a78", "wire": "e89a3c", "oil": "463228", "glue": "8a8a3a", "ration": "e8552a"}

# Workshop tiers, in the order they open. Which tier a machine is in is worked out from what it needs (main.gd tier_of).
const TIERS := ["Junk", "Steam", "Electric", "Wrong"]

const CATS := ["Hull", "Refining", "Steam", "Power", "Automation", "Food and water", "Fishing", "Defence", "Signals", "Wrong"]

# w = weight against buoyancy (default 1). debt = debt per minute while it stands.
# steam / pow: positive makes, negative needs. Everything on the raft shares one steam
# network and one electrical network.
const BUILD := {
	"tile": {"n": "Raft tile", "cat": "Hull", "cost": {"plank": 1, "rope": 1}, "d": "Open water beside the raft. Floats 3."},
	"hull": {"n": "Plate a tile", "cat": "Hull", "cost": {"plate": 2, "glue": 1}, "d": "Upgrade a tile: twice as tough, floats 6."},
	"repair": {"n": "Mend tile", "cat": "Hull", "cost": {"plank": 1}, "d": "Restore a chewed tile."},
	"remove": {"n": "Break down a machine", "cat": "Hull", "cost": {}, "d": "Returns half its parts."},

	"bench": {"n": "Sorting bench", "cat": "Refining", "cost": {"plank": 2, "scrap": 2}, "debt": 0.1, "d": "Lets you beat scrap into tin plate."},
	"smelter": {"n": "Smelter", "cat": "Refining", "cost": {"plate": 3, "scrap": 2}, "w": 3, "steam": -1, "debt": 0.2, "d": "Pipe and wire. Needs steam."},
	"vat": {"n": "Rendering vat", "cat": "Refining", "cost": {"plank": 3, "rope": 1}, "w": 2, "debt": 0.1, "d": "Render catch to fat, then oil and glue."},

	"boiler": {"n": "Boiler", "cat": "Steam", "cost": {"plate": 4, "scrap": 2, "rope": 1}, "w": 4, "steam": 6, "debt": 0.25, "d": "Makes 6 steam. Burns oil, or wood faster."},
	"winch": {"n": "Steam winch", "cat": "Steam", "cost": {"plank": 2, "rope": 2, "pipe": 1}, "w": 2, "steam": -2, "debt": 0.2, "d": "Faster bites and a wider strike."},
	"still": {"n": "Still", "cat": "Steam", "cost": {"plate": 1, "pipe": 2, "glass": 1}, "w": 2, "steam": -1, "debt": 0.15, "d": "Seawater in, a flask every 15 seconds."},
	"screw": {"n": "Steam screw", "cat": "Steam", "cost": {"plate": 3, "pipe": 3}, "w": 3, "steam": -3, "debt": 0.3, "d": "Pushes you through wreckage: far more crates."},

	"paddle": {"n": "Paddle generator", "cat": "Power", "cost": {"plank": 3, "wire": 2, "plate": 1}, "w": 2, "pow": 2, "debt": 0.25, "d": "Makes 2 power from the current, always."},
	"solar": {"n": "Solar panel", "cat": "Power", "cost": {"glass": 3, "wire": 2, "plate": 1}, "pow": 3, "debt": 0.3, "d": "Makes 3 power by day, none at night."},
	"dynamo": {"n": "Steam dynamo", "cat": "Power", "cost": {"plate": 2, "wire": 3, "pipe": 1}, "w": 3, "steam": -2, "pow": 4, "debt": 0.3, "d": "Turns 2 steam into 4 power."},
	"battery": {"n": "Jar battery", "cat": "Power", "cost": {"glass": 2, "wire": 1, "plate": 1}, "w": 2, "debt": 0.2, "d": "Stores surplus power for the night."},

	"net": {"n": "Salvage net", "cat": "Automation", "cost": {"plank": 1, "rope": 3}, "debt": 0.1, "d": "Goes on the edge and trails in the water. Catches salvage drifting within reach."},
	"sorter": {"n": "Auto-sorter", "cat": "Automation", "cost": {"plank": 2, "plate": 1, "wire": 1}, "w": 2, "pow": -1, "debt": 0.25, "d": "Turns spare wood, weed and scrap into parts."},

	"catcher": {"n": "Rain catcher", "cat": "Food and water", "cost": {"plank": 1, "scrap": 2}, "d": "A flask every 30 seconds."},
	"grill": {"n": "Grill", "cat": "Food and water", "cost": {"scrap": 3, "plank": 1}, "d": "Fish feed you half again as well."},
	"smoker": {"n": "Smoker", "cat": "Food and water", "cost": {"plank": 3, "plate": 1}, "w": 2, "debt": 0.1, "d": "Turns fresh catch into rations that keep."},
	"icebox": {"n": "Icebox", "cat": "Food and water", "cost": {"plate": 3, "wire": 1, "glue": 1}, "w": 2, "pow": -1, "debt": 0.2, "d": "While powered, nothing in the hold spoils."},

	"crabpot": {"n": "Crab pot", "cat": "Fishing", "cost": {"scrap": 2, "rope": 2}, "debt": 0.1, "d": "Brings something up every 50 seconds."},
	"lantern": {"n": "Gland lantern", "cat": "Fishing", "cost": {"scrap": 2, "gland": 1}, "d": "Light. Nights cost half the sanity."},

	"spikes": {"n": "Bone spikes", "cat": "Defence", "cost": {"bone": 3, "plank": 1, "rope": 1}, "debt": 0.1, "d": "Each bite may drive it off."},
	"shockhull": {"n": "Shock coil", "cat": "Defence", "cost": {"wire": 4, "plate": 2, "glass": 1}, "w": 2, "pow": -2, "debt": 0.3, "d": "While powered, the first bite is its last."},
	"ward": {"n": "Ward", "cat": "Defence", "cost": {"chitin": 2, "ink": 2}, "debt": 0.2, "d": "It comes half as often."},
	"altar": {"n": "Altar", "cat": "Defence", "cost": {"bone": 3, "plank": 2}, "d": "Offer catch back to pay down the debt."},
	"chute": {"n": "Offering chute", "cat": "Defence", "cost": {"plank": 2, "bone": 2}, "debt": 0.1, "d": "Needs an altar. Spoiled catch is offered for you."},

	"sail": {"n": "Patchwork sail", "cat": "Signals", "cost": {"plank": 2, "rope": 3}, "debt": 0.1, "d": "You travel half again as fast. With a rudder, you can steer."},
	"rudder": {"n": "Rudder", "cat": "Signals", "cost": {"plank": 2, "plate": 1, "rope": 1}, "debt": 0.1, "d": "With a sail, lets you steer: stand by it and press {repel} to take the helm, then {left} and {right} turn the raft."},
	"sonar": {"n": "Sonar", "cat": "Signals", "cost": {"plate": 2, "wire": 3, "glass": 1}, "w": 2, "pow": -2, "debt": 0.3, "d": "Names what bites. Warns sooner of what rises."},
	"radio": {"n": "Radio", "cat": "Signals", "cost": {"wire": 2, "plate": 1, "glass": 1}, "pow": -1, "debt": 0.3, "d": "Sometimes someone answers. Sometimes it is not someone."},

	"choir": {"n": "Choir engine", "cat": "Wrong", "cost": {"bone": 6, "gland": 3, "chitin": 3}, "w": 2, "pow": 8, "debt": 3.0, "d": "Makes 8 power from nothing. It is not nothing."},
	"tithenet": {"n": "Tithe net", "cat": "Wrong", "cost": {"bone": 3, "ink": 3, "gland": 2}, "debt": 2.0, "d": "Hauls up an aberration every minute, unasked."},
}

const ROD := {
	1: {"n": "Fishing rod (hook and line)", "cost": {"plank": 1, "rope": 2}},
	2: {"n": "Deep line (Rod II)", "cost": {"plank": 2, "rope": 3, "scrap": 2}},
	3: {"n": "Trench line (Rod III)", "cost": {"bone": 4, "ink": 3, "wire": 2}},
}

const UNLOCKS := {
	"pile": {"n": "Bigger pile", "cost": 10, "d": "start on 3x3"},
	"tin": {"n": "Tin of chum", "cost": 6, "d": "start with 3 chum"},
	"catcher": {"n": "Dented funnel", "cost": 8, "d": "start with a rain catcher"},
	"stomach": {"n": "Strong stomach", "cost": 15, "d": "aberrant meat costs half the sanity"},
	"line": {"n": "Inherited line", "cost": 20, "d": "start with Rod II"},
}

const NOTES := [
	"Bottle: 'Day 40. It feeds me every morning. I have stopped asking why.'",
	"Bottle: 'Do not build past what you can pay for. It counts the planks.'",
	"Bottle: 'The lighthouse is not on any coast. It follows the rafts.'",
	"Bottle: 'I threw the strange ones back. The water was grateful. I felt it.'",
	"Bottle: 'Whatever you take is written down. I have seen the fish it is written on.'",
	"Bottle: 'The engine I built from their bones never needs feeding. I do the feeding now.'",
	"Bottle: a page of tally marks. The last row is in a different hand.",
]

# The Dead Lamp was your raft. Found things only, never said outright. [how near the lamp, in cells; line]
const ISLE_LINES := [
	[8.0, "Tally marks are cut into the first post. The fifth stroke leans left, the way yours does."],
	[6.0, "The boats here are tied off with your knot."],
	[4.0, "The dock is old raft planks, patched in the order you would patch them."],
	[2.0, "A page under a stone, in your hand: 'Paid in full. The raft stopped. I keep the lamp for the next one.'"],
	[1.5, "The great lamp is cold. A tally in its base counts to {n}, one for each plank of your raft. Then it goes on."],
]

const RADIO := [
	"Radio: static, then a man counting planks. He reaches your number and stops.",
	"Radio: '...anyone on the current, do not answer the lighthouse...'",
	"Radio: a weather report for a coast that is not on any chart.",
	"Radio: a woman reads a list of names. Rafts, you think. Some are crossed out mid-word.",
	"Radio: your own voice, calling for help, from a day you have not had yet.",
]
