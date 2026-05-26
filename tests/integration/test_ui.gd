extends GdUnitTestSuite

# Smoke tests for TitleScreen + DialogOverlay. UI visual correctness is verified
# by manual playtest (per CLAUDE.md "manual playtest is a hard gate"), but the
# wiring — signal emission, fade timer, visibility toggles — can be unit-tested.


# --- TitleScreen --------------------------------------------------------

func test_title_screen_instantiates() -> void:
	# Load the .tscn rather than calling .new() — TitleScreen.gd has
	# `@onready var content = $Content` which requires the scene's Content
	# child node to exist (only the .tscn provides it).
	var scene := load("res://ui/TitleScreen.tscn") as PackedScene
	var t := scene.instantiate() as TitleScreen
	add_child(t)
	auto_free(t)
	assert_object(t).is_not_null()


# TitleScreen no longer owns input handling — Main polls Input.is_action_pressed
# in its _physics_process state machine. The end-to-end title-to-play behavior is
# covered by tests/playtest/playtest_title_flow.gd, which loads Main.tscn and
# drives a real input via GdUnit4's SceneRunner.


# --- DialogOverlay ------------------------------------------------------

func _make_dialog() -> DialogOverlay:
	# Instantiate from the scene so the child ColorRect + Label exist.
	var scene := load("res://ui/DialogOverlay.tscn") as PackedScene
	var d := scene.instantiate() as DialogOverlay
	add_child(d)
	auto_free(d)
	return d


func test_dialog_starts_hidden() -> void:
	var d := _make_dialog()
	assert_bool(d.visible).is_false()


func test_dialog_show_sets_text_and_starts_timer() -> void:
	var d := _make_dialog()
	d.show_dialog("WAVE 3 COMPLETE", 200)
	assert_bool(d.visible).is_true()
	assert_str(d.text_label.text).is_equal("WAVE 3 COMPLETE")
	assert_int(d.timer).is_equal(200)


func test_dialog_background_starts_transparent() -> void:
	var d := _make_dialog()
	d.show_dialog("X", 200)
	# Per source: alpha = 1 - dialogTimer, where dialogTimer starts at 1.0.
	# So alpha = 0 at start.
	assert_float(d.background.color.a).is_equal_approx(0.0, 0.01)


func test_dialog_background_fades_in_over_duration() -> void:
	# Source fade: alpha goes from 0 → 1 across the 200-tick lifetime.
	var d := _make_dialog()
	d.show_dialog("X", 10)   # short duration for fast test
	for i in 5:
		d.tick()
	# Halfway through: alpha around 0.5
	assert_float(d.background.color.a).is_between(0.4, 0.6)


func test_dialog_emits_expired_when_timer_hits_zero() -> void:
	var d := _make_dialog()
	d.show_dialog("X", 5)
	var fired := [false]
	d.expired.connect(func(): fired[0] = true)
	for i in 6:
		d.tick()
	assert_bool(fired[0]).is_true()
	assert_bool(d.visible).is_false()
