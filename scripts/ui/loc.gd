class_name Loc
extends RefCounted

const CSV_PATH: String = "res://resources/localization/ui_strings.csv"

static var _loaded: bool = false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	TranslationServer.set_locale("en")
	if not FileAccess.file_exists(CSV_PATH):
		push_warning("Loc: Translation CSV not found at %s" % CSV_PATH)
		return
	var file := FileAccess.open(CSV_PATH, FileAccess.READ)
	if file == null:
		return
	var tr_en := Translation.new()
	tr_en.locale = "en"
	var is_header := true
	while not file.eof_reached():
		var row := file.get_csv_line()
		if is_header:
			is_header = false
			continue
		if row.size() < 2:
			continue
		var key := row[0].strip_edges()
		if key.is_empty():
			continue
		tr_en.add_message(key, row[1])
	file.close()
	TranslationServer.add_translation(tr_en)
	TranslationServer.set_locale("en")


static func t(key: String, args: Array = []) -> String:
	ensure_loaded()
	var text := TranslationServer.translate(key)
	if args.is_empty():
		return text
	return text % args
