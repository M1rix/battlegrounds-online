extends SceneTree
const Channel = preload("res://server/combat/ChannelController.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
var checks: int=0
var failures: int=0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("M05_CHANNEL_FAIL "+label)

func _initialize() -> void:
	var channel: Channel=Channel.new()
	check(not channel.start_after_validated_hit("b",1,3.0),"missing source rejected")
	if channel.load_pinned()!=OK:
		printerr("M05_CHANNEL_LOAD_FAIL")
		quit(1)
		return
	check(channel.definition()["duration_ms"]==3000 and channel.definition()["period_ms"]==1000,"DBC timing")
	check(channel.definition()["mana_pct"]==31 and channel.definition()["range_yards"]==30.0,"DBC cost and range")
	check(channel.parent_spell(196)["cost"]==60 and channel.parent_spell(196)["gcd"]==45,"parent decoded cost and GCD")
	var child: Dictionary=channel.child()
	check(child["id"]==7268 and child["speed"]==20.0,"actual triggered child")
	check(Damage.effect_bounds(child["effects"][0],10,int(child["base_level"]),int(child["level"]),int(child["max_level"]))==Vector2i(24,24),"child raw effect")
	check(not channel.start_after_validated_hit("",1,3.0),"invalid target")
	check(channel.start_after_validated_hit("b",1,3.0),"validated parent hit")
	check(not channel.start_after_validated_hit("b",2,4.0),"no simultaneous channel")
	check(channel.advance(30).is_empty(),"no early trigger")
	var first: Array[Dictionary]=channel.advance(31)
	check(first.size()==1 and first[0]["id"]==7268 and first[0]["tick"]==31 and first[0]["crit_pct"]==3.0,"trigger and inherited crit")
	check(channel.advance(31).is_empty(),"no duplicate trigger")
	var rest: Array[Dictionary]=channel.advance(91)
	check(rest.size()==2 and rest[0]["tick"]==61 and rest[1]["tick"]==91 and not channel.active(),"three triggers and expiry")
	check(channel.start_after_validated_hit("b",100,4.0),"second channel")
	channel.advance(105)
	check(channel.direct_damage_pushback(105,0),"first 25 percent delay")
	channel.advance(110)
	check(channel.direct_damage_pushback(110,0),"second 25 percent delay")
	channel.advance(115)
	check(not channel.direct_damage_pushback(115,0),"third delay rejected")
	check(channel.advance(130).size()==1,"first trigger retained")
	check(channel.advance(190).is_empty() and not channel.active(),"two later triggers lost")
	check(channel.start_after_validated_hit("b",200,5.0),"third channel")
	channel.advance(205)
	check(not channel.direct_damage_pushback(205,100),"full pushback reduction")
	channel.cancel()
	check(channel.advance(300).is_empty() and not channel.active(),"cancel no future triggers")
	check(not channel.start_after_validated_hit("b",199,5.0),"stale start rejected")
	print("M05_CHANNEL_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_CHANNEL_PASS")
	quit(0 if failures==0 else 1)
