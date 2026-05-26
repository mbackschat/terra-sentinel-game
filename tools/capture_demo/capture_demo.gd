extends GdUnitTestSuite

# One-shot demo-asset capture harness. Drives Main.tscn through a sequence of
# visually-interesting states and writes PNGs to user://playtest_screenshots/demo/.
# A separate shell wrapper (tools/capture_demo/capture.sh) then assembles the
# numbered frame sequences into GIFs + MP4s and copies everything into docs/demo/.
#
# This file is intentionally outside tests/ so runtests.sh (which defaults to
# tests/) does NOT pick it up. Invoke explicitly:
#     ./tools/capture_demo/capture.sh
#
# Must run windowed — Godot's headless renderer produces blank textures.
# See docs/playtest-guide.md "screenshot caveats" and docs/demo-capture.md.
#
# Outputs:
#   Stills (single PNG each)
#     title-info               TitleScreen, INFO phase
#     title-highscores         TitleScreen, HIGH_SCORES phase
#     gameplay-firing          Wave 1 with a lazer beam in flight
#     paused                   Pause overlay
#     frag-explosion           Player ship mid-frag
#     enemy-lander             Lander descending toward a humanoid
#     enemy-mutant             Mutant pursuing the player
#     enemy-bomber             Bomber with a dropped bomb on the field
#     enemy-pod                Pod drifting in the upper half
#     enemy-baiter             Baiter darting at the player
#     enemy-humanoid           Humanoid mid-abduction (Lander carrying it up)
#     enemy-swarmers           8-Swarmer burst after a Pod kill
#     feature-smartbomb-hud    HUD widget showing 3 remaining Smart Bombs
#     feature-smartbomb-clear  Many enemies mid-frag from a single Smart Bomb press
#     feature-space-explosion  Mid-animation mountain frag scatter (planet destroyed)
#     feature-space-mode       Space mode active wave — starfield, mutants only
#   Animations (numbered frame sequences)
#     anim1_NNN.png            "Defend the humanoids" hero clip (lazers + frag)
#     anim2_NNN.png            Enemy variety showcase
#     anim3_NNN.png            Pod → Swarmer burst payoff
#     anim4_NNN.png            Space-mode planet explosion (mountains frag-scatter)
#     anim5_NNN.png            Smart Bomb screen clear (every visible enemy frags at once)

const MAIN_SCENE: String = "res://main/Main.tscn"
const OUT_DIR: String = "user://playtest_screenshots/demo/"

# 80 frames × simulate_frames(2) ≈ 160 ticks ≈ 2.7 s of gameplay. ffmpeg outputs
# 30 fps GIF → 2.7 s clip. ANIM_FRAMES_LONG is the budget for the gameplay clips
# that need room for multi-phase maneuvers (descend → fire → ascend → reverse);
# ANIM_FRAMES stays for the focused single-moment clips (space-explosion, smart-bomb).
const ANIM_FRAMES: int = 80
const ANIM_FRAMES_LONG: int = 130
const ANIM_STRIDE: int = 2


func before() -> void:
	# Wipe prior captures so leftover frames don't sneak into the GIF.
	var d := DirAccess.open("user://")
	if d == null:
		return
	if not d.dir_exists("playtest_screenshots"):
		d.make_dir("playtest_screenshots")
	if d.dir_exists("playtest_screenshots/demo"):
		var sub := DirAccess.open(OUT_DIR)
		if sub != null:
			for f in sub.get_files():
				sub.remove(f)
	else:
		d.make_dir_recursive("playtest_screenshots/demo")


