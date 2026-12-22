extends Node

## Zero-copyright procedural PCM audio & ambient white-noise soundscape mixer.
## Synthesizes cozy SFX (meow, purr trill, mechanical key thock, mouse squeak, achievement chime, thunder)
## plus 3 independently mixable focus soundscapes: Cat Purring ASMR, Soft Rain, and Cozy Fireplace.

const SAMPLE_RATE := 22050

var sfx_enabled: bool = true
var sfx_volume: float = 0.7
var purr_ambient_volume: float = 0.0
var rain_ambient_volume: float = 0.0
var fireplace_ambient_volume: float = 0.0

var _sfx_bank: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _purr_player: AudioStreamPlayer
var _rain_player: AudioStreamPlayer
var _fire_player: AudioStreamPlayer
var _headless: bool = false

func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	if _headless:
		return

	# Pool of 6 SFX players for overlapping cozy sounds
	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)

	_sfx_bank["meow"] = _synth_meow()
	_sfx_bank["purr_short"] = _synth_purr_loop(0.9, false)
	_sfx_bank["key_tap"] = _synth_key_tap()
	_sfx_bank["squeak"] = _synth_mouse_squeak()
	_sfx_bank["catch"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.09)
	_sfx_bank["achievement"] = _synth_arpeggio([440.0, 554.37, 659.25, 880.0], 0.12)
	_sfx_bank["box"] = _synth_arpeggio([392.0, 523.25, 659.25], 0.08)
	_sfx_bank["click"] = _synth_ui_click()
	_sfx_bank["thunder"] = _synth_thunder()

	# Ambient looping soundscape players
	_purr_player = _create_ambient_player(_synth_purr_loop(3.0, true))
	_rain_player = _create_ambient_player(_synth_rain_loop(3.5))
	_fire_player = _create_ambient_player(_synth_fireplace_loop(3.5))
	_sync_ambient_volumes()

func _create_ambient_player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	return p

func play_sfx(name: String, pitch_scale: float = 1.0) -> void:
	if _headless or not sfx_enabled or sfx_volume <= 0.01:
		return
	var stream: AudioStreamWAV = _sfx_bank.get(name)
	if stream == null:
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = stream
			p.pitch_scale = clampf(pitch_scale, 0.7, 1.5)
			p.volume_db = linear_to_db(sfx_volume * 0.45)
			p.play()
			return

func set_ambient_volumes(purr: float, rain: float, fireplace: float) -> void:
	purr_ambient_volume = clampf(purr, 0.0, 1.0)
	rain_ambient_volume = clampf(rain, 0.0, 1.0)
	fireplace_ambient_volume = clampf(fireplace, 0.0, 1.0)
	_sync_ambient_volumes()

func _sync_ambient_volumes() -> void:
	if _headless:
		return
	_apply_ambient(_purr_player, purr_ambient_volume * 0.45)
	_apply_ambient(_rain_player, rain_ambient_volume * 0.28)
	_apply_ambient(_fire_player, fireplace_ambient_volume * 0.35)

func shutdown() -> void:
	if _headless:
		return
	for p in _sfx_players:
		if is_instance_valid(p) and p.playing:
			p.stop()
	for ap in [_purr_player, _rain_player, _fire_player]:
		if is_instance_valid(ap) and ap.playing:
			ap.stop()

func _apply_ambient(player: AudioStreamPlayer, linear_vol: float) -> void:
	if player == null:
		return
	if linear_vol <= 0.005:
		if player.playing:
			player.stop()
	else:
		player.volume_db = linear_to_db(linear_vol)
		if not player.playing:
			player.play()

# --- Procedural WAV Synthesizers (16-bit signed mono PCM) ---

func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.data = bytes
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

func _synth_meow() -> AudioStreamWAV:
	var dur := 0.34
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		# Cute upward-then-downward feline pitch contour (~520 -> 780 -> 480 Hz)
		var freq := 520.0 + sin(t * PI) * 260.0 - t * 60.0
		var env := sin(t * PI) * pow(1.0 - t, 0.35)
		phase += TAU * freq / float(SAMPLE_RATE)
		var tone := sin(phase) * 0.65 + sin(phase * 2.0) * 0.22 + sin(phase * 3.0) * 0.08
		out[i] = tone * env * 0.55
	return _pack_wav(out)

func _synth_purr_loop(dur: float, loop: bool) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var breath := 0.55 + 0.45 * sin(TAU * (t / dur) * 2.0)
		var purr_mod := 0.5 + 0.5 * sin(TAU * 26.0 * t)
		var base := sin(TAU * 52.0 * t) * 0.5 + sin(TAU * 78.0 * t) * 0.25
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.92 + noise * 0.08
		var env := 1.0 if loop else sin((float(i) / float(n)) * PI)
		out[i] = (base * 0.65 + lp * 0.6) * purr_mod * breath * env * 0.6
	return _pack_wav(out, loop)

func _synth_key_tap() -> AudioStreamWAV:
	var dur := 0.045
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * 14.0)
		var thock := sin(TAU * (240.0 - 90.0 * t) * float(i) / float(SAMPLE_RATE)) * 0.65
		var click := rng.randf_range(-1.0, 1.0) * exp(-t * 32.0) * 0.45
		out[i] = (thock + click) * env * 0.5
	return _pack_wav(out)

func _synth_mouse_squeak() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := 1650.0 + sin(t * PI * 2.0) * 320.0
		phase += TAU * freq / float(SAMPLE_RATE)
		out[i] = sin(phase) * sin(t * PI) * 0.35
	return _pack_wav(out)

func _synth_arpeggio(freqs: Array, note_dur: float) -> AudioStreamWAV:
	var note_samples := int(note_dur * SAMPLE_RATE)
	var total := note_samples * freqs.size()
	var out := PackedFloat32Array()
	out.resize(total)
	for idx in range(freqs.size()):
		var f := float(freqs[idx])
		for j in range(note_samples):
			var t := float(j) / float(note_samples)
			var env := minf(1.0, t * 14.0) * exp(-t * 3.8)
			var val := sin(TAU * f * float(j) / float(SAMPLE_RATE)) * 0.7 + sin(TAU * f * 2.0 * float(j) / float(SAMPLE_RATE)) * 0.2
			out[idx * note_samples + j] = val * env * 0.45
	return _pack_wav(out)

func _synth_ui_click() -> AudioStreamWAV:
	var dur := 0.03
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		out[i] = sin(TAU * 680.0 * float(i) / float(SAMPLE_RATE)) * exp(-t * 18.0) * 0.35
	return _pack_wav(out)

func _synth_thunder() -> AudioStreamWAV:
	var dur := 1.4
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := minf(1.0, t * 6.0) * pow(1.0 - t, 1.5)
		lp = lp * 0.96 + rng.randf_range(-1.0, 1.0) * 0.04
		var sub := sin(TAU * 48.0 * float(i) / float(SAMPLE_RATE)) * 0.35
		out[i] = (lp * 2.4 + sub) * env * 0.55
	return _pack_wav(out)

func _synth_rain_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var lp := 0.0
	for i in range(n):
		var white := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.84 + white * 0.16
		out[i] = lp * 0.42
	return _pack_wav(out, true)

func _synth_fireplace_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 606
	var lp := 0.0
	for i in range(n):
		var white := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.95 + white * 0.05
		var crackle := 0.0
		if rng.randf() < 0.0018:
			crackle = rng.randf_range(-0.65, 0.65)
		out[i] = clampf(lp * 1.4 + crackle, -0.9, 0.9) * 0.45
	return _pack_wav(out, true)
