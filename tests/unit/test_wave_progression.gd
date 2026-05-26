extends GdUnitTestSuite

# Tier 1 — Pure logic on the per-wave count derivation (game.monkey2:150-175).
# WaveManager.next_attack_wave is a pure mutator on GameState — we set the wave
# counter and assert the derived fields.


func before_test() -> void:
	GameState.reset()


func test_wave_1_difficulty_zero() -> void:
	# Source: Difficulty = Sqrt(Min((AttackWave-1)/20.0, 1.0))
	WaveManager.compute_for_wave(1)
	assert_float(GameState.difficulty).is_equal_approx(0.0, 0.001)


func test_wave_21_difficulty_one() -> void:
	# Saturation at wave 21: (21-1)/20 = 1.0 → sqrt(1.0) = 1.0
	WaveManager.compute_for_wave(21)
	assert_float(GameState.difficulty).is_equal_approx(1.0, 0.001)


func test_wave_6_difficulty_is_sqrt_quarter() -> void:
	# (6-1)/20 = 0.25 → sqrt = 0.5
	WaveManager.compute_for_wave(6)
	assert_float(GameState.difficulty).is_equal_approx(0.5, 0.001)


# --- Defender 1980 roster lookup ---------------------------------------
# Williams Defender uses a fixed 4-row table: waves 1, 2, 3, and 4+. The port
# previously used smooth formulas (mini(wave*5+15, 30), clampi((wave-2)*3, 0, 9),
# clampi(wave-1, 0, 5)) that overshot Defender at every wave; the lookup table
# below restores arcade-faithful counts. See docs/waves.md §8.1 and §8.6 step 1.

func test_wave_1_defender_roster() -> void:
	# Defender wave 1: 15 landers, 0 bombers, 0 pods — gentle tutorial wave.
	WaveManager.compute_for_wave(1)
	assert_int(GameState.landers_to_warp).is_equal(15)
	assert_int(GameState.active_bombers).is_equal(0)
	assert_int(GameState.active_pods).is_equal(0)


func test_wave_2_defender_roster() -> void:
	# Defender wave 2: 20 / 3 / 1.
	WaveManager.compute_for_wave(2)
	assert_int(GameState.landers_to_warp).is_equal(20)
	assert_int(GameState.active_bombers).is_equal(3)
	assert_int(GameState.active_pods).is_equal(1)


func test_wave_3_defender_roster() -> void:
	# Defender wave 3: 20 / 4 / 3.
	WaveManager.compute_for_wave(3)
	assert_int(GameState.landers_to_warp).is_equal(20)
	assert_int(GameState.active_bombers).is_equal(4)
	assert_int(GameState.active_pods).is_equal(3)


func test_wave_4_through_n_defender_final() -> void:
	# Defender flattens at wave 4: 20 / 5 / 4 forever after. Escalation thereafter
	# comes from the difficulty curve (velocity/fire-rate scaling), not roster size.
	for wave in [4, 5, 6, 10, 21]:
		WaveManager.compute_for_wave(wave)
		assert_int(GameState.landers_to_warp).is_equal(20)
		assert_int(GameState.active_bombers).is_equal(5)
		assert_int(GameState.active_pods).is_equal(4)


# --- Humanoid replenish every 5 waves -----------------------------------

func test_wave_5_replenishes_humanoids() -> void:
	# Source: If AttackWave Mod 5=0 → ActiveHumanoids = 10
	GameState.active_humanoids = 3   # we've lost some
	WaveManager.compute_for_wave(5)
	assert_int(GameState.active_humanoids).is_equal(10)


func test_wave_3_does_not_replenish_humanoids() -> void:
	GameState.active_humanoids = 7
	WaveManager.compute_for_wave(3)
	assert_int(GameState.active_humanoids).is_equal(7)


# --- Mutants, swarmers, landers start at 0 ------------------------------

func test_active_mutants_starts_zero_each_wave() -> void:
	GameState.active_mutants = 5
	WaveManager.compute_for_wave(7)
	assert_int(GameState.active_mutants).is_equal(0)


func test_active_swarmers_starts_zero_each_wave() -> void:
	GameState.active_swarmers = 8
	WaveManager.compute_for_wave(7)
	assert_int(GameState.active_swarmers).is_equal(0)


func test_active_landers_starts_zero_each_wave() -> void:
	# Landers are spawned over time via warp_landers — start count is 0.
	GameState.active_landers = 5
	WaveManager.compute_for_wave(7)
	assert_int(GameState.active_landers).is_equal(0)


# --- Baiter timer ramps with difficulty --------------------------------

func test_wave_1_init_baiter_timer_is_2400() -> void:
	# Source: InitBaiterTimer = 2400 - 1200*Difficulty → wave 1 (diff=0) = 2400
	WaveManager.compute_for_wave(1)
	assert_int(GameState.init_baiter_timer).is_equal(2400)


func test_wave_21_init_baiter_timer_is_1200() -> void:
	# difficulty=1 → 2400 - 1200 = 1200
	WaveManager.compute_for_wave(21)
	assert_int(GameState.init_baiter_timer).is_equal(1200)


func test_baiter_timer_matches_init_at_wave_start() -> void:
	WaveManager.compute_for_wave(1)
	assert_int(GameState.baiter_timer).is_equal(GameState.init_baiter_timer)
