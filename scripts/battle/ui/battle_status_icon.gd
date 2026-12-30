extends RefCounted
class_name BattleStatusIcon

## 地图与详情共用的公开状态。只读战斗已有的效果，不从手牌或尚未声明的意图推断。
const ATLAS := preload("res://assets/art/ui/battle_hud/status_marks.svg")
const POSITIVE := Color("8fedd6")
const DEFENSE := Color("a1dfff")
const NEGATIVE := Color("ffa077")
const CURSED := Color("e1adff")
const CURSES := {
	"blood": 32, "cripple": 33, "possession": 34, "unrest": 35,
	"drowning": 36, "isolation": 37, "scale": 38, "martyrdom": 39,
	"alms": 40, "ascension": 41, "judgment": 42,
}
const MARKS := {
	"guard": 1, "block": 2, "tenacity": 3, "stun": 4, "slow": 5, "poison": 6, "ranger_burn": 7,
	"ranger_rooted": 8, "ranger_blind": 9, "cripple": 10, "breach": 11, "opportunity": 12,
	"siege_counter": 13, "siege_block": 14, "enemy_turn_damage_bonus": 15, "river_blessing": 16,
	"soul_link": 17, "standard_shout": 18, "standard_march": 19, "oracle": 20,
	"thorn_coat": 21, "temporary_curse_report": 22, "druid_anomaly": 23, "ranger_weaken": 24,
	"ranger_dissection": 25, "phalanx_shatter": 26, "martin_companion": 27, "ranger_gain_multiplier": 28,
	"phalanx_mechanism": 29, "phalanx_derail": 30, "druid_assist": 31,
	"scale_ward": 38, "frenzy": 44, "ranger_move_surcharge": 45, "druid_weakness": 46,
	"phalanx_brake": 5, "phalanx_crack": 47, "next_attack_bonus": 15, "next_attack_reduction": 14,
	"counter_guard": 13, "thorn_back": 21, "root_symbiosis": 46, "taunt": 31,
}
const DEFENSES := ["guard", "block", "tenacity", "siege_block", "scale_ward", "next_attack_reduction"]
const PENALTIES := ["stun", "slow", "poison", "ranger_burn", "ranger_rooted", "ranger_blind", "cripple",
	"breach", "ranger_weaken", "ranger_dissection", "ranger_move_surcharge", "druid_anomaly", "druid_weakness",
	"ranger_gain_multiplier", "phalanx_brake", "phalanx_derail", "phalanx_shatter", "phalanx_crack"]

var key: String
var symbol: int
var color: Color
var title: String
var description: String
var count := ""
var spent := false


static func collect(unit: BattleUnitState) -> Array[BattleStatusIcon]:
	var icons: Array[BattleStatusIcon] = []
	if unit.enemy_state == null:
		return icons
	for s in unit.statuses:
		# 护甲和生命共用一行。已达到阈值的眩晕虽为 0 层，跳过行动的效果仍在。
		if s == null or s.status_id == "armor" or s.display_name.is_empty() or s.should_remove():
			continue
		if s is OracleStatus and unit.is_stealthed():
			continue
		icons.append(BattleStatusIcon.new(unit, s))
	return icons