func test_capture_demo_assets() -> void:
	var runner := scene_runner(MAIN_SCENE)
	PlaytestHelper.reset_input_state()
	await runner.simulate_frames(4)

	var main: Main = runner.scene() as Main
	var viewport: Viewport = main.get_viewport()

	# --- Title stills (no PLAYING state needed) ---
	main.title_screen.phase = TitleScreen.Phase.INFO
	main.title_screen._render_current_phase()
	await runner.simulate_frames(6)
	_save(viewport, "title-info")

	HighScores.scores = [12500, 8200, 5400, 3100, 1500]
	main.title_screen.phase = TitleScreen.Phase.HIGH_SCORES
	main.title_screen._render_current_phase()
	await runner.simulate_frames(6)
	_save(viewport, "title-highscores")

	# --- Enter PLAYING ---
	main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	main.invincible_label.visible = false
	await runner.simulate_frames(20)

	# --- gameplay-firing still (early-wave + lazer beam visible) ---
	Input.action_press("fire")
	await runner.simulate_frames(2)
	Input.action_release("fire")
	await runner.simulate_frames(2)
	_save_clean(viewport, main, runner, "gameplay-firing")

	# --- Per-enemy stills: clear, spawn one, position player, snap ---
	await _capture_enemy_stills(runner, main, viewport)

	# --- Three animation sequences ---
	await _capture_anim1_humanoid_drama(runner, main, viewport)
	await _capture_anim2_enemy_showcase(runner, main, viewport)
	await _capture_anim3_pod_burst(runner, main, viewport)

	# --- paused still ---
	_reset_scene(main, Vector2(500, 200))
	await runner.simulate_frames(4)
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(6)
	_save_paused(viewport, main, "paused")

	# Force-exit pause directly rather than pressing the action again. The action
	# rebound + rising-edge tracker is flaky when chained tightly with other
	# captures (we observed the second press silently no-op'ing in windowed mode,
	# leaving "PAUSED" visible on subsequent screenshots).
	main.mode = Main.GameMode.PLAYING
	main.dialog_overlay.visible = false
	# Critical: _enter_pause sets get_tree().paused = true. The force-exit must
	# clear it or every subsequent simulate_frames call halts the whole scene
	# tree and the capture hangs / Godot aborts.
	main.get_tree().paused = false
	await runner.simulate_frames(2)

	# --- frag-explosion still (player mid-explode) ---
	main.player.explode()
	await runner.simulate_frames(30)
	_save_clean(viewport, main, runner, "frag-explosion")

	# --- Defender-fidelity feature stills ---
	await _capture_feature_stills(runner, main, viewport)


# -----------------------------------------------------------------------------
# Per-enemy stills
# -----------------------------------------------------------------------------

