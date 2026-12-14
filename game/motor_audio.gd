extends Node
## Short procedural recordings shared by the device mixer and fixed-rate replay.
## Only offline video capture mixes individual samples in GDScript.

const RATE := 22050
const REF_RPM := 3300.0
const LOOP_SIZE := 17640 # 44 crank turns at 3300 rpm
enum { MOTOR, INTAKE, ROAD, TYRES, TURBO, GRAVEL, FORD, CUE, RIP, BITE, CHARGE, JET, FIRST_HIT }
const HIT_VOICES := 3
static var _loops: Array[AudioStreamWAV] = []
static var _hits: Array[AudioStreamWAV] = []
static var _lights: Array[AudioStreamWAV] = []
static var _victory: AudioStreamWAV
static var _tear_clip: AudioStreamWAV
static var _bite_clip: AudioStreamWAV
static var _charge_clips: Array[AudioStreamWAV] = []
static var _jet_clip: AudioStreamWAV

class Voice:
	var player: AudioStreamPlayer
	var clip: AudioStreamWAV
	var pitch := 1.0
	var gain := 0.0
	var last_pitch := 1.0
	var last_gain := 0.0
	var cursor := 0.0

var _voices: Array[Voice] = []
var _offline := false
var _paused := false
var _muted := false
var _throttle := 0.0
var _revs := 900.0
var _slip := 0.0
var _spool := 0.0
var _sliding := false
var _charge := 0.0
var _burst := 0.0
var _bite_time := 0.0
var _slide_mix := 0.0
var _next_hit := 0
var _cooldown := 0.0
var _last_weight := 0.0
var _road_input := Vector3.ZERO
var _sand := 0.0
var _water := 0.0
var _tear_time := 0.0
var _detune := RandomNumberGenerator.new()
var _audio := PackedByteArray()
var _fraction := 0.0

func build(offline := false) -> void:
	if not _voices.is_empty(): return
	_offline = offline
	_detune.seed = 2793
	if _loops.is_empty():
		_bake_drive()
		for material in 5: _hits.append(_bake_impact(material))
		_lights.assign([_chime(false),_chime(true)])
		_victory = _fanfare()
		_tear_clip = _panel_tear()
		_bite_clip = _breakaway()
		for i in 3: _charge_clips.append(_charge_step(i))
		_jet_clip = _jet()
	for i in FIRST_HIT + HIT_VOICES:
		var voice := Voice.new()
		_voices.append(voice)
		if not _offline:
			voice.player = AudioStreamPlayer.new()
			voice.player.volume_db = -80.
			add_child(voice.player)
		if i < CUE:
			_start(i,_loops[i],0.,900. / REF_RPM if i <= INTAKE else 1.)

func _start(index: int, clip: AudioStreamWAV, gain: float, pitch: float) -> void:
	var v := _voices[index]
	v.clip = clip
	v.cursor = 0.
	v.gain = gain
	v.pitch = pitch
	v.last_pitch = pitch
	v.last_gain = gain
	if _offline: return
	v.player.stream = clip
	v.player.pitch_scale = pitch
	v.player.volume_db = -80.
	v.player.play()
	v.player.stream_paused = _paused
	_apply_levels()

func set_muted(on: bool) -> void:
	_muted = on
	if not _offline: _apply_levels()

func set_paused(on: bool) -> void:
	_paused = on
	if not _offline:
		for v in _voices: v.player.stream_paused = on

func impact(weight: float, material: int) -> void:
	if _paused or _muted or _voices.is_empty() or weight <= 0.: return
	# A single collapsing obstacle can report dozens of contacts in one frame.
	var w := clampf(weight,0.,1.)
	if _cooldown > 0. and w < _last_weight + .25: return
	_cooldown = .06
	_last_weight = w
	var pitch := lerpf(1.23,.91,w) * _detune.randf_range(.94,1.06)
	_start(FIRST_HIT+_next_hit,_hits[clampi(material,0,4)],.35*sqrt(w),pitch)
	_next_hit = (_next_hit+1) % HIT_VOICES

## Mean of the loaded contact patches. Depth is in metres, slip in m/s.
func terrain(loose: float, depth: float, slip: float) -> void:
	_road_input = Vector3(clampf(loose,0.,1.),clampf(depth,0.,.5),absf(slip))

