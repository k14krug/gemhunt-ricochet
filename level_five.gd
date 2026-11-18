extends "res://level_one.gd"

const PORTAL_Y := 354.0
const ENTRANCES := [Vector2(28, PORTAL_Y), Vector2(1252, PORTAL_Y)]
const EXITS := [Vector2(85, PORTAL_Y), Vector2(1195, PORTAL_Y)]


func _configure_arena() -> void:
	level_number = 5
	level_name = "PORTAL CIRCUIT"
	spawn_points.assign([Vector2(225, 467), Vector2(831, 354)])
	patrol_start = Vector2(302, 251)
	patrol_end = Vector2(492, 251)
	shooter = Vector2(774, 196)
	sentry = Vector2(978, 475)
	green_home = Vector2(594, 194)
	initial_gold.assign([Vector2(418, 221), Vector2(911, 352)])
	gold_spots.assign([
		Vector2(119, 167), Vector2(110, 359), Vector2(119, 515), Vector2(224, 562),
		Vector2(314, 121), Vector2(425, 126), Vector2(435, 494), Vector2(524, 558),
		Vector2(649, 128), Vector2(658, 507), Vector2(742, 311), Vector2(797, 582),
		Vector2(911, 352), Vector2(987, 124), Vector2(1097, 582), Vector2(1150, 332)
	])
	portals.assign(ENTRANCES)
	portal_exits.assign(EXITS)
	walls.assign([
		Wall.new(Vector2(449, 364), Vector2(152, 24), 0.0, Wall.Kind.SOLID),
		Wall.new(Vector2(730, 424), Vector2(129, 16), 0.0, Wall.Kind.ENERGY),
		Wall.new(Vector2(932, 246), Vector2(132, 17), -0.42, Wall.Kind.RICOCHET)
	])
	# This shallow bank sends the shell across the upper-right lane.
	bank_aim = shooter.direction_to(walls[2].center + Vector2(-21, 5))