func _capture_enemy_stills(runner, main: Main, viewport: Viewport) -> void:
	# All stills frame the action around player.position. We move the player to
	# a clean, mountain-clear region for each shot.
	var px: float = 800.0
	var py: float = 200.0

	# enemy-lander: a Lander descending toward a humanoid below it.
	_reset_scene(main, Vector2(px, py))
	var lander_h := _spawn(main, Humanoid, Vector2(px + 80, World.mountain_y(px + 80) - 8))
	lander_h.state = Humanoid.STATE_UNDER_ATTACK
	var lander := _spawn(main, Lander, Vector2(px + 80, py + 40)) as Lander
	lander.state = Lander.STATE_ATTACKING
	lander.humanoid = lander_h
	lander_h.lander = lander
	await runner.simulate_frames(6)
	_save_clean(viewport, main, runner, "enemy-lander")

	# enemy-humanoid: dramatic abduction shot — Lander carrying humanoid up.
	_reset_scene(main, Vector2(px, py + 40))
	var pickup_h := _spawn(main, Humanoid, Vector2(px + 60, py - 40))
	var pickup_l := _spawn(main, Lander, Vector2(px + 60, py - 40)) as Lander
	pickup_l.state = Lander.STATE_PICKINGUP
	pickup_l.humanoid = pickup_h
	pickup_h.lander = pickup_l
	pickup_h.state = Humanoid.STATE_PICKED_UP
	await runner.simulate_frames(8)
	_save_clean(viewport, main, runner, "enemy-humanoid")

	# enemy-mutant: a Mutant in pursuit.
	_reset_scene(main, Vector2(px, py))
	_spawn(main, Mutant, Vector2(px + 120, py + 20))
	await runner.simulate_frames(6)
	_save_clean(viewport, main, runner, "enemy-mutant")

	# enemy-bomber: a Bomber with a freshly-dropped bomb visible.
	_reset_scene(main, Vector2(px, py))
	_spawn(main, Bomber, Vector2(px + 100, py - 30))
	_spawn(main, Bomb, Vector2(px + 80, py + 60))
	await runner.simulate_frames(6)
	_save_clean(viewport, main, runner, "enemy-bomber")

	# enemy-pod: a Pod drifting in the upper half.
	_reset_scene(main, Vector2(px, py + 60))
	_spawn(main, Pod, Vector2(px + 100, py - 20))
	await runner.simulate_frames(6)
	_save_clean(viewport, main, runner, "enemy-pod")

	# enemy-baiter: a Baiter darting at the player.
	_reset_scene(main, Vector2(px, py))
	_spawn(main, Baiter, Vector2(px + 120, py - 10))
	await runner.simulate_frames(6)
	_save_clean(viewport, main, runner, "enemy-baiter")

	# enemy-swarmers: aftermath of a Pod kill — 8 swarmers scattered.
	_reset_scene(main, Vector2(px, py + 60))
	var burst_pod := _spawn(main, Pod, Vector2(px + 80, py - 20)) as Pod
	# Kill the pod through its on_killed handler so the 8-swarmer burst fires.
	burst_pod.on_killed()
	burst_pod.destroy()
	await runner.simulate_frames(20)   # let swarmers spread out
	_save_clean(viewport, main, runner, "enemy-swarmers")


# -----------------------------------------------------------------------------
# Animation 1 — "Defend the humanoids" hero clip
# -----------------------------------------------------------------------------

