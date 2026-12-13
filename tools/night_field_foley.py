"""Render original mono one-shots for Night Field using the Python standard library."""
from array import array
from math import exp, pi, sin
from pathlib import Path
from random import Random
import sys
import wave

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "audio" / "night_field"


def render(name, seconds, sample, peak=0.77):
    noise = Random(7302)
    frames = [sample(i / RATE, noise) for i in range(int(seconds * RATE))]
    scale = peak * 32767 / max(abs(v) for v in frames)
    pcm = array("h", (round(v * scale) for v in frames))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUT / (name + ".wav")), "wb") as output:
        output.setparams((1, 2, RATE, len(pcm), "NONE", "not compressed"))
        output.writeframes(pcm.tobytes())


def chain(t, noise):
    value = 0
    for time, force, pitch in [(0, 1, 840), (.093, .72, 1130), (.148, .44, 940),
                               (.282, .36, 780), (.43, .21, 1030)]:
        age = t - time
        if age < 0:
            continue
        ring = sum(sin(2*pi*age*pitch*ratio)*gain*exp(-age*decay)
                   for ratio, gain, decay in [(1, 1, 24), (1.49, .6, 31), (2.61, .32, 43)])
        value += force*(1-exp(-age*800))*(ring + noise.uniform(-1, 1)*exp(-age*82))
    return value


def scrape(t, noise):
    envelope = (1-exp(-t*35))*exp(-t*5.8)
    grit = max(0, sin(2*pi*(20*t+14*t*t)))**2
    return envelope*(grit*.7+.15)*noise.uniform(-1, 1) + .13*sin(2*pi*(130*t-15*t*t))*envelope


def radio(t, noise):
    value = noise.uniform(-.16, .16)*exp(-((t-.055)/.024)**2)
    for start, frequency in [(.10, 811), (.29, 1075)]:
        age = t-start
        if 0 <= age <= .14:
            value += sin(2*pi*age*frequency)*sin(pi*age/.14)**2
    return value


def wood(t, noise):
    tap = (1-exp(-t*180))*exp(-t*23)
    return tap*(sin(2*pi*87*t)+.48*sin(2*pi*181*t)+.25*noise.uniform(-1, 1))

def bullet_impact(t, noise):
    # Leave a short gap after the muzzle crack, then a muted thump and fabric slap.
    t -= .022
    if t < 0:
        return 0
    attack = 1-exp(-t*750)
    thump = sin(2*pi*(160*t + 2.2*(1-exp(-t*55))))*exp(-t*40)
    slap = (.34*sin(2*pi*790*t) + .30*noise.uniform(-1, 1))*exp(-t*100)
    return attack*(thump + slap)


if __name__ == "__main__":
    render("gate-chain", .86, chain)
    render("hand-scrape", .85, scrape)
    render("relay-answer", .57, radio)
    render("chapel-step", .40, wood)
    render("bullet-impact", .17, bullet_impact)
