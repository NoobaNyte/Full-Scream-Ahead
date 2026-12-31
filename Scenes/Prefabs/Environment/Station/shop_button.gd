extends Area3D
## Press E to buy. Put one for each item at every station.

enum Item { CAR, FUEL }

@export var item := Item.CAR

func interact() -> void:
	var game := get_tree().get_first_node_in_group("game")
	if item == Item.CAR:
		game.buy_car()
	else:
		game.buy_fuel()
