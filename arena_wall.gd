extends RefCounted

enum Kind { SOLID, RICOCHET, ENERGY, CRYSTAL }

# `home` is the authored position. `center` moves for sliding plates and shifting walls.
# An unobstructed wall rests at `home` and reports `present`.
var home: Vector2
var center: Vector2
var size: Vector2
var angle: float
var kind: Kind
var present := true
var closing := 0.0


func _init(at: Vector2, dimensions: Vector2, rotation: float, material: Kind) -> void:
	home = at
	center = at
	size = dimensions
	angle = rotation
	kind = material


# Resets motion so each round and each replay starts from the authored layout.
func relax() -> void:
	center = home
	present = true
	closing = 0.0


func contains(point: Vector2, margin: float) -> bool:
	if not present:
		return false
	var local := (point - center).rotated(-angle).abs()
	var bounds := size * 0.5 + Vector2.ONE * margin
	return local.x < bounds.x and local.y < bounds.y


# The xy components are the impact normal and z is the fraction along the segment.
func impact(from: Vector2, to: Vector2, margin: float) -> Vector3:
	if not present:
		return Vector3(0, 0, INF)
	var start := (from - center).rotated(-angle)
	var motion := (to - from).rotated(-angle)
	var bounds := size * 0.5 + Vector2.ONE * margin
	var enter := -INF
	var leave := 1.0
	var normal := Vector2.ZERO
	for axis in 2:
		if is_zero_approx(motion[axis]):
			if absf(start[axis]) > bounds[axis]:
				return Vector3(0, 0, INF)
			continue
		var side := signf(motion[axis])
		var near := (-side * bounds[axis] - start[axis]) / motion[axis]
		var far := (side * bounds[axis] - start[axis]) / motion[axis]
		if near > enter:
			enter = near
			normal = Vector2.ZERO
			normal[axis] = -side
		leave = minf(leave, far)
	if enter < 0.0 or enter > leave:
		return Vector3(0, 0, INF)
	normal = normal.rotated(angle)
	return Vector3(normal.x, normal.y, enter)