func _capture_anim1_humanoid_drama(runner, main: Main, viewport: Viewport) -> void:
	# Curated demo of the game's core fantasy. Story beats inside ~4.3s:
	#   1. Player dives into a field of three active humanoid abductions.
	#   2. Two Landers are killed mid-PICKINGUP; their captives drop and fall.
	#   3. Player rises past a Bomber, fires at a Pod → 8-Swarmer burst.
	#   4. Player flips direction, engages a trailing Mutant + Lander.
	# Beats are scripted via on_killed() calls between phases so the timing is
	# deterministic across captures — the autonomous "thrust + fire" pattern was
	# too sparse to read as a hero clip.
	var px: float = 800.0
	var py: float = 220.0
	_reset_scene(main, Vector2(px - 280, py))

	# Four humanoids distributed across the player's flight path.
	var ground_h := _spawn(main, Humanoid, Vector2(px - 60, World.mountain_y(px - 60) - 8))
	var carry_h1 := _spawn(main, Humanoid, Vector2(px + 60, py - 20))
	var carry_h2 := _spawn(main, Humanoid, Vector2(px + 220, py - 60))
	var carry_h3 := _spawn(main, Humanoid, Vector2(px + 380, py - 100))

	# Three Landers actively carrying humanoids upward — the visual signature of
	# Defender. Each is wired so on_killed() drops the humanoid to FALLING.
	var lander1 := _spawn(main, Lander, Vector2(px + 60, py - 20)) as Lander
	lander1.state = Lander.STATE_PICKINGUP
	lander1.humanoid = carry_h1
	carry_h1.lander = lander1
	carry_h1.state = Humanoid.STATE_PICKED_UP

	var lander2 := _spawn(main, Lander, Vector2(px + 220, py - 60)) as Lander
	lander2.state = Lander.STATE_PICKINGUP
	lander2.humanoid = carry_h2
	carry_h2.lander = lander2
	carry_h2.state = Humanoid.STATE_PICKED_UP

	var lander3 := _spawn(main, Lander, Vector2(px + 380, py - 100)) as Lander
	lander3.state = Lander.STATE_PICKINGUP
	lander3.humanoid = carry_h3
	carry_h3.lander = lander3
	carry_h3.state = Humanoid.STATE_PICKED_UP

	# A Bomber drifting in at altitude (creates a vertical-dodge moment).
	_spawn(main, Bomber, Vector2(px + 150, py - 80))
	# The Pod that will burst into 8 swarmers in the middle of the clip.
	var pod := _spawn(main, Pod, Vector2(px + 320, py - 60)) as Pod
	# A Baiter for late-clip pressure.
	_spawn(main, Baiter, Vector2(px + 500, py + 20))
	# Trailing threat group on the left — engaged after the mid-clip reverse.
	_spawn(main, Mutant, Vector2(px - 360, py - 20))
	_spawn(main, Lander, Vector2(px - 320, py + 30))

	await runner.simulate_frames(4)
	var n: int = 0

	# Phase 1 (frames 0–12): dive — thrust + brief pitch_down toward the first Lander.
	n = await _phase(runner, viewport, "anim1", n, 12, [&"thrust", &"pitch_down"], 4)

	# Beat: kill the first abducting Lander. Lander.on_killed() with state=PICKINGUP
	# automatically drops carry_h1 into STATE_FALLING (per lander.monkey2:99-105).
	lander1.on_killed()

	# Phase 2 (frames 12–30): thrust + fire — fly through the falling humanoid + onward to lander2.
	n = await _phase(runner, viewport, "anim1", n, 18, [&"thrust"], 4)

	# Beat: kill the second abducting Lander.
	lander2.on_killed()

	# Phase 3 (frames 30–50): pitch_up + fire — climb past the Bomber toward the Pod.
	n = await _phase(runner, viewport, "anim1", n, 20, [&"thrust", &"pitch_up"], 4)

	# Beat: detonate the Pod — spawns 8 Swarmers via Pod.on_killed().
	pod.on_killed()

	# Phase 4 (frames 50–75): pitch_down + fire — weave back down through the
	# expanding Swarmer cloud.
	n = await _phase(runner, viewport, "anim1", n, 25, [&"thrust", &"pitch_down"], 5)

	# Beat: REVERSE direction — flip and engage the trailing threats.
	Input.action_press(&"reverse")
	await runner.simulate_frames(2)
	Input.action_release(&"reverse")

	# Phase 5 (frames 75–100): thrust + fire — fly back toward the trailing Mutant + Lander.
	n = await _phase(runner, viewport, "anim1", n, 25, [&"thrust"], 4)

	# Phase 6 (remainder): thrust + pitch_up + fire — finish on a climb.
	n = await _phase(runner, viewport, "anim1", n, ANIM_FRAMES_LONG - n, [&"thrust", &"pitch_up"], 5)


# -----------------------------------------------------------------------------
# Animation 2 — Enemy variety showcase
# -----------------------------------------------------------------------------

