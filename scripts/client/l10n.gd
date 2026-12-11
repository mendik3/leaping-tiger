class_name L10n
extends RefCounted
## The game's languages (ADR 0018): English, Russian and Hebrew. Client only,
## look only: the language never reaches scripts/shared/ or the network, so
## every peer simulates the same Match whatever each player reads.
##
## Text: the English line is its own translation key. Code passes it through
## tr() (or L10n.t() where there is no Object to call tr() on) where it is
## shown; tools/l10n/extract.py collects every such key into
## locale/messages.pot, and tools/l10n/translate.py writes locale/ru.po and
## locale/he.po from its cached translations. Text kept in Rules (fighter,
## Arena and Signature names, the Giant AI's lines) stays English there and is
## translated here, when shown. A line whose key is only in a constant is
## marked "# l10n" on its line so the extractor finds it.
##
## The setting "gameplay/language" is "" (follow the system, else English) or
## a code from LANGUAGES. Changing it rebuilds the menus (Client).
##
## Voices: a voice clip "<name>_<lang>" (assets/audio/voice/) replaces
## "<name>" in that language when it exists (voice_clip()), else the English
## clip plays. The referee's "Hajime!" is Japanese in every language.

const LANGUAGES: Array[String] = ["en", "ru", "he"]
## Each language by its own name, as the picker lists it (never translated).
const NATIVE_NAMES := {"en": "English", "ru": "Русский", "he": "עברית"}
const FALLBACK := "en"


## The language the setting asks for: the system's when it is "" or unknown,
## English when the system's is not one of LANGUAGES.
static func resolve(setting: String) -> String:
	if setting in LANGUAGES:
		return setting
	var system := OS.get_locale_language()
	return system if system in LANGUAGES else FALLBACK


## Switches the game's text to the language the setting asks for.
static func apply(setting: String) -> void:
	TranslationServer.set_locale(resolve(setting))


## The language shown now ("en", "ru" or "he").
static func current() -> String:
	var lang := TranslationServer.get_locale().get_slice("_", 0)
	return lang if lang in LANGUAGES else FALLBACK


## Whether the language now reads right to left (Hebrew).
static func is_rtl() -> bool:
	return TextServerManager.get_primary_interface().is_locale_right_to_left(current())


## tr() for code with no Object at hand (static functions).
static func t(message: String) -> String:
	return TranslationServer.translate(message)


## The voice clip to play for `clip` in the current language: "<clip>_<lang>"
## if `exists` says there is one, else the English clip.
static func voice_clip(clip: String, exists: Callable) -> String:
	var lang := current()
	if lang != FALLBACK and exists.call("%s_%s" % [clip, lang]):
		return "%s_%s" % [clip, lang]
	return clip


## A fighter's name as players read it (Rules.title_of, translated).
static func fighter_title(animal: String) -> String:
	return t(Rules.title_of(animal))


## A Taunt line of the Giant AI (Rules.ai_taunt_text) in the current
## language: the line and the fighter's name in it both translated.
static func ai_taunt_text(m: String, n: int, animal: String, pool: int) -> String:
	var lines: Array = Rules.AI_TAUNTS.get(m, Rules.AI_TAUNTS_ANIMAL.get(m, []))
	if n < 0 or n >= lines.size():
		return ""
	var title := t("Somebody")
	if Rules.ANIMALS.has(animal):
		title = fighter_title(animal)
	return t(String(lines[n])).format({"title": title, "pool": pool})
