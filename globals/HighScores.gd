extends Node

# Polish-pass feature (not in source): persistent top-5 scores in user://highscores.cfg.
# Loaded once at game start; updated on each game-over before the dialog runs.

const SAVE_PATH: String = "user://highscores.cfg"
const SECTION: String = "scores"
const KEY: String = "top"
const MAX_ENTRIES: int = 5

# In-memory cache, sorted descending. Empty array means no scores yet.
var scores: Array[int] = []


func _ready() -> void:
	load_scores()


func load_scores() -> void:
	scores.clear()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var data: Variant = cfg.get_value(SECTION, KEY, [])
	if not (data is Array):
		return
	for v in data:
		if v is int:
			scores.append(v)
	scores.sort()
	scores.reverse()
	_truncate()


func save_scores() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, KEY, scores)
	cfg.save(SAVE_PATH)


# Insert a new score; returns true if it made the top-N list. Sorts descending and
# trims to MAX_ENTRIES.
func add_score(value: int) -> bool:
	if value <= 0:
		return false
	# Qualifies if list isn't full OR beats the lowest entry.
	var qualifies: bool = scores.size() < MAX_ENTRIES or value > scores[-1]
	if not qualifies:
		return false
	scores.append(value)
	scores.sort()
	scores.reverse()
	_truncate()
	save_scores()
	return true


# Returns the top score, or 0 if none recorded yet.
func top_score() -> int:
	if scores.is_empty():
		return 0
	return scores[0]


func clear() -> void:
	scores.clear()
	save_scores()


func _truncate() -> void:
	if scores.size() > MAX_ENTRIES:
		scores.resize(MAX_ENTRIES)