func _init(unit: BattleUnitState, s: StatusEffect) -> void:
	key = s.status_id
	title = s.display_name
	if s is EnemyCurseRules.Passive:
		symbol = CURSES[s.curse_id]
		color = CURSED
		description = EnemyCurseRules.EFFECTS[s.curse_id]
		spent = s.triggered_turn == unit.turn_serial
		if spent:
			description += " 本回合已触发。" if s.curse_id != "possession" else " 本回合的首次打击已结束。"
		return
	symbol = MARKS.get(key, 0)
	color = NEGATIVE if key in PENALTIES else DEFENSE if key in DEFENSES else POSITIVE
	if s.stacks > 1:
		count = str(s.stacks)
		title += " ×%d" % s.stacks
	if s is TideBlessingStatus:
		symbol = 43 if s.prayer else 16
		description = "伤害 +%d，伤害减免 +%d。" % [3 * s.stacks, s.stacks] if s.prayer else "武器打击伤害 +%d，剩余 %d 次吸血。" % [s.stacks, s.charges]
		return
	match key:
		"next_attack_bonus":
			description = "下一次攻击的伤害加值 +%d。" % s.stacks
		"next_attack_reduction":
			description = "下次受到攻击时，伤害减免 +%d。" % s.stacks
		"counter_guard":
			description = "受到攻击后反击，反击不会再次触发反击。"
		"thorn_coat":
			description = "受到攻击后，对攻击者造成 %d 点固定伤害。" % s.stacks
		"thorn_back":
			description = "受到攻击后，对相邻的所有敌人造成 %d 点固定伤害。" % s.stacks
		"root_symbiosis":
			description = "伤害减免 +%d。" % s.stacks
		"taunt":
			description = "仇恨等级 +2，持续至下个自身回合开始。"
		"druid_assist":
			description = "2 格内具有根系的友军打击后，协助打击其目标。每回合限一次。"
		"temporary_curse_report":
			description = "临时获得诅咒之报，到期时移除。"
		"stun":
			title = "眩晕 · " + StunStatus.progress(unit)
			count = "!" if s.skip_turn >= 0 else str(s.stacks)
			description = "下个自身回合跳过行动，仍结算回合开始和结束效果。" if s.skip_turn >= 0 else "累计达到 %d 层时，跳过下个自身回合的行动。" % StunStatus.resistance(unit)
		"poison":
			color = Color("c5ef7a")
			description = "自身回合结束时失去 %d 生命，然后减少 1 层。" % s.stacks
		"slow":
			description = "普通移动距离 −%d。自身回合结束时减少 1 层。" % s.stacks
		"cripple":
			description = "移动距离减半，最低为 1。自身回合开始时减少 1 层。"
		"ranger_dissection":
			description = "每次受到的伤害 +%d。自身回合结束时移除。" % s.stacks
		"ranger_rooted":
			description = "不能主动移动，持续至%s结束。" % ("本回合" if s.expires_on_turn_serial <= unit.turn_serial else "下个自身回合")
		"ranger_burn":
			count = str(s.remaining_turns)
			description = "自身回合开始时受到 %d 点火焰伤害，剩余 %d 次。" % [s.damage_per_turn, s.remaining_turns]
		"ranger_blind":
			description = "武器射程最多 %d 格。还需经过 %d 次自身回合结束。" % [s.maximum_range, s.remaining_turn_ends]
		"ranger_move_surcharge":
			description = "下次疾跑的 AP 消耗 +%d。" % s.surcharge
		"ranger_gain_multiplier":
			description = "%s降至原本的 %d%%。" % ["受到的治疗" if s.gain_kind == RangerGainMultiplierStatus.GainKind.HEALING else "获得的护甲", roundi(s.multiplier * 100)]
		"ranger_weaken":
			description = "造成的普通伤害降低 40%，持续到自身回合结束。"
		"druid_weakness":
			description = "伤害加值 −%d。" % s.stacks
		"druid_anomaly":
			description = "下个自身回合开始时失去 %d 生命。" % s.stacks
		"block":
			description = ("首层可替相邻友军抵挡伤害。" if s.shared else "") + "每层抵挡一次伤害，自身回合开始时清空。"
		"tenacity":
			description = "受到致命伤害或斩杀时消耗 1 层，保留 1 生命。"
		"breach":
			description = "来自%s的攻击伤害翻倍。" % ("所有方向" if s.full else "标记方向 120° 内")
		"guard":
			description = "替相邻友军承受单体武器打击。每轮对每名友军最多 %d 次。" % s.stacks
		"opportunity":
			description = "敌人主动离开警戒范围时发动打击。若使其损失生命，截停这次移动。"
		"siege_block":
			spent = unit.battle_controller != null and s.spent_round == unit.battle_controller.battle_round
			description = "每轮首次受到武器打击时减免 %d 点伤害。" % SiegeBlockStatus.REDUCTION + (" 本轮已触发。" if spent else "")
		"siege_counter":
			description = "受攻击后反击。自身回合开始时移除。"
		"river_blessing":
			description = "%s移动距离 +1，伤害 +2。" % ("本回合" if s.active_turn == unit.turn_serial else "下个自身回合")
		"scale_ward":
			description = "伤害减免 +%d，持续至下个自身回合开始。" % s.stacks
		"soul_link":
			description = "与同组友军分担穿透防御的伤害，其他成员每人每次最多分担 2 点。"
		"standard_march":
			description = "移动距离 +2，离开战旗范围后依然生效。"
		"standard_shout":
			description = "伤害加值 %+d。" % (s.signum * s.stacks)
			if s.signum < 0:
				color = NEGATIVE
		"martin_companion":
			description = "下次主动攻击前，小马丁会协助攻击。"
		"enemy_turn_damage_bonus":
			description = "%s伤害加值 +%d。" % ["下个自身回合" if s.active_turn > unit.turn_serial else "本回合", s.stacks]
		"phalanx_mechanism":
			title = "机体故障"
			description = s.display_name
		"phalanx_brake", "phalanx_derail", "phalanx_shatter", "phalanx_crack":
			description = "该部件已永久损坏。下次声明对应招式时显示变更。"
		"frenzy":
			description = "已进入第二阶段，锁定饕餮之业。"
		"oracle":
			title = "神谕"
			description = s.display_name.trim_prefix("神谕·")
		_:
			if s is DruidCorrosionPendingStatus or s is CurseDiseasePendingStatus:
				color = NEGATIVE
				symbol = 6
				description = "到期时若这张牌仍在手中，放逐它，失去 %d 生命并获得 1 咒波。" % (1 if s is DruidCorrosionPendingStatus else 2)


