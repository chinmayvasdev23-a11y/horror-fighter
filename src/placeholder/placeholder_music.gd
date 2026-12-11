class_name PlaceholderMusic
extends RefCounted
# Music built in code for the placeholder fights (S4.4): two sections, "calm"
# and "fight", of four stems each (pad, pulse, arp, strings) that come in as
# the music intensity rises. Nothing is recorded; every stem is a looping
# AudioStreamWAV (16-bit mono, 11025 Hz) that is exactly loop_bars bars long
# and wraps without a seam: tones use whole numbers of cycles per loop and
# notes that ring past the end wrap round to the start. Rendering takes about
# half a second, so build once and keep the track.

const MIX_RATE: int = 11025
const BPM: float = 90.0
const BEATS_PER_BAR: int = 4
const LOOP_BARS: int = 2

const SECTION_CALM: StringName = &"calm"
const SECTION_FIGHT: StringName = &"fight"
const LAYER_PAD: StringName = &"pad"
const LAYER_PULSE: StringName = &"pulse"
const LAYER_ARP: StringName = &"arp"
const LAYER_STRINGS: StringName = &"strings"

# Peak level of each stem before the track's own gain, 0 to 1.
const STEM_PEAK: float = 0.6


static func build_track() -> MusicTrackDefinition:
	var track: MusicTrackDefinition = MusicTrackDefinition.new()
	track.track_id = &"placeholder_dread"
	track.bpm = BPM
	track.beats_per_bar = BEATS_PER_BAR
	track.loop_bars = LOOP_BARS
	var calm: MusicSectionDefinition = _section(SECTION_CALM, false)
	var fight: MusicSectionDefinition = _section(SECTION_FIGHT, true)
	track.sections = [calm, fight]
	return track


static func _section(section_id: StringName, fight: bool) -> MusicSectionDefinition:
	var sec: MusicSectionDefinition = MusicSectionDefinition.new()
	sec.section_id = section_id
	var frames: int = frame_count()
	var list: Array[MusicLayerDefinition] = []
	list.append(_layer(LAYER_PAD, _wav(_pad(frames, fight)), 0.0, 0.15))
	list.append(_layer(LAYER_PULSE, _wav(_pulse(frames, fight)), 0.2, 0.45))
	list.append(_layer(LAYER_ARP, _wav(_arp(frames, fight)), 0.45, 0.7))
	list.append(_layer(LAYER_STRINGS, _wav(_strings(frames, fight)), 0.7, 0.95))
	sec.layers = list
	return sec


static func _layer(layer_id: StringName, stream: AudioStream, from: float, full: float) -> MusicLayerDefinition:
	var l: MusicLayerDefinition = MusicLayerDefinition.new()
	l.layer_id = layer_id
	l.stream = stream
	l.fade_in_start = from
	l.fade_in_end = full
	l.max_db = -4.0
	return l


# Frames in one loop.
static func frame_count() -> int:
	return int(roundf(60.0 / BPM * float(BEATS_PER_BAR * LOOP_BARS) * float(MIX_RATE)))


static func loop_seconds() -> float:
	return float(frame_count()) / float(MIX_RATE)


# A frequency moved to the nearest one with a whole number of cycles per loop,
# so a tone starts and ends at the same phase.
static func _seamless(freq: float) -> float:
	var cycles: float = maxf(roundf(freq * loop_seconds()), 1.0)
	return cycles / loop_seconds()


static func _pad(frames: int, fight: bool) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(frames)
	var notes: Array[float] = [55.0, 82.41]
	if fight:
		notes = [55.0, 58.27, 82.41]
	var span: float = loop_seconds()
	for n: float in notes:
		var f: float = _seamless(n)
		for i: int in frames:
			var t: float = float(i) / float(MIX_RATE)
			var swell: float = 0.75 + 0.25 * cos(TAU * t / span)
			var tone: float = sin(TAU * f * t) + 0.3 * sin(TAU * 2.0 * f * t)
			buf[i] += tone * swell
	return _normalised(buf)


static func _pulse(frames: int, fight: bool) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(frames)
	var beat: int = frames / (BEATS_PER_BAR * LOOP_BARS)
	var hits: Array[int] = [0, 4]
	if fight:
		hits = [0, 1, 2, 3, 4, 5, 6, 7]
	for h: int in hits:
		var start: int = h * beat
		var weight: float = 1.0 if h % BEATS_PER_BAR == 0 else 0.7
		for i: int in int(0.6 * float(MIX_RATE)):
			var t: float = float(i) / float(MIX_RATE)
			var phase: float = TAU * (45.0 * t + 70.0 / 30.0 * (1.0 - exp(-30.0 * t)))
			buf[(start + i) % frames] += sin(phase) * exp(-9.0 * t) * weight
	return _normalised(buf)


static func _arp(frames: int, fight: bool) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(frames)
	# A minor pentatonic from A2.
	var scale: Array[float] = [110.0, 130.81, 146.83, 164.81, 196.0]
	var order: Array[int] = [0, 2, 1, 3, 2, 4, 3, 1]
	var steps: int = 8 if not fight else 16
	var step_frames: int = frames / steps
	for s: int in steps:
		var f: float = scale[order[s % order.size()]]
		var start: int = s * step_frames
		for i: int in int(1.0 * float(MIX_RATE)):
			var t: float = float(i) / float(MIX_RATE)
			var ph: float = fposmod(f * t, 1.0)
			var tri: float = 4.0 * absf(ph - 0.5) - 1.0
			var attack: float = minf(t / 0.005, 1.0)
			buf[(start + i) % frames] += tri * exp(-6.0 * t) * attack
	return _normalised(buf)


static func _strings(frames: int, fight: bool) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(frames)
	var notes: Array[float] = [440.0, 466.16, 659.25]
	if fight:
		notes = [440.0, 466.16, 659.25, 932.33]
	var span: float = loop_seconds()
	for n: float in notes:
		var f: float = _seamless(n)
		for i: int in frames:
			var t: float = float(i) / float(MIX_RATE)
			# Zero at both ends of the loop, full in the middle.
			var swell: float = 0.5 - 0.5 * cos(TAU * t / span)
			var shimmer: float = 0.85 + 0.15 * sin(TAU * 5.0 * t)
			buf[i] += sin(TAU * f * t) * swell * shimmer
	return _normalised(buf)


# Scales a buffer so its largest sample is STEM_PEAK.
static func _normalised(buf: PackedFloat32Array) -> PackedFloat32Array:
	var peak: float = 0.0
	for v: float in buf:
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		var scale: float = STEM_PEAK / peak
		for i: int in buf.size():
			buf[i] *= scale
	return buf


static func _wav(buf: PackedFloat32Array) -> AudioStreamWAV:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i: int in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = buf.size()
	return wav
