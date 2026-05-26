class_name Main
extends Node2D

# Top-level state machine ported from stargate.monkey2:219-282.
# Flow:
#   TITLE → (Space) → PLAYING
#   PLAYING → wave cleared → DIALOG (WAVE_COMPLETE) → next wave restart
#   PLAYING → player killed, lives > 0 → IMMEDIATE restart (NO DIALOG, per source)
#   PLAYING → player killed, lives == 0 → DIALOG (GAME_OVER) → TITLE

const NUM_HUMANOIDS: int = 10
# Debug: flip to true to start with player invincibility enabled. Toggle in-game with F1.
const START_INVINCIBLE: bool = false
# Match source's 200-tick fade duration (stargate.monkey2:238 — dialogTimer -= .005).
const DIALOG_TICKS: int = 200

enum GameMode { TITLE, PLAYING, DIALOG, PAUSED, DEMO }
enum DialogKind { WAVE_COMPLETE, GAME_OVER }

# Attract-mode demo idle threshold (seconds). After this much idle time on TITLE,
# a BotController takes over the player and plays wave 1 silently — the classic
# Williams Defender 1980 attract pattern. var (not const) so tests can shorten it.
var DEMO_IDLE_THRESHOLD_SEC: float = 6.0

# Action names that count as "user is paying attention" — any press resets the
# idle timer on TITLE and exits the DEMO (start_game has special handling, so
# it's tracked separately).
const _DEMO_WAKE_ACTIONS: Array[StringName] = [
	&"thrust", &"reverse", &"fire", &"pitch_up", &"pitch_down",
	&"hyperspace", &"smart_bomb", &"pause", &"fullscreen",
]

@onready var planet: Planet = $Planet
@onready var actors_root: Node2D = $Actors
@onready var wave_manager: WaveManager = $WaveManager
@onready var score_label: Label = $HUD/ScoreLabel
@onready var invincible_label: Label = $HUD/InvincibleLabel
@onready var dialog_overlay: DialogOverlay = $HUD/DialogOverlay
@onready var title_screen: TitleScreen = $HUD/TitleScreen

var player: Player = null
var camera: Camera2D = null
var mode: int = GameMode.TITLE
var dialog_kind: int = DialogKind.WAVE_COMPLETE
# Rising-edge tracker for "start_game" so a held key only triggers once. Same pattern
# as Player.fire_held / reverse_held. Polled in _physics_process — works whether the
# press comes from a real keyboard event (which dispatches InputEvent) or from a test
# helper calling Input.action_press (which only sets state, no event dispatched).
var _start_game_held: bool = false
# Rising-edge tracker for "pause". Same pattern as _start_game_held.
var _pause_held: bool = false
# Mode to return to when unpausing — either PLAYING or DIALOG.
var _pause_resume_mode: int = GameMode.PLAYING
# Rising-edge tracker for "fullscreen". Same pattern as _pause_held.
var _fullscreen_held: bool = false
# Attract-mode idle accumulator. Incremented while TITLE is idle; reset on any
# wake action; triggers _enter_demo at the threshold.
var _idle_timer: float = 0.0


func _ready() -> void:
	# Pause architecture: Main keeps _physics_process'ing while the scene tree
	# is paused so the pause-input polling and quit-to-title polling stay live.
	# Children of Main (Planet, Actors, WaveManager, HUD) are explicitly
	# PAUSABLE so they halt as expected. New Actors added under actors_root
	# inherit PAUSABLE from there — they halt automatically.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_PAUSABLE

	GameState.reset()
	ActorRegistry.reset()
	_install_collision_matrix()
	_install_actor_points()
	_install_blip_colors()
	Audio.init_sounds()

	# Player persists across the whole session — created once, restarted in place.
	player = Player.new()
	actors_root.add_child(player)
	player.restart()
	player.invincible = START_INVINCIBLE
	GameState.current_player = player
	_update_invincible_display()

	# Camera is a sibling of the actors and updated manually in _update_camera.
	camera = Camera2D.new()
	camera.zoom = Vector2.ONE
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.process_mode = Node.PROCESS_MODE_PAUSABLE
	camera.make_current()
	_update_camera()

	# DialogOverlay emits when its fade finishes; we transition state in the handler.
	dialog_overlay.expired.connect(_on_dialog_expired)

	# Start on title screen, like the source.
	_enter_title()


