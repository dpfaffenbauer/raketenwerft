extends SceneTree
## Bilder für den Grafik-Vergleich (kein Test, nur Fotos). Aufruf mit Fenster:
##   Godot --path . --resolution 1280x800 -s tools/showcase.gd -- --show=launch|boom --shots=/pfad [--quality=N]
## launch: Titel, Werft, Startplatz, Abheben, Aufstieg.  boom: Hüpfer stürzt ab -> Explosion in mehreren Bildern.

var main
var shots := "/tmp"
var show := "launch"
var n := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
		if a.begins_with("--show="): show = a.substr(7)
	DirAccess.make_dir_recursive_absolute(shots)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%02d_%s.png" % [shots, show, n, name]); n += 1
	print("SHOT ", name)

func _alt() -> float:
	var v = main.flight.vessel
	if v == null:
		return -1.0
	return sqrt(v.x * v.x + v.y * v.y) - 60000.0

func _mission(id: String) -> int:
	var L = load("res://scripts/missions.gd").LIST
	for i in L.size():
		if L[i].id == id:
			return i
	return 0

func _run() -> void:
	await _wait(2.5)
	if show == "launch":
		await _shot("titel")
		main.begin_mission(_mission("orbit"))
		await _wait(2.5)
		await _shot("werft")
		main.hangar_warned = true
		main.hangar_launch()
		await _wait(2.5)
		await _shot("startplatz")
		main.touch_tap("auto")
		while _alt() < 25.0:
			await process_frame
		await _shot("abheben")
		while _alt() < 160.0:
			await process_frame
		await _shot("abheben2")
		while _alt() < 1500.0:
			await process_frame
		await _shot("aufstieg")
		main.flight.set_cam_mode(2)
		await _wait(2.0)
		await _shot("aufstieg_weit")
	elif show == "boom":
		main.begin_mission(_mission("hop"))
		await _wait(2.0)
		main.hangar_warned = true
		main.hangar_launch()
		await _wait(1.5)
		var f = main.flight
		main.touch_tap("fire")
		await _wait(0.3)
		main.ui.touch.held["fire"] = true
		while _alt() < 260.0:
			await process_frame
		# Rakete kippt nach unten und rast in den Boden
		f.sas = "hold"; f.hold = -PI / 2.0
		while f.vessel.group.visible:
			f.hold = -PI / 2.0
			await process_frame
		main.ui.touch.held.erase("fire")
		var last := 0.0
		for t in [0.08, 0.35, 0.8, 1.6, 3.0, 6.0]:
			await _wait(t - last); last = t
			await _shot("explosion_%.1fs" % t)
	elif show == "orbit":
		main.begin_mission(_mission("home"))
		await _wait(3.0)
		var f = main.flight
		for cm in [0, 2, 3]:
			f.set_cam_mode(cm); f.snap_cam()
			await _wait(1.5)
			await _shot("orbit_cam%d" % cm)
		# Nachtseite: Rakete auf die andere Seite der Erde setzen
		f.place_in_orbit(f.vessel, deg_to_rad(205.0 + 180.0))
		f.set_cam_mode(3); f.snap_cam()
		await _wait(1.5)
		await _shot("orbit_nacht")
		f.place_in_orbit(f.vessel, deg_to_rad(120.0))
		f.set_cam_mode(3); f.cam_pitch = -0.2; f.snap_cam()
		await _wait(1.5)
		await _shot("orbit_rand")
	await _wait(0.5)
	quit(0)
