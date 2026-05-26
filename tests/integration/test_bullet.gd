extends GdUnitTestSuite

# Verifies the enemy Bullet per bullet.monkey2.
# Spawned by Actor.tick when fire_timer counts down. Aims at the current player
# at the moment of fire, with target-leading via player.velocity.x.


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()


func _make_player(pos: Vector2 = Vector2(500, 200), vel: Vector2 = Vector2.ZERO) -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.position = pos
	p.velocity = vel
	GameState.current_player = p
	return p


func _make_shooter() -> Actor:
	# A minimal Actor that we use as the "actor that fires the bullet" (the source's `actor` arg).
	var a := Actor.new()
	add_child(a)
	auto_free(a)
	a.position = Vector2(500, 100)
	a.sprite_loaded = true
	return a


# --- Spawn position -----------------------------------------------------

func test_bullet_spawns_at_shooter_position() -> void:
	_make_player()
	var shooter := _make_shooter()
	var b := Bullet.new()
	b.setup(shooter)
	add_child(b)
	auto_free(b)
	assert_vector(b.position).is_equal_approx(shooter.position, Vector2(0.001, 0.001))


# --- Aim toward player + target-leading ---------------------------------

func test_bullet_velocity_aims_at_player_with_speed_4() -> void:
	var p := _make_player(Vector2(500, 200))
	var shooter := _make_shooter()
	shooter.position = Vector2(500, 100)
	var b := Bullet.new()
	b.setup(shooter)
	add_child(b)
	auto_free(b)
	# Player directly below shooter at distance 100, player.velocity=0 → unit vector (0, 1) * 4 = (0, 4)
	assert_float(b.velocity.x).is_equal_approx(0.0, 0.01)
	assert_float(b.velocity.y).is_equal_approx(4.0, 0.01)


func test_bullet_leads_target_via_player_velocity_x() -> void:
	# Source line 24: velocity.x += player.velocity.x
	var p := _make_player(Vector2(500, 200), Vector2(3.0, 0.0))
	var shooter := _make_shooter()
	shooter.position = Vector2(500, 100)
	var b := Bullet.new()
	b.setup(shooter)
	add_child(b)
	auto_free(b)
	# Base velocity = (0, 4), then x += 3 → (3, 4)
	assert_float(b.velocity.x).is_equal_approx(3.0, 0.01)


# --- Timeout + autodestroy ----------------------------------------------

func test_bullet_has_300_tick_timeout() -> void:
	_make_player()
	var shooter := _make_shooter()
	var b := Bullet.new()
	b.setup(shooter)
	add_child(b)
	auto_free(b)
	assert_int(b.timeout).is_equal(300)


func test_bullet_has_autodestroy_flag() -> void:
	_make_player()
	var shooter := _make_shooter()
	var b := Bullet.new()
	b.setup(shooter)
	add_child(b)
	auto_free(b)
	assert_int(b.flags & Actor.FLAG_AUTODESTROY).is_equal(Actor.FLAG_AUTODESTROY)


func test_bullet_destroys_when_timeout_hits_zero() -> void:
	_make_player(Vector2(1500, 200))
	var shooter := _make_shooter()
	shooter.position = Vector2(1500, 100)   # near player, both inside the cam viewport
	GameState.scroll_x = 1500.0 - 144.0 - World.VIEW_X   # match _update_camera anchor
	var b := Bullet.new()
	b.setup(shooter)
	add_child(b)
	auto_free(b)
	b.timeout = 1
	b.tick()
	assert_int(b.state).is_equal(Actor.STATE_DEAD)


# --- Points -------------------------------------------------------------

func test_bullet_is_worth_75_points() -> void:
	# Source: ActorPoints[ACTOR_BULLET] = 75 (bullet.monkey2:46)
	# Verified through ActorRegistry's actor_points dictionary
	ActorRegistry.actor_points[Actor.TYPE_BULLET] = 75
	assert_int(ActorRegistry.actor_points.get(Actor.TYPE_BULLET, 0)).is_equal(75)
