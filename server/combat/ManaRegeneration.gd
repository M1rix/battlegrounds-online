extends RefCounted
## Player::Regenerate(POWER_MANA), Player.cpp:2060ff; Unit.cpp:10765.
## Inputs are verified base/modified rates, not a fixed gain per second.
const FIVE_SECOND_MS: int = 5000
var fraction: float = 0.0

static func level_rate(level: int,world_rate: float) -> float:
	return world_rate*(2.066-float(level)*0.066) if level<15 else world_rate

func advance(current: int,maximum: int,elapsed_ms: int,now_ms: int,last_spend_ms: int,level: int,world_rate: float,normal_per_sec: float,interrupted_per_sec: float) -> int:
	assert(current>=0 and current<=maximum and elapsed_ms>=0 and world_rate>=0.0)
	var recent: bool = last_spend_ms>=0 and now_ms-last_spend_ms<FIVE_SECOND_MS
	var rate: float = interrupted_per_sec if recent else normal_per_sec
	var gain: float = rate*level_rate(level,world_rate)*float(elapsed_ms)/1000.0
	if gain<=0.0 or current==maximum:
		return current
	gain+=fraction
	var whole: int = int(gain)
	var next: int = current+whole
	if next>maximum:
		fraction=0.0
		return maximum
	fraction=gain-float(whole)
	return next