func draw(canvas: Control, rect: Rect2, focused := false) -> void:
	var p := rect.get_center()
	var r := rect.size.x * 0.5
	var edge := Color("ffe7a1") if focused else color
	var tint := color.darkened(0.43) if spent and not focused else color
	canvas.draw_circle(p, r, Color("100f19"), true, -1, true)
	canvas.draw_circle(p, r - 1, Color("161a24").lerp(color, 0.16 if focused else 0.08), true, -1, true)
	canvas.draw_arc(p, r - 1, 0, TAU, 20, Color(edge, 1.0 if focused else 0.48 if spent else 0.84), 1.6 if focused else 1.0, true)
	var extent := floorf(rect.size.x * 0.76)
	var cell := Vector2(symbol % 8, symbol / 8) * 72
	canvas.draw_texture_rect_region(ATLAS, Rect2((p - Vector2.ONE * extent * 0.5).round(), Vector2.ONE * extent), Rect2(cell, Vector2(72, 72)), tint)
	if not count.is_empty():
		var px := clampi(roundi(r * 1.05), 10, 14)
		var face := InspectionLeaf.reading(600)
		var at := rect.end.round() + Vector2(1 - face.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 1)
		canvas.draw_string_outline(face, at, count, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color("0e1018"))
		canvas.draw_string(face, at, count, HORIZONTAL_ALIGNMENT_LEFT, -1, px, BattleMapMarks.PAPER)


## 贴近当前图标的即时说明。留在棋盘可读区域，不参与拾取和避让。
func draw_tip(view: Control, unit: BattleUnitState, icon: Rect2, safe: Rect2) -> void:
	var font := InspectionLeaf.reading(500)
	var heading := InspectionLeaf.reading(600)
	var width := minf(292, safe.size.x - 8)
	if width < 145:
		return
	var copy_width := width - 24
	var copy := description
	var breaks := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var height := font.get_multiline_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, copy_width, 15, -1, breaks).y
	var size := Vector2(width, 48 if copy.is_empty() else 61 + height)
	var p := icon.end + Vector2(10, 6)
	if p.x + size.x > safe.end.x:
		p.x = icon.position.x - size.x - 10
	if p.y + size.y > safe.end.y:
		p.y = icon.position.y - size.y - 7
	p = p.clamp(safe.position, (safe.end - size).max(safe.position)).round()
	BattleMapMarks.plaque(view, Rect2(p, size), color)
	draw(view, Rect2(p + Vector2(11, 9), Vector2(30, 30)))
	view.draw_string(heading, p + Vector2(51, 22), title, HORIZONTAL_ALIGNMENT_LEFT, width - 61, 16, color)
	view.draw_string(font, p + Vector2(51, 39), unit.get_display_name(), HORIZONTAL_ALIGNMENT_LEFT, width - 61, 12, InspectionLeaf.MUTED)
	if copy.is_empty():
		return
	view.draw_line(p + Vector2(12, 47), p + Vector2(width - 12, 47), Color(color, 0.44))
	view.draw_multiline_string(font, p + Vector2(12, 52 + font.get_ascent(15)), copy, HORIZONTAL_ALIGNMENT_LEFT, copy_width, 15, -1, BattleMapMarks.PAPER, breaks)
