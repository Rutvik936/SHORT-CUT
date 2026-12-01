extends RefCounted
## Short, deterministic placeholder clips with no external audio dependencies.

static func cue(duration: float, beats: Array[float], hz: float, decay: float, seed_value: int) -> AudioStreamWAV:
	const RATE := 11025
	var count := roundi(duration * RATE)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for i in count:
		var time := float(i) / RATE
		var envelope := 0.0
		for beat in beats:
			var age := time - beat
			if age >= 0.0:
				envelope += minf(age * 300.0, 1.0) * exp(-age * decay)
		var tone := sin(TAU * hz * time) * 0.55 + random.randf_range(-0.40, 0.40)
		samples.encode_s16(i * 2, roundi(clampf(envelope * tone, -1.0, 1.0) * 10500.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = samples
	return wave
