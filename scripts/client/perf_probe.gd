class_name PerfProbe
extends Node
## --perf-log PATH (debugging): records every frame's time per screen (title,
## menu, lobby, match...) and writes a summary to PATH as JSON when the game
## quits (and prints it). Frame time is wall clock between frames. "script"
## is the time all nodes' _process took this frame and "physics" all their
## _physics_process (the rollback simulation runs there), measured between a
## node that runs first and one that runs last. A frame longer than HITCH_MS is
## printed as it happens, with that split, so it lines up with the log.
## --perf-no-vsync turns vsync off; --perf-quit S quits after S seconds.

const HITCH_MS := 33.0

var path: String = ""
var screen_of: Callable  ## () -> String: the screen being shown
var quit_after: float = -1.0

var _last_us: int = 0
var _start_us: int = 0
var _phys_us: int = 0  ## physics time so far this frame
## screen -> {"ft": [ms...], "script": [...], "physics": [...], "draws": [...], "nodes": int, "objs": int}
var _data: Dictionary = {}
var _written := false
var _first: _First


## Runs before every other node, to start the clocks.
class _First extends Node:
	var proc_at: int = 0
	var phys_at: int = 0

	func _ready() -> void:
		process_priority = -100000
		process_physics_priority = -100000

	func _process(_d: float) -> void:
		proc_at = Time.get_ticks_usec()

	func _physics_process(_d: float) -> void:
		phys_at = Time.get_ticks_usec()


func _ready() -> void:
	process_priority = 100000  # after everything else this frame
	process_physics_priority = 100000
	_first = _First.new()
	add_child(_first)
	_start_us = Time.get_ticks_usec()
	_last_us = _start_us


func _physics_process(_d: float) -> void:
	if _first.phys_at > 0:
		_phys_us += Time.get_ticks_usec() - _first.phys_at


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ft := (now - _last_us) / 1000.0
	_last_us = now
	var script_ms := (now - _first.proc_at) / 1000.0 if _first.proc_at > 0 else 0.0
	var phys_ms := _phys_us / 1000.0
	_phys_us = 0
	var screen := String(screen_of.call()) if screen_of.is_valid() else "?"
	var d: Dictionary = _data.get(screen, {})
	if d.is_empty():
		d = {"ft": [], "script": [], "physics": [], "draws": [], "nodes": 0, "objs": 0}
		_data[screen] = d
	(d["ft"] as Array).append(ft)
	(d["script"] as Array).append(script_ms)
	(d["physics"] as Array).append(phys_ms)
	(d["draws"] as Array).append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	d["nodes"] = maxi(int(d["nodes"]), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	d["objs"] = maxi(int(d["objs"]), int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	if ft > HITCH_MS:
		print("[perf] hitch %.1f ms at %.2f s on %s (script %.1f, physics %.1f)" % [ft,
			(now - _start_us) / 1e6, screen, script_ms, phys_ms])
	if quit_after > 0.0 and (now - _start_us) / 1e6 >= quit_after:
		quit_after = -1.0
		write()
		get_tree().quit()


func _exit_tree() -> void:
	write()


func write() -> void:
	if _written or path == "":
		return
	_written = true
	var out := {}
	for screen: String in _data:
		var d: Dictionary = _data[screen]
		var ft := PackedFloat32Array(d["ft"])
		var n := ft.size()
		if n < 10:
			continue
		var over25 := 0
		var over50 := 0
		var total := 0.0
		for v in ft:
			total += v
			over25 += 1 if v > 25.0 else 0
			over50 += 1 if v > 50.0 else 0
		var sc := PackedFloat32Array(d["script"])
		var ph := PackedFloat32Array(d["physics"])
		out[screen] = {
			"frames": n, "fps": n / (total / 1000.0), "ft_mean": total / n,
			"ft_p50": _pct(ft, 0.5), "ft_p99": _pct(ft, 0.99), "ft_max": _pct(ft, 1.0),
			"over_25ms": over25, "over_50ms": over50,
			"script_mean": _mean(sc), "script_p99": _pct(sc, 0.99),
			"physics_mean": _mean(ph), "physics_p99": _pct(ph, 0.99), "physics_max": _pct(ph, 1.0),
			"draw_calls_mean": _mean(PackedFloat32Array(d["draws"])), "nodes_max": d["nodes"], "objects_max": d["objs"],
		}
	var text := JSON.stringify(out, "  ", false)
	print("[perf] ", text)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)


static func _mean(a: PackedFloat32Array) -> float:
	var t := 0.0
	for v in a:
		t += v
	return t / maxi(a.size(), 1)


static func _pct(a: PackedFloat32Array, p: float) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(s.size() * p), 0, s.size() - 1)]
