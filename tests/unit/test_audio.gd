extends GdUnitTestSuite

# Verifies the audio scaffold per docs/vendor/monkey2-to-godot4-migration.md §3.6 and the
# verbatim-port policy in CLAUDE.md. The autoload exists and exposes the right API
# but never plays anything by default — the source has every PlaySound call commented.


func test_audio_autoload_is_accessible() -> void:
	# If this asserts, the autoload registration in project.godot is broken.
	assert_object(Audio).is_not_null()


func test_play_is_a_noop_before_init() -> void:
	# Calling Audio.play() without init_sounds() must not crash. This is the verbatim
	# path — every # Audio.play(...) comment in actor code is dormant by default, and
	# if someone uncomments without calling init_sounds(), the call should be silent
	# rather than blow up.
	Audio.play("laser")           # would error if the impl tried to use uninit'd players
	Audio.play("explosion")
	Audio.play("nonexistent")     # unknown name — still a no-op


func test_known_sound_names_match_source_assets() -> void:
	# Source InitAssets and PlaySound call sites reference these three .wav files.
	# Source: assets.monkey2:6-8, player.monkey2:92, actor.monkey2:90, lander.monkey2:113.
	for name in ["laser", "explosion", "powerup"]:
		assert_bool(Audio.SOUND_PATHS.has(name)).is_true()


func test_wav_assets_exist_at_expected_paths() -> void:
	# Files must be present even though we don't play them by default.
	for path in Audio.SOUND_PATHS.values():
		assert_bool(FileAccess.file_exists(path)).is_true()


func test_sound_paths_include_heartbeat() -> void:
	# HBDV — Defender's "Heart-Beat Distorto" game-start cue (sound ROM cmd $01).
	# Plays as a one-shot when the player presses Space; not a background loop.
	# See docs/vendor/defender-arcade.md §3.
	assert_bool(Audio.SOUND_PATHS.has("heartbeat")).is_true()


func test_loop_paths_include_background() -> void:
	# BG1 — Defender's continuous filtered-noise background (sound ROM cmd $0F).
	# Distinct from the HBDV heartbeat one-shot. See docs/vendor/defender-arcade.md §3.2.
	assert_bool(Audio.LOOP_PATHS.has("background")).is_true()


func test_loop_wav_assets_exist() -> void:
	for path in Audio.LOOP_PATHS.values():
		assert_bool(FileAccess.file_exists(path)).is_true()


func test_init_sounds_sets_loop_end_for_looping_wavs() -> void:
	# Regression: Godot 4.6's WAV importer leaves AudioStreamWAV.loop_end=0
	# even when edit/loop_end=-1 is set in the .import file. Looping with
	# loop_end=0 is "loop samples 0..0" (empty), so playback ends after the
	# first iteration. init_sounds() must override loop_end to mix_rate * length.
	# See docs/plans/done/defender-quick-wins.md §3 "Deviations & findings" gotcha #2.
	Audio.init_sounds()
	for name in Audio.LOOP_PATHS:
		var p: AudioStreamPlayer = Audio._loop_players.get(name) as AudioStreamPlayer
		assert_object(p).is_not_null()
		var stream: AudioStreamWAV = p.stream as AudioStreamWAV
		assert_object(stream).is_not_null()
		assert_int(stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
		assert_int(stream.loop_end).is_greater(0)


func test_start_stop_loop_are_noops_before_init() -> void:
	# Same dormant-by-default contract as play() — calling without init_sounds()
	# must not crash. Important for tests that don't boot the full Main scene.
	Audio.start_loop("background")
	Audio.stop_loop("background")
	Audio.stop_all_loops()
	Audio.start_loop("nonexistent_loop")   # unknown name — no-op


func test_start_loop_respects_demo_mute() -> void:
	# Mirrors play()'s demo_mute behaviour — attract demo must stay silent
	# even with the looping API.
	Audio.init_sounds()
	Audio.demo_mute = true
	Audio.start_loop("background", -12.0)
	var p: AudioStreamPlayer = Audio._loop_players.get("background") as AudioStreamPlayer
	assert_object(p).is_not_null()
	assert_bool(p.playing).is_false()
	# Cleanup so subsequent tests aren't affected.
	Audio.demo_mute = false
	Audio.stop_all_loops()
