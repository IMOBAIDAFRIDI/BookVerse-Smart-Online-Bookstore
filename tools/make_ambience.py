"""Generates BookVerse's ten ambient loops from scratch (no recordings, no third-party audio).
Each loop is 30 s, mono, seamless (cross-faded ends). Output: assets/sounds/<scene>.mp3"""
import numpy as np, subprocess, os, wave
SR = 22050; T = 30; N = SR * T
rng = np.random.default_rng(7)
t = np.arange(N) / SR

def lp(x, a):  # one-pole low-pass, a in (0,1)
    y = np.empty_like(x); acc = 0.0
    for i in range(len(x)): acc += a * (x[i] - acc); y[i] = acc
    return y
def lpf(x, cutoff): return lp(x, 1 - np.exp(-2 * np.pi * cutoff / SR))
def hpf(x, cutoff): return x - lpf(x, cutoff)
def pink(n):
    w = rng.standard_normal(n); f = np.fft.rfft(w); k = np.arange(len(f)); k[0] = 1
    return np.fft.irfft(f / np.sqrt(k), n)
def env(n, a, r):
    e = np.ones(n); a = int(a * SR); r = int(r * SR)
    e[:a] = np.linspace(0, 1, a); e[-r:] = np.linspace(1, 0, r); return e
def add_at(buf, snd, pos):
    end = min(len(buf), pos + len(snd)); buf[pos:end] += snd[:end - pos]
def chirp(dur, f0, f1, amp=.3):
    n = int(dur * SR); tt = np.arange(n) / SR; f = np.linspace(f0, f1, n)
    return amp * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * tt / dur) ** 2
def bell(f, dur=3.0, amp=.25):
    n = int(dur * SR); tt = np.arange(n) / SR
    return amp * (np.sin(2*np.pi*f*tt) + .5*np.sin(2*np.pi*f*2.76*tt) + .25*np.sin(2*np.pi*f*5.4*tt)) * np.exp(-tt * 1.6)
def norm(x, peak=.6): return x / (np.max(np.abs(x)) + 1e-9) * peak
def loopify(x, fade=2.0):
    f = int(fade * SR); head = x[:f].copy(); x = x[f:]
    x[-f:] = x[-f:] * np.linspace(1, 0, f) + head * np.linspace(0, 1, f); return x

def rain():
    x = hpf(pink(N), 400) * .5
    drops = np.zeros(N)
    for p in rng.integers(0, N, 2600): add_at(drops, rng.uniform(.05, .25) * np.exp(-np.arange(300) / 40) * rng.standard_normal(300), p)
    return x + hpf(drops, 1500)
def murmur(): return lpf(pink(N), 500) * (1 + .3 * np.sin(2*np.pi*.07*t))
def wind(): return lpf(pink(N), 300) * (.6 + .4 * np.sin(2*np.pi*.05*t + 1) ** 2)
def birds():
    b = np.zeros(N)
    for p in rng.integers(0, N - SR, 70):
        f0 = rng.uniform(2200, 4200)
        for k in range(rng.integers(2, 6)): add_at(b, chirp(rng.uniform(.06, .14), f0, f0 * rng.uniform(.8, 1.3), .18), p + k * int(.12 * SR))
    return b
def ticks():
    c = np.zeros(N); tick = np.exp(-np.arange(400) / 30) * np.sin(2 * np.pi * 2200 * np.arange(400) / SR) * .5
    for p in range(0, N - 400, SR): add_at(c, tick, p)
    return c
def crackle():
    c = np.zeros(N)
    for p in rng.integers(0, N - 400, 900): add_at(c, rng.uniform(.2, 1) * np.exp(-np.arange(200) / 25) * rng.standard_normal(200), int(p))
    return c
SCENES = {
    'space': lambda: norm(sum(np.sin(2*np.pi*f*t + 3*np.sin(2*np.pi*.03*t*(i+1))) * (.5 + .5*np.sin(2*np.pi*.02*(i+1)*t)) for i, f in enumerate([55, 82.4, 110, 164.8])) * .3 + lpf(pink(N), 2000) * .04, .45),
    'rainy_cafe': lambda: norm(rain() + murmur() * .5, .55),
    'forest': lambda: norm(wind() * .5 + birds(), .5),
    'beach': lambda: norm(lpf(pink(N), 900) * (.25 + .75 * (.5 + .5*np.sin(2*np.pi*t/7.5)) ** 3) + birds() * .15, .6),
    'royal': lambda: norm(lpf(pink(N), 250) * .3 + sum(np.roll(np.pad(bell(f, 4, .2), (0, N))[:N], int(p)) for f, p in zip([392, 494, 587, 784, 659, 523], np.linspace(SR, N - 5*SR, 6))), .4),
    'mountain_cabin': lambda: norm(wind() * .6 + crackle() * .5 + lpf(pink(N), 120) * .6, .55),
    'japanese_garden': lambda: norm(lpf(hpf(pink(N), 300), 2500) * .4 + sum(np.roll(np.pad(bell(f, 3.5, .25), (0, N))[:N], int(p)) for f, p in zip([880, 1174, 988, 1318], rng.integers(SR, N - 4*SR, 4))), .5),
    'cyberpunk': lambda: norm(rain() * .5 + lpf(np.sign(np.sin(2*np.pi*55*t)) * .3, 180) * (.7 + .3*np.sin(2*np.pi*.1*t)) + np.sin(2*np.pi*220*t) * .05 * (np.sin(2*np.pi*.25*t) > .6), .55),
    'ancient': lambda: norm(lpf(pink(N), 160) * .7 + np.sin(2*np.pi*65*t) * .08 + sum(np.roll(np.pad(bell(f, 5, .15), (0, N))[:N], int(p)) for f, p in [(196, 5*SR), (147, 19*SR)]), .45),
    'personal_room': lambda: norm(lpf(pink(N), 400) * .15 + ticks(), .35),
}
out = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
for name, fn in SCENES.items():
    x = loopify(np.asarray(fn(), dtype=np.float64))
    x = np.clip(x, -1, 1); pcm = (x * 32767).astype('<i2')
    wav = f'/tmp/{name}.wav'
    with wave.open(wav, 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-codec:a', 'libmp3lame', '-b:a', '64k', os.path.join(out, f'{name}.mp3')], check=True)
    print(name)
