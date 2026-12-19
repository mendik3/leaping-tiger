extends RefCounted
## Bot difficulty levels in a Room (docs/bot-difficulty.md): each bot's level
## is stored, defaulted, changed by the host, refused mid-Match, shown to
## everyone and handed to its BotBrain. Run by tests/test_rules.gd.

var t: RuleTests


## A Room hosted in player 1's game (Net.host_match), with Bo (2) joined.
func hosted_room() -> Room:
	var room := Room.new("TEST")
	room._rng.seed = 7
	room.local_id = 1
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(1, "Ana", "tiger")
	room.add_player(2, "Bo", "panda")
	return room


func bot_ids(room: Room) -> Array[int]:
	var out: Array[int] = []
	for id: int in room.players:
		if room.is_bot(id):
			out.append(id)
	return out


func brain(room: Room, id: int) -> BotBrain:
	return room._bots[id] as BotBrain


func test_bot_level_stored_and_defaulted() -> void:
	print("bot levels: a bot keeps the level it was added at, Normal by default or for an unknown one")
	var room := hosted_room()
	room.remove_player(2)  # room for three bots
	t.check(room.add_bot() == "", "a bot without a level joins")
	t.check(room.add_bot("hard") == "", "a Hard bot joins")
	t.check(room.add_bot("silly") == "", "a bot with an unknown level joins")
	var ids := bot_ids(room)
	t.check(ids.size() == 3, "three bots")
	t.check(String(room.players[ids[0]]["level"]) == Rules.BOT_DEFAULT_LEVEL, "the first is at the default level")
	t.check(String(room.players[ids[1]]["level"]) == "hard", "the second is Hard")
	t.check(String(room.players[ids[2]]["level"]) == Rules.BOT_DEFAULT_LEVEL, "an unknown level becomes the default")
	t.check(brain(room, ids[1]).level == "hard" and brain(room, ids[0]).level == Rules.BOT_DEFAULT_LEVEL,
		"each BotBrain has its bot's level")
	t.check(not room.players[1].has("level"), "a person has no level")
	t.done()


func test_bot_level_changed_by_host_and_shown() -> void:
	print("bot levels: the host changes one bot's level, and every player sees it in the Room state")
	var room := hosted_room()
	var sent: Array = []
	room.send = func(peer: int, kind: String, data: Variant) -> void:
		if kind == "room_state":
			sent.append([peer, data])
	room.add_bot()
	room.add_bot()
	var ids := bot_ids(room)
	sent.clear()
	t.check(room.set_bot_level(1, ids[0], "easy") == "", "the host makes the first bot Easy")
	t.check(String(room.players[ids[0]]["level"]) == "easy" and brain(room, ids[0]).level == "easy",
		"the Room and its BotBrain have it")
	t.check(String(room.players[ids[1]]["level"]) == Rules.BOT_DEFAULT_LEVEL, "the other bot keeps its level")
	t.check(sent.size() == 2, "both people get the new Room state")
	var levels := {}
	for p: Dictionary in (sent[1][1] as Dictionary)["players"]:
		if p.has("level"):
			levels[int(p["id"])] = String(p["level"])
	t.check(levels.get(ids[0], "") == "easy" and levels.get(ids[1], "") == Rules.BOT_DEFAULT_LEVEL,
		"the Room state carries each bot's level")
	t.check(levels.size() == 2, "and only bots have one")
	t.done()


func test_bot_level_refused() -> void:
	print("bot levels: another player, a person, an unknown level and the training dummy are refused")
	var room := hosted_room()
	room.add_bot("hard")
	var bot: int = bot_ids(room)[0]
	t.check(room.set_bot_level(2, bot, "easy") != "", "a player who is not the host may not")
	t.check(room.set_bot_level(1, 2, "easy") != "", "a person has no level to change")
	t.check(not room.players[2].has("level"), "and gets none")
	t.check(room.set_bot_level(1, bot, "impossible") != "", "an unknown level is refused")
	t.check(String(room.players[bot]["level"]) == "hard" and brain(room, bot).level == "hard", "the bot is still Hard")
	var free := Room.new("FREE")  # a dedicated server's Room: no player hosts it
	free.add_player(5, "Cy", "tiger")
	free.add_bot()
	t.check(free.set_bot_level(5, bot_ids(free)[0], "hard") == "", "on a dedicated server anyone in the Room may")
	var dojo := hosted_room()
	dojo.remove_player(2)
	dojo.set_training(Rules.DUMMY_MODES[0])
	t.check(dojo.set_bot_level(1, bot_ids(dojo)[0], "hard") != "", "the training dummy has no level")
	t.done()


func test_bot_level_not_mid_match() -> void:
	print("bot levels: no change mid-Match; the level carries on into the next Match")
	var room := hosted_room()
	room.add_bot("easy")
	var bot: int = bot_ids(room)[0]
	t.check(room.start_match() == "", "the Match starts")
	t.check(room.in_match, "it is running")
	t.check(room.set_bot_level(1, bot, "hard") != "", "the level cannot change mid-Match")
	t.check(String(room.players[bot]["level"]) == "easy" and brain(room, bot).level == "easy", "the bot stays Easy")
	room.end_match_early()
	t.check(not room.in_match, "the Match is over")
	t.check(String(room.players[bot]["level"]) == "easy" and brain(room, bot).level == "easy",
		"the bot is still Easy afterwards")
	t.check(room.set_bot_level(1, bot, "hard") == "" and brain(room, bot).level == "hard", "and can change again")
	t.done()
