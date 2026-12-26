"""A film's soundtrack: the campaign's voice clips where the scene speaks them, over stand-ins.
    python sound.py <take folder> <voice clips' folder and prefix> <out.wav>
The voices are the game's. Everything else is made here from scratch, because the game's music, drums and wind
are Roblox library clips that can't leave Roblox: it shows when they play and how loud, not what they sound like.
"""
import json, subprocess, sys
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

R = 44100
take, clips, out = sys.argv[1:4]
head = json.load(open(take + '/take.json'))
cues, start = head['cues'], head['from']
total = int((head['long'] - start) * R)
rng = np.random.default_rng(3)


def band(x, lo, hi):
    if lo:
        x = sosfilt(butter(2, lo, 'high', fs=R, output='sos'), x)
    return sosfilt(butter(2, hi, 'low', fs=R, output='sos'), x) if hi else x


def put(bus, x, at, gain=1.0):
    i = int(at * R)
    a, b = max(0, i), min(len(bus), i + len(x))
    if b > a:
        bus[a:b] += x[a - i:b - i] * gain


def ramp(points):  # [(t, value)], straight between
    t, v = zip(*sorted(points))
    return np.interp(np.arange(total) / R, t, v)


ROOM = rng.standard_normal(int(2.6 * R)) * np.exp(-np.arange(int(2.6 * R)) / R * 2.6)
ROOM = band(ROOM, 180, 5200)
ROOM /= np.sqrt((ROOM ** 2).sum())


def hall(x, wet):
    return x + wet * fftconvolve(x, ROOM)[:len(x)]


def drum(size, hard):  # one stroke: a skin's note that falls, and the snares or the stick
    t = np.arange(int(0.6 * R)) / R
    f = size * (1 + 0.7 * np.exp(-t * 38))
    body = np.sin(2 * np.pi * np.cumsum(f) / R) * np.exp(-t * (11 if size < 120 else 17))
    rattle = band(rng.standard_normal(len(t)), 900, 6500) * np.exp(-t * 24)
    return (body + (0.42 if size > 120 else 0.10) * rattle) * hard


def note(f, long, bright, kind):  # a string section or a horn: many a little out of tune
    n = int((long + 0.9) * R)
    t = np.arange(n) / R
    x = np.zeros(n)
    for k in range(7 if kind == 'strings' else 3):
        g = f * 2 ** ((rng.random() - 0.5) * (0.16 if kind == 'strings' else 0.05) / 12)
        wave = np.zeros(n)
        turn = 2 * np.pi * g * t + 0.05 * f / 200 * np.sin(2 * np.pi * (5 + rng.random()) * t + rng.random() * 6) + rng.random() * 6
        for h in range(1, 14):
            if g * h > 9000:
                break
            wave += np.sin(turn * h) / h ** (1.25 if kind == 'strings' else 1.0) * np.exp(-(h * g / bright) ** 1.4)
        x += wave
    rise = 0.35 if kind == 'strings' else 0.09
    env = np.minimum(1, t / rise) * np.where(t > long, np.exp(-(t - long) * 5), 1)
    return x * env / (7 if kind == 'strings' else 3)


def pitch(name):
    return 440 * 2 ** ((dict(C=-9, D=-7, E=-5, F=-4, G=-2, A=0, B=2)[name[0]] + name.count('#') - name.count('b') + 12 * (int(name[-1]) - 4)) / 12)


def play(score, beat, kind, bright, gain):  # [(name, beats)]
    long = sum(b for _, b in score) * beat
    x = np.zeros(int((long + 2) * R))
    at = 0
    for names, beats in score:
        for name in names.split():
            if name != '-':
                put(x, note(pitch(name), beats * beat * 0.97, bright, kind), at, gain)
        at += beats * beat
    return x


def dawn(long):  # slow strings, then a far horn over them
    b = 1.05
    x = play([('D3 A3 F4', 4), ('Bb2 F3 D4', 4), ('F3 C4 A4', 4), ('C3 G3 E4', 4)] * 3, b, 'strings', 1500, 0.30)
    y = play([('-', 6), ('D4', 1.5), ('E4', .5), ('F4', 3), ('E4', 1), ('C4', 4), ('D4', 1.5), ('F4', .5), ('A4', 3), ('G4', 1), ('E4', 4), ('F4', 2), ('E4', 2), ('D4', 6)], b, 'horn', 1100, 0.34)
    n = min(len(x), len(y))
    return hall(x[:n] + y[:n], 0.5)


def stand(long):  # brass and low strings on a march's beat
    b = 0.5
    x = play([('D3 A3 D4 F4', 4), ('Bb2 F3 D4 F4', 4), ('F2 C3 A3 F4', 4), ('C3 G3 E4 G4', 4), ('D3 A3 F4 A4', 4), ('Bb2 F3 D4 Bb4', 4), ('A2 E3 C#4 A4', 6)], b, 'strings', 2300, 0.34)
    y = play([('D4', 1.5), ('E4', .5), ('F4', 1), ('A4', 1), ('Bb4', 2), ('A4', 1), ('G4', 1), ('A4', 3), ('F4', 1), ('G4', 2), ('E4', 2), ('F4', 1.5), ('G4', .5), ('A4', 1), ('D5', 1), ('D5', 2), ('Bb4', 2), ('A4', 6)], b, 'horn', 2400, 0.42)
    n = max(len(x), len(y))
    x, y = np.pad(x, (0, n - len(x))), np.pad(y, (0, n - len(y)))
    d = np.zeros(n)
    for i in range(int(n / R / b)):
        put(d, drum(72, 1), i * b, 0.9 if i % 2 == 0 else 0.45)
        if i % 4 == 3:
            for k in range(4):
                put(d, drum(205, 1), (i + k / 4) * b, 0.30)
    return hall(x + y + d, 0.45)


