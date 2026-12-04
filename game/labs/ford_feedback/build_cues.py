"""Deterministic synthetic field foley. No samples; Python and ffmpeg only."""
from pathlib import Path
import math
import random
import struct
import subprocess
import tempfile
import wave

RATE = 32000
ROOT = Path(__file__).resolve().parent
TRACKS = {
    "raise": (.58, [(0,.55,210),(0.10,.62,330),(0.24,.48,390)], .38),
    "turn": (.67, [(0,.58,129),(0.15,.46,153),(0.31,.47,114)], .66),
    "lock": (.46, [(0,.95,530),(.041,.58,385),(.091,.26,341)], .34),
    "scatter": (.72, [(0,.79,109),(.104,.5,143),(.24,.37,293)], .75),
    "block": (.52, [(0,.99,317),(.016,.52,689),(.065,.37,357)], .55),
}

for name,(duration,events,grit) in TRACKS.items():
    rng = random.Random(8150+len(name))
    low=0.
    pcm=bytearray()
    for i in range(round(RATE*duration)):
        t=i/RATE
        raw = rng.uniform(-1,1)
        low=.89*low+.11*raw
        content=0.
        for at,amp,f in events:
            e=t-at
            if e<0: continue
            onset=min(1,e*420)
            resonance=(math.sin(math.tau*f*e)*.49+math.sin(math.tau*f*2.17*e)*.28+math.sin(math.tau*f*4.73*e)*.18)*math.exp(-e*20)
            scrape=grit*(raw*.35+low*.84)*math.exp(-e*26)
            thump=math.sin(math.tau*max(39,82-e*115)*e)*.52*math.exp(-e*22)
            content+=onset*amp*(resonance+scrape+thump)
        content*=min(1,max(0,(duration-t)/.045))
        pcm+=struct.pack("<h",round(math.tanh(content*.90)*22000))
    with tempfile.TemporaryDirectory() as tempdir:
        fp=Path(tempdir)/"sound.wav"
        with wave.open(str(fp),"wb") as wav:
            wav.setparams((1,2,RATE,0,"NONE","not compressed"))
            wav.writeframes(pcm)
        subprocess.run(["ffmpeg","-v","error","-y","-i",str(fp),"-c:a","libvorbis","-q:a","5",str(ROOT/(name+".ogg"))],check=True)
