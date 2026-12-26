extends Node2D

var enemy_id: String
var enemy_name: String
var death_grid: Vector2i
var death_position: Vector2
var discovered = false
var hero = ""           # one who fell in an earlier journey: their key in FallenHeroes.places
var person = false      # a townsperson the player killed
var murder_turn = 0
var reported = false    # someone already found or saw it

func _draw():
	if hero != "":
		_draw_hero()
		return
	# A pale skull and crossed remains stay readable on both grass and stone.
	draw_line(Vector2(7, 26), Vector2(25, 17), Color(0.06, 0.04, 0.07), 5)
	draw_line(Vector2(7, 17), Vector2(25, 26), Color(0.06, 0.04, 0.07), 5)
	draw_line(Vector2(7, 26), Vector2(25, 17), Color(0.70, 0.63, 0.53), 2)
	draw_line(Vector2(7, 17), Vector2(25, 26), Color(0.70, 0.63, 0.53), 2)
	draw_rect(Rect2(10, 9, 12, 11), Color(0.08, 0.06, 0.08))
	draw_rect(Rect2(11, 10, 10, 8), Color(0.84, 0.78, 0.65))
	draw_rect(Rect2(13, 17, 6, 4), Color(0.84, 0.78, 0.65))
	draw_rect(Rect2(12, 12, 3, 3), Color(0.10, 0.08, 0.10))
	draw_rect(Rect2(17, 12, 3, 3), Color(0.10, 0.08, 0.10))

# One who came as far as the player has: laid out, with their blade standing by them.
func _draw_hero():
	var dark = Color(0.05, 0.05, 0.08)
	var bone = Color(0.80, 0.86, 0.88)
	draw_rect(Rect2(3, 21, 19, 7), dark)
	draw_rect(Rect2(4, 22, 17, 5), Color(0.33, 0.42, 0.50)) # the cloak drawn over them
	draw_rect(Rect2(4, 22, 17, 1), Color(0.48, 0.60, 0.68))
	draw_rect(Rect2(4, 12, 11, 11), dark)
	draw_rect(Rect2(5, 13, 9, 7), bone)
	draw_rect(Rect2(7, 19, 5, 3), bone)
	draw_rect(Rect2(6, 15, 3, 3), dark)
	draw_rect(Rect2(10, 15, 3, 3), dark)
	draw_rect(Rect2(22, 3, 5, 25), dark)
	draw_rect(Rect2(19, 7, 11, 4), dark)
	draw_rect(Rect2(23, 10, 3, 17), Color(0.72, 0.80, 0.86))
	draw_rect(Rect2(20, 8, 9, 2), Color(0.78, 0.66, 0.38))
	draw_rect(Rect2(23, 4, 3, 4), Color(0.52, 0.38, 0.26))
