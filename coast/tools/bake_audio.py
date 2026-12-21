"""Reproducible, sample-free surf field recordings: thermal noise, filtered swells,
aerated grains and entrained bubble resonators. ffmpeg + scipy, no field recordings.
"""
from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io.wavfile import write
import subprocess, tempfile
OUT=Path(__file__).resolve().parents[1]/"assets"; OUT.mkdir(exist_ok=True)
SR=24000; rng=np.random.default_rng(5511872)
def terrain(x,start,width,period,decay): # asymmetric crest that comes around seamlessly
    t=np.remainder(x-start,period); return (1-np.exp(-(t/width)**2))*np.exp(-t/decay)
def fil(x,lo,hi):
    typ='bandpass' if lo and hi else 'lowpass' if hi else 'highpass'
    freq=[lo,hi] if lo and hi else (hi or lo)
    sos=signal.butter(2,freq,btype=typ,fs=SR,output='sos')
    return signal.sosfilt(sos,np.r_[x[-min(SR,len(x)):],x])[-len(x):]
def band(n,lo,hi):
    a=fil(rng.normal(size=n),lo,hi);return a/(np.std(a)+1e-8)
def scatter(n,rate,lo,hi,env=None):
    a=np.zeros(n);L=int(.05*SR);q=np.arange(L)/SR
    for _ in range(round(n/SR*rate)):
        p=rng.integers(n);fq=rng.uniform(lo,hi);life=rng.uniform(.005,.02)
        f=np.sin(2*np.pi*fq*(q-.0012*np.exp(-q/.002)))*np.exp(-q/life)*np.minimum(q/.001,1)
        idx=(p+np.arange(L))%n
        a[idx]+=f*rng.uniform(.04,.40)*(1 if env is None else env[p])
    return a
def make(name,duration,fn,rms,loop=True):
    n=round(SR*duration);t=np.arange(n)/SR
    shared=rng.normal(size=n)
    channels=[]
    for c in range(2):
        a=fn(t,n,c,duration,shared)
        a=fil(a,29,None);channels.append(a)
    out=np.array(channels).T
    out*=rms/(np.sqrt(np.mean(out**2))+1e-10)
    if not loop:
        L=120
        out[:L]*=np.linspace(0,1,L)[:,None];out[-L:]*=np.linspace(1,0,L)[:,None]
    else:
        # A tiny circular splice tip prevents discontinuities without a macro fade each cycle.
        L=round(.011*SR); w=np.linspace(0,1,L)[:,None]
        out[:L]=out[:L]*w+out[-L:]*(1-w)
    peak=np.max(abs(out));out*=min(1,.79/max(peak,1e-8))
    # Ship FLAC-style PCM WAV only for local listening diagnostics; game gets vorbis.
    tmp=Path(tempfile.gettempdir())/f'surf-{name}.wav';write(tmp,SR,np.round(out*32767).astype('<i2'))
    subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(tmp),'-c:a','libvorbis','-q:a','2','-metadata','artist=Gherkin Games','-metadata','title='+name,str(OUT/(name+'.ogg'))],check=True)
    pk=20*np.log10(np.max(abs(out))); print(f'{name:14s} {duration:5.2f}s {pk:5.1f} dBFS peak')
def sea(t,n,c,d,shared):
    p=t/d*2*np.pi; late=.2*c
    amp=.39+.18*np.sin(p*2-.5)+.10*np.cos(p+1.4)+.04*np.sin(p*5+late)
    body=fil(shared,44,260);body/=body.std()
    chop=band(n,131,670)
    spit=band(n,450,1480)
    crest=sum(terrain(t,s+.25*c,.75,d,2.4) for s in (1.0,6.8,11.9))
    return (.74*body+.32*chop)*amp+(.16*chop+.14*spit)*crest
def shore(t,n,c,d,shared):
    p=t/d*2*np.pi
    crest=sum(terrain(t,s+.31*c,k,d,decay)*w for s,k,decay,w in ((.1,.61,2.35,.8),(4.5,.38,1.95,.68),(7.7,.45,2.05,.75)))
    lace=sum(terrain(t,s+.24*c,.27,d,1.1) for s in (1.55,5.63,9.12))
    body=fil(shared,160,590);body/=body.std()
    z=band(n,410,1800); fine=band(n,1100,4100);pops=scatter(n,180,520,2300,lace)
    return crest*(.39*body+.46*z)+lace*((.22+.045*np.sin(p*17))*fine+.48*pops)+z*.04
def rail(t,n,c,d,shared):
    p=t*2*np.pi/d; a=(.77+.11*np.sin(p*3.0)+.07*np.cos(p*7+.63*c));sw=terrain(t,c*.20,.33,d,.86)+terrain(t,3.8+.23*c,.49,d,.7)
    body=fil(shared,150,630);body/=body.std()
    return (.36*body+.29*band(n,360,1440)+.42*band(n,1100,3250))*a+.43*sw*band(n,1750,4600)+scatter(n,90,610,1900)*.20
def tunnel(t,n,c,d,shared):
    p=2*np.pi*t/d; bed=fil(shared,65,215)+fil(shared,310,720)*.30;bed/=bed.std()
    a=bed*.63+.32*band(n,120,350)+.25*band(n,380,790)+.08*band(n,780,1500)
    for lag,gain in ((.045,.23),(.082,.16),(.134,.09)):
        a+=gain*np.roll(a,round((lag+.006*c)*SR))
    return a*(.78+.12*np.sin(p*2)+.10*np.cos(p*3+.4))
def entry(t,n,c,d,shared):
    ripple=1-np.exp(-t/.008);wet=np.exp(-t/.17)*ripple
    low=fil(shared,38,227);low/=low.std()
    a=low*(1-np.exp(-t/.032))*np.exp(-t/.39)*.64
    a+=wet*(.66*band(n,170,920)+.38*band(n,850,3120))
    a+=scatter(n,115,300,1200)*np.exp(-((t-.52)/.36)**2)*.74
    return a
def step(t,n,c,d,shared):
    a=fil(shared,68,335);a/=a.std()
    heel=(1-np.exp(-t/.012))*np.exp(-t/.072)
    toe=np.clip(t-.073,0,None); roll=(1-np.exp(-toe/.033))*np.exp(-toe/.065)
    return .66*a*heel+.48*band(n,410,1750)*roll+.19*band(n,1120,3400)*roll
def dry_step(t,n,c,d,shared):
    a=fil(shared,89,310);a/=a.std()
    env=(1-np.exp(-t/.02))*np.exp(-t/.11)
    tx=np.maximum(0,t-.11)
    return .5*a*env+.28*band(n,350,1370)*env+.37*band(n,1100,4300)*(1-np.exp(-tx/.025))*np.exp(-tx/.059)
def board_water(t,n,c,d,shared):
    # A damped hollow hull, then a short spray of droplets sliding off the rail.
    body=fil(shared,80,440);body/=body.std()
    spray=band(n,620,3700)
    return (.62*body*(1-np.exp(-t/.003))*np.exp(-t/.046)
            + .35*spray*(1-np.exp(-t/.013))*np.exp(-t/.060)
            + .19*scatter(n,92,450,1900)*np.exp(-((t-.10)/.085)**2))
if __name__=="__main__":
    make('sea',15.17,sea,.154);make('shore',11.61,shore,.126)
    make('rail',6.73,rail,.139);make('tube',8.37,tunnel,.145)
    make('entry',1.22,entry,.133,False)
    make('step_wet',.34,step,.126,False);make('step_dry',.40,dry_step,.118,False)
    rng=np.random.default_rng(74631)
    make('board_water',.39,board_water,.13,False)
