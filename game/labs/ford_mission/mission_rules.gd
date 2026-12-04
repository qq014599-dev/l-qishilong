extends "res://game/labs/ford_counterplay/route_assault.gd"
## Record distinct events, not just the last cast: later misses cannot erase
## a real opening, and a successful pre-contact shot isn't a missed push.
var contest_casts := 0
var openings := 0
var expired_openings := 0
var blocked_casts := 0
var opening_bypassed_ward := false
var push_bypassed_ward := false
var peak_hits := 0
var loss_reason: StringName = &""
var settled_tick := -1

func cast_from(origin: Vector2, at: Vector2) -> int:
	var active := stage==1 and not push_ordered
	var protected := guard_live()
	var before := opening_until
	var hit := super.cast_from(origin,at)
	if active and hit>=0:
		contest_casts += 1
		peak_hits = maxi(peak_hits,hit)
		blocked_casts += int(impact_kind==BLOCKED)
		if opening_until>before and opening_left()>0:
			openings += 1
			opening_bypassed_ward = protected and ward_face!=Vector2.LEFT
	return hit

func order_push() -> bool:
	if not super.order_push():
		return false
	push_bypassed_ward = opening_bypassed_ward
	return true

func step() -> void:
	var before := stage
	var had_open := opening_left()>0
	super.step()
	if before==1 and had_open and opening_left()==0 and not push_ordered:
		expired_openings += 1
	if before<3 and stage==3:
		settled_tick = tick
		if victor==0:
			return
		if push_ordered:
			loss_reason = &"outfought"
		elif openings>0:
			loss_reason = &"expired"
		elif contest_casts==0:
			loss_reason = &"no_support"
		elif blocked_casts==contest_casts:
			loss_reason = &"blocked"
		elif peak_hits>0:
			loss_reason = &"glanced"
		else:
			loss_reason = &"miss"

func outcome() -> PackedStringArray:
	if victor==0:
		if push_bypassed_ward:
			return PackedStringArray(["诱盾成功", "护盾转向后，你从空当压制盾阵，步兵夺旗。"])
		if push_route==FLANK:
			return PackedStringArray(["侧翼突破", "侧翼压制争取了时间，蓝军前队进入旗圈。"])
		return PackedStringArray(["正面速攻", "龙息打乱盾阵，推进号令紧跟上了破绽。"])
	match loss_reason:
		&"expired":
			return PackedStringArray(["错过推进窗口", "盾阵已被打乱。下次在画面提示推进时立即按 F。"])
		&"no_support":
			return PackedStringArray(["前队没有得到有效支援", "等蓝军过桥接战，准星变红时，再用 X 压制盾阵。"])
		&"blocked":
			return PackedStringArray(["龙息被护盾挡下", "别对着实线护盾喷。绕到另一面再回头瞄准。"])
		&"glanced":
			return PackedStringArray(["压制范围不够", "龙息擦过阵边。把准星移到红方盾阵中央再喷。"])
		&"miss":
			return PackedStringArray(["龙息打空", "先对准红方盾阵，看到准星变红再喷。"])
		_:
			return PackedStringArray(["蓝军没有守住桥头", "下一局试试在前队损失过多前完成压制与推进。"])
