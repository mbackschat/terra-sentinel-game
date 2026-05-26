extends Node

# Globals from game.monkey2 lines 19-41. Populated/cleared by WaveManager.

var score: int = 0
var lives: int = 3

# Source uses a `Global PlayerUp:Player` referenced by Mutant, Baiter, Bullet, Bomber.
# Set by Main when the player is spawned; read by enemy AI that needs to target the player.
var current_player: Player = null

var scroll_x: float = 0.0

var attack_wave: int = 0
var difficulty: float = 0.0

var active_humanoids: int = 0
var active_landers: int = 0
var active_mutants: int = 0
var active_bombers: int = 0
var active_pods: int = 0
var active_swarmers: int = 0
var active_enemies: int = 0

var landers_to_warp: int = 0
var lander_warp_timer: int = 0

var init_baiter_timer: int = 0
var baiter_timer: int = 0

var attack_wave_complete: bool = false
var player_killed: bool = false

# Williams Defender 1980 planet-destroyed "Space" mode. Entered when every
# humanoid is gone; the next wave becomes mutants-only on a starfield-only
# background. Cleared at the next %5 restock wave. See docs/waves.md §8.6 step 5.
var in_space_mode: bool = false

# Attract-mode flag. WaveManager suppresses Space-mode entry and tops up humanoid
# and lander counts when set, so the demo plays wave 1 forever. Set by Main on
# demo enter/exit. See docs/plans/attract-demo-plan.md.
var demo_active: bool = false


func reset() -> void:
	score = 0
	lives = 3
	current_player = null
	scroll_x = 0.0
	attack_wave = 0
	difficulty = 0.0
	active_humanoids = 0
	active_landers = 0
	active_mutants = 0
	active_bombers = 0
	active_pods = 0
	active_swarmers = 0
	active_enemies = 0
	landers_to_warp = 0
	lander_warp_timer = 0
	init_baiter_timer = 0
	baiter_timer = 0
	attack_wave_complete = false
	player_killed = false
	in_space_mode = false
	demo_active = false