func _capture_anim2_enemy_showcase(runner, main: Main, viewport: Viewport) -> void:
	# Cluster one of each major enemy type around the player. The clip weaves
	# through them: descend into the bomb zone, climb past the upper Pod and
	# Bomber, flip direction to take a second pass.
	var px: float = 1200.0
	var py: float = 220.0
	_reset_scene(main, Vector2(px - 220, py))

	_spawn(main, Lander, Vector2(px + 60, py + 30))
	_spawn(main, Mutant, Vector2(px + 140, py + 10))
	_spawn(main, Bomber, Vector2(px + 80, py - 80))
	_spawn(main, Pod, Vector2(px + 220, py - 40))
	_spawn(main, Baiter, Vector2(px + 280, py))
	# A couple of humanoids for ground context
	_spawn(main, Humanoid, Vector2(px + 40, World.mountain_y(px + 40) - 8))
	_spawn(main, Humanoid, Vector2(px + 200, World.mountain_y(px + 200) - 8))
	# Threats behind for the reverse phase
	_spawn(main, Lander, Vector2(px - 320, py - 20))
	_spawn(main, Mutant, Vector2(px - 360, py + 40))

	await runner.simulate_frames(4)
	var n: int = 0
	# Phase 1: descend + fire — swooping through the low Lander/Mutant pair.
	n = await _phase(runner, viewport, "anim2", n, 30, [&"thrust", &"pitch_down"], 5)
	# Phase 2: climb + fire — rising past the Bomber/Pod altitude.
	n = await _phase(runner, viewport, "anim2", n, 30, [&"thrust", &"pitch_up"], 5)
	# Phase 3: REVERSE direction (tap) then thrust + descend + fire toward the
	# trailing threats.
	Input.action_press(&"reverse")
	await runner.simulate_frames(1)
	Input.action_release(&"reverse")
	n = await _phase(runner, viewport, "anim2", n, 35, [&"thrust", &"pitch_down"], 5)
	# Phase 4: pull up + fire to finish.
	n = await _phase(runner, viewport, "anim2", n, ANIM_FRAMES_LONG - n, [&"thrust", &"pitch_up"], 5)


# -----------------------------------------------------------------------------
# Animation 3 — Pod → Swarmer burst payoff
# -----------------------------------------------------------------------------

func _capture_anim3_pod_burst(runner, main: Main, viewport: Viewport) -> void:
	# Player approaches the Pod from below (climb), fires hard to kill it, then
	# dives away as the 8 Swarmers scatter. The dive-away part is the strategy
	# the survival section of the manual prescribes — "kill only when you have
	# room to clear the swarmer cloud".
	var px: float = 1600.0
	var py: float = 200.0
	_reset_scene(main, Vector2(px - 180, py + 40))

	_spawn(main, Pod, Vector2(px + 40, py - 40))
	# A humanoid on the ground for scale
	_spawn(main, Humanoid, Vector2(px - 40, World.mountain_y(px - 40) - 8))

	await runner.simulate_frames(4)
	var n: int = 0
	# Phase 1: climb toward the Pod, firing on every 4th frame to land the kill fast.
	n = await _phase(runner, viewport, "anim3", n, 50, [&"thrust", &"pitch_up"], 4)
	# Phase 2: dive away — pitch_down + thrust as the Swarmer cloud expands.
	n = await _phase(runner, viewport, "anim3", n, 40, [&"thrust", &"pitch_down"], 5)
	# Phase 3: REVERSE direction and engage the chasing Swarmers from the other side.
	Input.action_press(&"reverse")
	await runner.simulate_frames(1)
	Input.action_release(&"reverse")
	n = await _phase(runner, viewport, "anim3", n, ANIM_FRAMES_LONG - n, [&"thrust"], 4)


# -----------------------------------------------------------------------------
# Defender-fidelity feature stills
# -----------------------------------------------------------------------------

func _capture_feature_stills(runner, main: Main, viewport: Viewport) -> void:
	# feature-smartbomb-hud: clean playing scene with the HUD bomb-icon row visible.
	# Player.restart() ran on scene setup so smart_bombs is at the start count.
	# Bring it back to 3 explicitly in case prior captures consumed bombs somehow.
	var px: float = 800.0
	var py: float = 200.0
	_reset_scene(main, Vector2(px, py))
	main.player.smart_bombs = Player.SMART_BOMB_START_COUNT
	_spawn(main, Lander, Vector2(px + 120, py + 20))
	_spawn(main, Lander, Vector2(px + 160, py - 30))
	_spawn(main, Mutant, Vector2(px + 80, py - 50))
	await runner.simulate_frames(6)
	_save_clean(viewport, main, runner, "feature-smartbomb-hud")

	# Smart Bomb screen-clear animation + feature-smartbomb-clear still.
	await _capture_anim5_smart_bomb(runner, main, viewport)

	# Space-mode explosion animation + feature-space-explosion + feature-space-mode stills.
	await _capture_anim4_space_explosion(runner, main, viewport)


