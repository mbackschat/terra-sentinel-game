class_name Sprites
extends Object

# Port of assets.monkey2's `GrabImage` / `GrabAnim` helpers + every `InitX()`
# function's atlas-region call. The Monkey 2 source loads one PNG at startup and
# extracts sub-images per actor type; we mirror that with a static class — no
# autoload needed, no per-instance state, no editor .tres files.
#
# All atlas coordinates below come straight from the source (`bananas/stargate/
# src/<actor>.monkey2:InitX`). If the atlas is ever swapped, only this file
# changes — each Actor subclass references the symbolic constants below.

const ATLAS: Texture2D = preload("res://assets/sprites/stargatesprites.png")


# --- assets.monkey2 helper translation ---------------------------------

# Build a single-frame AtlasTexture for a sub-region of the atlas.
static func grab_image(x: int, y: int, w: int, h: int) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = ATLAS
	t.region = Rect2(float(x), float(y), float(w), float(h))
	return t


# Build a horizontal animation as an array of AtlasTextures, each `pitch` pixels
# apart starting at (x, y). Mirrors `GrabAnim(x, y, w, h, count, pitch)` in
# assets.monkey2. Single-frame anims pass pitch=0.
static func grab_anim(x: int, y: int, w: int, h: int, count: int, pitch: int) -> Array[AtlasTexture]:
	var arr: Array[AtlasTexture] = []
	for i in count:
		arr.append(grab_image(x + i * pitch, y, w, h))
	return arr


# --- Per-actor anim arrays (eagerly built at first class access) -------
# Source: each actor's InitX() function in bananas/stargate/src/<name>.monkey2.

static var PLAYER_ANIM:   Array[AtlasTexture] = grab_anim( 44,  27, 30, 12, 1,  0)
static var HUMANOID_ANIM: Array[AtlasTexture] = grab_anim(164,   1,  6, 16, 2, 36)
static var LANDER_ANIM:   Array[AtlasTexture] = grab_anim(204, 169, 18, 16, 4, 60)
static var MUTANT_ANIM:   Array[AtlasTexture] = grab_anim(  0,   1, 18, 16, 1,  0)
static var BOMBER_ANIM:   Array[AtlasTexture] = grab_anim(308,   0, 12, 16, 4, 52)
static var BAITER_ANIM:   Array[AtlasTexture] = grab_anim(338, 144, 22,  8, 4, 68)
static var POD_ANIM:      Array[AtlasTexture] = grab_anim(112,   0, 14, 14, 1,  0)
static var SWARMER_ANIM:  Array[AtlasTexture] = grab_anim(  0,  26, 10,  8, 1,  0)
static var BULLET_ANIM:   Array[AtlasTexture] = grab_anim(578,   0,  6,  6, 1,  0)
static var BOMB_ANIM:     Array[AtlasTexture] = grab_anim(542,   1,  6,  6, 2, 36)
static var BONUS_ANIM:    Array[AtlasTexture] = grab_anim( 68, 101, 22, 10, 1,  0)
