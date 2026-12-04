extends RefCounted
const RANGE := 55.0

static func ground_hit(ray_origin: Vector3, ray_direction: Vector3, land: Callable, water_y: float) -> Vector3:
	# Intersect actual height samples, not a sea-level plane: otherwise allied
	# banks and hilly background read as if the cursor were sliding under them.
	var prev := ray_origin
	for i in range(1,45):
		var probe := ray_origin+ray_direction*(float(i)*2.0)
		var ground := maxf(water_y,float(land.call(probe.x,probe.z)))
		if probe.y<=ground:
			var lo := prev
			var hi := probe
			for refine in 7:
				var mid := lo.lerp(hi,.5)
				if mid.y>maxf(water_y,float(land.call(mid.x,mid.z))):
					lo = mid
				else:
					hi = mid
			return hi
		prev = probe
	return Vector3.INF

static func in_range(origin: Vector3, hit: Vector3) -> bool:
	return hit.is_finite() and origin.distance_squared_to(hit)<=RANGE*RANGE
