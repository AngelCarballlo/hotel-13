"""Generate Hotel 13's authored, original score (NumPy + FFmpeg, no external samples).

Each loop is eight bars. Delays wrap into the front of the loop, preserving the tail.
Usage: python tools/compose_score.py
"""
from pathlib import Path
import math
import subprocess
import tempfile
import wave
import numpy as np

RATE = 32000
BEAT = .8
SIZE = round(32 * BEAT * RATE)
DEST = Path(__file__).resolve().parents[1] / "art" / "score"
CHORDS = [(38,53,57,64), (34,53,60,65), (43,55,58,65), (33,55,61,64)]
# (beat, MIDI pitch, gain). Handwritten motif: D–F–E ... A–Bb–G.
TUNE = [(0.5,62,.94),(2,65,.75),(3.25,64,.55),(5,69,.80),
        (6.6,70,.66),(8.2,67,.83),(10.5,64,.53),(13.5,61,.64),
        (16.5,62,.87),(18,65,.72),(19.25,64,.47),(21,69,.75),
        (22.6,70,.65),(24.2,67,.77),(27,65,.54),(30,62,.68)]

def note(pitch, seconds, kind, seed):
    t = np.arange(round(seconds * RATE)) / RATE
    hz = 440 * 2 ** ((pitch-69)/12)
    ph = math.tau * hz * t
    if kind == "felt":
        y = (np.sin(ph) + .21*np.sin(ph*2.002) + .075*np.sin(ph*3.01)
             + .045*np.sin(ph*4.06)*np.exp(-t*16)) * np.exp(-t*3.4)
        attack = np.minimum(t*220,1)
    elif kind == "clock":
        y = (.64*np.sin(ph) + .24*np.sin(1.48*ph) + .12*np.sin(2.81*ph)) * np.exp(-t*9.5)
        attack = np.minimum(t*280,1)
    else:
        rng = np.random.default_rng(seed)
        y = .69*np.sin(ph+.095*np.sin(t*6.86+seed%9)) + .19*np.sin(ph*2.001)
        y += .081*np.sin(ph*1.499+rng.uniform(-2,2))
        attack = np.minimum(t*3.6,1)
    release = np.minimum((seconds-t)* (5.0 if kind == "reed" else 19.0),1)
    return y * attack * release

class Loop:
    def __init__(self):
        self.mix = np.zeros((SIZE,2),dtype=np.float64)
    def add(self, beat, pitch, seconds, kind, amp, pan=0.0, delay=True):
        sample = note(pitch,seconds,kind,pitch+round(beat*9)) * amp
        left = math.sqrt((1-pan)/2)
        right = math.sqrt((1+pan)/2)
        indices = np.arange(sample.size) + round(beat*BEAT*RATE)
        self.mix[indices%SIZE] += sample[:,None] * np.array([left,right])
        if delay:
            self.mix[(indices+int(.23*RATE))%SIZE] += sample[:,None] * np.array([right*.14,left*.14])
            self.mix[(indices+int(.43*RATE))%SIZE] += sample[:,None] * np.array([left*.07,right*.07])

def compose(cue):
    audio = Loop()
    for phrase in range(2):
        for bar, chord in enumerate(CHORDS):
            origin = 16*phrase + 4*bar
            if cue == "lobby":
                for i,pitch in enumerate(chord):
                    audio.add(origin + .11*i,pitch,3.8,"reed", [.063,.040,.032,.024][i],(i-1.5)*.24)
            elif cue == "desk":
                for i,pitch in enumerate(chord):
                    audio.add(origin + .36*i,pitch + (12 if i==0 else 0),2.3,"felt",[.070,.049,.043,.039][i],(i-1.5)*.30)
            elif cue == "midnight":
                audio.add(origin,chord[0]-12,3.3,"reed",.090,-.14)
                audio.add(origin+.2,chord[2]-12,2.4,"reed",.038,.33)
                for i in [0,1.5,2,3.5]:
                    audio.add(origin + i,chord[0]+12, .43,"felt",.045 if i!=0 else .071,-.22)
                for i in [.75,1.75,2.75,3.75]:
                    audio.add(origin+i,79 if bar%2==0 else 77,.20,"clock",.019,.48)
            else:
                final = [38,55,57,64] if bar==3 else chord
                for i,pitch in enumerate(final):
                    audio.add(origin+.22*i,pitch,2.6,"felt",[.073,.050,.042,.034][i],(i-1.5)*.27)
                if bar%2==0:
                    audio.add(origin+2.25,chord[1]+24, 1.15,"felt",.041,.36)
    for i,(when,pitch,gain) in enumerate(TUNE):
        pan = .26 if i%2==0 else -.28
        if cue == "lobby":
            audio.add(when,pitch+12,1.45,"felt",.12*gain,pan)
        elif cue == "desk":
            audio.add(when,pitch,1.00,"felt",.11*gain,pan)
        elif cue == "midnight" and i%2==0:
            audio.add(when,pitch,1.2,"reed",.041*gain,pan)
        elif cue == "report" and i%3==0:
            audio.add(when,pitch,1.8,"felt",.079*gain,pan)
    # Continuous circular modulation and no hard cut on the sample boundary.
    drift = np.linspace(0,math.tau,SIZE,endpoint=False)
    wet = audio.mix * (.94+.06*np.sin(drift))[:,None]
    rms = np.sqrt(np.mean(wet ** 2))
    gain = min(.56/np.max(np.abs(wet)), 10 ** (-27/20)/rms)
    return np.int16(np.clip(wet*gain*32767,-32768,32767))

def main():
    DEST.mkdir(parents=True,exist_ok=True)
    for cue in ["lobby","desk","midnight","report"]:
        sound = compose(cue)
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)/"cue.wav"
            with wave.open(str(path),"wb") as file:
                file.setparams((2,2,RATE,SIZE,"NONE","not compressed"))
                file.writeframes(sound.tobytes())
            subprocess.run(["ffmpeg","-v","error","-y","-i",str(path),"-c:a","libvorbis","-q:a","2",
                            "-metadata",f"title=Hotel 13 — {cue}",str(DEST/f"{cue}.ogg")],check=True)
            rms = np.sqrt(np.mean((sound.astype(float)/32767)**2))
            print(f"{cue:10s} {SIZE/RATE:4.1f}s  RMS {20*math.log10(rms):.1f} dBFS")

if __name__ == "__main__":
    main()
