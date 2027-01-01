# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name TestCrew
extends RefCounted
## Tests the men on the ship. Four minutes on board, in big steps. dev_test.gd starts it.

const MINUTES := 4


static func run(ship: PirateShip, check: Callable) -> void:
	var crew := ship.crew
	check.call("seven men are on board", crew.men.size() == 7)
	var did: Dictionary[String, PackedStringArray] = {}
	for title in crew.men:
		did[title] = PackedStringArray([crew.men[title].doing])
	var far := 0.0
	var low := 0.0
	var loose := 0
	var steers := 0
	var left := 0.0
	var right := 0.0
	var mop := 0.0
	var slow := 0.0
	for n in MINUTES * 60 * 30:
		var before := Time.get_ticks_usec()
		crew.live(1.0 / 30.0)
		slow += Time.get_ticks_usec() - before
		for title in crew.men:
			var man := crew.men[title]
			if man.doing != did[title][-1]:
				did[title].append(man.doing)
			if n % 10 > 0:
				continue
			var hips := man.on_ship() * man.bone_at("Hips")
			var near := Geometry3D.get_closest_point_to_segment(hips, man.walk_from + Vector3.UP, man.walk_to + Vector3.UP)
			far = maxf(far, Vector2(hips.x - near.x, hips.z - near.z).length())
			var foot := minf((man.on_ship() * man.bone_at("LeftToeBase")).y, (man.on_ship() * man.bone_at("RightToeBase")).y)
			low = maxf(low, absf(foot - man.position.y))
		if crew.men["helmsman"].doing.begins_with("steer") and n % 10 == 0:
			steers += 1
			var at := crew.men["helmsman"].on_ship() * crew.men["helmsman"].grip("Right").origin
			loose += 1 if at.distance_to(crew.wheel.position) > Crew.HANDLE_FAR + 0.15 else 0
		left = minf(left, crew._turn_speed)
		right = maxf(right, crew._turn_speed)
		mop = maxf(mop, absf(crew._things["mop"].position.y - Crew.PLACES["swabber"].y))
	print("      crew: %.2f m from their place at most, feet %.2f m from the deck, %.2f ms per step" % [far, low, slow / (MINUTES * 60 * 30) / 1000.0])
	check.call("everybody stays on his place", far < 1.3)
	check.call("and with a foot near the deck", low < 0.3)
	check.call("the man at the wheel holds it", steers > 100 and loose < steers / 10)
	check.call("the wheel turns both ways", left < -0.1 and right > 0.1)
	check.call("the mop stays on the deck", mop < 0.01)
	var least := 99
	var regular := false
	for title in did:
		var all := did[title]
		var kinds: Dictionary[String, bool] = {}
		for what in all:
			kinds[what] = true
		least = mini(least, kinds.size())
		# always the same order would look like a machine
		regular = regular or (all.size() > 17 and all.slice(0, 8) == all.slice(8, 16))
	check.call("nobody does only one thing", least >= 3)
	check.call("and not in a fixed order", not regular)
