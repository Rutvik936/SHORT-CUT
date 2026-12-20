extends VBoxContainer
const Detector=preload("res://scripts/forest5/final/room.gd")
@onready var preferences=get_node("/root/InterfaceSettings")
var mic=Detector.new()
var status=Label.new()
var bar=ProgressBar.new()
var controls=VBoxContainer.new()

func _ready():
	add_child(mic)
	var option=CheckButton.new()
	option.text="Final forest microphone detection"
	option.set_pressed_no_signal(Detector.opted_in)
	option.toggled.connect(func(on):
		preferences.set_value("forest_mic",on)
		controls.visible=on
		if not on:mic.stop())
	add_child(option)
	var note=Label.new()
	note.text="V is always required. Local levels only during stealth or testing. Use headphones to reduce speaker bleed."
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	add_child(controls)
	controls.visible=Detector.opted_in
	var devices=OptionButton.new()
	var names=AudioServer.get_input_device_list()
	if not names.has("Default"):names.insert(0,"Default")
	if not names.has(Detector.device):
		Detector.calibrated=false
		preferences.set_value("mic_device","Default")
	for item in names:devices.add_item(item)
	devices.fit_to_longest_item=false
	devices.clip_text=true
	devices.select(names.find(Detector.device))
	devices.item_selected.connect(func(i):
		mic.stop()
		preferences.set_value("mic_device",names[i])
		Detector.calibrated=false)
	controls.add_child(devices)
	var label=Label.new()
	label.text="Microphone sensitivity"
	controls.add_child(label)
	var slider=HSlider.new()
	slider.min_value=24
	slider.max_value=60
	slider.value=-Detector.sensitivity
	slider.value_changed.connect(func(v):preferences.set_value("mic_threshold",-v))
	controls.add_child(slider)
	var buttons=HBoxContainer.new()
	controls.add_child(buttons)
	for caption in ["Live input test","Calibrate background","Stop"]:
		var b=Button.new()
		b.text=caption
		b.pressed.connect(_action.bind(caption))
		buttons.add_child(b)
	bar.max_value=1.
	bar.show_percentage=false
	bar.custom_minimum_size.y=7.
	controls.add_child(bar)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(status)
	visibility_changed.connect(func():
		if not is_visible_in_tree():mic.stop())

func _action(caption):
	if caption=="Stop":mic.stop()
	else:mic.start(caption=="Calibrate background")

func _process(dt):
	mic.update(dt)
	bar.value=mic.level
	status.text=mic.status+(" · Room %.0f dB" % Detector.floor_db if Detector.calibrated else "")
