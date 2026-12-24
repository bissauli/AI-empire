class_name Lang
extends RefCounted
## English and Spanish. The English text is the key, so the code stays readable; data/es.json has the Spanish.

const PATH := "res://data/es.json"
const CODES: Array[String] = ["en", "es"]

static var code := "en"
static var _spanish: Dictionary = {}


## `text` in the current language, with `args` filled in.
static func t(text: String, args: Array = []) -> String:
	var line: String = spanish().get(text, text) if code == "es" else text
	return line % args if not args.is_empty() else line


static func spanish() -> Dictionary:
	if _spanish.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		assert(parsed is Dictionary, "data/es.json is missing or malformed")
		_spanish = parsed
	return _spanish


## Changes the language. Fixed texts of the interface follow by themselves, through Godot's translations.
static func use(p_code: String) -> void:
	code = p_code if p_code in CODES else "en"
	if TranslationServer.get_translation_object("es") == null or TranslationServer.get_translation_object("es").get_locale() != "es":
		var table := Translation.new()
		table.locale = "es"
		for text: String in spanish():
			table.add_message(text, spanish()[text])
		TranslationServer.add_translation(table)
	TranslationServer.set_locale(code)


## The language of the operating system, if the game speaks it.
static func system() -> String:
	return OS.get_locale_language() if OS.get_locale_language() in CODES else "en"
