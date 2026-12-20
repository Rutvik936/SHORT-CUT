extends Node
## Optional microphone gameplay. Audio never leaves the muted, short-lived input bus.
static var opted_in=false
static var device="Default"
static var sensitivity=-42.
static var floor_db=-78.
static var calibrated=false
const BUS=&"FinalForestInput"
const WINDOW=.02
var capture:AudioEffectCapture
var stream:AudioStreamPlayer
var previous=""
var status="Off"
var level=0.
var exposure=0.
var grace=0.
var gap=0.
var dead=0.
var check=0.
var peak=-80.
var samples=[]
var learning=false
var resume_capture=false
var proximity=0.
var danger=0.


func start(calibrate=false):
	stop()
	if not opted_in:return
	if DisplayServer.get_name()=="headless" or not AudioServer.get_input_device_list().has(device):
		status="Input unavailable. Hold V."
		return
	if OS.get_name()=="Android" and not OS.request_permission("RECORD_AUDIO"):
		status="Allow microphone access and retry. V stays available."
		return
	if AudioServer.get_bus_index(BUS)>=0:return
	previous=AudioServer.input_device
	AudioServer.input_device=device
	var index=AudioServer.get_bus_count()
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,BUS)
	AudioServer.set_bus_mute(index,true)
	capture=AudioEffectCapture.new()
	capture.buffer_length=.18
	AudioServer.add_bus_effect(index,capture)
	stream=AudioStreamPlayer.new()
	stream.bus=BUS
	stream.stream=AudioStreamMicrophone.new()
	add_child(stream)
	stream.play()
	learning=calibrate or not calibrated
	status="Stay quiet for two seconds" if learning else "Listening locally"

func stop(reason="Off"):
	if stream:
		stream.stop()
		stream.stream=null
		stream.queue_free()
		stream=null
		capture.clear_buffer()
		capture=null
		var index=AudioServer.get_bus_index(BUS)
		if index>=0:AudioServer.remove_bus(index)
		if AudioServer.get_input_device_list().has(previous):AudioServer.input_device=previous
	status=reason
	level=0.
	exposure=0.
	grace=0.
	gap=0.
	dead=0.
	peak=-80.
	check=0.
	danger=0.

	samples.clear()
	learning=false

func _exit_tree():stop()

func _notification(what):
	if what==NOTIFICATION_PAUSED:
		resume_capture=capture!=null
		if capture:stop("Paused. Hold V.")
	elif what==NOTIFICATION_UNPAUSED and resume_capture:
		resume_capture=false
		if opted_in and get_window().has_focus():start()
	elif what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		resume_capture=false
		if capture:stop("Paused. Hold V.")

func update(dt):
	if not capture:return
	if not opted_in:
		stop()
		return
	check-=dt
	if check<=0.:
		check=.5
		if not AudioServer.get_input_device_list().has(device) or AudioServer.input_device!=device:
			stop("Device disconnected. Hold V.")
			return
	var frames=roundi(AudioServer.get_mix_rate()*WINDOW)
	gap+=dt
	# Retain recent output peaks for speaker and room latency. Compare with
	# the game mix only, never route the microphone to the output.
	var output=maxf(AudioServer.get_bus_peak_volume_left_db(0,0),AudioServer.get_bus_peak_volume_right_db(0,0))
	peak=maxf(output,peak-24.*dt)
	while capture.can_get_buffer(frames):
		var power=0.
		for frame in capture.get_buffer(frames):power+=frame.length_squared()*.5
		gap=0.
		dead=dead+WINDOW if power==0 else 0.
		if dead>2.:
			stop("No input. Check microphone permission. Hold V.")
			return
		feed(linear_to_db(maxf(.0001,sqrt(power/frames))),WINDOW,peak)
	if gap>1.5:stop("No input. Check microphone permission. Hold V.")
	elif gap>.12:feed(-80.,dt,peak)

func feed(db,dt,output=-80.):
	if learning:
		samples.append(clampf(db,-80.,-26.))
		if samples.size()>=100:
			samples.sort()
			floor_db=samples[68]
			samples.clear()
			calibrated=true
			learning=false
			status="Listening locally"
		return
	var threshold=maxf(sensitivity,floor_db+11.)-proximity*3.
	# Speakers can leak back into the room. Raise the gate for loud game
	# transients, retaining a path for speech louder than the spill.
	threshold=maxf(threshold,output-17.)
	var energy=smoothstep(threshold-11.,threshold+14.,db)
	level=lerpf(level,energy,1.-exp(-dt*(23. if energy>level else 7.)))
	var audible=db>threshold and level>.18
	grace=grace+dt if audible else maxf(0.,grace-dt*2.)
	danger=level if grace>.14 else 0.
	var strength=lerpf(.21,1.38,proximity)*danger
	exposure=clampf(exposure+dt*(strength if danger>0 else -.32),0.,1.)
