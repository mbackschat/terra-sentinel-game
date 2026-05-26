extends GdUnitTestSuite

# Camera/rendering tier — pins the visual contract for the player anchor.
# Added 2026-05-25 after the Step 7 playtest revealed three visual bugs that
# the logic/FSM tests missed. See migration doc §6 (corrected) and CLAUDE.md.
#
# The camera is NOT a Camera2D child of the Player. It's a sibling positioned
# manually each tick so:
#   - The player anchors at screen x = player.render_x (≈144 from left when facing right)
#   - The camera Y is locked at the *playfield* centre, NOT the viewport centre,
#     so the playfield occupies the screen band below the scanner without overlap.
#     World Y=0 (top of playfield) maps to screen Y=SCANNER_HEIGHT.


func _camera_x(player_x: float, render_x: float) -> float:
	# Mirror of Main._update_camera(): camera world x = player.x - render_x + VIEW_WIDTH/2
	return player_x - render_x + float(World.VIEW_WIDTH) * 0.5


# --- X anchor -----------------------------------------------------------

func test_camera_anchors_player_at_render_x_when_facing_right() -> void:
	# Player at world x=1840, render_x=144 → camera at 1840-144+480 = 2176.
	# Player appears at screen x = 1840 - (camera_x - 480) = 1840 - 1696 = 144. ✓
	var cam_x := _camera_x(1840.0, 144.0)
	assert_float(cam_x).is_equal_approx(2176.0, 0.001)
	# Verify player's resulting screen position
	var player_screen_x := 1840.0 - (cam_x - 480.0)
	assert_float(player_screen_x).is_equal_approx(144.0, 0.001)


func test_camera_anchors_player_at_render_x_when_facing_left() -> void:
	# Facing left: render_x is in the right half (VIEW_WIDTH - 144 = 816).
	var cam_x := _camera_x(1840.0, 816.0)
	var player_screen_x := 1840.0 - (cam_x - 480.0)
	assert_float(player_screen_x).is_equal_approx(816.0, 0.001)


func test_camera_x_tracks_player_x_minus_render_x() -> void:
	# Move player by +60 world units while render_x stays the same → camera moves by +60.
	var before := _camera_x(1840.0, 144.0)
	var after := _camera_x(1900.0, 144.0)
	assert_float(after - before).is_equal_approx(60.0, 0.001)


func test_camera_x_compensates_when_render_x_drifts_forward() -> void:
	# As the player accelerates, render_x drifts from 144 toward 304. Camera should
	# move forward by less than the player so the visible-on-screen position changes.
	var pos: float = 1840.0
	var cam_at_idle := _camera_x(pos, 144.0)
	var cam_at_accel := _camera_x(pos, 200.0)   # render_x drifted forward 56
	# Camera world x decreases (moves "back" in world) so the player visibly shifts right on screen.
	assert_float(cam_at_accel).is_less(cam_at_idle)


# --- Y lock -------------------------------------------------------------

func _camera_y() -> float:
	# Mirror of Main._update_camera(): camera world y = VIEW_HEIGHT/2 - SCANNER_HEIGHT/2.
	return float(World.VIEW_HEIGHT) * 0.5 - float(World.SCANNER_HEIGHT) * 0.5


func test_camera_y_is_locked_at_playfield_centre_not_viewport_centre() -> void:
	# Playfield (height = VIEW_HEIGHT = 460) sits below scanner (SCANNER_HEIGHT = 80)
	# in a WINDOW_HEIGHT=540 viewport. Camera Y must put the playfield centre at the
	# screen-Y midpoint of the band below the scanner, i.e. screen Y = 310.
	# screen_y(world_y=230) = 230 - cam_y + 270 → 310 when cam_y = 190.
	var cam_y := _camera_y()
	assert_float(cam_y).is_equal_approx(190.0, 0.001)


func test_world_y_zero_maps_to_screen_y_scanner_height() -> void:
	# The actual contract: the top of the playfield must sit immediately under the scanner.
	# screen_y(world_y) = world_y - cam_y + WINDOW_HEIGHT/2.
	var cam_y := _camera_y()
	var screen_y_at_world_top: float = 0.0 - cam_y + float(World.WINDOW_HEIGHT) * 0.5
	assert_float(screen_y_at_world_top).is_equal_approx(float(World.SCANNER_HEIGHT), 0.001)


func test_world_y_bottom_maps_to_screen_y_window_bottom() -> void:
	# And the bottom of the playfield must reach the bottom of the viewport (no dead band).
	var cam_y := _camera_y()
	var screen_y_at_world_bottom: float = \
		float(World.VIEW_HEIGHT) - cam_y + float(World.WINDOW_HEIGHT) * 0.5
	assert_float(screen_y_at_world_bottom).is_equal_approx(float(World.WINDOW_HEIGHT), 0.001)


# --- Visible window ------------------------------------------------------

func test_visible_world_window_is_one_viewport_wide() -> void:
	# With camera at (cam_x, cam_y), visible rect is (cam_x±480, cam_y±270) for a 960×540 viewport.
	# Y range: cam_y - 270 to cam_y + 270 = -80 to 460 → so world Y=[0, 460] occupies
	# screen Y=[80, 540], leaving the top 80px empty for the scanner overlay.
	assert_int(World.VIEW_WIDTH).is_equal(960)
	assert_int(World.WINDOW_HEIGHT).is_equal(540)
	assert_int(World.VIEW_HEIGHT).is_equal(460)
	assert_int(World.SCANNER_HEIGHT).is_equal(80)
	# Top of visible world should be at -SCANNER_HEIGHT (world coords), bottom at VIEW_HEIGHT.
	var cam_y := _camera_y()
	var visible_top: float = cam_y - float(World.WINDOW_HEIGHT) * 0.5
	var visible_bottom: float = cam_y + float(World.WINDOW_HEIGHT) * 0.5
	assert_float(visible_top).is_equal_approx(-float(World.SCANNER_HEIGHT), 0.001)
	assert_float(visible_bottom).is_equal_approx(float(World.VIEW_HEIGHT), 0.001)