func tear(intensity: float) -> void:
	if _paused or _muted or _voices.is_empty() or intensity<=0. or _tear_time>0.: return
	var strength := clampf(intensity,0.,1.)
	# Multiple failure events may belong to a single departing body panel.
	_tear_time = .18
	var pitch := lerpf(1.26,.84,strength)*_detune.randf_range(.96,1.04)
	_start(RIP,_tear_clip,.38*sqrt(strength),pitch)

func beep(go: bool) -> void:
	if not go: _reset_drift()
	if not _paused and not _muted and not _voices.is_empty():
		_start(CUE,_lights[int(go)],.21,1.)

func finish() -> void:
	_reset_drift()
	if not _paused and not _muted and not _voices.is_empty():
		_start(CUE,_victory,.29,1.)

func _reset_drift() -> void:
	_sliding = false
	_charge = 0.
	_burst = 0.
	_bite_time = 0.
	_slide_mix = 0.
	if _voices.is_empty(): return
	for channel in range(BITE,FIRST_HIT):
		if not _offline: _voices[channel].player.stop()
		_voices[channel].clip = null

## Read once before update(). Track transitions even when muted so that
## restoring the volume cannot replay a reward from an earlier frame.
func drift(active: bool, charge: float, burst: float) -> void:
	if _paused or _voices.is_empty(): return
	charge = clampf(charge,0.,3.)
	var tier := floori(charge)
	if not _muted:
		if active and not _sliding and _bite_time<=0.:
			_bite_time = .32
			_start(BITE,_bite_clip,.22-.09*_sand-.13*_water,1.-.12*_sand)
		if active and tier>floori(_charge):
			_start(CHARGE,_charge_clips[tier-1],.22+.024*tier,1.)
		if burst>0. and _burst<=0.:
			_start(JET,_jet_clip,.29+.043*tier,.91+.048*tier)
	_sliding = active
	_charge = charge if active else 0.
	_burst = burst

func _drive(index: int, gain: float, pitch: float) -> void:
	var v := _voices[index]
	v.gain = gain
	v.pitch = pitch
	if not _offline: v.player.pitch_scale = pitch

func update(delta: float, rpm: float, throttle: float, skid: float, boost: bool, speed: float) -> void:
	if _voices.is_empty() or delta <= 0.: return
	if not _paused:
		_cooldown -= delta
		_tear_time -= delta
		_bite_time -= delta
		_slide_mix = lerpf(_slide_mix,float(_sliding),1.-exp(-18.*delta))
		_revs = lerpf(_revs,clampf(rpm,750.,9200.),1.-exp(-24.*delta))
		_throttle = lerpf(_throttle,clampf(throttle,0.,1.),1.-exp(-17.*delta))
		_slip = lerpf(_slip,clampf(skid,0.,1.),1.-exp(-25.*delta))
		var jet := boost or _burst>0.
		_spool = lerpf(_spool,float(jet),1.-exp((-10. if jet else -5.)*delta))
		var pace := clampf(absf(speed)/45.,0.,1.)
		var wheelspin := smoothstep(.16,8.,_road_input.z)
		var moving := sqrt(clampf(1.43*pace+.21*wheelspin,0.,1.))
		var ford := smoothstep(.001,.259,_road_input.y)
		_water = lerpf(_water,sqrt(ford),1.-exp(-delta*(28. if ford>_water else 6.)))
		_sand = lerpf(_sand,sqrt(_road_input.x)*(1.-_water),1.-exp(-16.*delta))
		var paved := 1.-clampf(_water+_sand,0.,1.)
		var pitch := _revs/REF_RPM
		_drive(MOTOR,.081+.054*_revs/8500.+.060*_throttle,pitch)
		_drive(INTAKE,.018+.126*_throttle,pitch)
		_drive(ROAD,(.092*sqrt(pace)+.066*pace*pace)*(.38+.62*paved),.53+pace*1.05)
		var squeal := (.144+.058*_slide_mix)*_slip*(.12+.88*paved)
		_drive(TYRES,squeal,.75+.27*pace+.11*_slip+.041*_charge)
		_drive(TURBO,(.136+.056*smoothstep(0.,.18,_burst))*_spool,.70+.34*_spool+.21*pace)
		_drive(GRAVEL,(.164+.101*wheelspin)*moving*_sand,.71+.62*pace+.19*wheelspin)
		_drive(FORD,.30*moving*_water,.67+.46*pace+.11*wheelspin)
	if _offline: _capture(delta)
	else: _apply_levels()

