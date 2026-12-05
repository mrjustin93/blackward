"""Render deterministic original ambience and one-shot sounds for Night Field."""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1]/"audio"/"night_field"
SR = 22050
RNG = np.random.default_rng(83433)


def time(seconds):
    return np.arange(round(SR*seconds))/SR


def band(t, low, high):
    f = np.fft.rfftfreq(len(t),1/SR)
    shape = np.exp(-(f/high)**2)*(1-np.exp(-(f/low)**2))
    noise = np.fft.irfft(np.fft.rfft(RNG.normal(size=len(t)))*shape,n=len(t))
    return noise/max(np.std(noise),1e-6)


def write(name, mix, peak):
    mix = np.int16(np.clip(mix/max(np.max(np.abs(mix)),1e-6)*peak,-1,1)*32767)
    with wave.open(str(OUT/(name+".wav")),"wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SR)
        out.writeframes(mix.astype("<i2").tobytes())


def meadow():
    t = time(16)
    # FFT bands and integral numbers of modulation cycles meet smoothly at the seam.
    wind = .44+.19*np.sin(2*np.pi*t/16-.4)+.13*np.cos(2*np.pi*t/8)
    mix = band(t,35,210)*wind*.33 + band(t,700,3900)*wind**2*.21
    for offset in [1.7,3.2,9.4,13.1]:
        u = np.maximum(0,t-offset)
        env = (t>=offset)*(1-np.exp(-u*3.5))*np.exp(-u*2)
        mix += np.sin(t*2*np.pi*(3020+22*np.sin(2*np.pi*t*9)))*env*.018
    write("meadow",mix,.47)


def rush():
    t = time(3.4)
    env = np.zeros_like(t)
    for start,width,amount in [(.19,.15,.48),(.47,.22,.83),(.88,.37,1.0),(1.57,.31,.64),(2.2,.42,.32)]:
        env += np.exp(-((t-start)/width)**2)*amount
    write("reed-rush",env*(band(t,320,3000)*.49+band(t,1600,6900)*.31),.75)


def bell():
    t = time(5.8)
    mix = np.zeros_like(t)
    for ratio,weight,decay in [(.501,.16,.83),(1,.34,.76),(1.19,.12,1.14),(1.51,.10,1.36),
                               (2.04,.15,1.54),(2.65,.13,1.83),(3.02,.06,2.71),(4.16,.06,3.88)]:
        f = 268*ratio
        pair = np.sin(t*2*np.pi*f)+.26*np.sin(t*2*np.pi*(f+.59*ratio))
        mix += weight*pair*np.exp(-t*decay)
    mix = mix*(1-np.exp(-t*145)) + band(t,340,3100)*.06*np.exp(-t*49)
    mix *= np.minimum(1,(len(t)/SR-t)*6)
    write("belfry",mix,.70)


def footfall():
    t = time(.33)
    heel = np.exp(-((t-.062)/.044)**2)
    toe = np.exp(-((t-.175)/.061)**2)
    mix = band(t,43,185)*(.51*heel+.23*toe) + band(t,680,4300)*(.13*heel+.22*toe)
    mix *= np.minimum(1,t*85)*np.minimum(1,(.33-t)*36)
    write("field-step",mix,.63)


def hare_breath():
    # A small, close rasp with a breathy onset and a descending nasal overtone.
    t = time(.48)
    pulse = (1-np.exp(-t*95))*np.exp(-t*8.1)*np.minimum(1,(.48-t)*25)
    f = 520+310*np.exp(-t*5.6)+29*np.sin(t*2*np.pi*31)
    phase = 2*np.pi*np.cumsum(f)/SR
    air = band(t,770,5200)*(.44+.15*np.sin(phase*.073))
    mix = pulse*(air + .11*np.sin(phase) + .035*np.sin(phase*1.97))
    write("hare-rasp",mix,.61)


if __name__ == "__main__":
    OUT.mkdir(parents=True,exist_ok=True)
    meadow()
    rush()
    bell()
    footfall()
    hare_breath()
