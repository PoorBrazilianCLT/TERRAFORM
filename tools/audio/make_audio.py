"""Gera os sons e a música do jogo em art/audio (WAV). Composição e síntese originais, sem amostras externas.
Rodar: python tools/audio/make_audio.py"""
import math, os, random, struct, wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "audio")
random.seed(7)


def buf(seconds):
    return [0.0] * int(seconds * RATE)


def tone(out, start, dur, f0, f1=None, vol=0.3, shape="sine", attack=0.01, release=0.1, loop=False):
    f1 = f0 if f1 is None else f1
    n, first, phase = int(dur * RATE), int(start * RATE), 0.0
    for i in range(n):
        t = i / n
        phase += (f0 + (f1 - f0) * t) / RATE
        p = phase % 1.0
        if shape == "sine":
            v = math.sin(2 * math.pi * p)
        elif shape == "tri":
            v = 4 * abs(p - 0.5) - 1
        elif shape == "saw":
            v = 2 * p - 1
        elif shape == "soft":
            v = math.tanh(3 * math.sin(2 * math.pi * p))
        else:
            v = random.uniform(-1, 1)
        env = min(1.0, i / (attack * RATE + 1), (n - i) / (release * RATE + 1))
        j = first + i
        if loop:
            j %= len(out)
        if j < len(out):
            out[j] += v * env * vol


def lowpass(data, cutoff):
    a, y, res = 1 - math.exp(-2 * math.pi * cutoff / RATE), 0.0, []
    for v in data:
        y += a * (v - y)
        res.append(y)
    return res


def noise_hit(out, start, dur, cutoff, vol, loop=False):
    part = buf(dur)
    tone(part, 0, dur, 100, vol=1.0, shape="noise", attack=0.002, release=dur)
    for i, v in enumerate(lowpass(part, cutoff)):
        j = int(start * RATE) + i
        if loop:
            j %= len(out)
        if j < len(out):
            out[j] += v * vol


def save(name, data, peak=0.85):
    top = max(1e-6, max(abs(v) for v in data))
    scale = min(1.0, peak / top)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v * scale * 32767)) for v in data))