func _headroom() -> float:
	if _muted or _paused: return 0.
	var peak := 0.
	for v in _voices:
		if v.clip:
			if not _offline and not v.player.playing: continue
			peak += v.gain
	return 1./maxf(1.,peak)

func _apply_levels() -> void:
	var scale := _headroom()
	for v in _voices:
		if v.clip:
			v.player.volume_db = linear_to_db(maxf(.0001,v.gain*scale))

func _capture(delta: float) -> void:
	var exact := delta * RATE + _fraction
	var count := floori(exact+1.e-9)
	_fraction = exact-count
	if count <= 0: return
	var mix := PackedFloat32Array()
	mix.resize(count)
	if not _paused:
		var scale := _headroom()
		for v in _voices:
			if not v.clip: continue
			if v.last_gain==0. and v.gain==0. and v.clip.loop_mode==AudioStreamWAV.LOOP_FORWARD:
				v.cursor = fposmod(v.cursor+count*v.pitch,LOOP_SIZE)
				v.last_pitch = v.pitch
				continue
			var data := v.clip.data
			var length := data.size() >> 1
			var loop := v.clip.loop_mode == AudioStreamWAV.LOOP_FORWARD
			var cursor := v.cursor
			var gain := v.gain*scale
			# New impacts can reduce the safe gain for the whole mix. Apply
			# this bound immediately, then fade back up on subsequent frames.
			if scale<1.: v.last_gain = minf(v.last_gain,gain)
			var step := (v.pitch-v.last_pitch)/count
			var fade := (gain-v.last_gain)/count
			for i in count:
				var k := int(cursor)
				var a := data.decode_s16(2*k)
				var b := data.decode_s16(2*(k+1)) if k+1 < length else (data.decode_s16(0) if loop else 0)
				mix[i] += lerpf(a,b,cursor-k)*(v.last_gain+fade*i)
				cursor += v.last_pitch+step*i
				if cursor >= length:
					if loop: cursor -= length
					else:
						v.clip = null
						break
			v.last_pitch = v.pitch
			v.last_gain = gain
			v.cursor = cursor
	var start := _audio.size()
	_audio.resize(start+2*count)
	for i in count:
		_audio.encode_s16(start+i*2,0 if _muted else clampi(roundi(mix[i]),-32767,32767))

func save_wav(path: String) -> Error:
	if _audio.is_empty(): return ERR_UNCONFIGURED
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = _audio
	return wav.save_to_wav(path)

static func _pcm(data: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size()*2)
	for i in data.size():
		bytes.encode_s16(i*2,roundi(30100.*tanh(data[i])))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = data.size()
	return wav

