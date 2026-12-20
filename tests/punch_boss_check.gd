extends "res://tests/haveli_boss_check.gd"
## Isolate the real arena and its counter windows from investigation/CP8 progression.
func _run() -> void:
	if not await _setup_chapter() or not await _reach_arrival(Sleep.HOME_ROUTE):
		_check(false, "Could not load Haveli")
		await _finish()
		return
	await _place_wada(Vector3(6.5,0,.60),132)
	chapter = haveli.exploration
	sequence = chapter.confrontation
	boss = chapter.boss
	await _place_wada(Vector3(0,0,10.))
	sequence._set_boss_ready()
	boss.opening_done = true
	boss.start()
	# The exploration loop only ticks after CP9. Drive the same boss clock in isolation.
	var advance_boss := boss.tick.bind(1./Engine.physics_ticks_per_second)
	physics_frame.connect(advance_boss)
	_idle()
	boss._place_actor(wada.to_global(Vector3(0,0,11.24)))
	await fixture.advance(4)
	camera.look_at(boss.actor_target.global_position + Vector3.UP * 1.1)
	var hands = camera.get_node("Hands")
	var fx = safe.interaction.get_node("PunchFeedback")
	var before := boss.prayer.completed
	_check(boss._aim(1.4), "Clear line of sight to Bhakshi")
	hands.start()
	await fixture.advance(40)
	_check(boss.stagger_left == 0. and hands._hit_age < 0., "No counter in idle")
	boss._set_stage(Boss.Stage.RECOVERY,2.55)
	boss.physical_used = false
	_check(hands.start(), "First-person punch during recovery")
	await fixture.advance(11)
	_check(boss.physical_used and boss.stagger_left > .9 and hands._hit_age >= 0., "Recovery counter staggers at contact")
	_check(not fx._parts.is_empty() and fx._spray.color.r < .15, "Boss uses spirit feedback")
	await fixture.advance(29)
	hands.start()
	await fixture.advance(12)
	_check(hands._hit_age < 0. and boss.stagger_left < .5, "No second stagger in one window")
	_check(boss.prayer.completed == before and boss.actor.visible and boss.stage != Boss.Stage.HANDOFF, "No defeat or prayer bypass")
	physics_frame.disconnect(advance_boss)
	await _finish()
