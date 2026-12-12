extends RefCounted

const RATE := 16000
const DURATION := .125

static func clip(soft: bool) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(roundi(RATE*DURATION)*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 611 if soft else 742
	var brushed := 0.0
	for i in range(pcm.size()/2):
		var t := float(i)/RATE
		brushed = lerpf(brushed,rng.randf_range(-1.0,1.0),.12 if soft else .48)
		var heel := sin(TAU*(96.0-130.0*t)*t)*exp(-t*(53.0 if soft else 39.0))
		var roll := maxf(0.0,t-(.027 if soft else .018))
		var sole := smoothstep(0,.005,roll)*exp(-roll*(65.0 if soft else 57.0))
		var attack := sin(TAU*422.0*t)*exp(-t*115.0)
		var mix := .56*heel+.72*brushed*sole
		if not soft:
			mix += .49*attack+.37*sin(TAU*792.0*roll)*sole
		mix *= smoothstep(0,.003,t)*(1.0-smoothstep(.103,.122,t))
		pcm.encode_s16(i*2,roundi(mix*(8800.0 if soft else 14200.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = pcm
	return wav
