"""Original synthesized mission sound cues. No external samples (Python + FFmpeg)."""
import math
from pathlib import Path
import random
import struct
import subprocess
import tempfile
import wave

RATE = 24000
ROOT = Path(__file__).resolve().parent

def env(t, d, attack=0.05, tail=0.18):
    return min(1.0, max(0.0, t/attack))*min(1.0, max(0.0, (d-t)/tail))

def render(name, duration, fn):
    rng = random.Random(311)
    n = 0.0
    samples = []
    for i in range(round(duration*RATE)):
        t = i/RATE
        raw = rng.uniform(-1.0, 1.0)
        n = n*0.90 + raw*0.10
        s = min(.999,max(-.999,fn(t, duration, n, raw)))
        samples.append(struct.pack('<h',round(s*32767)))
    with tempfile.TemporaryDirectory() as tmp:
        f = Path(tmp)/"tone.wav"
        with wave.open(str(f),"wb") as w:
            w.setparams((1,2,RATE,0,"NONE","not compressed"))
            w.writeframes(b"".join(samples))
        subprocess.run(["ffmpeg","-v","error","-y","-i",str(f),"-c:a","libvorbis","-q:a","5",str(ROOT/(name+".ogg"))],check=True)

def fire(t,d,n,raw):
    pulse = math.sin(math.tau*(67*t-23*t*t)) + .57*math.sin(math.tau*(79*t-22*t*t))
    crackle = n*(1+abs(math.sin(130*t))*.65)+raw*.18*(.5+.5*math.sin(35*t))
    body = (.34*n+.26*pulse*.55+.39*crackle)
    return body*env(t,d,.05,.31)*(1-.54*t/d)

def horn(f,t,length,amp):
    if not 0<=t<=length:
        return 0.0
    ph = math.tau*f*t + .06*math.sin(t*math.tau*4.3)
    tone = sum(math.sin(ph*i)/i**1.5 for i in range(1,8))
    return amp*tone*env(t,length,.08,.24)

def rally(t,d,n,raw):
    return horn(146.83,t,.56,.36)+horn(196,t-.24,.68,.31)+horn(196,t-.29,.50,.07)

def gate(t,d,n,raw):
    s = horn(110,t,d,.18)+horn(164.81,t-.18,d-.18,.20)
    return s+n*.015*env(t,d)

def result(t,d,n,raw,win):
    f = 130.81
    ratio = 1.50 if win else .67
    return horn(f,t,d,.16)+horn(f*ratio,t-.25,d-.25,.14)+horn(f*(2 if win else .84),t-.47,d-.47,.10)

render("dragon_breath",.82,fire)
render("field_rally",.99,rally)
render("line_ready",.85,gate)
render("ford_clear",1.42,lambda t,d,n,r:result(t,d,n,r,True))
render("ford_lost",1.21,lambda t,d,n,r:result(t,d,n,r,False))