static func _bake_drive() -> void:
	var layers: Array[PackedFloat32Array] = []
	for k in CUE:
		var layer := PackedFloat32Array()
		layer.resize(LOOP_SIZE)
		layers.append(layer)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7291
	var low := 0.
	var mid := 0.
	var rumble := 0.
	var rasp := 0.
	for i in LOOP_SIZE:
		var u := TAU*i/LOOP_SIZE
		var noise := rng.randf_range(-1.,1.)
		mid = lerpf(mid,noise,.43)
		low = lerpf(low,mid,.094)
		rumble = lerpf(rumble,low,.032)
		rasp = lerpf(rasp,rng.randf_range(-1.,1.),.35)
		var seam := smoothstep(0.,130.,mini(i,LOOP_SIZE-1-i))
		# Two banks of three cylinders with slight cyclic speed variation.
		var shaft := 44.*u+.09*sin(2.*u)+.028*sin(7.*u)
		var fire := 3.*shaft+.064*sin(.5*shaft)
		var pulse := .47*sin(fire)+.26*sin(2.*fire-.49)+.11*sin(3.*fire+.4)
		var bank := .28*sin(1.5*shaft+.4)+.16*sin(shaft)+.12*sin(4.5*shaft)
		layers[MOTOR][i] = pulse+bank+seam*(.66*low+.2*mid)
		var pressure := .56+.44*sin(fire-.62)
		layers[INTAKE][i] = .42*sin(fire+.48)+.31*sin(1.5*shaft)+.18*sin(5.*fire)+.11*sin(7.*fire)+1.7*rasp*seam*pressure
		layers[ROAD][i] = seam*(2.44*rumble+1.45*low+.28*mid+.09*noise)
		var squeal := 652.*u+2.7*sin(17.*u)+.9*sin(52.*u)
		layers[TYRES][i] = (.48*sin(squeal)+.28*sin(1.5*squeal+.16)+.19*sin(2.*squeal))*(.8+.2*sin(8.*u))+.69*rasp*seam
		layers[TURBO][i] = .11*sin(1304.*u+sin(7.*u))+seam*(1.03*(mid-low)+.32*noise+.28*rasp)
		layers[GRAVEL][i] = seam*(.26*mid+.18*noise+1.27*low)
		layers[FORD][i] = seam*(.66*mid+.38*noise+1.07*low+1.65*rumble)*(.78+.13*sin(u*5.)+.09*sin(u*11.))
	# Grit blows against the underfloor. Water adds lower, pitched bubbles
	# between the broad bow-wave and spray bands. Wrap tails at the seam.
	for j in 194:
		var start := rng.randi_range(0,LOOP_SIZE-1)
		var level := rng.randf_range(.08,.54)
		var hz := rng.randf_range(250.,1800.)
		for k in 315:
			var t := float(k)/RATE
			var slot := (start+k)%LOOP_SIZE
			var tap := sin(TAU*t*hz)+rng.randf_range(-.76,.76)
			layers[GRAVEL][slot] += tap*level*exp(-363.*t)
			layers[FORD][slot] += .51*level*sin(TAU*hz*t*(.68+14.*t))*exp(-229.*t)
	for layer in layers: _loops.append(_pcm(layer,true))

static func _breakaway() -> AudioStreamWAV:
	var data := PackedFloat32Array()
	data.resize(roundi(RATE*.23))
	var rng := RandomNumberGenerator.new()
	rng.seed = 379
	var tread := 0.
	for i in data.size():
		var t := float(i)/RATE
		tread = lerpf(tread,rng.randf_range(-1.,1.),.44)
		# Chirp climbs from the initial scrub into the sustained tyre loop.
		var ph := TAU*(894.*t-13.*(1.-exp(-24.*t)))+1.6*sin(119.*t)+.55*tread
		var env := smoothstep(0.,.005,t)*(1.-smoothstep(.034,.225,t))
		data[i] = env*(.57*sin(ph)+.21*sin(1.48*ph)+.86*tread)
	return _pcm(data)

static func _charge_step(tier: int) -> AudioStreamWAV:
	# Successive notes outline the same D major chord as the finish cue.
	var data := PackedFloat32Array()
	data.resize(roundi(RATE*.37))
	var hz: float = [587.33,739.99,880.][tier]
	_note(data,0.,hz*.75,.59,.113)
	_note(data,.048,hz,.83,.202)
	if tier==2: _note(data,.113,1174.66,.51,.248)
	return _pcm(data)

static func _jet() -> AudioStreamWAV:
	var data := PackedFloat32Array()
	data.resize(roundi(RATE*.52))
	var rng := RandomNumberGenerator.new()
	rng.seed = 8321
	var mid := 0.
	var low := 0.
	for i in data.size():
		var t := float(i)/RATE
		mid = lerpf(mid,rng.randf_range(-1.,1.),.56)
		low = lerpf(low,mid,.093)
		var kick := sin(TAU*(61.*t+4.2*(1.-exp(-35.*t))))*exp(-14.*t)
		var whistle := sin(TAU*(318.*t+66.*(1.-exp(-13.*t))))
		var valve := smoothstep(.012,.042,t)*exp(-6.9*t)
		var jet := 1.2*kick+1.95*low*exp(-8.*t)+valve*(.29*whistle+1.91*(mid-low))
		data[i] = smoothstep(0.,.002,t)*(1.-smoothstep(.32,.51,t))*jet
	return _pcm(data)

