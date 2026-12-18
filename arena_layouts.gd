extends RefCounted

const Wall = preload("res://arena_wall.gd")
const LAST_LEVEL := 20
const LEVELS_PER_WORLD := 5
const WORLD_COUNT := 4

const DIFFICULTIES := [
	{"name": "CASUAL", "lives": 10, "speed": 0.80, "fire": 0.78, "team": 6.0, "warning": 1.25},
	{"name": "NORMAL", "lives": 6, "speed": 1.0, "fire": 1.0, "team": 4.0, "warning": 1.0},
	{"name": "EXPERT", "lives": 4, "speed": 1.18, "fire": 1.25, "team": 3.0, "warning": 0.78},
]

# The first arena introducing a mechanic gets an illustrated card.
const INTRODUCTIONS := {
	1: ["THE HUNT", "Collect gold to reach 10 points.", "A activates a shield. Green gems recharge it.", "Collect two gold gems in time for a bonus."],
	2: ["MOVING GOLD", "Gold gems now drift around the arena.", "Watch their movement as you approach.", "Special power gems give temporary abilities."],
	3: ["BANK SHOTS", "Striped walls reflect tank shells.", "Dodge after a tank locks its amber aim line.", "A reflected shell can disable the tank."],
	4: ["ENERGY BARRIERS", "Glowing energy barriers stop shots.", "You can run straight through them.", "Use them for cover from the tanks."],
	5: ["PORTAL CIRCUIT", "Enter a glowing rim portal to cross the arena.", "Shots travel through the portals too.", "Watch out for the second shooting tank."],
	6: ["FROZEN CIRCUIT", "Ice keeps you sliding after you release the stick.", "Finish a gold pair to earn a shot. Aim and press X.", "Shoot a tank to drop a special +2 gold gem!"],
	11: ["MOLTEN CORE", "Lava pools cost a life. Avoid the orange pools.", "Sliding barriers block your path and stop shells.", "Move away when a vent flashes its warning ring."],
	16: ["QUANTUM FORTRESS", "Step into either linked gate to teleport.", "Ghost walls become solid and may trap you inside.", "Elite tanks fire three shells. Dodge the whole spread."],
}

# Each world owns a level range, palette and mechanic profile.
const WORLDS := [
	{
		"key": "foundry",
		"name": "NEON FOUNDRY",
		"tag": "THE ORIGINAL ARENA",
		"levels": [1, 5],
		"accent": Color("3cfafa"),
		"floor_a": Color("1a1e47"),
		"floor_b": Color("0c0e24"),
		"line": Color("3b5276"),
		"dot": Color("1b2b41"),
		"rim_outer": Color("555787"),
		"rim_inner": Color("9494c4"),
		"portal": Color("3cfafa"),
	},
	{
		"key": "frozen",
		"name": "FROZEN CIRCUIT",
		"tag": "SLIPPERY ICE AND CRYSTAL",
		"levels": [6, 10],
		"accent": Color("9be7ff"),
		"floor_a": Color("173c52"),
		"floor_b": Color("081a28"),
		"line": Color("2f6d86"),
		"dot": Color("1b4a60"),
		"rim_outer": Color("4d7d97"),
		"rim_inner": Color("c4f4ff"),
		"portal": Color("7fe9ff"),
	},
	{
		"key": "molten",
		"name": "MOLTEN CORE",
		"tag": "LAVA, PLATFORMS AND ERUPTIONS",
		"levels": [11, 15],
		"accent": Color("ff8a3d"),
		"floor_a": Color("3a1711"),
		"floor_b": Color("160806"),
		"line": Color("6b2a17"),
		"dot": Color("52200f"),
		"rim_outer": Color("6f3524"),
		"rim_inner": Color("ffb06a"),
		"portal": Color("ffb03d"),
	},
	{
		"key": "quantum",
		"name": "QUANTUM FORTRESS",
		"tag": "PORTALS, SHIFTING WALLS, ELITES",
		"levels": [16, 20],
		"accent": Color("d68cff"),
		"floor_a": Color("251647"),
		"floor_b": Color("0d0923"),
		"line": Color("4b3178"),
		"dot": Color("34205f"),
		"rim_outer": Color("5b477f"),
		"rim_inner": Color("d9c2ff"),
		"portal": Color("d68cff"),
	},
]

