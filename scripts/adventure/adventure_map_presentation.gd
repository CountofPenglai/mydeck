extends RefCounted
class_name AdventureMapPresentation

const Terrain := preload("res://scripts/adventure/adventure_map_terrain.gd")


static func for_room(floor: AdventureFloorState, room: AdventureRoomState, selected_room_id: String) -> Dictionary:
	var overrun := room.is_overrun() or AdventureDangerService.will_overrun(floor, room)
	var revealed := overrun or room.content_revealed
	var current := floor != null and room.room_id == floor.current_room_id
	var path := AdventureTravelService.plan(floor, room.room_id)
	var back_type := room.back_type
	var region := Terrain.region_at(floor, room.cell)
	var face_type := _front_symbol_type(room) if revealed else back_type
	if overrun:
		face_type = AdventureEnums.BackType.BATTLE
	var symbol := _symbol_path(face_type)
	if not overrun and revealed and room.is_black_market():
		symbol = "res://assets/art/adventure/hex_tiles/symbols/black_market.svg"
	elif not overrun and revealed and room.room_type == AdventureEnums.RoomType.CHEST:
		symbol = "res://assets/art/adventure/hex_tiles/symbols/chest.svg"
	elif not overrun and revealed and room.room_type in [AdventureEnums.RoomType.EVENT, AdventureEnums.RoomType.MYSTERY]:
		symbol = "res://assets/art/adventure/hex_tiles/symbols/event.svg"
	return {
		"room_id": room.room_id,
		"camp_badge": AdventureCamp.badge(room) if room.room_type == AdventureEnums.RoomType.SHELTER else "",
		"back_type": back_type,
		"face_type": face_type,
		"revealed": revealed,
		"symbol_path": symbol,
		"title": "强敌拦截" if overrun else _title(room, revealed),
		"overrun": overrun,
		"selected": room.room_id == selected_room_id,
		"current": current,
		"reachable": not path.is_empty(),
		"path": path,
		"terrain": Terrain.LABELS[region],
		"region": region,
		"scouted": not overrun and revealed and room.scouted,
		"visited": room.visited,
		"completed": room.completed,
	}


static func _front_symbol_type(room: AdventureRoomState) -> int:
	match room.room_type:
		AdventureEnums.RoomType.ALTAR:
			return AdventureEnums.BackType.ALTAR
		AdventureEnums.RoomType.START:
			return AdventureEnums.BackType.START
		AdventureEnums.RoomType.NORMAL_BATTLE:
			return AdventureEnums.BackType.BATTLE
		AdventureEnums.RoomType.ELITE_BATTLE:
			return AdventureEnums.BackType.ELITE
		AdventureEnums.RoomType.BOSS_BATTLE:
			return AdventureEnums.BackType.BOSS
		AdventureEnums.RoomType.SHELTER:
			return AdventureEnums.BackType.CAMP
		AdventureEnums.RoomType.SHOP:
			return AdventureEnums.BackType.SHOP
		_:
			return AdventureEnums.BackType.MYSTERY


static func _title(room: AdventureRoomState, revealed: bool) -> String:
	if room.room_type == AdventureEnums.RoomType.MYSTERY and room.scouted:
		return "已侦查的问号"
	if room.room_type == AdventureEnums.RoomType.SHELTER:
		return AdventureContentCatalog.get_shelter_name(room.shelter_type)
	if revealed and room.room_type == AdventureEnums.RoomType.EVENT:
		return AdventureContentCatalog.get_event_definition(room.content_id).title
	if not revealed:
		return AdventureEnums.back_type_label(room.back_type)
	return room.get_display_name()


static func _symbol_path(back_type: int) -> String:
	var names := {
		AdventureEnums.BackType.ALTAR: "altar",
		AdventureEnums.BackType.START: "start",
		AdventureEnums.BackType.MYSTERY: "mystery",
		AdventureEnums.BackType.BATTLE: "battle",
		AdventureEnums.BackType.ELITE: "elite",
		AdventureEnums.BackType.CAMP: "camp",
		AdventureEnums.BackType.SHOP: "shop",
		AdventureEnums.BackType.BOSS: "boss",
	}
	return "res://assets/art/adventure/hex_tiles/symbols/%s.svg" % str(names.get(back_type, "mystery"))