# -----------------------------------------------------------------------------
# Animation 5 — Smart Bomb screen clear
# -----------------------------------------------------------------------------

func _capture_anim5_smart_bomb(runner, main: Main, viewport: Viewport) -> void:
	# Setup: a cluster of enemies in view + a full Smart Bomb count. We pre-roll
	# a few frames so the viewer sees the screen-full-of-threats before the press.
	# Then fire_smart_bomb() puts every visible non-humanoid into STATE_FRAGGING
	# simultaneously — the dramatic moment is the synchronised 3×3 frag scatter.
	var px: float = 800.0
	var py: float = 200.0
	_reset_scene(main, Vector2(px, py))
	_suppress_wave_spawning()
	main.player.smart_bombs = Player.SMART_BOMB_START_COUNT
	_spawn(main, Lander, Vector2(px + 100, py + 30))
	_spawn(main, Lander, Vector2(px + 160, py - 20))
	_spawn(main, Lander, Vector2(px + 220, py + 40))
	_spawn(main, Mutant, Vector2(px + 80, py - 60))
	_spawn(main, Mutant, Vector2(px + 240, py - 40))
	_spawn(main, Baiter, Vector2(px + 180, py))
	_spawn(main, Bomber, Vector2(px + 280, py - 80))
	await runner.simulate_frames(2)

	# Pre-fire frames — the viewer should see the screen is dangerously crowded.
	var pre_frames: int = 6
	for i in pre_frames:
		await runner.simulate_frames(ANIM_STRIDE)
		_save(viewport, "anim5_%03d" % i)

	# Fire — every in-view non-humanoid enters STATE_FRAGGING this tick.
	main.player.fire_smart_bomb()

	# Frag scatter spans ~100 ticks (frag_speed = 0.01). At ANIM_STRIDE=2 that's
	# ~50 captures to cover the full implode + explode. We oversample slightly.
	var frag_frames: int = ANIM_FRAMES - pre_frames
	for i in frag_frames:
		await runner.simulate_frames(ANIM_STRIDE)
		_save(viewport, "anim5_%03d" % (pre_frames + i))
		# Save the still at frag_time ≈ 0.15 — chunks well-spread, still visible.
		if i == 7:
			_save_clean(viewport, main, runner, "feature-smartbomb-clear")


# -----------------------------------------------------------------------------
# Animation 4 — Planet-destroyed Space mode entry
# -----------------------------------------------------------------------------

func _capture_anim4_space_explosion(runner, main: Main, viewport: Viewport) -> void:
	# Setup: mountains visible, one mutant pre-spawned for after-the-explosion
	# context. F2-style rising edge triggers the audio cue + screen flash + the
	# Planet mountain-frag animation; we sample frames through the full 1.5 s
	# explode duration plus some pre/post buffer.
	var px: float = 800.0
	var py: float = 200.0
	_reset_scene(main, Vector2(px, py))
	_suppress_wave_spawning()
	GameState.in_space_mode = false   # ensure the rising edge below fires
	_spawn(main, Mutant, Vector2(px + 160, py - 20))
	# Pre-explosion frames — mountains intact.
	await runner.simulate_frames(2)
	for i in 4:
		await runner.simulate_frames(ANIM_STRIDE)
		_save(viewport, "anim4_%03d" % i)

	# Trigger the planet-explode rising edge.
	GameState.in_space_mode = true
	# The explosion animation lasts ~1.5 s. ANIM_STRIDE=2 → 2 ticks per captured
	# frame → ~45 captures to cover the full 1.5 s. Plus a few post-settle frames.
	var start_idx: int = 4
	var explosion_frames: int = 50
	for i in explosion_frames:
		await runner.simulate_frames(ANIM_STRIDE)
		_save(viewport, "anim4_%03d" % (start_idx + i))
		# Save the still mid-animation (about a third of the way through).
		if i == int(explosion_frames * 0.33):
			_save(viewport, "feature-space-explosion")

	# Post-settle: mountains fully gone, mutant prowling the starfield. Spawn a
	# few more for the "Space wave" still.
	_spawn(main, Mutant, Vector2(px + 60, py + 30))
	_spawn(main, Mutant, Vector2(px + 240, py - 60))
	_spawn(main, Mutant, Vector2(px - 80, py - 40))
	var post_start: int = start_idx + explosion_frames
	for i in (ANIM_FRAMES - post_start):
		await runner.simulate_frames(ANIM_STRIDE)
		_save(viewport, "anim4_%03d" % (post_start + i))
	_save_clean(viewport, main, runner, "feature-space-mode")

	# Restore normal state so any later captures aren't poisoned.
	GameState.in_space_mode = false
	await runner.simulate_frames(4)


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