func _physics_process(_delta: float) -> void:
	match mode:
		GameMode.TITLE:
			# Source: stargate.monkey2:223-234 — top-level OnUpdate polls Space.
			if Input.is_action_pressed(&"start_game"):
				if not _start_game_held:
					_start_game_held = true
					_on_title_start_pressed()
			else:
				_start_game_held = false
			# Attract-mode idle timer — increments only when no wake action is held.
			if _any_wake_action_pressed() or Input.is_action_pressed(&"start_game"):
				_idle_timer = 0.0
			else:
				_idle_timer += _delta
				if _idle_timer >= DEMO_IDLE_THRESHOLD_SEC:
					_enter_demo()
		GameMode.DEMO:
			# Mirrors PLAYING but the bot is invincible and waves don't progress;
			# WaveManager's demo top-up keeps humanoid + lander counts non-zero so
			# attack_wave_complete and Space-mode entry don't trigger.
			wave_manager.update_game(actors_root)
			if not (GameState.player_killed or GameState.attack_wave_complete):
				_collide_actors()
			_update_camera()
			# Belt-and-suspenders: if wave_complete somehow latches anyway, reset
			# the flag and respawn wave 1 fresh (bot stays invincible + controlled).
			if GameState.attack_wave_complete:
				GameState.attack_wave_complete = false
				wave_manager.restart_game(actors_root)
				player.invincible = true
			# start_game (rising edge) — straight into a fresh PLAYING game.
			if Input.is_action_pressed(&"start_game"):
				if not _start_game_held:
					_start_game_held = true
					_exit_demo()
					_on_title_start_pressed()
					return
			else:
				_start_game_held = false
			# Any other wake action — back to TITLE.
			if _any_wake_action_pressed():
				_exit_demo_to_title()
				return
		GameMode.PLAYING:
			wave_manager.update_game(actors_root)
			if not (GameState.player_killed or GameState.attack_wave_complete):
				_collide_actors()
			_update_camera()
			if GameState.attack_wave_complete:
				_enter_dialog(DialogKind.WAVE_COMPLETE)
			elif GameState.player_killed:
				if player.lives > 0:
					# Source stargate.monkey2:277-279 — instant restart, NO dialog.
					wave_manager.restart_game(actors_root)
				else:
					_enter_dialog(DialogKind.GAME_OVER)
		GameMode.DIALOG:
			# Source stargate.monkey2:236-244 — during the dialog, baiter/lander
			# warps continue and actors move, but collision and flag-setting are
			# suppressed. WaveManager.update_game early-returns on the flags so its
			# count-sync + flag-set tail doesn't run; we explicitly skip collision.
			wave_manager.update_game(actors_root)
			_update_camera()
			dialog_overlay.tick()
		GameMode.PAUSED:
			# Main keeps physics-processing while the tree is paused (we set Main
			# to PROCESS_MODE_ALWAYS in _ready, with children explicitly PAUSABLE).
			# That lets the pause polling below detect the unpause press and the
			# Q-to-quit key — Actors, Planet, WaveManager all halt because they're
			# PAUSABLE. No mode-specific work to do here.
			pass

	# Pause / quit-to-title / fullscreen polling — these work in every GameMode
	# including PAUSED (Main runs as ALWAYS so they stay live during pause).
	_handle_pause_input()
	_handle_fullscreen_input()

	if player != null and score_label != null:
		# Lives now rendered as ship icons by LivesIcons.gd (mirroring source's StatsView).
		# Two lines so the label fits in the 150 px column to the left of the
		# minimap (Williams Defender 1980 layout — see docs/game-analysis.md §11).
		score_label.text = "SCORE %d\nWAVE %d" % [player.score, GameState.attack_wave]


