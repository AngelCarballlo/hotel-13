extends RefCounted

const RATE := 16000
const PROFILES := {
	"door": [.23, 135.0, 0.53, .036],
	"eased_door": [.19, 229.0, 0.21, .078],
	"door_close": [.16, 104.0, 0.35, .018],
}

static func clip(kind: String) -> AudioStreamWAV:
	var spec: Array=PROFILES[kind]
	var count:=roundi(RATE*float(spec[0]))
	var tone: float=spec[1]
	var click_at: float=spec[3]
	var rng:=RandomNumberGenerator.new()
	rng.seed=1772+roundi(tone)
	var phase_noise:=0.0
	var peak:=0.001
	var samples:=PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t:=float(i)/RATE
		var lag:=maxf(0,t-click_at)
		var flap:=smoothstep(0,.002,lag)*exp(-lag*63.0)
		var click:=sin(TAU*tone*4.1*lag)*flap
		phase_noise=lerpf(phase_noise,rng.randf_range(-1,1),.29)
		var wood:=sin(TAU*tone*t+.2*sin(TAU*24.0*t))
		wood += .33*sin(TAU*tone*1.61*t)
		var scrape:=phase_noise*(.34+.23*sin(TAU*19.0*t))*exp(-t*15.0)
		var window:=smoothstep(0,.006,t)*(1.0-smoothstep(float(spec[0])-.017,float(spec[0])-.002,t))
		var sample:float=(.54*wood*exp(-t*(23.0 if kind=="eased_door" else 34.0))+.26*click+.45*scrape)*window
		samples[i]=sample
		peak=maxf(peak,absf(sample))
	var pcm:=PackedByteArray()
	pcm.resize(count*2)
	for i in range(count):
		pcm.encode_s16(i*2,roundi(samples[i]/peak*float(spec[2])*32767))
	var out:=AudioStreamWAV.new()
	out.format=AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate=RATE
	out.data=pcm
	return out
