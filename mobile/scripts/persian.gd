class_name Persian
extends Node
## Persische Buchstaben und Wörter mit Bild und Aussprache (aus der App „Persische Buchstaben“).

const DIR := "res://assets/persisch/"
const THEMES := [["buchstaben", "Buchstaben"], ["alle", "Alle Wörter"], ["tiere", "Tiere"], ["fruechte", "Früchte"], ["alltag", "Alltag"], ["spielzeuge", "Spielzeug"], ["fahrzeuge", "Fahrzeuge"]]
var letters: Array = []
var words: Array = []
var _queue: Array = []
var _p := AudioStreamPlayer.new()
var _wait := 0.0

static func available() -> bool:
	return FileAccess.file_exists(DIR + "woerter.json")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_p.volume_db = 3.0
	add_child(_p)

func load_data() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "woerter.json"))
	letters = d.letters
	words = d.words

func letter_of(c: String) -> Dictionary:
	if c == "آ":
		c = "ا"
	for l in letters:
		if l.char == c:
			return l
	return {}

## Liefert cnt Aufgaben: {kind, id, fa, tr, de, pic, parts, sounds}
func pick(theme: String, cnt: int) -> Array:
	var out := []
	if theme == "buchstaben":
		var ls := letters.duplicate()
		ls.shuffle()
		for l in ls.slice(0, cnt):
			out.append(_letter_item(l))
		return out
	var ws := words.filter(func(w: Dictionary) -> bool: return theme == "alle" or w.theme == theme)
	ws.shuffle()
	if ws.size() < cnt:
		var rest := words.filter(func(w: Dictionary) -> bool: return not w in ws)
		rest.shuffle()
		ws.append_array(rest.slice(0, cnt - ws.size()))
	var used := {}
	for w in ws: # kein Bild doppelt
		if out.size() < cnt and not used.has(w.picture):
			used[w.picture] = true
			out.append(word_item(w))
	return out

func word_item(w: Dictionary) -> Dictionary:
	var parts := []
	var snd := []
	for c in w.fa:
		var l := letter_of(c)
		if not l.is_empty():
			parts.append(l.id)
			snd.append("l_" + l.id)
	return {"kind": "wort", "tex": load(DIR + "bilder/%s.png" % w.picture), "figs": parts.map(func(x: String) -> Texture2D: return load(DIR + "buchstaben/%s.png" % x)), "id": w.id, "fa": w.fa, "tr": w.tr, "de": w.de, "pic": DIR + "bilder/%s.png" % w.picture, "parts": parts, "say": [w.id], "spell": snd + [w.id]}

func _letter_item(l: Dictionary) -> Dictionary:
	var first := words.filter(func(w: Dictionary) -> bool: return letter_of(w.fa[0]).get("id", "") == l.id)
	var ex: Array = first if not first.is_empty() else words.filter(func(w: Dictionary) -> bool: return l.char in w.fa)
	var it := {"kind": "buchstabe", "tex": load(DIR + "buchstaben/%s.png" % l.id), "id": l.id, "fa": l.char, "tr": l.name, "de": "", "pic": DIR + "buchstaben/%s.png" % l.id, "parts": [], "say": ["l_" + l.id], "spell": ["l_" + l.id]}
	if not ex.is_empty():
		var e := word_item(ex.pick_random())
		it.example = e
		it.spell = ["l_" + l.id, "", e.id]
	return it

func say(sounds: Array, delay := 0.0) -> void:
	_p.stop()
	_queue = sounds.duplicate()
	_wait = delay

func talking() -> bool:
	return _p.playing or not _queue.is_empty()

func _process(dt: float) -> void:
	_wait -= dt
	if _p.playing or _queue.is_empty() or _wait > 0.0:
		return
	var s: String = _queue.pop_front()
	_wait = 0.14
	if s == "":
		_wait = 0.45
		return
	_p.stream = load(DIR + "ton/%s.ogg" % s)
	_p.play()