# --- State transitions --------------------------------------------------

func _enter_title() -> void:
	mode = GameMode.TITLE
	title_screen.visible = true
	score_label.visible = false
	title_screen.refresh_high_scores()
	# BG1 continuous background plays only during PLAYING — silence on title.
	Audio.stop_all_loops()
	# Reset the rising-edge tracker so a held Space at game-over doesn't carry over
	# into the title screen and prevent the next press from triggering start_game.
	_start_game_held = Input.is_action_pressed(&"start_game")


# --- Pause (P / gamepad Start) ------------------------------------------
#
# Esc was deliberately removed: in Safari, the browser intercepts Esc to exit
# HTML5 fullscreen mode, so binding pause to Esc made it impossible to pause
# in fullscreen-Safari without also leaving fullscreen.

# Pause overlay uses BBCode + [table=2] to match the visual style of the title
# screen's CONTROLS panel (TitleScreen.gd::INFO_BBCODE). Rendered by
# DialogOverlay.pause_text (RichTextLabel); the regular Label-based text_label
# is hidden while paused. Layout: right-aligned key, left-aligned action.
const _PAUSE_BBCODE: String = "[center][color=#ffff00][font_size=28]PAUSED[/font_size][/color][/center]

[center][color=#00ff00][font_size=18]CONTROLS[/font_size][/color][/center]
[center][color=#00ccff][table=2]
[cell][right][code]A[/code][/right][/cell][cell]  Pitch up[/cell]
[cell][right][code]Z[/code][/right][/cell][cell]  Pitch down[/cell]
[cell][right][code]Alt[/code] / [code]Shift[/code] / [code]X[/code][/right][/cell][cell]  Reverse[/cell]
[cell][right][code].[/code][/right][/cell][cell]  Thrust[/cell]
[cell][right][code]/[/code][/right][/cell][cell]  Fire[/cell]
[cell][right][code]H[/code][/right][/cell][cell]  Hyperspace[/cell]
[cell][right][code]S[/code][/right][/cell][cell]  Smart Bomb[/cell]
[cell][right][code]F[/code][/right][/cell][cell]  Fullscreen[/cell]
[cell][right][code]P[/code][/right][/cell][cell]  Resume[/cell]
[cell][right][code]Q[/code][/right][/cell][cell]  Quit to title[/cell]
[/table][/color][/center]"

# Rising-edge tracker for quit-to-title (Q) so a held key doesn't re-fire.
var _quit_held: bool = false


func _handle_pause_input() -> void:
	# Pause toggles between PLAYING/DIALOG and PAUSED. While PAUSED, Q quits to
	# title (run abandoned; score discarded). Both run from polling rather than
	# _input so the playtest tier's `Input.action_press(...)` drives them — that
	# helper only updates the polling state, it doesn't fire _input events.
	if Input.is_action_pressed(&"pause"):
		if not _pause_held:
			_pause_held = true
			if mode == GameMode.PLAYING or mode == GameMode.DIALOG:
				_enter_pause()
			elif mode == GameMode.PAUSED:
				_exit_pause()
	else:
		_pause_held = false

	if Input.is_action_pressed(&"quit_to_title"):
		if not _quit_held:
			_quit_held = true
			if mode == GameMode.PAUSED:
				_exit_pause_to_title()
	else:
		_quit_held = false


func _enter_pause() -> void:
	_pause_resume_mode = mode
	mode = GameMode.PAUSED
	# BG1 background pauses with the rest of the playfield.
	Audio.stop_all_loops()
	# Halt every PAUSABLE node in the tree. Actors, Planet, WaveManager, etc.
	# all stop ticking — fixes the long-standing bug where pressing pause only
	# halted Main's orchestration loop while each Actor's individual
	# _physics_process kept running.
	get_tree().paused = true
	# Hide the dialog if it was showing so the PAUSED overlay isn't fighting it.
	dialog_overlay.visible = false
	# Show "PAUSED" + controls listing via DialogOverlay's pause_text
	# RichTextLabel (BBCode [table=2] matching the title screen's layout).
	# The plain-text label used by show_dialog stays hidden while paused; we
	# restore visibility in _restore_dialog_defaults.
	dialog_overlay.text_label.visible = false
	dialog_overlay.pause_text.text = _PAUSE_BBCODE
	dialog_overlay.pause_text.visible = true
	dialog_overlay.background.color = Color(0, 0, 0, 0.5)
	dialog_overlay.visible = true


func _exit_pause() -> void:
	get_tree().paused = false
	_restore_dialog_defaults()
	mode = _pause_resume_mode
	dialog_overlay.visible = (mode == GameMode.DIALOG and dialog_overlay.active)
	# Resume background ambience when returning to active gameplay (not DIALOG fade).
	if mode == GameMode.PLAYING:
		Audio.start_loop("background", -12.0)


func _exit_pause_to_title() -> void:
	# Q-from-PAUSED: unpause the tree, then drop into the title screen. Actors
	# stay alive on the playfield behind the title (matches the game-over flow)
	# — they get cleared next time WaveManager.start_new_game runs.
	get_tree().paused = false
	_restore_dialog_defaults()
	_enter_title()


# Hide the pause overlay's RichTextLabel and restore the plain-text Label
# visibility. Also hides the whole DialogOverlay so the 50%-black backdrop set
# by _enter_pause doesn't bleed through into TITLE/PLAYING after a quit-to-title.
# Both paths out of PAUSED (resume → DIALOG/PLAYING, quit → TITLE) call this;
# _exit_pause then re-shows the overlay only if we're returning to a real
# DIALOG that was already active.
func _restore_dialog_defaults() -> void:
	dialog_overlay.pause_text.visible = false
	dialog_overlay.text_label.visible = true
	dialog_overlay.visible = false


# --- Fullscreen toggle (F / gamepad Select) -----------------------------

# On desktop: switches DisplayServer between WINDOWED and FULLSCREEN.
# On the Web export: the same call invokes the HTML5 Fullscreen API; the browser
# requires a user gesture (this key press counts) and reserves ESC as the exit key.
func _handle_fullscreen_input() -> void:
	if Input.is_action_pressed(&"fullscreen"):
		if not _fullscreen_held:
			_fullscreen_held = true
			_toggle_fullscreen()
	else:
		_fullscreen_held = false


func _toggle_fullscreen() -> void:
	var current: int = DisplayServer.window_get_mode()
	if current == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or current == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _on_title_start_pressed() -> void:
	# Source: ContentView = playView; StartNewGame(); playing = True
	title_screen.visible = false
	score_label.visible = true
	_reset_player_state()
	wave_manager.start_new_game(actors_root)
	mode = GameMode.PLAYING
	# Defender's iconic heartbeat cue (HBDV, sound ROM cmd $01) — fires once at
	# game start. Layered with BG1 (cmd $0F) which loops continuously under
	# gameplay. See docs/vendor/defender-arcade.md §3.
	Audio.play("heartbeat", -6.0)
	Audio.start_loop("background", -12.0)


# --- Attract-mode demo (docs/plans/attract-demo-plan.md) ----------------

func _enter_demo() -> void:
	mode = GameMode.DEMO
	# Title stays visible at 30% opacity — TERRA SENTINEL wordmark anchors the screen
	# while the bot plays beneath. demo_overlay flag swaps Content to the minimal
	# wordmark-only bbcode (no controls table over gameplay).
	title_screen.visible = true
	title_screen.modulate.a = 0.3
	title_screen.demo_overlay = true
	title_screen._render_current_phase()
	score_label.visible = false
	_reset_player_state()
	player.invincible = true
	player.bot_controller = BotController.new()
	GameState.demo_active = true
	Audio.demo_mute = true
	_idle_timer = 0.0
	wave_manager.start_new_game(actors_root)


# Common teardown — bot off, audio on, flags cleared. Caller picks next mode
# via _on_title_start_pressed (→ PLAYING) or _exit_demo_to_title (→ TITLE).
func _exit_demo() -> void:
	player.bot_controller = null
	player.invincible = START_INVINCIBLE
	GameState.demo_active = false
	Audio.demo_mute = false
	# Restore the full title overlay for whatever screen comes next.
	title_screen.modulate.a = 1.0
	title_screen.demo_overlay = false
	title_screen._render_current_phase()
	_idle_timer = 0.0


func _exit_demo_to_title() -> void:
	_exit_demo()
	_enter_title()


# Zero score, restock lives + Smart Bombs. Used by demo enter and by
# _on_title_start_pressed for fresh game starts.
func _reset_player_state() -> void:
	player.score = 0
	player.lives = 3
	player.smart_bombs = Player.SMART_BOMB_START_COUNT
	player.hyperspace_invuln_ticks = 0


# True if any "wake" action (gameplay or system) is currently held. start_game is
# tracked separately so the TITLE branch can debounce it for the start-game flow.
func _any_wake_action_pressed() -> bool:
	for action in _DEMO_WAKE_ACTIONS:
		if Input.is_action_pressed(action):
			return true
	return false


func _enter_dialog(kind: int) -> void:
	mode = GameMode.DIALOG
	dialog_kind = kind
	var text: String = ""
	if kind == DialogKind.WAVE_COMPLETE:
		text = "ATTACK WAVE %d COMPLETE" % GameState.attack_wave
	else:
		text = "GAME OVER"
		# Polish pass: persist the final score before the dialog timer ticks down.
		HighScores.add_score(player.score)
		# BG1 background goes silent immediately on game-over.
		Audio.stop_all_loops()
	dialog_overlay.show_dialog(text, DIALOG_TICKS)


func _on_dialog_expired() -> void:
	if dialog_kind == DialogKind.GAME_OVER:
		# Source: ContentView = titlePage; playing = False
		# (The next StartNewGame call from the title will reset score/lives.)
		_enter_title()
	else:
		# WAVE_COMPLETE → next wave
		wave_manager.restart_game(actors_root)
		mode = GameMode.PLAYING


# --- Collision (port of actor.monkey2:313-346) --------------------------

func _collide_actors() -> void:
	for actor_type in ActorRegistry.collision_matrix.keys():
		var targets: Array = ActorRegistry.collision_matrix[actor_type]
		var attackers := get_tree().get_nodes_in_group(ActorRegistry._group_name_for(actor_type))
		for a_node in attackers:
			var a := a_node as Actor
			if a == null or a.state <= 0: continue
			for target_type in targets:
				var defenders := get_tree().get_nodes_in_group(ActorRegistry._group_name_for(target_type))
				for t_node in defenders:
					var t := t_node as Actor
					if t == null or t.state <= 0: continue
					if a.coll_rect.intersects(t.coll_rect):
						a.on_collide(t)
						if a.state <= 0: break


# --- Debug toggles ------------------------------------------------------
# F1: flip player invincibility.
# F2: explode every live humanoid — used to force entry into Space mode
#     without playing through ~5 minutes of natural humanoid loss. The
#     entry detection in WaveManager.update_game fires next tick.

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F1:
			if player != null:
				player.invincible = not player.invincible
				_update_invincible_display()
		elif event.physical_keycode == KEY_F2:
			_debug_destroy_all_humanoids()
	# (Pause / quit-to-title / title-screen "Press Space" handling lives in
	# _physics_process via polling — see _handle_pause_input and _start_game_held.
	# _input alone would skip events from Input.action_press, which is how the
	# playtest tier drives input.)


func _debug_destroy_all_humanoids() -> void:
	for node in get_tree().get_nodes_in_group(ActorRegistry._group_name_for(Actor.TYPE_HUMANOID)):
		var h: Humanoid = node as Humanoid
		if h != null and h.state > 0:
			h.explode()


func _update_invincible_display() -> void:
	if invincible_label != null and player != null:
		invincible_label.visible = player.invincible


# Camera anchors the player at screen-x = player.render_x (≈144 when facing right).
# Y is centred on the *playfield* (the band below the scanner), not the viewport, so
# the playfield occupies screen Y=[SCANNER_HEIGHT, WINDOW_HEIGHT] and never overlaps
# the minimap. World Y=0 (top of playfield) maps to screen Y=SCANNER_HEIGHT.
# The Monkey 2 sample achieved this via mojox layout views (separate GameView +
# ScannerView rectangles); the Godot port collapses to a single viewport and offsets
# the camera instead.
func _update_camera() -> void:
	if player == null or camera == null:
		return
	camera.global_position = Vector2(
		player.position.x - player.render_x + float(World.VIEW_WIDTH) * 0.5,
		float(World.VIEW_HEIGHT) * 0.5 - float(World.SCANNER_HEIGHT) * 0.5)


# --- Registry initialization --------------------------------------------

func _install_collision_matrix() -> void:
	# Terrain is deliberately absent here: in Defender the mountains are scenery,
	# not obstacles — neither the ship nor the lazer collides with them. Don't add
	# a terrain type to these lists.
	ActorRegistry.collision_matrix[Actor.TYPE_PLAYER] = [
		Actor.TYPE_LANDER, Actor.TYPE_BULLET, Actor.TYPE_MUTANT,
		Actor.TYPE_BOMBER, Actor.TYPE_BOMB, Actor.TYPE_BAITER]
	ActorRegistry.collision_matrix[Actor.TYPE_LAZER] = [
		Actor.TYPE_HUMANOID, Actor.TYPE_LANDER, Actor.TYPE_MUTANT,
		Actor.TYPE_BOMBER, Actor.TYPE_POD, Actor.TYPE_SWARMER, Actor.TYPE_BAITER]
	ActorRegistry.collision_matrix[Actor.TYPE_HUMANOID] = [Actor.TYPE_PLAYER]


func _install_actor_points() -> void:
	# Per-kill point values matching Williams Defender 1980. See docs/waves.md §8.4.
	ActorRegistry.actor_points[Actor.TYPE_LANDER] = 150
	ActorRegistry.actor_points[Actor.TYPE_MUTANT] = 150
	ActorRegistry.actor_points[Actor.TYPE_BAITER] = 200
	ActorRegistry.actor_points[Actor.TYPE_BOMBER] = 250
	ActorRegistry.actor_points[Actor.TYPE_POD] = 1000
	ActorRegistry.actor_points[Actor.TYPE_SWARMER] = 150
	ActorRegistry.actor_points[Actor.TYPE_BULLET] = 75


# Source: BlipColors set in each Init*() function. Note: Bullet, Bomb, Bonus, Lazer
# are deliberately omitted — they have no blip on the original scanner.
func _install_blip_colors() -> void:
	ActorRegistry.blip_colors[Actor.TYPE_PLAYER] = Color(1, 1, 1, 1)        # white
	ActorRegistry.blip_colors[Actor.TYPE_HUMANOID] = Color(1, 0, 1, 1)      # magenta
	ActorRegistry.blip_colors[Actor.TYPE_LANDER] = Color(0, 1, 0, 1)        # green
	ActorRegistry.blip_colors[Actor.TYPE_MUTANT] = Color(0, 0.3, 0, 1)      # dark green
	ActorRegistry.blip_colors[Actor.TYPE_BOMBER] = Color(1, 0, 0.5, 1)      # pink
	ActorRegistry.blip_colors[Actor.TYPE_POD] = Color(1, 0.5, 1, 1)         # light pink
	ActorRegistry.blip_colors[Actor.TYPE_SWARMER] = Color(1, 0.25, 0, 1)    # orange
	ActorRegistry.blip_colors[Actor.TYPE_BAITER] = Color(0, 1, 1, 1)        # cyan