# Clear all enemies, repositioning the player. Player retains invincibility.
#
# PlaytestHelper.clear_all_enemies sets GameState.landers_to_warp = 0, which on
# the next physics tick makes WaveManager flip attack_wave_complete = true (since
# active_enemies + landers_to_warp == 0). Main then transitions into DIALOG mode
# and the "ATTACK WAVE N COMPLETE" overlay starts fading in — and lands on every
# screenshot from that point on. So after clearing, we restore landers_to_warp
# to a positive value and explicitly clear the wave-complete + dialog state so
# the next simulate_frames run stays cleanly in PLAYING mode.
func _reset_scene(main: Main, player_pos: Vector2) -> void:
	PlaytestHelper.clear_all_enemies(main.actors_root)
	# Also clear any leftover humanoids — they accumulate across scenes.
	# Use free() (not queue_free) so the cleanup is synchronous with the rest of
	# clear_all_enemies, matching that helper's pattern.
	for child in main.actors_root.get_children():
		if child is Humanoid:
			main.actors_root.remove_child(child)
			child.free()
	# Suppress the wave-complete trigger that clear_all_enemies would otherwise
	# cause on the next tick.
	GameState.landers_to_warp = 30
	GameState.attack_wave_complete = false
	GameState.player_killed = false
	# If we already entered DIALOG (e.g. from a prior reset that fired before
	# we got here), force back to PLAYING and hide the overlay.
	if main.mode != Main.GameMode.PLAYING:
		main.mode = Main.GameMode.PLAYING
	main.dialog_overlay.visible = false
	# Full Player reset between scenes — restart() clears FLAG_X_FLIP_IMAGE,
	# render_x, direction, velocity, and all rising-edge held flags. Without this
	# the sprite stays mirrored from a prior animation's reverse, so the next
	# animation renders the ship facing the wrong way while moving forward.
	# Lives / score / smart_bombs / hyperspace_invuln_ticks are preserved (restart
	# explicitly doesn't touch them; smart_bombs persists per the same rule).
	main.player.restart()
	main.player.position = player_pos


func _suppress_wave_spawning() -> void:
	# Curated captures (smart-bomb, space-explosion) need a static enemy roster.
	# Live WaveManager would inject new Landers via the warp queue the moment
	# active_landers hits zero, and new Baiters as baiter_timer counts down —
	# they'd appear in the GIF as "survivors" of a Smart Bomb or as Landers
	# wandering through a supposedly-mutants-only Space mode.
	#
	# Block both spawn paths:
	#   * Inflate the Lander count so `active_landers > 0` (the first half of
	#     warp_landers' gate) stays true even as scene Landers die.
	#   * Push lander_warp_timer way out so the timer half of the gate stays
	#     true forever in the capture's timescale.
	#   * Push both baiter timers way out so warp_baiter never reaches zero.
	ActorRegistry.counts[Actor.TYPE_LANDER] = 1000
	GameState.active_landers = 1000
	GameState.lander_warp_timer = 99999
	GameState.baiter_timer = 99999
	GameState.init_baiter_timer = 99999


