extends "res://tools/projectile_review.gd"
## Live demo of the halfway-charge projectiles (ChargeProjectileFx) with their cast
## sounds, through the match camera on real Arena floors. Each Fighter in turn fires
## one shot that runs out of reach, then a rally: the shot is Parried back and forth
## four times, gaining a boost each time, until it is spent. Loops until closed.
##   godot --path . --script res://tools/projectile_demo.gd -- [slow] [arena,arena]
## slow: a time scale for the flight, e.g. 0.5 for half speed (default 1.0).

const LANE := 8.0  ## distance between the shooter and the one who Parries
const GAP := 0.9   ## seconds between segments
const BOOST_SPEED := 1.12  ## each Parry sends it back 12% faster

var _slow := 1.0
var _sfx: Sfx
var _animal := 0
var _arena_i := 0
var _step := -1  ## -1: lone shot; 0..4: rally legs, boosts = step
var _t := 0.0
var _wait := 0.0
var _id := 0
var _a := Vector2(-4.0, 1.4)
var _b := Vector2.ZERO
var _dir := Vector2.ZERO


func _start() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_slow = maxf(0.05, float(a[0]))
	if a.size() > 1:
		_arenas.assign(a[1].split(","))
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	_setup_world()
	_sfx = Sfx.new()
	root.add_child(_sfx)
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_constant_override("outline_size", 8)
	_label.position = Vector2(16, 10)
	_set_arena(_arenas[0])
	_cam.fov = 50
	_cam.look_at_from_position(CAM_POS, CAM_LOOK)
	_dir = Vector2(0.94, 0.33).normalized()
	_b = _a + _dir * LANE
	_next_animal()
	process_frame.connect(_demo)


func _next_animal() -> void:
	_clear()
	var animal := ANIMALS[_animal]
	_fighter(animal, Vector3(_a.x, 0, _a.y) - Vector3(_dir.x, 0, _dir.y) * 0.9, _dir, Fighter.State.SWING, 0.1)
	var foe := "panda" if animal != "panda" else "bear"
	_fighter(foe, Vector3(_b.x, 0, _b.y) + Vector3(_dir.x, 0, _dir.y) * 0.9, -_dir)
	_new_fx(true)
	_step = -1
	_wait = 0.4
	_t = 0.0
	_label.text = "%s  (%s)%s" % [ChargeProjectileFx.title(animal), animal,
		"" if is_equal_approx(_slow, 1.0) else "   %.2f× speed" % _slow]


func _demo() -> void:
	var dt := root.get_process_delta_time()
	var animal := ANIMALS[_animal]
	if _wait > 0.0:
		_wait -= dt
		_fx.call("show_shots", [], dt)
		if _wait <= 0.0:
			_id += 1
			_t = 0.0
			if _step <= 0:
				_sfx.play("projectile_" + animal, -6.0)
		return
	_t += dt * _slow
	var boosts := maxi(_step, 0)
	var speed := Rules.PROJECTILE_SPEED * pow(BOOST_SPEED, boosts)
	var reach := Rules.PROJECTILE_RANGE if _step < 0 or _step == 4 else LANE
	var dist := speed * _t
	if dist >= reach:
		if _step >= 0 and _step < 4:  # Parried: same shot, one more boost, back the other way
			_step += 1
			_t = 0.0
			_sfx.play("parry", -4.0, pow(BOOST_SPEED, _step))
			_fly_leg(animal, dt)
			return
		_fx.call("show_shots", [], dt)  # spent
		if _step == -1:
			_step = 0
			_wait = GAP
			return
		_animal = (_animal + 1) % ANIMALS.size()
		if _animal == 0:
			_arena_i = (_arena_i + 1) % _arenas.size()
			_set_arena(_arenas[_arena_i])
		_next_animal()
		return
	_fly_leg(animal, dt)


func _fly_leg(animal: String, dt: float) -> void:
	var boosts := maxi(_step, 0)
	var speed := Rules.PROJECTILE_SPEED * pow(BOOST_SPEED, boosts)
	var from := _a if _step < 0 or _step % 2 == 0 else _b
	var dir := _dir if _step < 0 or _step % 2 == 0 else -_dir
	var p := from + dir * speed * _t
	_fx.call("show_shots", [[_id, animal, p.x, p.y, dir.x, dir.y, boosts]], dt * _slow)