static func _panel_tear() -> AudioStreamWAV:
	var data := PackedFloat32Array()
	data.resize(RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var rasp := 0.
	for i in RATE:
		var t := float(i)/RATE
		rasp = lerpf(rasp,rng.randf_range(-1.,1.),.48)
		var ring := sin(TAU*619.*t)+.46*sin(TAU*1423.*t)+.24*sin(TAU*2251.*t)
		var flex := sin(TAU*(106.*t+4.7*(1.-exp(-39.*t))))
		var rip := 1.64*rasp*(.73+.23*sin(TAU*48.*t))*exp(-10.*t)
		data[i] = smoothstep(0.,.001,t)*(.67*flex*exp(-14.*t)+.25*ring*exp(-5.9*t)+rip)
	for j in 21:
		var spread := rng.randf()
		var start := roundi(RATE*(.006+.64*spread*spread))
		var hz := rng.randf_range(470.,1750.)
		for i in roundi(.225*RATE):
			var t := float(i)/RATE
			var tap := sin(TAU*hz*t)+.48*sin(TAU*1.82*hz*t)+rng.randf_range(-.3,.3)
			data[start+i] += (.45-.31*spread)*tap*exp(-41.*t)
	return _pcm(data)

static func _bake_impact(kind: int) -> AudioStreamWAV:
	# Wood, plastic, masonry, sheet metal, guard rail. A short damped body
	# mode gives the hit weight. Later, smaller fragments scatter and ring.
	var pitch: float = [212.,325.,134.,384.,102.][kind]
	var decay: float = [23.,16.,28.,9.,13.][kind]
	var fragments: int = [13,6,30,12,9][kind]
	var data := PackedFloat32Array()
	data.resize(RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 813+kind
	var grit := 0.
	for i in roundi(.72*RATE):
		var t := float(i)/RATE
		var noise := rng.randf_range(-1.,1.)
		grit = lerpf(grit,noise,.31)
		var thud := sin(TAU*(53.*t+2.5*(1.-exp(-43.*t))))*exp(-15.*t)
		var ph := TAU*pitch*t
		var body := .47*sin(ph)+.32*sin(ph*2.41)+.17*sin(ph*4.76)
		var crack := (grit*1.8+noise*.52)*exp(-31.*t)
		if kind == 4: crack += (.89*grit+.26*noise)*exp(-7.*t)
		data[i] = smoothstep(0.,.00065,t)*(.95*thud+body*exp(-decay*t)+crack)
	for j in fragments:
		var scatter := rng.randf()
		var start := roundi((.004+.52*scatter*scatter)*RATE)
		var hz := pitch*rng.randf_range(1.6,6.7)
		var level := (.68-.46*scatter)*rng.randf_range(.52,1.)
		var damping := rng.randf_range(35.,100.) if kind != 3 else rng.randf_range(16.,45.)
		for i in mini(data.size()-start,roundi(6.*RATE/damping)):
			var t := float(i)/RATE
			var tap := sin(TAU*hz*t)+.28*sin(TAU*hz*t*2.67)+rng.randf_range(-.39,.39)
			data[start+i] += level*exp(-damping*t)*tap
	return _pcm(data)

static func _note(data: PackedFloat32Array, start_s: float, hz: float, volume: float, duration: float) -> void:
	var start := roundi(start_s*RATE)
	for i in mini(data.size()-start,roundi(duration*RATE)):
		var t := float(i)/RATE
		var ph := TAU*hz*t
		var envelope := smoothstep(0.,.004,t)*(1.-smoothstep(.22*duration,duration,t))
		data[start+i] += volume*envelope*(sin(ph)+.25*sin(2.*ph)*exp(-13.*t)+.1*sin(3.*ph))

static func _chime(go: bool) -> AudioStreamWAV:
	var length := .43 if go else .16
	var data := PackedFloat32Array()
	data.resize(roundi(RATE*length))
	_note(data,0.,1046.5 if go else 659.25,.98,length)
	if go: _note(data,.02,1568.,.33,.26)
	return _pcm(data)

static func _fanfare() -> AudioStreamWAV:
	var data := PackedFloat32Array()
	data.resize(RATE*2)
	var notes := [293.66,440.,587.33,739.99,880.,1174.66]
	for i in notes.size():
		_note(data,i*.125,notes[i],.79,.39 if i<5 else 1.25)
	_note(data,0.,146.83,.46,.6)
	_note(data,.625,293.66,.54,1.14)
	_note(data,.625,739.99,.48,1.08)
	_note(data,.625,880.,.43,1.24)
	return _pcm(data)
