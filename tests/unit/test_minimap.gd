extends GdUnitTestSuite

# Verifies the Minimap (Scanner) coordinate math per actor.monkey2:365-385 and
# planet.monkey2:65-72. Pure-logic tests; the actual rendering is covered by
# tests/playtest/playtest_minimap.gd.


func before_test() -> void:
	GameState.scroll_x = 0.0


# --- Planet-X → Scanner-X (blips) ---------------------------------------
# Source: x := ScannerX(actor.position.x) * sx, where sx = SCANNER_WIDTH/PLANET_WIDTH.

func test_blip_x_at_left_edge_when_actor_at_scroll_origin() -> void:
	GameState.scroll_x = 1000.0
	# An actor at planet_x = 1000 has scanner_x = wrap(1000 - 1000) = 0.
	# Scanner pixel = 0 * (640/3680) = 0.
	assert_float(Minimap.planet_to_scanner_x(1000.0)).is_equal_approx(0.0, 0.001)


func test_blip_x_at_right_edge_when_actor_at_scroll_plus_planet_width() -> void:
	GameState.scroll_x = 1000.0
	# planet_x = 1000 + (PLANET_WIDTH - 1) ≈ at the cylindrical seam.
	# scanner_x = wrap(1000 + 3679 - 1000) = 3679. Pixel = 3679 * 640/3680 ≈ 639.83.
	assert_float(Minimap.planet_to_scanner_x(1000.0 + 3679.0)).is_equal_approx(639.83, 0.1)


func test_blip_x_wraps_with_scroll() -> void:
	# When scroll is past the seam, blips on the other side of the planet map to lower x.
	GameState.scroll_x = 3000.0
	# planet_x = 100 → wrap(100 - 3000) = wrap(-2900) = 780. Scanner = 780 * 640/3680 ≈ 135.65.
	assert_float(Minimap.planet_to_scanner_x(100.0)).is_equal_approx(135.65, 0.1)


# --- Actor-Y → Scanner-Y (blips) ----------------------------------------
# Source: y := actor.position.y * sy, where sy = SCANNER_HEIGHT/PLANET_HEIGHT.

func test_blip_y_at_top_when_actor_at_play_area_top() -> void:
	assert_float(Minimap.planet_to_scanner_y(0.0)).is_equal_approx(0.0, 0.001)


func test_blip_y_at_bottom_when_actor_at_play_area_bottom() -> void:
	# y = PLANET_HEIGHT = 460 → scanner = 460 * 80/460 = 80.
	assert_float(Minimap.planet_to_scanner_y(460.0)).is_equal_approx(80.0, 0.001)


func test_blip_y_scales_linearly() -> void:
	# y = 230 (half) → scanner = 40 (half of 80).
	assert_float(Minimap.planet_to_scanner_y(230.0)).is_equal_approx(40.0, 0.1)


# --- Mountain rendering math --------------------------------------------
# Source: mini-mountains pre-rendered as pixmap, then drawn at -scroll_x*scale.
# Our port renders live every frame — at each scanner pixel x, sample
# mountains[wrap(scroll_x + x * PLANET_WIDTH/SCANNER_WIDTH)] and scale y.

func test_mountain_sample_planet_x_for_scanner_pixel() -> void:
	# At scanner_pixel = 0 and scroll_x = 100, sampled planet_x = wrap(100 + 0 * step) = 100.
	GameState.scroll_x = 100.0
	assert_float(Minimap.scanner_to_planet_x(0)).is_equal_approx(100.0, 0.001)


func test_mountain_sample_steps_evenly_across_scanner() -> void:
	# Step = PLANET_WIDTH / SCANNER_WIDTH = 3680/640 = 5.75.
	GameState.scroll_x = 0.0
	var step_size: float = float(World.PLANET_WIDTH) / float(World.SCANNER_WIDTH)
	assert_float(Minimap.scanner_to_planet_x(1) - Minimap.scanner_to_planet_x(0)) \
		.is_equal_approx(step_size, 0.001)


# --- View-indicator rectangle (Defender-fidelity arcade overlay) --------
# Source: docs/vendor/defender-arcade.md §1.2. The indicator marks the
# visible playfield band inside the wider look-ahead scanner view. In our
# scroll-relative scanner, the bounding rectangle is INVARIANT in scanner
# coordinates — always at pixels [~236.5, ~403.5], 167 wide. The scanner
# content (mountains/blips) scrolls under it as the player moves.
# Rendered as two open brackets (top + bottom edges with short vertical stubs
# at the ends), per Minimap._draw_view_indicator; the rect returned here is
# the logical bounding box.
# Expected width  = VIEW_WIDTH * SCANNER_WIDTH / PLANET_WIDTH  ≈ 166.96 px.
# Expected left   = VIEW_X    * SCANNER_WIDTH / PLANET_WIDTH  ≈ 236.52 px.

func test_view_indicator_bounding_rect_centered_in_scanner() -> void:
	var r: Rect2 = Minimap.view_indicator_rect()
	assert_float(r.position.x).is_between(236.0, 237.0)
	assert_float(r.size.x).is_between(166.0, 168.0)
	assert_float(r.size.y).is_equal_approx(float(World.SCANNER_HEIGHT), 0.001)


func test_view_indicator_does_not_depend_on_scroll_x() -> void:
	# The bounding box is a constant — depends only on World.* constants
	# (VIEW_X, VIEW_WIDTH, SCANNER_WIDTH, PLANET_WIDTH). Calling with any
	# GameState.scroll_x must yield the same result.
	var r0: Rect2 = Minimap.view_indicator_rect()
	GameState.scroll_x = 1000.0
	var r1: Rect2 = Minimap.view_indicator_rect()
	GameState.scroll_x = float(World.PLANET_WIDTH) - 100.0
	var r2: Rect2 = Minimap.view_indicator_rect()
	assert_float(r1.position.x).is_equal_approx(r0.position.x, 0.001)
	assert_float(r1.size.x).is_equal_approx(r0.size.x, 0.001)
	assert_float(r2.position.x).is_equal_approx(r0.position.x, 0.001)
	assert_float(r2.size.x).is_equal_approx(r0.size.x, 0.001)
