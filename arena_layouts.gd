extends RefCounted

const Wall = preload("res://arena_wall.gd")
const LAST_LEVEL := 10

# Wall entries contain kind, center, length, thickness, and rotation in radians.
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
		"bank_target": Vector2(911, 251),
		"walls": [
			[Wall.Kind.SOLID, Vector2(449, 364), 152, 24, 0.0],
			[Wall.Kind.ENERGY, Vector2(730, 424), 129, 16, 0.0],
			[Wall.Kind.RICOCHET, Vector2(932, 246), 132, 17, -0.42],
		],
	},
	6: {
		"name": "THE SWITCHBACK",
		"patrol": [Vector2(656, 222), Vector2(1050, 222)],
		"shooter": Vector2(295, 228),
		"gold": [Vector2(214, 444), Vector2(1038, 470)],
		"green": Vector2(645, 528),
		"walls": [
			[Wall.Kind.RICOCHET, Vector2(117, 233), 210, 16, PI / 2],
			[Wall.Kind.SOLID, Vector2(402, 340), 224, 20, 0.0],
			[Wall.Kind.SOLID, Vector2(792, 444), 248, 20, 0.0],
		],
	},
	7: {
		"name": "SLALOM",
		"patrol": [Vector2(373, 388), Vector2(813, 388)],
		"shooter": Vector2(1080, 235),
		"sentry": Vector2(540, 185),
		"gold": [Vector2(206, 248), Vector2(1006, 492)],
		"green": Vector2(584, 498),
		"walls": [
			[Wall.Kind.SOLID, Vector2(313, 390), 268, 20, PI / 2],
			[Wall.Kind.SOLID, Vector2(890, 325), 250, 20, PI / 2],
			[Wall.Kind.ENERGY, Vector2(643, 279), 154, 16, 0.0],
			[Wall.Kind.RICOCHET, Vector2(1200, 238), 144, 16, PI / 2],
		],
	},
	8: {
		"name": "MIRROR RUN",
		"patrol": [Vector2(190, 465), Vector2(494, 465)],
		"shooter": Vector2(958, 486),
		"sentry": Vector2(630, 329),
		"spawns": [Vector2(224, 154), Vector2(1052, 154)],
		"gold": [Vector2(324, 254), Vector2(1045, 333)],
		"green": Vector2(650, 511),
		"portal_y": 302.0,
		"walls": [
			[Wall.Kind.RICOCHET, Vector2(1142, 486), 224, 16, PI / 2],
			[Wall.Kind.RICOCHET, Vector2(491, 267), 192, 16, -0.43],
			[Wall.Kind.ENERGY, Vector2(761, 390), 194, 14, 0.43],
		],
	},
	9: {
		"name": "THE GAUNTLET",
		"patrol": [Vector2(210, 286), Vector2(715, 286)],
		"shooter": Vector2(1020, 348),
		"sentry": Vector2(780, 515),
		"gold": [Vector2(136, 170), Vector2(1059, 536)],
		"green": Vector2(609, 460),
		"walls": [
			[Wall.Kind.SOLID, Vector2(338, 430), 208, 24, 0.0],
			[Wall.Kind.SOLID, Vector2(668, 394), 183, 24, 0.0],
			[Wall.Kind.ENERGY, Vector2(848, 225), 188, 16, PI / 2],
			[Wall.Kind.RICOCHET, Vector2(1186, 361), 200, 16, PI / 2],
		],
	},
	10: {
		"name": "THE FINAL CIRCUIT",
		"patrol": [Vector2(275, 235), Vector2(775, 235)],
		"shooter": Vector2(934, 270),
		"sentry": Vector2(678, 487),
		"gold": [Vector2(164, 456), Vector2(1087, 442)],
		"green": Vector2(629, 137),
		"portal_y": 473.0,
		"walls": [
			[Wall.Kind.RICOCHET, Vector2(1128, 231), 254, 17, -0.24],
			[Wall.Kind.SOLID, Vector2(384, 388), 216, 22, -0.30],
			[Wall.Kind.SOLID, Vector2(865, 416), 197, 22, 0.31],
			[Wall.Kind.ENERGY, Vector2(639, 299), 194, 16, 0.0],
		],
	},
}
