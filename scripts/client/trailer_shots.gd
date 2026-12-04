class_name TrailerShots
extends RefCounted
## The trailer's staged gameplay shots, played by TrailerDirector
## (--trailer-shot <name>). Dev tool for tools/trailer/; not part of the game.
##
## A shot: arena; fighters [{animal, at (metres on the ground), face?, balance?}];
## len (seconds of fight); cam {focus: [fighter indices], dist, pitch, yaw
## (degrees round from +z), fov, lift, ease, follow_rate, point?} and cams
## [[t, {changes}], ...]; captions [[t, dur, kicker, name, seal glyph], ...];
## countdown: true to open with the Round's run-in instead of mid-fight.
## acts, each {t, do, who (fighter index), ...}:
##   move   to (point or fighter index), speed, dur        walk
##   swing  hold, at                                     charge and release
##   combo  at, dur                                       tap out the Combo
##   cut    at, hold                                      full charge, then Flash Cut
##   parry                                                tap Parry
##   sig    at, steer (seconds to keep aiming)            the Signature
##   dodge  dir | to                                      Dodge (mid-Knockback: Recovery)
##   bot    dur                                           the shared BotBrain plays
##   zero   dur                                           Balance held at 0 (any hit Smashes)
##   balance value                                        Balance set
##   slow   dur, scale, ramp (no who)                     slow motion