func _spawn(main: Main, klass, pos: Vector2) -> Actor:
	var a: Actor = klass.new()
	main.actors_root.add_child(a)
	a.position = pos
	# Bypass the default implode-on-spawn animation so the actor is immediately
	# visible in its idle form rather than mid-implode.
	a.state = Actor.STATE_ALIVE
	a.frag_time = 0.0
	return a


func _save(viewport: Viewport, name: String) -> void:
	var img: Image = viewport.get_texture().get_image()
	if img == null:
		push_warning("capture_demo: viewport image was null for '%s' (headless?)" % name)
		return
	img.save_png(OUT_DIR + name + ".png")


# Run a captured phase: hold the given continuous-press actions for the duration,
# fire on a cadence (fire_every == 0 → no firing), save N frames numbered from
# `start`. Returns the next frame index. Used to chain multi-phase animations
# (descend → fire → ascend → reverse → chase) without each phase having to
# re-derive the press/release plumbing.
func _phase(runner, viewport: Viewport, anim_prefix: String, start: int,
			frames: int, hold: Array[StringName], fire_every: int) -> int:
	for a in hold:
		Input.action_press(a)
	for i in frames:
		if fire_every > 0 and i % fire_every == 0:
			Input.action_press(&"fire")
			await runner.simulate_frames(1)
			Input.action_release(&"fire")
			await runner.simulate_frames(ANIM_STRIDE - 1)
		else:
			await runner.simulate_frames(ANIM_STRIDE)
		_save(viewport, "%s_%03d" % [anim_prefix, start + i])
	for a in hold:
		Input.action_release(a)
	return start + frames


# Strict save for stills that should show "clean PLAYING" — no dialog overlay,
# no pause overlay, no wave-complete leak. Auto-detect a dirty state, force-fix
# it, re-render for one tick, then capture. Future capture-script breakage that
# accidentally leaks the dialog overlay into a still will trigger a GdUnit
# warning showing exactly which still and which state field was wrong.
func _save_clean(viewport: Viewport, main: Main, runner, name: String) -> void:
	var dirty: Array[String] = []
	if main.mode != Main.GameMode.PLAYING:
		dirty.append("mode=%d (expected PLAYING)" % main.mode)
	if main.dialog_overlay.visible:
		var t: String = main.dialog_overlay.text_label.text if main.dialog_overlay.text_label != null else ""
		dirty.append("dialog_overlay.visible=true (text='%s')" % t)
	if GameState.attack_wave_complete:
		dirty.append("GameState.attack_wave_complete=true")
	if GameState.player_killed:
		dirty.append("GameState.player_killed=true")
	if not dirty.is_empty():
		push_warning("capture_demo[%s]: dirty state detected, forcing clean and re-rendering. Issues: %s" % [name, ", ".join(dirty)])
		main.mode = Main.GameMode.PLAYING
		main.dialog_overlay.visible = false
		GameState.attack_wave_complete = false
		GameState.player_killed = false
		GameState.landers_to_warp = max(GameState.landers_to_warp, 30)
		await runner.simulate_frames(2)
	_save(viewport, name)


# Strict save for the paused still — asserts mode is actually PAUSED, otherwise
# the pause action didn't take effect and the screenshot would be misleading.
func _save_paused(viewport: Viewport, main: Main, name: String) -> void:
	if main.mode != Main.GameMode.PAUSED:
		push_warning("capture_demo[%s]: expected PAUSED but mode=%d. Pause action likely didn't take." % [name, main.mode])
	if not main.dialog_overlay.visible:
		push_warning("capture_demo[%s]: PAUSED overlay not visible — screenshot would be wrong." % name)
	_save(viewport, name)