def triumph(long):  # the horns in the major, drums under them
    b = 0.46
    x = play([('D3 A3 D4 F#4', 4), ('G2 D3 B3 G4', 4), ('D3 A3 D4 F#4', 4), ('A2 E3 C#4 A4', 4), ('B2 F#3 D4 B4', 4), ('G2 D3 B3 G4', 4), ('A2 E3 C#4 A4', 4), ('D3 A3 D4 F#4', 6)], b, 'strings', 3000, 0.34)
    y = play([('D4', 1), ('F#4', 1), ('A4', 1.5), ('A4', .5), ('B4', 1), ('A4', 1), ('G4', 2), ('F#4', 1), ('A4', 1), ('D5', 1.5), ('C#5', .5), ('A4', 4), ('B4', 1), ('C#5', 1), ('D5', 1.5), ('B4', .5), ('G4', 1), ('B4', 1), ('D5', 2), ('C#5', 1), ('B4', 1), ('A4', 1), ('C#5', 1), ('D5', 6)], b, 'horn', 3000, 0.42)
    n = max(len(x), len(y))
    x, y = np.pad(x, (0, n - len(x))), np.pad(y, (0, n - len(y)))
    d = np.zeros(n)
    for i in range(int(n / R / b)):
        put(d, drum(72, 1), i * b, 0.7 if i % 2 == 0 else 0.35)
        for k in range(4 if i % 4 == 3 else 2):
            put(d, drum(205, 1), (i + k / (4 if i % 4 == 3 else 2)) * b, 0.26)
    return hall(x + y + d, 0.45)


PIECES = {'dawn': (dawn, 0.55), 'stand': (stand, 0.8), 'triumph': (triumph, 0.75), 'defeat': (dawn, 0.55)}
music, drums, voice = np.zeros(total), np.zeros(total), np.zeros(total)
turns = [c for c in cues if c.get('music')]
for i, c in enumerate(turns):
    if c['music'] in PIECES:
        end = turns[i + 1]['at'] if i + 1 < len(turns) else head['long']
        piece, loud = PIECES[c['music']]
        x = piece(end - c['at'])[:int((end - c['at'] + 1.2) * R)]
        x *= np.minimum(1, (len(x) - np.arange(len(x))) / (1.2 * R))
        put(music, x, c['at'] - start, loud)

near, now = [(0, 0)], 0
for c in cues:
    if c.get('drums') is not None:
        near += [(c['at'] - start, now), (c['at'] - start + 0.8, c['drums'])]
        now = c['drums']
if now or len(near) > 1:
    b, step = 0.52, 0
    while step * b < total / R:
        k = step % 4
        put(drums, drum(168, 1), step * b, 1.0 if k == 0 else 0.7)
        if k in (1, 3):
            put(drums, drum(182, 1), (step + 0.5) * b, 0.5)
        if k == 3:
            for r in range(1, 4):
                put(drums, drum(182, 1), (step + 0.5 + r / 8) * b, 0.42)
        put(drums, drum(64, 1), step * b, 0.8 if k in (0, 2) else 0)
        step += 1
    level = ramp(near)
    far = band(drums, 60, 700)
    drums = hall(far * (1 - level) + drums * level, 0.55) * level ** 0.9

for c in cues:
    if c.get('line'):
        raw = subprocess.run(['ffmpeg', '-v', 'quiet', '-i', f"{clips}{c['line']}.ogg", '-f', 'f32le', '-ac', '1', '-ar', str(R), '-'], capture_output=True).stdout
        put(voice, np.frombuffer(raw, np.float32).astype(float), c['said'] - start)

wind = band(rng.standard_normal(total), 120, 650)
wind /= np.abs(wind).max()
wind *= 0.6 + 0.4 * np.sin(np.arange(total) / R * 0.7) * np.sin(np.arange(total) / R * 0.23 + 1)


def level(x, rms):
    on = np.abs(x) > 1e-4
    return x * rms / max(1e-9, np.sqrt((x[on] ** 2).mean())) if on.any() else x


# While somebody speaks the rest goes down (MusicRules.UNDER_SPEECH).
duck = np.ones(total)
for c in cues:
    if c.get('line'):
        a, b = c['said'] - start, c['said'] - start + c['speaks']
        t = np.arange(total) / R
        duck = np.minimum(duck, 1 - 0.55 * np.clip((t - a + 0.2) / 0.3, 0, 1) * np.clip((b + 0.5 - t) / 0.6, 0, 1))
mix = level(voice, 0.15) + duck * (level(music, 0.085) + drums * 0.16 / max(1e-9, np.abs(drums).max()) * 3) + wind * 0.035
mix[:int(.4 * R)] *= np.linspace(0, 1, int(.4 * R))
mix[-int(.6 * R):] *= np.linspace(1, 0, int(.6 * R))
mix = np.tanh(mix * 1.15)
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(R), '-ac', '1', '-i', '-', '-af', 'loudnorm=I=-16:TP=-1.5', '-ar', '44100', out], input=mix.astype(np.float32).tobytes(), check=True)
