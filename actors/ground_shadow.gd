extends RefCounted

# The dark patch under whoever stands on a tile and whatever lies on it: without
# it the glyphs seem to float. Stepped on the glyphs' 4 px cells, quite still.

const NAME = "GroundShadow"
const CELL = 4
const FOOT = Vector2(0, 12) # from the middle of the sprite to where it touches the ground

static var _patches := {}

static func _patch(cells: int) -> Texture2D:
	if not _patches.has(cells):
		var rows = 3
		var image = Image.create(cells * CELL, rows * CELL, false, Image.FORMAT_RGBA8)
		for x in cells:
			for y in rows:
				var out = Vector2((x + 0.5) / cells * 2.0 - 1.0, (y + 0.5) / rows * 2.0 - 1.0).length()
				if out < 1.12: image.fill_rect(Rect2i(x * CELL, y * CELL, CELL, CELL), Color(0, 0, 0, 0.55 if out < 0.7 else 0.30))
		_patches[cells] = ImageTexture.create_from_image(image)
	return _patches[cells]

# Someone standing: the patch goes with the sprite as it steps from tile to tile.
static func under(sprite: Sprite2D, flying := false):
	var patch = _own(sprite)
	patch.texture = _patch(5 if flying else 7)
	patch.show_behind_parent = true
	patch.scale = Vector2.ONE / sprite.scale
	patch.position = (FOOT + Vector2(0, 3 if flying else 0)) * patch.scale
	patch.modulate = Color(1, 1, 1, 0.6 if flying else 1.0)

# Something lying there: the patch belongs to the tile, not to the sprite.
static func below(thing: Node2D):
	var patch = _own(thing)
	patch.texture = _patch(6)
	patch.position = Vector2(16, 16) + FOOT
	thing.move_child(patch, 0)

static func clear(holder: Node):
	var old = holder.get_node_or_null(NAME)
	if old: old.free()

static func _own(holder: Node) -> Sprite2D:
	var patch = holder.get_node_or_null(NAME)
	if patch == null:
		patch = Sprite2D.new()
		patch.name = NAME
		patch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(patch)
	return patch
