extends GdUnitTestSuite

# Verifies the mountain heightmap generator ported from planet.monkey2:18-48.
# The original uses a constrained random walk in [y0, y1] = [PlanetHeight-160, PlanetHeight-16]
# with a seam-smoothing tail across the last 160 columns.
#
# Mountains[x] = y - 1, so values live in [y0-1, y1-1] = [299, 443] given PlanetHeight=460.

const Y0_MINUS_1: int = World.PLANET_HEIGHT - 160 - 1   # 299
const Y1_MINUS_1: int = World.PLANET_HEIGHT - 16 - 1    # 443


func test_mountains_size_equals_planet_width() -> void:
	var m := Planet.generate_mountains()
	assert_int(m.size()).is_equal(World.PLANET_WIDTH)


func test_all_values_within_band() -> void:
	var m := Planet.generate_mountains()
	var min_v: float = m[0]
	var max_v: float = m[0]
	for v in m:
		if v < min_v: min_v = v
		if v > max_v: max_v = v
	assert_float(min_v).is_greater_equal(float(Y0_MINUS_1))
	assert_float(max_v).is_less_equal(float(Y1_MINUS_1))


func test_seam_is_smooth() -> void:
	# Per source: tail loop ramps y back up to y1, so Mountains[0] and Mountains[PlanetWidth-1]
	# both end at y1-1 = 443.
	var m := Planet.generate_mountains()
	assert_float(m[0]).is_equal_approx(float(Y1_MINUS_1), 0.001)
	assert_float(m[World.PLANET_WIDTH - 1]).is_equal_approx(float(Y1_MINUS_1), 0.001)


func test_generation_is_deterministic_with_seed() -> void:
	seed(42)
	var a := Planet.generate_mountains()
	seed(42)
	var b := Planet.generate_mountains()
	assert_int(a.size()).is_equal(b.size())
	for i in range(a.size()):
		assert_float(a[i]).is_equal(b[i])


func test_neighbors_differ_by_at_most_one() -> void:
	# Random walk takes dy of +/-1 per step (with bounce). Adjacent cells differ by exactly 1 or 0
	# (0 happens if the random check flips dy after the assignment).
	var m := Planet.generate_mountains()
	for i in range(1, m.size()):
		var d: float = abs(m[i] - m[i - 1])
		assert_float(d).is_less_equal(1.0)