def note(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def bell(out, start, midi, vol, dur=0.6, loop=False):
    for mult, gain in ((1, 1.0), (2.01, 0.35), (3.0, 0.15)):
        tone(out, start, dur, note(midi) * mult, vol=vol * gain, attack=0.003, release=dur, loop=loop)


# --- Efeitos ---
os.makedirs(OUT, exist_ok=True)
s = buf(0.9)  # construção: marteladas e zumbido subindo
for t in (0.0, 0.16, 0.32):
    noise_hit(s, t, 0.09, 1800, 0.8)
    tone(s, t, 0.1, 190, 90, vol=0.5, release=0.09)
tone(s, 0.4, 0.45, 220, 440, vol=0.18, shape="soft", release=0.25)
save("build", s)
s = buf(0.7)  # obra concluída
for i, m in enumerate((72, 79, 84)):
    bell(s, i * 0.09, m, 0.3, 0.45)
save("build_done", s)
s = buf(1.0)  # evolução
for i, m in enumerate((60, 64, 67, 72, 76, 79)):
    bell(s, i * 0.075, m, 0.24, 0.5)
tone(s, 0.0, 0.8, 200, 900, vol=0.12, shape="tri", attack=0.2, release=0.35)
save("upgrade", s)
s = buf(0.9)  # desligamento
tone(s, 0.0, 0.85, 520, 60, vol=0.45, shape="soft", release=0.3)
tone(s, 0.0, 0.85, 780, 90, vol=0.15, shape="tri", release=0.3)
save("power_off", s)
s = buf(0.6)  # religar
tone(s, 0.0, 0.5, 120, 620, vol=0.35, shape="soft", release=0.2)
save("power_on", s)
s = buf(1.0)  # desmontagem
for i in range(7):
    noise_hit(s, i * 0.11 + random.uniform(0, 0.03), 0.08, 2600, 0.6 - i * 0.05)
    tone(s, i * 0.11, 0.07, 300 - i * 25, 150, vol=0.25, shape="tri", release=0.06)
save("demolish", s)
s = buf(2.2)  # alarme de invasão
for i in range(4):
    tone(s, i * 0.5, 0.25, 660, vol=0.32, shape="soft", release=0.05)
    tone(s, i * 0.5 + 0.25, 0.23, 495, vol=0.32, shape="soft", release=0.05)
    tone(s, i * 0.5, 0.48, 110, vol=0.25, shape="saw", release=0.08)
save("alarm", lowpass(s, 3500))
s = buf(0.25)  # lote na fila
bell(s, 0.0, 88, 0.25, 0.2)
tone(s, 0.0, 0.1, 500, 1100, vol=0.15, release=0.05)
save("send", s)
# Conquistas: quanto maior a medalha, mais rica a fanfarra.
for name, notes, sparkle in (("medal_1", (60, 64, 67, 72), 0), ("medal_2", (62, 66, 69, 74, 78), 8), ("medal_3", (64, 68, 71, 76, 80, 83), 20)):
    s = buf(3.2)
    for i, m in enumerate(notes):
        tone(s, i * 0.16, 0.5 if i < len(notes) - 1 else 1.8, note(m), vol=0.2, shape="soft", release=0.3)
        bell(s, i * 0.16, m + 12, 0.14, 0.7)
    end = (len(notes) - 1) * 0.16
    for m in (notes[0] - 12, notes[1], notes[2]):
        tone(s, end, 1.9, note(m), vol=0.14, shape="tri", release=0.9)
    noise_hit(s, end, 0.6, 7000, 0.18)
    for i in range(sparkle):
        bell(s, end + 0.1 + i * 0.07, random.choice(notes) + 24, 0.07, 0.3)
    save(name, lowpass(s, 6000))
s = buf(2.4)  # derrota
for i, m in enumerate((64, 60, 57, 52)):
    tone(s, i * 0.35, 0.7 if i < 3 else 1.2, note(m), note(m) * 0.97, vol=0.3, shape="tri", release=0.4)
save("defeat", s)

# --- Música: ambiente em lá menor, 16 compassos a 84 bpm, emenda perfeita no fim. ---
BEAT = 60 / 84
BAR = BEAT * 4
m = buf(BAR * 16)
chords = [(45, 57, 60, 64), (41, 57, 60, 65), (48, 55, 60, 64), (43, 55, 59, 62),
          (45, 57, 60, 64), (38, 57, 62, 65), (41, 57, 60, 65), (40, 56, 59, 64)]
for k in range(16):
    chord = chords[k % 8]
    t = k * BAR
    for n in chord[1:]:  # camada longa
        for detune in (0.997, 1.004):
            tone(m, t, BAR * 1.15, note(n) * detune, vol=0.040, shape="tri", attack=0.7, release=0.9, loop=True)
    for b in range(8):  # baixo pulsando
        tone(m, t + b * BEAT / 2, BEAT * 0.42, note(chord[0]), vol=0.11 if b % 2 == 0 else 0.07, attack=0.01, release=0.2, loop=True)
    for b in range(8):  # arpejo
        n = chord[1 + [0, 1, 2, 1, 0, 2, 1, 2][b]] + 12
        if k >= 4:
            for echo, gain in ((0, 1.0), (BEAT * 0.75, 0.4)):
                bell(m, t + b * BEAT / 2 + echo, n, 0.045 * gain, 0.35, loop=True)
    for b in range(4):  # percussão leve
        tone(m, t + b * BEAT, 0.14, 120, 45, vol=0.20 if b % 2 == 0 else 0.11, release=0.12, loop=True)
        noise_hit(m, t + b * BEAT + BEAT / 2, 0.05, 6000, 0.05, loop=True)
    if k >= 8 and k % 2 == 0:  # melodia
        for i, (n, at, length) in enumerate(((chord[3] + 12, 0, 1.5), (chord[2] + 12, 1.5, 0.5), (chord[1] + 12, 2, 2))):
            tone(m, t + at * BEAT, length * BEAT, note(n), vol=0.06, shape="soft", attack=0.06, release=0.3, loop=True)
save("music", lowpass(m, 4200), 0.7)
print("sons gerados")
