extends GdUnitTestSuite

# Verifies the Sprites helper. Coordinates come from the InitX() functions in
# the Monkey 2 source — see actors/Sprites.gd comments for the cross-references.


func test_atlas_loaded() -> void:
	assert_object(Sprites.ATLAS).is_not_null()
	# Atlas dimensions per the source PNG (608x512 at 4-bit indexed).
	assert_int(Sprites.ATLAS.get_width()).is_equal(608)
	assert_int(Sprites.ATLAS.get_height()).is_equal(512)


# --- grab_image -----------------------------------------------------------

func test_grab_image_returns_atlas_texture_with_correct_region() -> void:
	var tex := Sprites.grab_image(44, 27, 30, 12)
	assert_object(tex).is_instanceof(AtlasTexture)
	assert_object(tex.atlas).is_same(Sprites.ATLAS)
	assert_vector(tex.region.position).is_equal_approx(Vector2(44, 27), Vector2(0.001, 0.001))
	assert_vector(tex.region.size).is_equal_approx(Vector2(30, 12), Vector2(0.001, 0.001))


# --- grab_anim ------------------------------------------------------------

func test_grab_anim_returns_count_frames() -> void:
	var anim := Sprites.grab_anim(204, 169, 18, 16, 4, 60)
	assert_int(anim.size()).is_equal(4)


func test_grab_anim_frames_step_by_pitch() -> void:
	# Source GrabAnim: frame i at (x + i*pitch, y) with size (w, h).
	var anim := Sprites.grab_anim(204, 169, 18, 16, 4, 60)
	assert_float(anim[0].region.position.x).is_equal_approx(204.0, 0.001)
	assert_float(anim[1].region.position.x).is_equal_approx(264.0, 0.001)
	assert_float(anim[2].region.position.x).is_equal_approx(324.0, 0.001)
	assert_float(anim[3].region.position.x).is_equal_approx(384.0, 0.001)


# --- Per-actor anim arity matches source GrabAnim count ------------------

func test_player_anim_has_1_frame() -> void:
	assert_int(Sprites.PLAYER_ANIM.size()).is_equal(1)


func test_humanoid_anim_has_2_frames() -> void:
	# Source humanoid.monkey2: GrabAnim(164, 1, 6, 16, 2, 36)
	assert_int(Sprites.HUMANOID_ANIM.size()).is_equal(2)


func test_lander_anim_has_4_frames() -> void:
	assert_int(Sprites.LANDER_ANIM.size()).is_equal(4)


func test_mutant_anim_has_1_frame() -> void:
	assert_int(Sprites.MUTANT_ANIM.size()).is_equal(1)


func test_bomber_anim_has_4_frames() -> void:
	assert_int(Sprites.BOMBER_ANIM.size()).is_equal(4)


func test_baiter_anim_has_4_frames() -> void:
	assert_int(Sprites.BAITER_ANIM.size()).is_equal(4)


func test_pod_anim_has_1_frame() -> void:
	assert_int(Sprites.POD_ANIM.size()).is_equal(1)


func test_swarmer_anim_has_1_frame() -> void:
	assert_int(Sprites.SWARMER_ANIM.size()).is_equal(1)


func test_bullet_anim_has_1_frame() -> void:
	assert_int(Sprites.BULLET_ANIM.size()).is_equal(1)


func test_bomb_anim_has_2_frames() -> void:
	assert_int(Sprites.BOMB_ANIM.size()).is_equal(2)


func test_bonus_anim_has_1_frame() -> void:
	assert_int(Sprites.BONUS_ANIM.size()).is_equal(1)


# --- Sprite dimensions match Actor subclass sprite_size ------------------

func test_player_anim_frame_dimensions() -> void:
	# Player.gd: sprite_size = Vector2(30, 12). Source assets.monkey2: GrabAnim(44, 27, 30, 12).
	assert_vector(Sprites.PLAYER_ANIM[0].region.size).is_equal_approx(Vector2(30, 12), Vector2(0.001, 0.001))


func test_lander_anim_frame_dimensions() -> void:
	assert_vector(Sprites.LANDER_ANIM[0].region.size).is_equal_approx(Vector2(18, 16), Vector2(0.001, 0.001))
