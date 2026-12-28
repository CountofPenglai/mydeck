extends Resource
class_name BattleConfig

@export var base_ap: int = 4
@export_range(1, 12, 1) var base_movement: int = 2
@export_range(1, 20, 1) var agility_per_move_cell: int = 3
@export_range(0, 12, 1) var dash_ap_cost: int = 2
@export var starting_hand_size: int = 1
## 使用牌库的训练敌人独立发牌，不套用玩家的起手调整。
@export var enemy_starting_hand_size: int = 3
@export var hand_limit: int = 5
@export var intelligence_per_starting_hand_card: int = 2
@export var player_draw_count: int = 2
@export var basic_attack_ap_cost: int = 2
@export var default_token_radius: float = 24.0


func hand_size(intelligence: int, opening: bool, for_enemy := false) -> int:
	var base := hand_limit
	if opening:
		base = enemy_starting_hand_size if for_enemy else starting_hand_size
	if intelligence_per_starting_hand_card > 0:
		base += floori(float(intelligence) / intelligence_per_starting_hand_card)
	return maxi(0, base)
