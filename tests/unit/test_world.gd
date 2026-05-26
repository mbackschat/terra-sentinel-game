extends GdUnitTestSuite

# Verifies the cylindrical coordinate helpers ported from game.monkey2:55-92.
# All values are derived from the source constants:
#   WindowWidth=960, ScannerHeight=80, ScannerWidth=640,
#   PlanetHeight=460, PlanetWidth=3680, ViewWidth=960, ViewX=1360.


func before_test() -> void:
	GameState.scroll_x = 0.0


# --- Constants -----------------------------------------------------------

func test_constants_match_monkey2_source() -> void:
	assert_int(World.WINDOW_WIDTH).is_equal(960)
	assert_int(World.WINDOW_HEIGHT).is_equal(540)
	assert_int(World.SCANNER_HEIGHT).is_equal(80)
	assert_int(World.SCANNER_WIDTH).is_equal(640)
	assert_int(World.PLANET_HEIGHT).is_equal(460)
	assert_int(World.PLANET_WIDTH).is_equal(3680)
	assert_int(World.VIEW_WIDTH).is_equal(960)
	assert_int(World.VIEW_HEIGHT).is_equal(460)
	assert_int(World.VIEW_X).is_equal(1360)


# --- wrap_x --------------------------------------------------------------

func test_wrap_x_inside_range_returns_unchanged() -> void:
	assert_float(World.wrap_x(0.0)).is_equal_approx(0.0, 0.001)
	assert_float(World.wrap_x(100.0)).is_equal_approx(100.0, 0.001)
	assert_float(World.wrap_x(3679.0)).is_equal_approx(3679.0, 0.001)


func test_wrap_x_below_zero_wraps_forward() -> void:
	assert_float(World.wrap_x(-10.0)).is_equal_approx(3670.0, 0.001)
	assert_float(World.wrap_x(-1.0)).is_equal_approx(3679.0, 0.001)


func test_wrap_x_at_or_above_planet_width_wraps_back() -> void:
	assert_float(World.wrap_x(3680.0)).is_equal_approx(0.0, 0.001)
	assert_float(World.wrap_x(3681.0)).is_equal_approx(1.0, 0.001)


# --- delta_x --------------------------------------------------------------

func test_delta_x_zero_for_same_point() -> void:
	assert_float(World.delta_x(100.0, 100.0)).is_equal_approx(0.0, 0.001)


func test_delta_x_short_path_within_half_planet() -> void:
	assert_float(World.delta_x(0.0, 100.0)).is_equal_approx(100.0, 0.001)
	assert_float(World.delta_x(100.0, 0.0)).is_equal_approx(-100.0, 0.001)


func test_delta_x_wraps_when_long_way_round() -> void:
	# 10 -> 3670 is short -20 across the seam, not +3660
	assert_float(World.delta_x(10.0, 3670.0)).is_equal_approx(-20.0, 0.001)
	# 3670 -> 10 is short +20
	assert_float(World.delta_x(3670.0, 10.0)).is_equal_approx(20.0, 0.001)


func test_delta_x_at_half_planet_boundary() -> void:
	# t == PlanetWidth/2 should subtract PlanetWidth per source
	assert_float(World.delta_x(0.0, 1840.0)).is_equal_approx(-1840.0, 0.001)


# --- scanner_x, render_x, planet_x ---------------------------------------

func test_scanner_x_with_zero_scroll() -> void:
	assert_float(World.scanner_x(100.0)).is_equal_approx(100.0, 0.001)


func test_scanner_x_with_nonzero_scroll() -> void:
	GameState.scroll_x = 50.0
	assert_float(World.scanner_x(100.0)).is_equal_approx(50.0, 0.001)


func test_scanner_x_wraps_when_scroll_pushes_negative() -> void:
	GameState.scroll_x = 100.0
	assert_float(World.scanner_x(50.0)).is_equal_approx(3630.0, 0.001)


func test_render_x_is_scanner_minus_view_x() -> void:
	# ViewX = 1360. With scroll=0, render_x(1360) should be 0.
	assert_float(World.render_x(1360.0)).is_equal_approx(0.0, 0.001)


func test_planet_x_is_inverse_of_render_x() -> void:
	# Round-trip identity for a render-space pixel.
	for rx in [0, 100, 500, 959]:
		var px := World.planet_x(float(rx))
		assert_float(World.render_x(px)).is_equal_approx(float(rx), 0.001)


func test_planet_x_with_scroll() -> void:
	GameState.scroll_x = 200.0
	# planet_x(0) = wrap(scroll_x + ViewX + 0) = wrap(1560) = 1560
	assert_float(World.planet_x(0.0)).is_equal_approx(1560.0, 0.001)
