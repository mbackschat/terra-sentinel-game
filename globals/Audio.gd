extends Node

# Audio scaffold per verbatim-port policy.
#
# Source state (2026-05-25): every `PlaySound(...)` call in the Monkey 2 codebase
# is commented out — see actor.monkey2:90, lander.monkey2:113, player.monkey2:92.
# Whoever last updated the sample built it silent and we preserve that. The four
# .wav files in assets/sounds/ are copied from src/ for future use; this autoload
# is the scaffolded API that the (currently commented) Audio.play() calls in the
# ported actors will eventually use when the audio polish pass enables them.
#
# To enable sounds later: uncomment the call sites (search for `# Audio.play(`)
# and call `Audio.init_sounds()` from Main._ready before any actor spawns.

const SOUND_PATHS: Dictionary = {
	"laser": "res://assets/sounds/Laser_Shoot5.wav",
	"explosion": "res://assets/sounds/Explosion6.wav",
	"powerup": "res://assets/sounds/Powerup8.wav",
	"powerup_alt": "res://assets/sounds/Powerup10.wav",
	# HBDV (cmd $01 in Defender's sound ROM, "Heart-Beat Distorto") — a 1.2 s
	# one-shot that fires at game start. The arcade also has a separate
	# continuous heartbeat background (BG1, cmd $0F) which we don't yet have an
	# asset for. See docs/vendor/defender-arcade.md §3.
	"heartbeat": "res://assets/sounds/bg_heartbeat.wav",
}

# Looping background sounds. Each gets its own dedicated AudioStreamPlayer.
# BG1 (Defender sound ROM cmd $0F, FNOISE engine) — the continuous low rumbling
# pulse that runs under arcade gameplay. Distinct from the HBDV one-shot
# heartbeat in SOUND_PATHS. See docs/vendor/defender-arcade.md §3.2.
const LOOP_PATHS: Dictionary = {
	"background": "res://assets/sounds/bg_background.wav",
}

# Eight-voice player pool — same shape as the migration doc §3.6 example.
const POOL_SIZE: int = 8

var _sounds: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _loop_players: Dictionary = {}   # name -> AudioStreamPlayer (one per loop)
var _initialized: bool = false

# Attract-mode hook: when true, play() and start_loop() are no-ops. Set by Main
# on demo enter/exit so the bot's lazer firing doesn't turn the title into a
# concert. Active loops are also stopped when this flips true.
var demo_mute: bool = false


# Lazy init: only sets up players + loads streams when called. The verbatim port
# never calls this, so the autoload has zero startup cost.
func init_sounds() -> void:
	if _initialized:
		return
	for key in SOUND_PATHS:
		var stream: AudioStream = load(SOUND_PATHS[key]) as AudioStream
		if stream != null:
			_sounds[key] = stream
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# One dedicated player per looping sound. We set both loop_mode and loop_end
	# at runtime because Godot's WAV importer doesn't auto-fill loop_end from the
	# `edit/loop_end=-1` import param — the resulting AudioStreamWAV has
	# loop_end=0, which means "loop samples 0..0" (empty), so playback ends
	# immediately after the first iteration. Set loop_end to the actual sample
	# count so the loop is the full file.
	for key in LOOP_PATHS:
		var loop_stream: AudioStream = load(LOOP_PATHS[key]) as AudioStream
		if loop_stream == null:
			continue
		if loop_stream is AudioStreamWAV:
			var w := loop_stream as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			if w.loop_end <= 0:
				w.loop_end = int(w.get_length() * float(w.mix_rate))
		var lp := AudioStreamPlayer.new()
		lp.stream = loop_stream
		add_child(lp)
		_loop_players[key] = lp
	_initialized = true


# Play a named sound at the given volume. No-op until init_sounds() is called.
# Source mapping:
#   "laser"     ← Laser_Shoot5.wav     (player.monkey2:92, commented)
#   "explosion" ← Explosion6.wav       (actor.monkey2:90, commented)
#   "powerup"   ← Powerup8.wav         (lander.monkey2:113, commented)
func play(sound_name: String, volume_db: float = 0.0) -> void:
	if demo_mute:
		return
	if not _initialized:
		return
	if not _sounds.has(sound_name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sounds[sound_name]
			p.volume_db = volume_db
			p.play()
			return


# Start (or restart) a looping background sound. Idempotent — calling while the
# loop is already playing just adjusts the volume. Respects demo_mute.
func start_loop(name: String, volume_db: float = 0.0) -> void:
	if demo_mute:
		return
	if not _initialized:
		return
	if not _loop_players.has(name):
		return
	var p: AudioStreamPlayer = _loop_players[name]
	p.volume_db = volume_db
	if not p.playing:
		p.play()


func stop_loop(name: String) -> void:
	if not _loop_players.has(name):
		return
	var p: AudioStreamPlayer = _loop_players[name]
	if p.playing:
		p.stop()


# Halt every active loop. Called from Main on TITLE/GAME_OVER/PAUSE transitions
# so the heartbeat doesn't bleed across gameplay boundaries.
func stop_all_loops() -> void:
	for name in _loop_players:
		stop_loop(name)
