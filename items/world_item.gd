extends Node2D

class_name WorldItem

const GroundShadow = preload("res://actors/ground_shadow.gd")

# `position` is exactly the corner of the tile it lies on: every rule that asks
# what is on a tile goes by it. Shift the sprite, never the node, for looks.
var item_data: BaseItem

@onready var label = $Label
var _bob_tween: Tween

func _ready():
	z_index = 4
	if item_data:
		_update_label()

func _exit_tree():
	if _bob_tween:
		_bob_tween.kill()
		_bob_tween = null

func set_item(data: BaseItem):
	item_data = data
	if is_inside_tree():
		_update_label()

func _update_label():
	if item_data and item_data.name:
		$Sprite2D.texture = ItemLooks.texture_of(item_data)
		$Sprite2D.position = Vector2(16, 16)
		$Label.visible = false
		GroundShadow.below(self)
		_start_bob()

func _start_bob():
	if _bob_tween:
		_bob_tween.kill()
	_bob_tween = create_tween().set_loops()
	
	var target_node = get_node_or_null("Sprite2D") if (has_node("Sprite2D") and $Sprite2D.visible) else get_node_or_null("Label")
	if not target_node:
		return
		
	var start_y = 15.0 if target_node is Sprite2D else 6.0
	var end_y = 17.0 if target_node is Sprite2D else 8.0
	_bob_tween.tween_property(target_node, "position:y", start_y, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_tween.tween_property(target_node, "position:y", end_y, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

