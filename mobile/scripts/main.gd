extends Node
## Schaltet zwischen Menü, Rennen und Hubschrauber um.

var scene: Node
var _load_layer: CanvasLayer
var _bar: ProgressBar
var _msg: Label
var _click: AudioStreamPlayer

func _ready() -> void:
	get_tree().quit_on_go_back = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	var test := OS.get_cmdline_user_args()
	if not test.is_empty() and FileAccess.file_exists("res://test/shots.gd"):
		add_child((load("res://test/shots.gd") as GDScript).new(test, self))
		return
	show_menu()

func _clear() -> void:
	get_tree().paused = false
	if scene:
		scene.queue_free()
		scene = null
		await get_tree().process_frame

func show_menu() -> void:
	await _clear()
	get_viewport().scaling_3d_scale = [0.6, 0.85, 1.0][Save.opt.quality]
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var m := Menu.new()
	m.start.connect(start)
	scene = m
	add_child(m)

func start() -> void:
	await _clear()
	_loading()
	await get_tree().process_frame
	var g: Node = Flight.new() if Save.opt.mode == "heli" else Race.new()
	g.process_mode = Node.PROCESS_MODE_PAUSABLE
	scene = g
	add_child(g)
	g.connect("quit_race", show_menu)
	g.connect("restart_race", start)
	await g.call("setup", _progress)
	await _progress(1.0, "Los geht’s!")
	for _i in 4: # Shader einmal zeichnen lassen, bevor der Vorhang aufgeht
		await get_tree().process_frame
	_load_layer.queue_free()
	_load_layer = null

func _progress(f: float, t: String) -> void:
	_bar.value = f
	_msg.text = t
	await get_tree().process_frame
	await get_tree().process_frame

func _loading() -> void:
	_load_layer = CanvasLayer.new()
	_load_layer.layer = 50
	add_child(_load_layer)
	var img := TextureRect.new()
	img.texture = load("res://assets/ui/%s.jpg" % (Save.opt.track + ("_heli" if Save.opt.mode == "heli" else "")))
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_layer.add_child(img)
	var sh := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.02, 0.03, 0.05, 0.25))
	gr.set_color(1, Color(0.02, 0.03, 0.05, 0.95))
	gt.gradient = gr
	gt.fill_to = Vector2(0, 1)
	sh.texture = gt
	sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_layer.add_child(sh)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	v.offset_left = 90
	v.offset_right = -90
	v.offset_top = -210
	v.offset_bottom = -50
	v.add_theme_constant_override("separation", 10)
	_load_layer.add_child(v)
	v.add_child(Ui.label({"tehran": "Teheran", "vienna": "Wien", "berlin": "Berlin"}[Save.opt.track], 76, "BoldItalic"))
	_msg = Ui.label(" ", 28, "SemiBold", Ui.MUTED)
	v.add_child(_msg)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 10
	var bg := Ui.box(Color(1, 1, 1, 0.16), 5, 0)
	var fg := Ui.box(Ui.ACCENT, 5, 0)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", fg)
	v.add_child(_bar)