const SHOTS := {
	"test": {
		"arena": "dojo", "len": 4.0,
		"fighters": [{"animal": "panda", "at": Vector2(-1.2, 0)}, {"animal": "tiger", "at": Vector2(1.2, 0)}],
		"cam": {"dist": 9.0, "pitch": 30.0, "yaw": 0.0, "fov": 40.0},
		"acts": [{"t": 0.5, "do": "combo", "who": 0, "at": 1}],
		"captions": [[0.4, 2.5, "3-HIT COMBO", "Belly Bounce", "连"]],
	},
	# Cold open: Iron Horn's Iron Wall Charge plows two fighters, in slow motion; Xiao Shu is Smashed.
	"open": {
		"arena": "volcano_rim", "len": 3.6,
		"fighters": [{"animal": "rhino", "at": Vector2(-4.2, 0.0), "face": Vector2(1, 0)},
			{"animal": "mouse", "at": Vector2(-0.6, 0.25)}, {"animal": "frog", "at": Vector2(0.9, -0.35)},
			{"animal": "elephant", "at": Vector2(-1.0, -5.0)}],
		"cam": {"focus": [0, 1, 2], "dist": 8.5, "pitch": 20.0, "yaw": -15.0, "fov": 42.0, "lift": 0.7},
		"cams": [[1.2, {"focus": [0], "dist": 10.0, "pitch": 26.0}]],
		"acts": [{"t": 0.35, "do": "sig", "who": 0, "at": Vector2(5, 0)},
			{"t": 0.0, "do": "zero", "who": 1, "dur": 2.0},
			{"t": 0.55, "do": "slow", "dur": 0.75, "scale": 0.25, "ramp": 0.1}],
	},
	# Montage: Captain Salmon's Catch of the Day hooks Lao Heffalump from across the raft.
	"m_bear": {
		"arena": "lantern_raft", "len": 2.6,
		"fighters": [{"animal": "bear", "at": Vector2(-2.8, 0.4)}, {"animal": "rabbit", "at": Vector2(2.6, -0.2)}],
		"cam": {"dist": 10.0, "pitch": 28.0, "yaw": 10.0, "fov": 42.0},
		"acts": [{"t": 0.3, "do": "sig", "who": 0, "at": 1, "steer": 0.3}],
	},
	# Montage: Lao Heffalump's Monsoon Trumpet blasts two fighters onto a rain puddle.
	"m_elephant": {
		"arena": "hot_spring", "len": 2.6,
		"fighters": [{"animal": "elephant", "at": Vector2(-3.0, 0.0), "face": Vector2(1, 0)},
			{"animal": "rabbit", "at": Vector2(0.2, 0.7)}, {"animal": "mouse", "at": Vector2(0.4, -0.8)}],
		"cam": {"focus": [0, 1, 2], "dist": 10.5, "pitch": 30.0, "yaw": 25.0, "fov": 42.0},
		"acts": [{"t": 0.3, "do": "sig", "who": 0, "at": Vector2(3, 0)}],
	},
	# Master Bao: Dumpling Avalanche rolls up two fighters and flings them.
	"a_panda": {
		"arena": "zen_garden", "len": 3.2,
		"fighters": [{"animal": "panda", "at": Vector2(-4.0, 0.0), "face": Vector2(1, 0)},
			{"animal": "bear", "at": Vector2(-0.6, 0.3)}, {"animal": "mouse", "at": Vector2(1.6, -0.3)}],
		"cam": {"focus": [0], "dist": 10.0, "pitch": 28.0, "yaw": -10.0, "fov": 42.0, "follow_rate": 3.0},
		"acts": [{"t": 0.25, "do": "sig", "who": 0, "at": Vector2(7, 0), "steer": 1.2}],
		"captions": [[0.3, 2.7, "SIGNATURE", "Dumpling Avalanche", "滚"]],
	},
	# Tig-Hu: Bounce Bounce Pounce onto Iron Horn.
	"a_tiger": {
		"arena": "frozen_pond", "len": 3.0,
		"fighters": [{"animal": "tiger", "at": Vector2(-3.4, 0.0)}, {"animal": "frog", "at": Vector2(2.9, 0.2)},
			{"animal": "mouse", "at": Vector2(-0.4, -0.7)}],
		"cam": {"focus": [0, 1], "dist": 10.0, "pitch": 24.0, "yaw": 0.0, "fov": 42.0, "lift": 1.0},
		"acts": [{"t": 0.2, "do": "sig", "who": 0, "at": 1, "steer": 1.4}],
		"captions": [[0.25, 2.6, "SIGNATURE", "Bounce Bounce Pounce", "跳"]],
	},
	# Xiao Wukong: Hair Clone. Vanishes, slips behind Captain Salmon, the decoy spins, then a Combo.
	"a_monkey": {
		"arena": "bamboo_grove", "len": 3.0,
		"fighters": [{"animal": "monkey", "at": Vector2(-1.0, 0.0)}, {"animal": "bear", "at": Vector2(0.9, 0.0)}],
		"cam": {"point": Vector2(0.3, 0), "dist": 8.5, "pitch": 26.0, "yaw": 0.0, "fov": 42.0},
		"acts": [{"t": 0.2, "do": "sig", "who": 0},
			{"t": 0.3, "do": "move", "who": 0, "to": Vector2(2.4, 0.3), "dur": 0.75},
			{"t": 1.1, "do": "sig", "who": 0},
			{"t": 1.3, "do": "combo", "who": 0, "at": 1},
			{"t": 0.25, "do": "swing", "who": 1, "hold": 0.5, "at": Vector2(-3, 0)}],
		"captions": [[0.25, 2.5, "SIGNATURE", "Hair Clone", "分"]],
	},
	# Lady Lotus: Lotus Dance turns Roo-Roo's swing back on him.
	"a_crane": {
		"arena": "dojo", "len": 3.2,
		"fighters": [{"animal": "crane", "at": Vector2(-1.0, 0.0)}, {"animal": "kangaroo", "at": Vector2(1.4, 0.0)}],
		"cam": {"point": Vector2(0.6, 0), "dist": 8.5, "pitch": 24.0, "yaw": 0.0, "fov": 42.0, "lift": 0.9},
		"acts": [{"t": 0.25, "do": "sig", "who": 0},
			{"t": 0.45, "do": "move", "who": 1, "to": 0, "dur": 0.4},
			{"t": 0.75, "do": "swing", "who": 1, "hold": 0.6, "at": 0, "to": 0}],
		"captions": [[0.2, 2.8, "SIGNATURE", "Lotus Dance", "舞"]],
	},
	# Roo-Roo: Pouch Punch on Master Bao.
	"a_kangaroo": {
		"arena": "tea_house_roof", "len": 2.8,
		"fighters": [{"animal": "kangaroo", "at": Vector2(-2.2, 1.6)}, {"animal": "mouse", "at": Vector2(0.4, 1.6)}],
		"cam": {"point": Vector2(0.2, 1.6), "dist": 8.5, "pitch": 30.0, "yaw": 10.0, "fov": 42.0, "lift": 0.8},
		"acts": [{"t": 0.25, "do": "sig", "who": 0, "at": 1}],
		"captions": [[0.25, 2.4, "SIGNATURE", "Pouch Punch", "拳"]],
	},
	# Jade Rabbit: Power Chord, burrowing over to two fighters and blasting them with sound.
	"a_rabbit": {
		"arena": "lantern_raft", "len": 3.4,
		"fighters": [{"animal": "rabbit", "at": Vector2(-4.0, 0.0)},
			{"animal": "tiger", "at": Vector2(2.6, -1.0)}, {"animal": "monkey", "at": Vector2(3.0, 0.8)}],
		"cam": {"point": Vector2(0.4, 0), "dist": 11.0, "pitch": 42.0, "yaw": 0.0, "fov": 42.0},
		"cams": [[1.0, {"point": Vector2(2.2, 0), "dist": 9.5}]],
		"acts": [{"t": 0.2, "do": "sig", "who": 0, "at": Vector2(2.6, 0), "to": Vector2(2.2, 0), "steer": 0.95}],
		"captions": [[0.25, 2.9, "SIGNATURE", "Power Chord", "弦"]],
	},
	# Lily-Za: Ping-Pong Smash pulls Lao Heffalump in and paddles him back out.
	"a_frog": {
		"arena": "hot_spring", "len": 2.8,
		"fighters": [{"animal": "frog", "at": Vector2(-2.6, 0.0)}, {"animal": "kangaroo", "at": Vector2(2.0, 0.0)}],
		"cam": {"point": Vector2(-0.4, 0), "dist": 10.0, "pitch": 26.0, "yaw": 0.0, "fov": 42.0},
		"acts": [{"t": 0.25, "do": "sig", "who": 0, "at": 1}],
		"captions": [[0.25, 2.4, "SIGNATURE", "Ping-Pong Smash", "乒"]],
	},
	# Auntie Yaya: knocked off the edge, she floats back on her Umbrella Glide and whacks the Rhino.
	"a_duck": {
		"arena": "volcano_rim", "len": 4.4,
		"fighters": [{"animal": "duck", "at": Vector2(7.4, 0.0), "balance": 45.0}, {"animal": "rhino", "at": Vector2(5.8, 0.0)}],
		"cam": {"point": Vector2(7.0, 0), "dist": 9.8, "pitch": 20.0, "yaw": 0.0, "fov": 44.0, "lift": 1.6},
		"acts": [{"t": 0.0, "do": "swing", "who": 1, "hold": 0.7, "at": 0},
			{"after": "hit", "who": 0, "delay": 0.35, "do": "sig"},
			{"after": "hit", "who": 0, "delay": 0.4, "do": "move", "to": 1, "dur": 2.0},
			{"after": "hit", "who": 0, "delay": 1.6, "do": "sig"}],
		"captions": [[0.9, 2.8, "SIGNATURE", "Umbrella Glide", "伞"]],
	},
	# 3-hit Combos.
	"c_rabbit": {
		"arena": "bamboo_grove", "len": 1.9,
		"fighters": [{"animal": "rabbit", "at": Vector2(-0.6, 0.5)}, {"animal": "bear", "at": Vector2(0.8, -0.3)}],
		"cam": {"point": Vector2(0.1, 0.1), "dist": 7.5, "pitch": 24.0, "yaw": -15.0, "fov": 42.0, "lift": 0.7},
		"acts": [{"t": 0.15, "do": "combo", "who": 0, "at": 1}],
		"captions": [[0.1, 1.7, "3-HIT COMBO", "Guitar Strum Combo", "连"]],
	},
	"c_mouse": {
		"arena": "frozen_pond", "len": 1.9,
		"fighters": [{"animal": "mouse", "at": Vector2(-0.9, 0.2)}, {"animal": "elephant", "at": Vector2(0.8, -0.2)}],
		"cam": {"point": Vector2(0.0, 0), "dist": 7.5, "pitch": 24.0, "yaw": 0.0, "fov": 42.0, "lift": 0.7},
		"acts": [{"t": 0.15, "do": "combo", "who": 0, "at": 1}],
		"captions": [[0.1, 1.7, "3-HIT COMBO", "Nibble Dash", "连"]],
	},
	"c_panda": {
		"arena": "lantern_raft", "len": 1.9,
		"fighters": [{"animal": "panda", "at": Vector2(-0.9, 0.0)}, {"animal": "tiger", "at": Vector2(0.7, 0.0)}],
		"cam": {"point": Vector2(0.2, 0), "dist": 7.0, "pitch": 22.0, "yaw": 0.0, "fov": 42.0, "lift": 0.7},
		"acts": [{"t": 0.15, "do": "combo", "who": 0, "at": 1}],
		"captions": [[0.1, 1.7, "3-HIT COMBO", "Belly Bounce", "连"]],
	},
	# Parries: a swing turned back on the swinger, with hit-stop.
	"p_panda": {
		"arena": "dojo", "len": 2.0,
		"fighters": [{"animal": "panda", "at": Vector2(-0.8, 0.0)}, {"animal": "tiger", "at": Vector2(0.9, 0.0)}],
		"cam": {"point": Vector2(0.0, 0), "dist": 7.0, "pitch": 18.0, "yaw": 0.0, "fov": 42.0, "lift": 0.8},
		"acts": [{"t": 0.2, "do": "swing", "who": 1, "hold": 0.6, "at": 0},
			{"t": 0.72, "do": "parry", "who": 0},
			{"t": 0.8, "do": "slow", "dur": 0.5, "scale": 0.3}],
		"captions": [[0.75, 1.2, "PERFECT TIMING", "Parry!", "格"]],
	},
	"p_rabbit": {
		"arena": "zen_garden", "len": 2.0,
		"fighters": [{"animal": "rabbit", "at": Vector2(-0.8, 0.0)}, {"animal": "rhino", "at": Vector2(1.0, 0.0)}],
		"cam": {"point": Vector2(0.0, 0), "dist": 7.0, "pitch": 18.0, "yaw": -20.0, "fov": 42.0, "lift": 0.8},
		"acts": [{"t": 0.2, "do": "swing", "who": 1, "hold": 0.6, "at": 0},
			{"t": 0.74, "do": "parry", "who": 0},
			{"t": 0.8, "do": "slow", "dur": 0.5, "scale": 0.3}],
	},
	"p_monkey": {
		"arena": "lantern_raft", "len": 2.0,
		"fighters": [{"animal": "monkey", "at": Vector2(-0.8, 0.0)}, {"animal": "bear", "at": Vector2(1.0, 0.0)}],
		"cam": {"point": Vector2(0.0, 0), "dist": 7.0, "pitch": 18.0, "yaw": 20.0, "fov": 42.0, "lift": 0.8},
		"acts": [{"t": 0.2, "do": "swing", "who": 1, "hold": 0.6, "at": 0},
			{"t": 0.74, "do": "parry", "who": 0},
			{"t": 0.8, "do": "slow", "dur": 0.5, "scale": 0.3}],
	},
	# Flash Cut: Tig-Hu holds a full charge and slices through two fighters.
	"flash_cut": {
		"arena": "dojo", "len": 2.6,
		"fighters": [{"animal": "tiger", "at": Vector2(-3.0, 0.0)},
			{"animal": "frog", "at": Vector2(-0.6, -0.3)}, {"animal": "kangaroo", "at": Vector2(0.9, -0.35)}],
		"cam": {"point": Vector2(-0.3, 0), "dist": 9.0, "pitch": 24.0, "yaw": 10.0, "fov": 42.0},
		"acts": [{"t": 0.0, "do": "cut", "who": 0, "at": Vector2(4, 0)},
			{"t": 1.05, "do": "slow", "dur": 0.45, "scale": 0.3}],
		"captions": [[0.6, 1.9, "FULL CHARGE", "Flash Cut", "斩"]],
	},
	# Recovery: Xiao Shu, knocked off the edge, dashes back through the air.
	"recovery": {
		"arena": "dojo", "len": 3.0,
		"fighters": [{"animal": "mouse", "at": Vector2(7.4, 1.0), "balance": 70.0}, {"animal": "elephant", "at": Vector2(5.3, 1.0)}],
		"cam": {"point": Vector2(7.6, 1.0), "dist": 9.5, "pitch": 16.0, "yaw": 10.0, "fov": 44.0, "lift": 1.4},
		"acts": [{"t": 0.0, "do": "swing", "who": 1, "hold": 0.6, "at": 0},
			{"after": "hit", "who": 0, "delay": 0.2, "do": "dodge", "to": Vector2(0, 1.0)}],
		"captions": [[0.75, 1.9, "SAVED!", "Recovery", "回"]],
	},
	# A Smash mid-Round: the corner splat, and the fight goes on.
	"splat_corner": {
		"arena": "hot_spring", "len": 3.0,
		"fighters": [{"animal": "bear", "at": Vector2(-1.3, 0.3)}, {"animal": "tiger", "at": Vector2(0.3, 0.0)},
			{"animal": "crane", "at": Vector2(3.2, 2.6)}, {"animal": "frog", "at": Vector2(2.4, -3.0)}],
		"cam": {"point": Vector2(0.8, 0), "dist": 12.5, "pitch": 34.0, "yaw": 0.0, "fov": 42.0},
		"acts": [{"t": 0.0, "do": "swing", "who": 0, "hold": 0.6, "at": 1},
			{"t": 0.0, "do": "zero", "who": 1, "dur": 1.0},
			{"t": 0.9, "do": "bot", "who": 2, "dur": 3.0}, {"t": 0.9, "do": "bot", "who": 3, "dur": 3.0}],
	},
	# The last fighter standing: Master Bao's rolling panda smash attack, and the big splat.
	"splat_center": {
		"arena": "zen_garden", "len": 6.4,
		"fighters": [{"animal": "panda", "at": Vector2(-4.0, 0.5), "face": Vector2(1, 0)},
			{"animal": "rabbit", "at": Vector2(1.5, 0.0)}],
		"cam": {"focus": [0, 1], "dist": 10.0, "pitch": 24.0, "yaw": -12.0, "fov": 42.0},
		"cams": [[0.85, {"focus": [0], "follow_rate": 1.5}]],
		"acts": [{"t": 0.3, "do": "sig", "who": 0, "at": 1, "steer": 1.0},
			{"t": 0.0, "do": "zero", "who": 1, "dur": 3.0},
			{"t": 0.68, "do": "slow", "dur": 0.45, "scale": 0.3}],
	},
}


static func get_shot(name: String) -> Dictionary:
	if not SHOTS.has(name):
		push_error("no trailer shot called %s" % name)
		return SHOTS["test"]
	return SHOTS[name]
