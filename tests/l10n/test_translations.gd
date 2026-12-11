extends RefCounted
## Translations (ADR 0018): every line players read has a key in
## locale/messages.pot, and every key has a translation in every language
## that keeps its placeholders. A new line fails here until
## `python3 tools/l10n/extract.py` and `tools/l10n/translate.py` have run.

const POT := "res://locale/messages.pot"
const SCRIPTS := "res://scripts"
const LANGUAGES: Array[String] = ["ru", "he"]

var t: RuleTests


func test_every_key_is_translated_in_every_language() -> void:
	var keys := _pot_keys()
	t.check(keys.size() > 100, "messages.pot has the game's lines (%d)" % keys.size())
	for lang in LANGUAGES:
		var translation := load("res://locale/%s.po" % lang) as Translation
		t.check(translation != null, "locale/%s.po loads" % lang)
		if translation == null:
			continue
		var missing: Array[String] = []
		var broken: Array[String] = []
		for key: Array in keys:
			var msgid := String(key[0])
			var plural := String(key[1])
			var forms: Array[String] = []
			if plural == "":
				forms.append(String(translation.get_message(msgid)))
			else:
				for n in [1, 2, 5]:
					forms.append(String(translation.get_plural_message(msgid, plural, n)))
			for f in forms:
				if f == "":
					missing.append(msgid)
					break
				if _placeholders(f, plural != "") != _placeholders(msgid, plural != ""):
					broken.append("%s -> %s" % [msgid, f])
					break
		t.check(missing.is_empty(), "every line has a %s translation (missing %d: %s)" % [lang, missing.size(),
			", ".join(missing.slice(0, 5))])
		t.check(broken.is_empty(), "every %s translation keeps its placeholders (%s)" % [lang, "; ".join(broken.slice(0, 3))])
	t.done()


## Every literal the code passes to tr() (or L10n.t()) is a key: the template
## is not out of date.
func test_every_translated_literal_is_a_key() -> void:
	var known := {}
	for key: Array in _pot_keys():
		known[String(key[0])] = true
	var re := RegEx.create_from_string("(?:\\btr|\\batr|\\bL10n\\.t|\\bTranslationServer\\.translate|\\btr_n)\\(\\s*\"((?:[^\"\\\\\\n]|\\\\.)*)\"")
	var missing: Array[String] = []
	for path in _scripts(SCRIPTS):
		var text := FileAccess.get_file_as_string(path)
		for m in re.search_all(text):
			var msgid := m.get_string(1).c_unescape()
			if not known.has(msgid):
				missing.append("%s: %s" % [path.get_file(), msgid])
	t.check(missing.is_empty(), "every tr() line is in messages.pot (run tools/l10n/extract.py; missing %d: %s)" % [
		missing.size(), ", ".join(missing.slice(0, 5))])
	t.done()


## The names and lines Rules keeps for players are keys too.
func test_rules_text_is_a_key() -> void:
	var known := {}
	for key: Array in _pot_keys():
		known[String(key[0])] = true
	var want: Array[String] = []
	for a: String in Rules.ANIMALS:
		for field: String in ["title", "tagline", "trait"]:
			want.append(String(Rules.ANIMALS[a][field]))
	for id: String in Rules.ARENAS:
		want.append(String(Rules.ARENAS[id]["title"]))
	for id: String in Rules.TWISTS:
		want.append(String(Rules.TWISTS[id]["title"]))
	for line: Dictionary in Rules.AI_SPEECH:
		want.append(String(line["text"]))
	for src: Dictionary in [Rules.AI_TAUNTS, Rules.AI_TAUNTS_ANIMAL]:
		for m: String in src:
			for line: String in src[m]:
				want.append(line)
	var missing := want.filter(func(s: String) -> bool: return not known.has(s))
	t.check(missing.is_empty(), "Rules' names and lines are in messages.pot (missing: %s)" % ", ".join(missing.slice(0, 5)))
	t.done()


## [msgid, msgid_plural] of every entry in the template.
func _pot_keys() -> Array[Array]:
	var out: Array[Array] = []
	var f := FileAccess.open(POT, FileAccess.READ)
	if f == null:
		return out
	var msgid := ""
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("msgid "):
			msgid = _unquote(line.substr(6))
			if msgid != "":
				out.append([msgid, ""])
		elif line.begins_with("msgid_plural ") and not out.is_empty():
			out[-1][1] = _unquote(line.substr(13))
	return out


func _unquote(s: String) -> String:
	return s.strip_edges().trim_prefix("\"").trim_suffix("\"").c_unescape()


## The sorted placeholders of a line (%s, %d, {title}, [tags]); a plural's
## %d is its count and may be left out of a form.
func _placeholders(s: String, plural: bool) -> Array:
	var re := RegEx.create_from_string("%(?:\\d+\\$)?[-+ 0#]*\\d*(?:\\.\\d+)?[sdifxXc%]|\\{[a-z_0-9]*\\}|\\[[^\\]\\s]{1,24}\\]")
	var out := []
	for m in re.search_all(s):
		if not (plural and m.get_string() == "%d"):
			out.append(m.get_string())
	out.sort()
	return out


func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append("%s/%s" % [dir, f])
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts("%s/%s" % [dir, d]))
	return out
