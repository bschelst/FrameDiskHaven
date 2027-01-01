# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
extends Node
## Tests cleaning up by hand. Starts with --trashtest=/folder/we/may/change. XDG_DATA_HOME must be a test folder too.

const CHANGE_SECONDS := 30.0

var main: Node
var folder := ""
var _failed := 0


func _ready() -> void:
	_run()


func _check(what: String, good: bool) -> void:
	print("%s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed += 1


func _until(test: Callable, seconds: float = 6.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await get_tree().process_frame
	return false


func _raw(path: String) -> PackedByteArray:
	return folder.path_join(path).to_utf8_buffer()


func _is_there(path: String) -> bool:
	return FileAccess.file_exists(folder.path_join(path))


func _is_in_trash(name: String) -> bool:
	return FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME").path_join("Trash/files").path_join(name))


func _run() -> void:
	if not folder.is_absolute_path() or not OS.get_environment("XDG_DATA_HOME").begins_with(folder.get_base_dir()):
		print("FAIL  the trash of this test is not in a test folder")
		get_tree().quit(1)
		return
	_check("scan finishes", await _until(func() -> bool: return main.haven.has_tree() and not main.haven.is_scanning()))
	await _until(func() -> bool: return main.city.focus == 0 and not main.city.is_entering())
	await _test_question()
	await _test_throw()
	await _test_rig()
	await _test_twice()
	await _test_problems()
	await _test_fast()
	await _test_back()
	await _test_under_water()
	await _test_net()
	print("SELFTEST %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
	get_tree().quit(1 if _failed else 0)


## Opens the block of this file and waits until you can take what is in it.
func _open(path: String) -> bool:
	main._go_to(main.haven.find(_raw(path)))
	return await _until(func() -> bool: return main.city.open_id() == main.haven.find(_raw(path)))


func _yes() -> bool:
	if not await _until(func() -> bool: return main.info_view._ask.visible and not main.info_view._yes.disabled):
		return false
	main.info_view._yes.pressed.emit()
	return true


func _no() -> void:
	(main.info_view._ask.get_child(2).get_child(1) as Button).pressed.emit()


func _test_question() -> void:
	var card: InfoView = main.info_view
	var haven: Node = main.haven
	_check("a folder has no trash button", await _until(func() -> bool:
		card.show_item(haven.find(_raw("docs")))
		return not card._trash.visible))
	_check("the block opens", await _open("docs/notes.txt"))
	_check("a file has one", card._trash.visible)
	_check("without a question nothing can go", not haven.trash_file(_raw("docs/notes.txt")))
	card._trash.pressed.emit()
	_check("asks first", card._ask.visible and card._yes.disabled and _is_there("docs/notes.txt"))
	_check("with the whole name", card._ask_name.text == "notes.txt")
	_check("the disk agrees", await _until(func() -> bool: return card._may_go))
	_check("yes waits a moment", card._yes.disabled)
	await _until(func() -> bool: return not card._yes.disabled)
	_check("one answer is for one file", not haven.trash_file(_raw("docs/small.txt")) and not haven.trash_file(_raw("docs/notes.txt")))
	_no()
	_check("no leaves it where it is", not card._ask.visible and _is_there("docs/notes.txt") and not _is_in_trash("notes.txt"))
	card._trash.pressed.emit()
	await _until(func() -> bool: return card._may_go)
	main._close_info()
	_check("closing the card is a no", not haven.trash_file(_raw("docs/notes.txt")) and not card._ask.visible)
	await _open("docs/notes.txt")
	card._trash.pressed.emit()
	await _until(func() -> bool: return card._may_go)
	await _open("docs/small.txt")
	_check("another file takes the question away", not card._ask.visible and not haven.trash_file(_raw("docs/notes.txt")))
	_check("nothing went", _is_there("docs/notes.txt") and _is_there("docs/small.txt"))


func _test_throw() -> void:
	var city: City = main.city
	var over: Overboard = main.overboard
	var hand := Node3D.new()
	add_child(hand)
	await _open("docs/new.iso")
	var place := city.content_place()
	_check("a hand can take what floats there", over.can_take(place) and not over.can_take(place + Vector3.UP))
	hand.global_position = place
	_check("it is in the hand", over.take(hand, place, main._selected_path) and over.is_held())
	_check("and not above the block", not city._open._content.visible and not over.can_take(place))
	hand.global_position += Vector3(0.05, 0.02, 0.0)
	await get_tree().create_timer(0.4).timeout
	_check("it follows the hand", over._thing.global_position.distance_to(hand.global_position) < 0.06)
	over.release()
	_check("put down slowly it goes back", over.state == Overboard.State.BACK)
	_check("and floats there again", await _until(func() -> bool: return over.state == Overboard.State.HOME and city._open._content.visible))
	_check("nobody asked anything", not main.info_view._ask.visible)

	over.take(hand, city.content_place(), main._selected_path)
	hand.global_position = Vector3(0.1, 1.2, 0.1)
	await get_tree().create_timer(0.5).timeout
	over.release()
	_check("dropped at your feet it goes back too", await _until(func() -> bool: return over.state == Overboard.State.BACK))
	await _until(func() -> bool: return over.state == Overboard.State.HOME)
	_check("still no question", not main.info_view._ask.visible)

	_throw(hand)
	_check("thrown away it flies", over.state == Overboard.State.FLYING)
	_check("in the sea it asks", await _until(func() -> bool: return main.info_view._ask.visible and over.state == Overboard.State.FLOATING))
	_check("it floats on the water", absf(over._thing.global_position.y + Harbour.SEA_DEEP) < 2.5)
	_check("the file did not move yet", _is_there("docs/new.iso"))
	_no()
	_check("no brings it back", over.state == Overboard.State.BACK)
	_check("into its block", await _until(func() -> bool: return over.state == Overboard.State.HOME and city._open._content.visible))

	_throw(hand)
	await _until(func() -> bool: return over.state == Overboard.State.FLOATING)
	# the disk changes while it floats
	var file := FileAccess.open(folder.path_join("docs/late.txt"), FileAccess.WRITE)
	file.store_string("late")
	file.close()
	_check("a live change comes in", await _until(func() -> bool: return main.haven.find(_raw("docs/late.txt")) >= 0, CHANGE_SECONDS))
	_check("the question stays", main.info_view._ask.visible and over.state == Overboard.State.FLOATING and not city._open._content.visible)
	_check("yes works", await _yes())
	_check("then it sinks", await _until(func() -> bool: return over.state == Overboard.State.SINKING))
	_check("only this file is in the trash", _is_in_trash("new.iso") and not _is_there("docs/new.iso") and _is_there("docs/notes.txt") and _is_there("docs/small.txt"))
	_check("the block is gone at once", city._open == null and not city.is_selected(main.haven.find(_raw("docs/new.iso"))))
	_check("everything is ready for the next one", await _until(func() -> bool: return over.state == Overboard.State.HOME and over._thing == null))
	_check("the tree knows it", await _until(func() -> bool: return main.haven.find(_raw("docs/new.iso")) < 0, CHANGE_SECONDS))
	_check("the card stays to get it back", main.info.visible and main.info_view.in_trash and main.info_view._back.visible)
	hand.queue_free()


## You say yes, and choose another block before the disk is ready.
func _test_fast() -> void:
	var city: City = main.city
	await _open("pics/sea.png")
	main.info_view._trash.pressed.emit()
	await _yes()
	main._select(main.haven.find(_raw("pics/dot.png")))
	_check("the file goes", await _until(func() -> bool: return _is_in_trash("sea.png")))
	await get_tree().create_timer(0.3).timeout
	_check("what you see now does not fly away", main.overboard.state == Overboard.State.HOME and main.info_view._name.text == "dot.png" and not main.info_view.in_trash)
	_check("and its block opens", await _until(func() -> bool: return city.open_id() >= 0 and city.open_id() == main.haven.find(_raw("pics/dot.png")) and city._open._content.visible))
	# the same answer once more, now that the other block stands open for sure
	var dot := city.open_id()
	main._on_trashed(_raw("pics/sea.png"), "")
	_check("a late answer leaves the open block alone", main.overboard.state == Overboard.State.HOME and dot >= 0 and city.open_id() == dot and city.is_selected(dot))
	_check("the other one cannot be put back from this card", not main.haven.put_back(_raw("pics/dot.png")) and _is_there("pics/dot.png"))


## First the button, and then you throw it too.
func _test_twice() -> void:
	var over: Overboard = main.overboard
	var hand := Node3D.new()
	add_child(hand)
	await _open("docs/notes.txt")
	main.info_view._trash.pressed.emit()
	_throw(hand)
	await _until(func() -> bool: return over.state != Overboard.State.FLYING)
	_check("a second question does not bring it back", over.state == Overboard.State.FLOATING and main.info_view._ask.visible)
	over.come_back(_raw("docs/small.txt"))
	_check("a problem with another file neither", over.state == Overboard.State.FLOATING)
	_no()
	await _until(func() -> bool: return over.state == Overboard.State.HOME)
	hand.queue_free()


func _throw(hand: Node3D) -> void:
	var over: Overboard = main.overboard
	hand.global_position = main.city.content_place()
	over.take(hand, hand.global_position, main._selected_path)
	over._speed = Vector3(2.0, 2.0, -5.0)
	over.release()


func _test_back() -> void:
	var card: InfoView = main.info_view
	await _open("docs/old.iso")
	card._trash.pressed.emit()
	_check("the button does it too", await _yes() and await _until(func() -> bool: return _is_in_trash("old.iso")))
	_check("and you see it fly", await _until(func() -> bool: return main.overboard.state != Overboard.State.HOME, 1.0))
	_check("without a second question", await _until(func() -> bool: return main.overboard.state == Overboard.State.HOME) and not card._ask.visible)
	await _until(func() -> bool: return main.haven.find(_raw("docs/old.iso")) < 0, CHANGE_SECONDS)
	card._back.pressed.emit()
	_check("it comes back", await _until(func() -> bool: return _is_there("docs/old.iso") and not _is_in_trash("old.iso")))
	_check("with its card", await _until(func() -> bool: return not card.in_trash and card.id == main.haven.find(_raw("docs/old.iso")) and card._name.text == "old.iso", CHANGE_SECONDS))
	_check("and its block", await _until(func() -> bool: return main.city.open_id() == card.id))
	_check("only once", not main.haven.put_back(_raw("docs/old.iso")))


func _test_problems() -> void:
	var card: InfoView = main.info_view
	await _open("docs/notes.txt")
	card._trash.pressed.emit()
	await _until(func() -> bool: return not card._yes.disabled)
	# somebody puts another file there just before the yes
	var other := folder.path_join("docs/other")
	var file := FileAccess.open(other, FileAccess.WRITE)
	file.store_string("not the one you saw")
	file.close()
	DirAccess.rename_absolute(other, folder.path_join("docs/notes.txt"))
	card._yes.pressed.emit()
	_check("another file with that name stays", await _until(func() -> bool: return card._note.text.contains("another file")) and _is_there("docs/notes.txt") and not _is_in_trash("notes.txt"))
	for strange: PackedByteArray in [PackedByteArray(), "../x".to_utf8_buffer(), _raw("docs/../docs/small.txt"), _raw("docs"), _raw("not here")]:
		var answers: Array[String] = []
		var listen := func(_p: PackedByteArray, _c: bool, problem: String) -> void: answers.append(problem)
		main.haven.trash_ready.connect(listen)
		main.haven.ask_trash(strange)
		var refused: bool = await _until(func() -> bool: return answers.size() == 1 and answers[0] != "")
		main.haven.trash_ready.disconnect(listen)
		_check("refused: %s" % strange.get_string_from_utf8().trim_prefix(folder), refused and not main.haven.trash_file(strange))


func _test_under_water() -> void:
	main.overboard.allowed = false
	await _open("docs/small.txt")
	_check("in another place a hand takes nothing", not main.overboard.can_take(main.city.content_place()))
	main.info_view._trash.pressed.emit()
	_check("the button still works there", await _yes() and await _until(func() -> bool: return _is_in_trash("small.txt")))
	_check("without the flying", main.overboard.state == Overboard.State.HOME)
	main.overboard.allowed = true


## What another program threw away is in the net too, and comes back from there.
func _test_net() -> void:
	var bin := OS.get_environment("XDG_DATA_HOME").path_join("Trash")
	var big := FileAccess.open(bin.path_join("files/other one.bin"), FileAccess.WRITE)
	big.store_buffer("x".repeat(3000000).to_utf8_buffer())
	big.close()
	var note := FileAccess.open(bin.path_join("info/other one.bin.trashinfo"), FileAccess.WRITE)
	note.store_string("[Trash Info]\nPath=%s\nDeletionDate=2026-12-24T18:30:05\n" % folder.path_join("docs/other%20one.bin"))
	note.close()
	var lost := FileAccess.open(bin.path_join("files/lost.bin"), FileAccess.WRITE)
	lost.store_buffer("x".repeat(200000).to_utf8_buffer())
	lost.close()
	var net: TrashNet = main.deep.net
	main._toggle_dive()
	await _until(func() -> bool: return main.dive.active and not main.dive.is_moving())
	_check("the trash is in the net, the biggest first", await _until(func() -> bool: return not net.kept.is_empty() and net.kept[0].item.name == "other one.bin"))
	_check("the sign tells how much", net._sign.text.begins_with("Trash\n") and net._sign.text.contains("item"))
	_check("the button goes to it", main.wrist_view._inside.text == "Trash" and not main.wrist_view._inside.disabled)
	main._toggle_inside()
	_check("you are there", await _until(func() -> bool: return not main.dive.is_moving()))
	var eye := get_viewport().get_camera_3d()
	var way := eye.global_position.direction_to(net.global_position + Vector3.UP)
	_check("and it is in front of you", way.dot(-eye.global_basis.z) > 0.8 and net.global_position.distance_to(eye.global_position) < 4.0)
	var hit := {}
	for n in net.kept.size():
		var found := main.deep.pick(eye.global_position, eye.global_position.direction_to(net.anchor_of(TrashNet.FIRST_ID - n))) as Dictionary
		if TrashNet.is_mine(found.get("id", -1)):
			hit = found
	_check("you can point at a chest", not hit.is_empty())
	main._on_hovered(hit)
	_check("then you see its name", net._name.visible)
	var view: InfoView = main.info_view
	main._select(TrashNet.FIRST_ID)
	_check("its card only has one button", main.info.visible and view.in_trash and view._back.visible and not view._trash.visible and not view._there.visible and not view._open.visible)
	_check("nothing else can be put back", not main.haven.put_back_kept(_raw("docs/notes.txt")))
	await get_tree().process_frame
	var button := view._back.get_global_rect()
	_check("the card is as high as what is on it", main.info.pixels.y < 600 and is_equal_approx(main.info.size_m.y / main.info.size_m.x, main.info.pixels.y / 820.0))
	_check("the button is at the lower right", button.end.x > 820 - 50 and button.end.y > main.info.pixels.y - 40 and button.end.y < main.info.pixels.y)
	var many := PackedStringArray()
	for n in 17:
		many.append("x".repeat(90))
	var was: Array[Node] = view._rows.get_children()
	var texts: Array = was.map(func(one: Label) -> String: return one.text)
	view._fill(many, many)
	await get_tree().create_timer(0.1).timeout
	button = view._back.get_global_rect()
	_check("too much on it: bars, and not bigger than it may be", main.info.pixels.y == main.info.most_pixels.y and view._scroll.get_h_scroll_bar().visible)
	_check("the button stays in sight then", button.end.x < 820 and button.end.y < main.info.pixels.y)
	view._fill(PackedStringArray([texts[0]]), PackedStringArray([texts[1]]))
	await get_tree().create_timer(0.1).timeout
	_check("and small again", main.info.pixels.y < 600 and not view._scroll.get_h_scroll_bar().visible and not view._scroll.get_v_scroll_bar().visible)
	view._put_back()
	_check("it goes back", await _until(func() -> bool: return _is_there("docs/other one.bin") and not _is_in_trash("other one.bin")))
	_check("and out of the net", await _until(func() -> bool: return net.kept.all(func(one: TrashNet.Kept) -> bool: return one.item.name != "other one.bin")))
	var at: int = net.kept.find_custom(func(one: TrashNet.Kept) -> bool: return one.item.name == "lost.bin")
	main._select(TrashNet.FIRST_ID - at)
	_check("without a note it cannot go back", at >= 0 and view.in_trash and not view._back.visible and view._note.text.contains("file manager"))
	main._close_info()
	main._end_trips()


func _test_rig() -> void:
	var city: City = main.city
	var over: Overboard = main.overboard
	var rig := XrRig.new()
	rig.world = main.world
	add_child(rig)
	rig.pointer.city = city
	rig.vibration = false
	rig.throw_with(over, func() -> PackedByteArray: return main._selected_path)
	var tracker := XRControllerTracker.new()
	tracker.name = &"left_hand"
	XRServer.add_tracker(tracker)
	var put := func(place: Vector3) -> void:
		var model: HandModel = rig._hands[rig.left]
		tracker.set_pose(rig.left.pose, Transform3D(Basis.IDENTITY, place - model.fingertip), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await _open("docs/notes.txt")
	put.call(city.content_place())
	rig._on_button("grip_click", rig.left)
	_check("the grip takes it, not the world or the lid", over.is_held() and not rig._grab[&"left"] and rig._lid.is_empty())
	rig._update_touch(0.02, false)
	_check("the hand is busy", rig._is_busy(rig.left) and over.is_held())
	rig.forget()
	main._on_tree(true, true)
	rig._update_touch(0.02, false)
	_check("new numbers from the disk do not take it away", over.is_held() and not rig._throw.is_empty() and not city._open._content.visible)
	rig._on_release("trigger_click", rig.left)
	_check("the other button does not let go", over.is_held())
	rig._on_release("grip_click", rig.left)
	_check("the grip does", not over.is_held() and rig._throw.is_empty())
	await _until(func() -> bool: return over.state == Overboard.State.HOME)
	rig._on_button("trigger_click", rig.left)
	_check("the trigger takes it too", over.is_held())
	rig.let_go()
	_check("headset off: it goes back and nobody asks", over.state == Overboard.State.BACK and rig._throw.is_empty() and not main.info_view._ask.visible)
	await _until(func() -> bool: return over.state == Overboard.State.HOME)
	rig._on_button("grip_click", rig.left)
	main._close_info()
	rig._update_touch(0.02, false)
	_check("closing the card takes it out of the hand", not over.is_held() and rig._throw.is_empty())
	await _until(func() -> bool: return over.state == Overboard.State.HOME)
	rig.queue_free()
	XRServer.remove_tracker(tracker)
