extends SceneTree
const Frame = preload("res://ui/UnitFrame.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("M05_UI_FAIL "+label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var frame: Frame = Frame.new()
	root.add_child(frame)
	await process_frame
	var row: Dictionary = {"id":"mage","team":1,"online":true,"hp":187,"max_hp":187,"mana":456,"max_mana":456,
		"auras":[{"id":168,"name":"Frost Armor","positive":true,"end_tick":54000},
			{"id":116,"name":"Frostbolt","positive":false,"end_tick":150}]}
	frame.show_unit(row,0)
	check(frame._auras.visible_count==2 and frame._auras.visible,"two actual DTO auras")
	check(frame._auras._slots[0].tooltip_text.begins_with("Frost Armor") and frame._auras._timers[0].text=="30m","buff tooltip and duration")
	check(frame._auras._slots[1].tooltip_text.contains("Дебафф") and frame._auras._timers[1].text=="5s","debuff tooltip and duration")
	frame.show_unit(row,150)
	check(frame._auras.visible_count==1 and not frame._auras._slots[1].visible,"expired debuff hidden")
	row["auras"].clear()
	frame.show_unit(row,151)
	check(frame._auras.visible_count==0 and not frame._auras.visible,"no fabricated auras")
	frame.show_unit({},151)
	check(not frame.visible,"target frame clears")
	var model = preload("res://ui/ChannelBarModel.gd")
	var channel: Dictionary = {"id":5143,"start_tick":1,"end_tick":91,"duration_ticks":90}
	check(model.view(channel,1)=={"max":90,"remaining":90},"channel begins full")
	check(model.view(channel,31)["remaining"]==60,"channel drains")
	channel["end_tick"]=69
	check(model.view(channel,31)["remaining"]==38,"pushback drains sooner")
	check(model.view(channel,69).is_empty() and model.view({},1).is_empty(),"channel expired or absent hidden")
	check(model.view({"id":20578,"start_tick":1,"end_tick":301,"duration_ticks":300},61)["remaining"]==240,"Cannibalize channel model")
	var spellbook = preload("res://ui/SpellBookPanel.gd").new()
	root.add_child(spellbook)
	await process_frame
	spellbook.set_test_slots({"7":{"id":5143,"name":"Arcane Missiles","cost":60,"cast_ticks":0,"cooldown_ticks":0,"enabled":true}})
	check(spellbook.row_count()==1 and spellbook._list.get_item_text(0)=="[7] Arcane Missiles","active book uses owned slots")
	check(spellbook._detail.text.contains("Доступно в тестовом матче"),"active book not falsely locked")
	spellbook.set_entries([{"id":5143,"name":"Arcane Missiles","required_level":8,"cast_ms":0,"cooldown_ms":0,"range_yards":30,"duration_ms":3000,"cost":60,"available":false,"reason":"SOURCE_NOT_VERIFIED"}])
	check(spellbook._detail.text.contains("ещё не прошли приёмку"),"normal catalog remains locked")
	var requested: Array[int]=[]
	spellbook.conjure_requested.connect(func(id: int) -> void: requested.append(id))
	spellbook.set_utility([{"id":587,"name":"Conjure Food","cost":78}],[{"id":5349,"name":"Conjured Muffin","count":10}],true)
	check(spellbook._utility_buttons.size()==1 and spellbook._bag_label.text.contains("×10"),"utility DTO projection")
	spellbook._utility_buttons[587].pressed.emit()
	check(requested==[587],"utility emits intent without network dependency")
	var consumed: Array[int]=[]
	spellbook.consume_requested.connect(func(id: int) -> void: consumed.append(id))
	check(spellbook._bag_buttons.is_empty(),"old DTO cannot enable item use")
	spellbook.set_utility([],[{"id":5349,"name":"Conjured Muffin","count":10,"usable":true}],true)
	check(spellbook._bag_buttons.size()==1 and not spellbook._bag_buttons[5349].disabled,"server item DTO enables use")
	spellbook._bag_buttons[5349].pressed.emit()
	check(consumed==[5349],"item use emits intent only")
	spellbook.set_utility([],[],false)
	check(spellbook._utility_buttons.is_empty() and spellbook._bag_buttons.is_empty() and not spellbook._bag_label.visible,"utility clears stale DTO")
	spellbook.queue_free()
	frame.queue_free()
	await process_frame
	var projectiles=preload("res://scenes/maps/ProjectileView.gd").new()
	root.add_child(projectiles)
	var target_actor=Node3D.new()
	target_actor.position=Vector3(10,0,0)
	root.add_child(target_actor)
	var flight: Dictionary={"id":1,"spell":205,"source":"a","target":"b","launch_tick":10,"due_tick":20,"x":0,"z":0}
	projectiles.sync([flight],10)
	projectiles.render(15.0,{"b":target_actor})
	check(projectiles.active_count()==1 and projectiles.observed["205"]==10 and is_equal_approx(projectiles._nodes[1].position.x,5.0),"projectile visual interpolates authoritative flight")
	projectiles.sync([flight],12)
	check(projectiles.active_count()==1,"duplicate snapshot no duplicate mesh")
	projectiles.sync([],20)
	check(projectiles.active_count()==0,"expired or cancelled projectile removed")
	projectiles.queue_free()
	target_actor.queue_free()
	await process_frame
	print("M05_UI_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_UI_PASS")
	quit(0 if failures==0 else 1)
