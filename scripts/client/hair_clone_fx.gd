class_name HairCloneFx
extends RefCounted
## The look of the Monkey's Hair Clone (glossary: Hair Clone), client only,
## look only: the decoys from the snapshot ("cl", RoundSim.clones_to_array)
## drawn as copies of their fighter, winding up a full charge while they stand,
## then spinning once and vanishing when their fighter reappears; and the
## vanished fighter itself, hidden on its opponents' screens and a faint
## shimmering ghost on its own player's and teammates' (ADR 0008).
##
## The client hands it two of its own functions: make_view(id) builds a model
## of fighter id in the world (name label, sash and all, so the decoy looks
## exactly like it) and pose(...) is Client._pose.

## Opacity of a vanished fighter as its own side sees it, and its shimmer.
const GHOST_ALPHA := 0.32
const GHOST_SHIMMER := 0.12

var _make_view: Callable
var _pose: Callable
## owner id -> {"view": Node3D, "pos": Vector3, "facing": Vector2, "age": float,
## "spin": float (seconds into its spin, < 0 while it stands), "poke": float
## (seconds into its staff strike, < 0 until then; it holds the staff level
## from ready_poke() on, its own club hidden, as SigFx draws the staff)}
var _decoys: Dictionary = {}
var _ghosts: Dictionary = {}  ## fighter id -> true while drawn as a ghost


func setup(make_view: Callable, pose: Callable) -> void:
	_make_view = make_view
	_pose = pose


## Every frame: brings the decoys in line with the snapshot's list and poses
## them. animal_of(id) gives a fighter's animal.
func update(cl: Array, animal_of: Callable, delta: float) -> void:
	var listed := {}
	for c: Array in cl:
		var id := int(c[0])
		listed[id] = true
		if not _decoys.has(id):
			_decoys[id] = {"view": _make_view.call(id), "pos": Vector3(float(c[1]), 0.0, float(c[2])),
				"facing": Vector2(float(c[3]), float(c[4])), "age": 0.0, "spin": -1.0, "poke": -1.0, "held": false}
	for id: int in _decoys.keys():
		var d: Dictionary = _decoys[id]
		var spinning := float(d["spin"]) >= 0.0
		var poking := float(d["poke"]) >= 0.0
		if not listed.has(id) and not spinning and not poking:
			_drop(id)  # gone without a word (its fighter walked off the Arena)
			continue
		var animal := String(animal_of.call(id))
		var view: Node3D = d["view"]
		d["age"] = float(d["age"]) + delta
		if poking or bool(d["held"]):
			if poking:
				d["poke"] = float(d["poke"]) + delta
				if float(d["poke"]) >= SigFx.STAFF_LIFE:
					_drop(id)
					continue
			_pose.call(view, d["pos"], d["facing"], Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0, false,
				Vector3.ZERO, -1.0)
			(view.get_node("Club") as Node3D).visible = false
		elif spinning:
			d["spin"] = float(d["spin"]) + delta
			if float(d["spin"]) >= Rules.SWING_RECOVERY:
				_drop(id)
				continue
			_pose.call(view, d["pos"], d["facing"], Fighter.State.SWING, float(d["spin"]), 0.0, 0.0, animal, 0.0, true,
				Vector3.ZERO, -1.0)
		else:
			# Winding up a full charge the whole time it stands: the spin to come.
			var hold := float(Rules.signature(animal).get("time", 1.0))
			_pose.call(view, d["pos"], d["facing"], Fighter.State.CHARGING, float(d["age"]),
				clampf(float(d["age"]) / hold, 0.0, 1.0), 0.0, animal, 0.0, false, Vector3.ZERO, -1.0)


## The decoy of fighter id spins (its fighter reappeared), then vanishes.
func spin(id: int) -> void:
	if _decoys.has(id):
		(_decoys[id] as Dictionary)["spin"] = 0.0


## The decoy of fighter id turns to face `facing` (where it will poke) and
## winds up its staff strike, holding the staff level.
func ready_poke(id: int, facing: Vector2) -> void:
	if _decoys.has(id):
		(_decoys[id] as Dictionary)["held"] = true
		(_decoys[id] as Dictionary)["facing"] = facing


## The decoy of fighter id strikes with its staff, then vanishes.
func poke(id: int) -> void:
	if _decoys.has(id):
		(_decoys[id] as Dictionary)["poke"] = 0.0


## The decoy of fighter id was popped: gone at once (SigFx draws the puff).
func pop(id: int) -> void:
	_drop(id)


## After the client posed fighter id's view: a vanished fighter is hidden from
## its opponents and a shimmering ghost to its own side (see_through).
func look(id: int, view: Node3D, state: int, animal: String, see_through: bool) -> void:
	var hidden := state == Fighter.State.SIGNATURE and String(Rules.signature(animal).get("kind", "")) == "clone"
	if not hidden:
		if _ghosts.has(id):
			_ghosts.erase(id)
			_set_alpha(view, 0.0)
		return
	if not see_through:
		view.visible = false
		return
	_ghosts[id] = true
	var shimmer := GHOST_SHIMMER * sin(LookTime.now() * 18.0 + float(id))
	_set_alpha(view, 1.0 - GHOST_ALPHA + shimmer)


func clear() -> void:
	for id: int in _decoys.keys():
		_drop(id)
	_ghosts.clear()


func _drop(id: int) -> void:
	var d: Dictionary = _decoys.get(id, {})
	_decoys.erase(id)
	if not d.is_empty() and is_instance_valid(d["view"]):
		(d["view"] as Node3D).queue_free()


## Sets every mesh and label of the model to this transparency (0 = solid).
static func _set_alpha(node: Node, transparency: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = transparency
	for c in node.get_children():
		_set_alpha(c, transparency)