# Wall entries contain kind, center, length, thickness, and rotation in radians.
# An optional sixth dictionary moves or shifts a wall:
#   {"move": Vector2, "speed": float, "phase": float, "shift": period, "offset": phase}
const ARENAS := {
	2: {
		"name": "SPLIT LANES",
		"patrol": [Vector2(175, 270), Vector2(460, 270)],
		"shooter": Vector2(950, 228),
		"gold": [Vector2(285, 465), Vector2(951, 475)],
		"green": Vector2(634, 535),
		"walls": [
			[Wall.Kind.SOLID, Vector2(633, 315), 312, 24, PI / 2],
			[Wall.Kind.RICOCHET, Vector2(1155, 233), 204, 16, PI / 2],
		],
	},
	3: {
		"name": "BANK SHOT",
		"patrol": [Vector2(270, 305), Vector2(545, 305)],
		"shooter": Vector2(835, 240),
		"gold": [Vector2(190, 180), Vector2(1005, 505)],
		"green": Vector2(598, 534),
		"walls": [
			[Wall.Kind.RICOCHET, Vector2(1030, 241), 248, 18, -0.35],
			[Wall.Kind.RICOCHET, Vector2(438, 449), 178, 18, 0.26],
		],
	},
	4: {
		"name": "ENERGY GRID",
		"patrol": [Vector2(225, 215), Vector2(575, 215)],
		"shooter": Vector2(973, 178),
		"gold": [Vector2(370, 470), Vector2(1055, 384)],
		"green": Vector2(585, 447),
		"walls": [
			[Wall.Kind.ENERGY, Vector2(409, 356), 266, 16, 0.0],
			[Wall.Kind.ENERGY, Vector2(834, 365), 242, 16, 0.0],
			[Wall.Kind.RICOCHET, Vector2(1145, 182), 164, 16, PI / 2],
		],
	},
	5: {
		"name": "PORTAL CIRCUIT",
		"spawns": [Vector2(225, 467), Vector2(831, 354)],
		"patrol": [Vector2(302, 251), Vector2(492, 251)],
		"shooter": Vector2(774, 196),
		"sentry": Vector2(978, 475),
		"gold": [Vector2(418, 221), Vector2(911, 352)],
		"green": Vector2(594, 194),
		"spots": [
			Vector2(119, 167), Vector2(110, 359), Vector2(119, 515), Vector2(224, 562),
			Vector2(314, 121), Vector2(425, 126), Vector2(435, 494), Vector2(524, 558),
			Vector2(649, 128), Vector2(658, 507), Vector2(742, 311), Vector2(797, 582),
			Vector2(911, 352), Vector2(987, 124), Vector2(1097, 582), Vector2(1150, 332),
		],
		"portal_y": 354.0,
		"walls": [
			[Wall.Kind.SOLID, Vector2(449, 364), 152, 24, 0.0],
			[Wall.Kind.ENERGY, Vector2(730, 424), 129, 16, 0.0],
			[Wall.Kind.RICOCHET, Vector2(932, 246), 132, 17, -0.42],
		],
	},
	6: {
		"name": "FROSTLINE",
		"patrol": [Vector2(656, 222), Vector2(1050, 222)],
		"shooter": Vector2(295, 228),
		"sentry": Vector2(993, 334),
		"gold": [Vector2(214, 444), Vector2(1038, 470)],
		"green": Vector2(645, 528),
		"walls": [
			[Wall.Kind.CRYSTAL, Vector2(117, 233), 210, 16, PI / 2],
			[Wall.Kind.SOLID, Vector2(402, 340), 224, 20, 0.0],
			[Wall.Kind.SOLID, Vector2(792, 444), 248, 20, 0.0],
			[Wall.Kind.CRYSTAL, Vector2(1120, 560), 170, 16, 0.35],
		],
	},
	7: {
		"name": "BLACK ICE",
		"patrol": [Vector2(373, 388), Vector2(813, 388)],
		"shooter": Vector2(1080, 235),
		"sentry": Vector2(540, 185),
		"gold": [Vector2(206, 248), Vector2(1006, 492)],
		"green": Vector2(584, 498),
		"walls": [
			[Wall.Kind.SOLID, Vector2(313, 390), 268, 20, PI / 2],
			[Wall.Kind.SOLID, Vector2(890, 325), 250, 20, PI / 2],
			[Wall.Kind.CRYSTAL, Vector2(643, 279), 154, 16, 0.0],
			[Wall.Kind.CRYSTAL, Vector2(1200, 238), 144, 16, PI / 2],
		],
	},
	8: {
		"name": "MIRROR FROST",
		"patrol": [Vector2(190, 465), Vector2(494, 465)],
		"shooter": Vector2(958, 486),
		"sentry": Vector2(630, 329),
		"spawns": [Vector2(224, 154), Vector2(1052, 154)],
		"gold": [Vector2(324, 254), Vector2(1045, 333)],
		"green": Vector2(650, 511),
		"walls": [
			[Wall.Kind.CRYSTAL, Vector2(1142, 486), 224, 16, PI / 2],
			[Wall.Kind.CRYSTAL, Vector2(491, 267), 192, 16, -0.43],
			[Wall.Kind.ENERGY, Vector2(761, 390), 194, 14, 0.43],
			[Wall.Kind.SOLID, Vector2(214, 620), 150, 18, 0.2],
		],
	},
	9: {
		"name": "CRYSTAL MAZE",
		"patrol": [Vector2(210, 286), Vector2(715, 286)],
		"shooter": Vector2(1020, 348),
		"sentry": Vector2(780, 515),
		"gold": [Vector2(136, 170), Vector2(1059, 536)],
		"green": Vector2(609, 460),
		"walls": [
			[Wall.Kind.SOLID, Vector2(338, 430), 208, 24, 0.0],
			[Wall.Kind.CRYSTAL, Vector2(668, 394), 183, 24, 0.0],
			[Wall.Kind.CRYSTAL, Vector2(848, 225), 188, 16, PI / 2],
			[Wall.Kind.CRYSTAL, Vector2(1186, 361), 200, 16, PI / 2],
			[Wall.Kind.SOLID, Vector2(1090, 590), 140, 18, -0.4],
		],
	},
	10: {
		"name": "GLACIER BREAK",
		"patrol": [Vector2(275, 235), Vector2(775, 235)],
		"shooter": Vector2(934, 270),
		"sentry": Vector2(678, 487),
		"gold": [Vector2(164, 456), Vector2(1087, 442)],
		"green": Vector2(629, 137),
		"walls": [
			[Wall.Kind.CRYSTAL, Vector2(1128, 231), 254, 17, -0.24],
			[Wall.Kind.SOLID, Vector2(384, 388), 216, 22, -0.30],
			[Wall.Kind.SOLID, Vector2(865, 416), 197, 22, 0.31],
			[Wall.Kind.ENERGY, Vector2(639, 299), 194, 16, 0.0],
		],
	},
	11: {
		"name": "EMBER YARD",
		"patrol": [Vector2(270, 240), Vector2(720, 240)],
		"shooter": Vector2(1000, 250),
		"gold": [Vector2(180, 470), Vector2(1050, 500)],
		"green": Vector2(600, 540),
		"lava": [[Vector2(400, 520), 70.0], [Vector2(820, 170), 60.0]],
		"eruptions": [Vector2(500, 300), Vector2(750, 480), Vector2(180, 220)],
		"walls": [
			[Wall.Kind.SOLID, Vector2(640, 350), 220, 22, 0.0, {"move": Vector2(0, 110), "speed": 1.1, "phase": 0.0}],
			[Wall.Kind.SOLID, Vector2(940, 520), 160, 20, 0.0, {"move": Vector2(-100, 0), "speed": 0.9, "phase": 1.2}],
		],
	},
	12: {
		"name": "CRUCIBLE",
		"patrol": [Vector2(350, 300), Vector2(900, 300)],
		"shooter": Vector2(1100, 380),
		"sentry": Vector2(250, 180),
		"gold": [Vector2(150, 540), Vector2(1080, 150)],
		"green": Vector2(560, 650),
		"lava": [[Vector2(300, 250), 60.0], [Vector2(950, 250), 70.0], [Vector2(650, 560), 60.0]],
		"eruptions": [Vector2(200, 400), Vector2(1000, 560), Vector2(520, 180)],
		"walls": [
			[Wall.Kind.SOLID, Vector2(500, 420), 200, 20, PI / 2, {"move": Vector2(80, 0), "speed": 1.0, "phase": 0.0}],
			[Wall.Kind.SOLID, Vector2(800, 420), 200, 20, PI / 2, {"move": Vector2(-80, 0), "speed": 1.0, "phase": PI}],
			[Wall.Kind.SOLID, Vector2(640, 250), 180, 18, 0.0, {"move": Vector2(0, 60), "speed": 1.3, "phase": 0.5}],
		],
	},
	13: {
		"name": "MAGMA FLOW",
		"patrol": [Vector2(300, 380), Vector2(980, 380)],
		"shooter": Vector2(880, 180),
		"sentry": Vector2(250, 550),
		"gold": [Vector2(1000, 520), Vector2(250, 120)],
		"green": Vector2(560, 600),
		"lava": [[Vector2(700, 560), 70.0], [Vector2(150, 300), 55.0], [Vector2(1050, 350), 60.0]],
		"eruptions": [Vector2(450, 300), Vector2(800, 220), Vector2(1100, 600)],
		"walls": [
			[Wall.Kind.SOLID, Vector2(640, 420), 260, 18, 0.0, {"move": Vector2(160, 0), "speed": 0.8, "phase": 0.0}],
			[Wall.Kind.SOLID, Vector2(400, 200), 180, 18, PI / 2, {"move": Vector2(0, 100), "speed": 1.1, "phase": 1.0}],
			[Wall.Kind.SOLID, Vector2(900, 300), 160, 18, PI / 2, {"move": Vector2(0, -80), "speed": 0.95, "phase": 2.0}],
		],
	},
	14: {
		"name": "FORGE FALLS",
		"patrol": [Vector2(250, 220), Vector2(850, 220)],
		"shooter": Vector2(1030, 450),
		"sentry": Vector2(500, 560),
		"gold": [Vector2(150, 430), Vector2(1100, 160)],
		"green": Vector2(650, 320),
		"lava": [[Vector2(180, 600), 60.0], [Vector2(1080, 600), 60.0], [Vector2(640, 180), 50.0]],
		"eruptions": [Vector2(350, 500), Vector2(950, 500), Vector2(640, 420)],
		"walls": [
			[Wall.Kind.SOLID, Vector2(450, 380), 240, 18, 0.0, {"move": Vector2(0, 120), "speed": 0.85, "phase": 0.0}],
			[Wall.Kind.SOLID, Vector2(800, 380), 240, 18, 0.0, {"move": Vector2(0, -120), "speed": 0.85, "phase": PI}],
			[Wall.Kind.SOLID, Vector2(640, 560), 180, 18, 0.0, {"move": Vector2(80, 0), "speed": 1.2, "phase": 0.5}],
		],
	},
	15: {
		"name": "THE CALDERA",
		"patrol": [Vector2(300, 250), Vector2(980, 250)],
		"shooter": Vector2(700, 120),
		"sentry": Vector2(1050, 550),
		"gold": [Vector2(180, 520), Vector2(1100, 480)],
		"green": Vector2(640, 620),
		"lava": [[Vector2(250, 300), 55.0], [Vector2(1030, 300), 55.0], [Vector2(640, 180), 55.0]],
		"eruptions": [Vector2(500, 600), Vector2(800, 600), Vector2(640, 380), Vector2(350, 480), Vector2(930, 480)],
		"walls": [
			[Wall.Kind.SOLID, Vector2(400, 360), 200, 20, PI / 2, {"move": Vector2(100, 0), "speed": 1.0, "phase": 0.0}],
			[Wall.Kind.SOLID, Vector2(880, 360), 200, 20, PI / 2, {"move": Vector2(-100, 0), "speed": 1.0, "phase": PI}],
			[Wall.Kind.SOLID, Vector2(640, 460), 180, 18, 0.0, {"move": Vector2(0, 80), "speed": 1.2, "phase": 0.7}],
		],
	},
	16: {
		"name": "PHASE GATE",
		"patrol": [Vector2(300, 300), Vector2(800, 300)],
		"shooter": Vector2(1080, 200),
		"sentry": Vector2(200, 560),
		"gold": [Vector2(1000, 520), Vector2(250, 140)],
		"green": Vector2(640, 560),
		"portal_pairs": [[Vector2(400, 150), Vector2(900, 600)], [Vector2(1100, 450), Vector2(180, 250)]],
		"portal_y": 300.0,
		"walls": [
			[Wall.Kind.SOLID, Vector2(500, 420), 180, 18, 0.0, {"shift": 2.4, "offset": 0.0}],
			[Wall.Kind.SOLID, Vector2(800, 420), 180, 18, 0.0, {"shift": 2.4, "offset": 1.2}],
			[Wall.Kind.ENERGY, Vector2(640, 220), 180, 16, 0.0, {"shift": 3.0, "offset": 0.0}],
		],
	},
	17: {
		"name": "PARADOX HALL",
		"patrol": [Vector2(250, 400), Vector2(1000, 400)],
		"shooter": Vector2(640, 160),
		"sentry": Vector2(1050, 530),
		"gold": [Vector2(150, 200), Vector2(1120, 300)],
		"green": Vector2(640, 640),
		"portal_pairs": [[Vector2(520, 120), Vector2(760, 600)], [Vector2(150, 600), Vector2(1120, 120)]],
		"walls": [
			[Wall.Kind.SOLID, Vector2(400, 250), 200, 18, 0.0, {"shift": 2.6, "offset": 0.0}],
			[Wall.Kind.SOLID, Vector2(880, 250), 200, 18, 0.0, {"shift": 2.6, "offset": 1.3}],
			[Wall.Kind.SOLID, Vector2(640, 470), 240, 18, 0.0, {"shift": 3.2, "offset": 0.6}],
			[Wall.Kind.CRYSTAL, Vector2(300, 560), 140, 16, 0.4, {"shift": 2.2, "offset": 0.3}],
		],
	},
	18: {
		"name": "QUBIT CORE",
		"patrol": [Vector2(350, 220), Vector2(850, 220)],
		"shooter": Vector2(1000, 350),
		"sentry": Vector2(300, 520),
		"gold": [Vector2(150, 480), Vector2(1100, 580)],
		"green": Vector2(640, 400),
		"portal_pairs": [[Vector2(560, 120), Vector2(720, 600)], [Vector2(1120, 300), Vector2(160, 600)]],
		"walls": [
			[Wall.Kind.SOLID, Vector2(640, 250), 260, 18, 0.0, {"shift": 2.8, "offset": 0.0}],
			[Wall.Kind.SOLID, Vector2(450, 470), 180, 18, 0.0, {"shift": 2.8, "offset": 1.4}],
			[Wall.Kind.ENERGY, Vector2(830, 470), 180, 16, 0.0, {"shift": 3.4, "offset": 0.7}],
			[Wall.Kind.CRYSTAL, Vector2(200, 180), 150, 16, 0.3, {"shift": 2.4, "offset": 1.1}],
		],
	},
	19: {
		"name": "ENTANGLE GRID",
		"patrol": [Vector2(250, 300), Vector2(950, 300)],
		"shooter": Vector2(640, 150),
		"sentry": Vector2(1050, 550),
		"gold": [Vector2(200, 520), Vector2(1100, 200)],
		"green": Vector2(640, 600),
		"portal_pairs": [[Vector2(300, 150), Vector2(980, 550)], [Vector2(1000, 150), Vector2(280, 550)]],
		"walls": [
			[Wall.Kind.SOLID, Vector2(400, 380), 160, 18, PI / 2, {"shift": 2.5, "offset": 0.0}],
			[Wall.Kind.SOLID, Vector2(880, 380), 160, 18, PI / 2, {"shift": 2.5, "offset": 1.25}],
			[Wall.Kind.SOLID, Vector2(640, 300), 200, 18, 0.0, {"shift": 3.1, "offset": 0.5}],
			[Wall.Kind.ENERGY, Vector2(640, 500), 200, 16, 0.0, {"shift": 2.7, "offset": 1.0}],
		],
	},
	20: {
		"name": "SINGULARITY",
		"patrol": [Vector2(300, 220), Vector2(900, 220)],
		"shooter": Vector2(700, 560),
		"sentry": Vector2(1080, 180),
		"gold": [Vector2(160, 400), Vector2(1120, 480)],
		"green": Vector2(640, 320),
		"portal_pairs": [[Vector2(400, 140), Vector2(880, 620)], [Vector2(1100, 260), Vector2(180, 620)]],
		"portal_y": 400.0,
		"walls": [
			[Wall.Kind.SOLID, Vector2(500, 360), 200, 18, 0.0, {"shift": 2.6, "offset": 0.0}],
			[Wall.Kind.SOLID, Vector2(780, 360), 200, 18, 0.0, {"shift": 2.6, "offset": 1.3}],
			[Wall.Kind.SOLID, Vector2(640, 480), 220, 18, 0.0, {"shift": 3.0, "offset": 0.6}],
			[Wall.Kind.ENERGY, Vector2(300, 550), 160, 16, 0.4, {"shift": 2.4, "offset": 1.0}],
			[Wall.Kind.CRYSTAL, Vector2(1000, 550), 160, 16, -0.3, {"shift": 2.2, "offset": 0.2}],
		],
	},
}


static func world_index_for(level: int) -> int:
	return clampi((level - 1) / LEVELS_PER_WORLD, 0, WORLD_COUNT - 1)


static func world_for(level: int) -> Dictionary:
	return WORLDS[world_index_for(level)]


static func first_level_of_world(index: int) -> int:
	return index * LEVELS_PER_WORLD + 1
