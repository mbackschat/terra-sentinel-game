extends Node

# Cylindrical coordinate helpers ported from game.monkey2:55-92.
# The world is a 1-D torus on X: positions live in [0, PLANET_WIDTH).

const WINDOW_WIDTH: int = 960
const WINDOW_HEIGHT: int = 540

const SCANNER_HEIGHT: int = 80
const SCANNER_WIDTH: int = SCANNER_HEIGHT * 8        # 640

const PLANET_HEIGHT: int = WINDOW_HEIGHT - SCANNER_HEIGHT   # 460
const PLANET_WIDTH: int = PLANET_HEIGHT * 8                 # 3680

const VIEW_WIDTH: int = WINDOW_WIDTH                        # 960
const VIEW_HEIGHT: int = PLANET_HEIGHT                      # 460
const VIEW_X: int = (PLANET_WIDTH - VIEW_WIDTH) / 2         # 1360

# Terrain heights at each planet-X column. Populated by the Planet scene
# (or by tests directly). Read by Humanoid and any actor needing ground level.
var mountains: PackedFloat32Array = PackedFloat32Array()


func mountain_y(x: float) -> float:
	if mountains.is_empty():
		return float(PLANET_HEIGHT - 16)   # fall back to nominal ground line
	var idx: int = int(wrap_x(x))
	return mountains[idx]


func wrap_x(x: float) -> float:
	if x >= PLANET_WIDTH:
		return x - PLANET_WIDTH
	if x < 0.0:
		return x + PLANET_WIDTH
	return x


func delta_x(sx: float, dx: float) -> float:
	var t := dx - sx
	if t >= PLANET_WIDTH * 0.5:
		return t - PLANET_WIDTH
	if t < -PLANET_WIDTH * 0.5:
		return t + PLANET_WIDTH
	return t


func scanner_x(x: float) -> float:
	return wrap_x(x - GameState.scroll_x)


func render_x(x: float) -> float:
	return scanner_x(x) - VIEW_X


func planet_x(x: float) -> float:
	return wrap_x(GameState.scroll_x + VIEW_X + x)


func random_position() -> Vector2:
	return Vector2(randf() * PLANET_WIDTH,
				   randf() * (PLANET_HEIGHT * 0.5) + PLANET_HEIGHT * 0.25)


func random_velocity(magnitude: float = 1.0) -> Vector2:
	var an := randf() * TAU
	return Vector2(cos(an), sin(an)) * magnitude
