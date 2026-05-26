extends GdUnitTestSuite


func test_smoke_toolchain_works() -> void:
	assert_int(1).is_equal(1)


func test_smoke_godot_version() -> void:
	var version: Dictionary = Engine.get_version_info()
	assert_int(version.major).is_equal(4)
	assert_int(version.minor).is_greater_equal(6)
