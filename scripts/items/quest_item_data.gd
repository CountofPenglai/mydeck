extends ItemData
class_name QuestItemData

## 一件任务道具占一格。资源描述交付条件，每件道具的身份由背包 stack_id 提供。
@export var delivery_site: AdventureEnums.ShelterType = AdventureEnums.ShelterType.OUTPOST
@export_range(1, 6) var equipment_choices := 3
