extends GdUnitTestSuite

# Verifies that every gameplay action has a gamepad binding in addition to
# its keyboard binding. We assert by checking the InputMap action's events
# list for at least one InputEventJoypadButton.


const _ACTIONS_REQUIRING_GAMEPAD: Array[StringName] = [
	&"thrust", &"reverse", &"fire",
	&"pitch_up", &"pitch_down",
	&"start_game", &"pause", &"fullscreen",
]


func test_every_action_has_a_gamepad_binding() -> void:
	for action in _ACTIONS_REQUIRING_GAMEPAD:
		var events := InputMap.action_get_events(action)
		var has_joypad: bool = false
		for ev in events:
			if ev is InputEventJoypadButton:
				has_joypad = true
				break
		assert_bool(has_joypad).is_true()


func test_pause_bound_to_start_button() -> void:
	# Standard gamepad mapping: Start (button 6) doubles as start_game on the title
	# and as pause during gameplay.
	var events := InputMap.action_get_events(&"pause")
	var start_button_found: bool = false
	for ev in events:
		if ev is InputEventJoypadButton and ev.button_index == 6:
			start_button_found = true
			break
	assert_bool(start_button_found).is_true()


func test_fullscreen_bound_to_f_and_select_button() -> void:
	# Fullscreen toggle: F key + gamepad Select/View (button_index 4). Chosen so it
	# doesn't conflict with the browser's own F11 binding for browser-chrome fullscreen.
	var events := InputMap.action_get_events(&"fullscreen")
	var f_key_found: bool = false
	var select_button_found: bool = false
	for ev in events:
		if ev is InputEventKey and ev.physical_keycode == KEY_F:
			f_key_found = true
		if ev is InputEventJoypadButton and ev.button_index == 4:
			select_button_found = true
	assert_bool(f_key_found).is_true()
	assert_bool(select_button_found).is_true()
