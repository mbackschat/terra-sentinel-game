extends GdUnitTestSuite

# Tier 1 — Score table assertions. The points-per-kill table is installed by
# Main._install_actor_points and consumed by the collision/kill paths via
# ActorRegistry.actor_points. These tests instantiate Main only to invoke that
# installer; no scene tree is required.
#
# Williams Defender 1980 reference values from docs/waves.md §8.4.


func before_test() -> void:
	# Each test rebuilds the table from a fresh Main, so reset first.
	ActorRegistry.reset()
	ActorRegistry.actor_points = {}


func _install() -> void:
	var main := Main.new()
	main._install_actor_points()
	main.free()


# --- Defender 1980 reference values ------------------------------------

func test_lander_point_value_matches_defender() -> void:
	# Defender 1980: 150 points per Lander.
	_install()
	assert_int(ActorRegistry.actor_points[Actor.TYPE_LANDER]).is_equal(150)


func test_mutant_point_value_matches_defender() -> void:
	# Defender 1980: 150 points per Mutant. Port previously had 200 — corrected
	# as part of docs/waves.md §8.6 step 2.
	_install()
	assert_int(ActorRegistry.actor_points[Actor.TYPE_MUTANT]).is_equal(150)


func test_baiter_point_value_matches_defender() -> void:
	# Defender 1980: 200 points per Baiter.
	_install()
	assert_int(ActorRegistry.actor_points[Actor.TYPE_BAITER]).is_equal(200)


func test_bomber_point_value_matches_defender() -> void:
	# Defender 1980: 250 points per Bomber.
	_install()
	assert_int(ActorRegistry.actor_points[Actor.TYPE_BOMBER]).is_equal(250)


func test_pod_point_value_matches_defender() -> void:
	# Defender 1980: 1000 points per Pod (base; smart-bomb kill of pod + swarmers
	# scores 1150-2050 once §8.6 step 4 lands).
	_install()
	assert_int(ActorRegistry.actor_points[Actor.TYPE_POD]).is_equal(1000)


func test_swarmer_point_value_matches_defender() -> void:
	# Defender 1980: 150 points per Swarmer. Port previously had 100 — corrected
	# as part of docs/waves.md §8.6 step 2.
	_install()
	assert_int(ActorRegistry.actor_points[Actor.TYPE_SWARMER]).is_equal(150)
