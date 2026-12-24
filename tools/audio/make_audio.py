"""Gera os sons e a música do jogo em art/audio (WAV estéreo). Composição e síntese originais,
sem amostras externas. Rodar: python tools/audio/make_audio.py"""
import array, math, os, random, wave

RATE = 32000
TAU = 2 * math.pi
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "audio")
random.seed(11)


def note(n):
    return 440.0 * 2 ** ((n - 69) / 12)


class Mix:
    """Três trilhas: esquerda, direita e o envio para a reverberação."""

    def __init__(self, seconds, loop=False):
        self.n = int(seconds * RATE)
        self.loop = loop
        self.l = [0.0] * self.n
        self.r = [0.0] * self.n
        self.send = [0.0] * self.n

    def add(self, start, data, vol=1.0, pan=0.0, wet=0.2):
        gl = vol * math.cos((pan + 1) * math.pi / 4)
        gr = vol * math.sin((pan + 1) * math.pi / 4)
        first = int(start * RATE)
        for i, v in enumerate(data):
            j = first + i
            if j >= self.n:
                if not self.loop:
                    break
                j %= self.n
            self.l[j] += v * gl
            self.r[j] += v * gr
            self.send[j] += v * vol * wet

    def save(self, name, peak=0.9, room=0.84):
        wet_l = reverb(self.send, (1557, 1617, 1491, 1422), (556, 441), room, self.loop)
        wet_r = reverb(self.send, (1580, 1640, 1514, 1445), (579, 464), room, self.loop)
        left = [a + b * 0.55 for a, b in zip(self.l, wet_l)]
        right = [a + b * 0.55 for a, b in zip(self.r, wet_r)]
        top = max(1e-6, max(max(map(abs, left)), max(map(abs, right))))
        # Saturação suave: mais corpo sem estourar.
        k = 1.6 / top
        norm = peak / math.tanh(1.6)
        pcm = array.array("h", [0]) * (self.n * 2)
        for i in range(self.n):
            pcm[2 * i] = int(math.tanh(left[i] * k) * norm * 32767)
            pcm[2 * i + 1] = int(math.tanh(right[i] * k) * norm * 32767)
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())


def reverb(data, combs, passes, room, loop):
    """Reverberação clássica (filtros pente e passa-tudo)."""
    scale = RATE / 44100
    source = data + data if loop else data  # no laço, a cauda do fim volta no começo
    out = [0.0] * len(source)
    for size in combs:
        d = int(size * scale)
        line, pos, store = [0.0] * d, 0, 0.0
        for i, v in enumerate(source):
            y = line[pos]
            store = y * 0.75 + store * 0.25
            line[pos] = v + store * room
            out[i] += y * 0.25
            pos = (pos + 1) % d
    for size in passes:
        d = int(size * scale)
        line, pos = [0.0] * d, 0
        for i, v in enumerate(out):
            y = line[pos]
            line[pos] = v + y * 0.5
            out[i] = y - v
            pos = (pos + 1) % d
    return out[len(data):] if loop else out


def env(n, attack, release, decay=0.0):
    a, r = max(1, int(attack * RATE)), max(1, int(release * RATE))
    k = math.exp(-decay / RATE) if decay else 1.0
    level, out = 1.0, []
    for i in range(n):
        out.append(min(1.0, i / a, (n - i) / r) * level)
        level *= k
    return out


def lowpass(data, c0, c1=None):
    c1 = c0 if c1 is None else c1
    y1 = y2 = 0.0
    out, n = [], len(data)
    for i, v in enumerate(data):
        if i % 64 == 0:
            a = 1 - math.exp(-TAU * (c0 + (c1 - c0) * i / n) / RATE)
        y1 += a * (v - y1)
        y2 += a * (y1 - y2)
        out.append(y2)
    return out


def noise(dur, c0, c1=None, attack=0.002, release=None, decay=0.0):
    n = int(dur * RATE)
    shape = env(n, attack, dur if release is None else release, decay)
    return [v * e for v, e in zip(lowpass([random.uniform(-1, 1) for _ in range(n)], c0, c1), shape)]


def sweep(dur, f0, f1, attack=0.005, release=0.1, decay=0.0, harmonics=((1, 1.0),), vibrato=0.0):
    n = int(dur * RATE)
    shape, phase, out = env(n, attack, release, decay), 0.0, []
    for i in range(n):
        f = f0 * (f1 / f0) ** (i / n)
        if vibrato:
            f *= 1 + vibrato * math.sin(TAU * 5.5 * i / RATE)
        phase += TAU * f / RATE
        v = 0.0
        for mult, gain in harmonics:
            v += math.sin(phase * mult) * gain
        out.append(v * shape[i])
    return out


def strings(freq, dur, attack=0.6, release=0.8, cutoff=1800, voices=5):
    """Naipe: dentes de serra desafinados, filtrados."""
    n = int(dur * RATE)
    total = [0.0] * n
    for k in range(voices):
        f = freq * (1 + (k - voices // 2) * 0.0032) / RATE
        p = random.random()
        for i in range(n):
            p += f
            if p >= 1.0:
                p -= 1.0
            total[i] += 2 * p - 1
    shape = env(n, attack, release)
    return [v * e / voices for v, e in zip(lowpass(total, cutoff), shape)]


def pluck(freq, dur, bright=0.5):
    """Corda dedilhada (Karplus-Strong)."""
    d = max(2, int(RATE / freq))
    line = [random.uniform(-1, 1) for _ in range(d)]
    out, pos = [], 0
    for i in range(int(dur * RATE)):
        v = line[pos]
        line[pos] = 0.996 * (v * bright + line[(pos + 1) % d] * (1 - bright))
        out.append(v)
        pos = (pos + 1) % d
    return lowpass(out, 5000)


def bell(freq, dur=1.2):
    n = int(dur * RATE)
    total = [0.0] * n
    for mult, gain, decay in ((1, 1.0, 3.5), (2.0, 0.45, 5), (2.76, 0.3, 7), (5.4, 0.12, 10)):
        for i, v in enumerate(sweep(dur, freq * mult, freq * mult, 0.002, 0.05, decay)):
            total[i] += v * gain
    return total


def kick():
    return sweep(0.45, 130, 38, 0.002, 0.05, 9)


def snare():
    body = sweep(0.25, 220, 150, 0.001, 0.05, 22)
    return [a * 0.6 + b for a, b in zip(body + [0.0] * 2000, noise(0.25, 5200, decay=16) + [0.0] * 2000)]


def hat(dur=0.07):
    raw = [random.uniform(-1, 1) for _ in range(int(dur * RATE))]
    low = lowpass(raw, 6500)
    return [(a - b) * e for a, b, e in zip(raw, low, env(len(raw), 0.001, 0.02, 55))]


def timpani(midi, dur=1.6):
    f = note(midi)
    skin = sweep(dur, f * 1.06, f, 0.002, 0.3, 3.2, ((1, 1.0), (1.5, 0.35), (1.99, 0.2)))
    hit = noise(0.12, 900, decay=30)
    return [v + (hit[i] * 1.5 if i < len(hit) else 0) for i, v in enumerate(skin)]


def metal_hit(freq, dur=0.6):
    body = sweep(dur, freq, freq * 0.99, 0.001, 0.05, 11, ((1, 1.0), (2.32, 0.7), (4.25, 0.45), (6.63, 0.25)))
    click = noise(0.05, 7000, decay=60)
    return [v * 0.6 + (click[i] * 2 if i < len(click) else 0) for i, v in enumerate(body)]


def brass(midi, dur, cutoff=2600):
    f = note(midi)
    a = strings(f, dur, 0.04, min(0.35, dur * 0.4), cutoff, 3)
    b = sweep(dur, f, f, 0.04, 0.3, 0.0, ((1, 0.5), (2, 0.2)), 0.004)
    return [x * 1.4 + y * 0.4 for x, y in zip(a, b)]


def effects():
    m = Mix(1.4)  # construção: batidas metálicas, furadeira e base pesada
    for t, f, p in ((0.0, 420, -0.4), (0.17, 510, 0.35), (0.34, 370, -0.1)):
        m.add(t, metal_hit(f, 0.35), 0.5, p, 0.3)
        m.add(t, kick(), 0.5, 0.0, 0.1)
    m.add(0.48, sweep(0.55, 90, 240, 0.08, 0.2, 0, ((1, 1), (2, .6), (3, .4), (5, .25))), 0.16, 0.2, 0.25)
    m.add(0.48, noise(0.55, 1200, 4000, 0.1, 0.2), 0.25, -0.2, 0.2)
    m.save("build", 0.8)
    m = Mix(1.5)  # obra concluída
    for i, n in enumerate((72, 76, 79, 84)):
        m.add(i * 0.09, bell(note(n), 1.0), 0.28, -0.45 + i * 0.3, 0.45)
    m.save("build_done", 0.75)
    m = Mix(2.0)  # evolução: energia subindo e acorde brilhante
    m.add(0.0, noise(0.8, 300, 7000, 0.6, 0.15), 0.5, 0.0, 0.4)
    m.add(0.0, sweep(0.8, 110, 880, 0.5, 0.1, 0, ((1, 1), (1.5, .5), (2, .3))), 0.22, 0.0, 0.3)
    for i, n in enumerate((60, 67, 72, 76, 79, 84)):
        m.add(0.72 + i * 0.045, bell(note(n), 1.1), 0.2, -0.6 + i * 0.24, 0.5)
    m.add(0.72, timpani(48, 1.0), 0.5, 0.0, 0.3)
    m.save("upgrade", 0.82)
    m = Mix(1.5)  # desligamento: motor parando e relé
    m.add(0.0, sweep(1.1, 330, 34, 0.01, 0.3, 1.0, ((1, 1), (2, .55), (3, .35), (4, .2))), 0.45, 0.0, 0.3)
    m.add(0.0, noise(1.1, 3000, 120, 0.01, 0.5), 0.35, 0.0, 0.3)
    m.add(0.02, metal_hit(240, 0.3), 0.3, 0.3, 0.3)
    m.save("power_off", 0.78)
    m = Mix(1.3)  # religar
    m.add(0.0, metal_hit(300, 0.25), 0.3, -0.3, 0.3)
    m.add(0.05, sweep(0.8, 40, 360, 0.15, 0.25, 0, ((1, 1), (2, .5), (3, .3))), 0.4, 0.0, 0.3)
    m.add(0.05, noise(0.8, 150, 3500, 0.4, 0.3), 0.3, 0.0, 0.3)
    m.add(0.8, bell(note(79), 0.45), 0.2, 0.2, 0.5)
    m.save("power_on", 0.78)
    m = Mix(1.7)  # desmontagem: parafusos, chapas caindo e estrondo
    for i in range(9):
        m.add(i * 0.05, noise(0.03, 6000, decay=80), 0.5, random.uniform(-0.6, 0.6), 0.2)
    for i, t in enumerate((0.45, 0.62, 0.74, 0.9, 1.0)):
        m.add(t, metal_hit(random.uniform(170, 460), 0.45), 0.45 - i * 0.05, random.uniform(-0.7, 0.7), 0.4)
    m.add(0.45, noise(0.9, 900, 150, 0.01, 0.6), 0.9, 0.0, 0.35)
    m.save("demolish", 0.82)
    m = Mix(3.2)  # alarme de invasão: sirene dupla, metais e tambores
    for i in range(3):
        t = i * 0.8
        for det, pan in ((1.0, -0.5), (1.012, 0.5)):
            m.add(t, sweep(0.5, 392 * det, 698 * det, 0.06, 0.08, 0, ((1, 1), (2, .5), (3, .35), (4, .2), (5, .12))), 0.17, pan, 0.4)
            m.add(t + 0.5, sweep(0.3, 698 * det, 415 * det, 0.02, 0.1, 0, ((1, 1), (2, .5), (3, .35), (4, .2))), 0.15, pan, 0.4)
        m.add(t, timpani(33, 1.0), 0.8, 0.0, 0.3)
        m.add(t + 0.4, timpani(33, 0.6), 0.45, 0.0, 0.3)
    for n in (45, 51, 57):
        m.add(2.35, brass(n, 0.8, 1800), 0.3, 0.0, 0.45)
    m.save("alarm", 0.88)
    m = Mix(0.7)  # lote na fila
    m.add(0.0, sweep(0.18, 500, 1500, 0.01, 0.06), 0.2, -0.3, 0.4)
    m.add(0.09, bell(note(88), 0.5), 0.3, 0.3, 0.4)
    m.save("send", 0.65)


def medals():
    # Quanto maior a medalha, mais longa e rica a fanfarra.
    plans = {
        "medal_1": [(0.0, 0.3, (60, 64)), (0.32, 0.3, (64, 67)), (0.64, 1.6, (60, 67, 72))],
        "medal_2": [(0.0, 0.22, (62, 66)), (0.24, 0.22, (62, 66)), (0.48, 0.45, (66, 69)), (0.96, 0.3, (64, 71)), (1.28, 2.0, (62, 69, 74, 78))],
        "medal_3": [(0.0, 0.18, (64, 68)), (0.2, 0.18, (64, 68)), (0.4, 0.18, (64, 68)), (0.6, 0.5, (68, 71)), (1.12, 0.45, (66, 73)), (1.6, 0.3, (68, 75)), (1.92, 2.6, (64, 71, 76, 80))],
    }
    for name, plan in plans.items():
        end, last_dur, chord = plan[-1]
        m = Mix(end + last_dur + 1.3)
        for t, dur, notes in plan:
            for i, n in enumerate(notes):
                m.add(t, brass(n, dur), 0.3, -0.45 + 0.9 * i / max(1, len(notes) - 1), 0.4)
            m.add(t, timpani(notes[0] - 24, 0.8), 0.45, 0.0, 0.3)
            m.add(t, snare(), 0.2, 0.15, 0.3)
        m.add(end, strings(note(chord[0] - 12), last_dur, 0.1, 1.0, 1500), 0.6, 0.0, 0.4)
        m.add(end, noise(1.8, 9000, 3000, 0.005, 1.4), 0.22, 0.0, 0.5)
        level = int(name[-1])
        for i in range((level - 1) * 12):
            m.add(end + 0.15 + i * 0.075, bell(note(random.choice(chord) + 24), 0.6), 0.07, random.uniform(-0.8, 0.8), 0.6)
        m.save(name, 0.88)
    m = Mix(4.0)  # derrota
    for i, n in enumerate((57, 53, 50)):
        m.add(i * 0.6, brass(n, 0.7, 1100), 0.35, -0.3, 0.45)
        m.add(i * 0.6, brass(n - 8, 0.7, 900), 0.25, 0.3, 0.45)
    for n in (33, 45, 48, 52):
        m.add(1.8, strings(note(n), 2.0, 0.1, 1.4, 900), 0.45, 0.0, 0.5)
    m.add(1.8, timpani(28, 2.0), 0.9, 0.0, 0.4)
    m.save("defeat", 0.85)


def music():
    """Trilha da partida: 32 compassos a 92 bpm, em quatro partes, emendando no começo."""
    beat = 60 / 92
    bar = beat * 4
    m = Mix(bar * 32, loop=True)
    chords = [(38, 57, 62, 65), (34, 58, 62, 65), (41, 57, 60, 65), (36, 55, 60, 64),
              (38, 57, 62, 65), (43, 55, 58, 62), (34, 58, 62, 65), (33, 57, 61, 64)]
    cache = {}

    def cached(key, make):
        if key not in cache:
            cache[key] = make()
        return cache[key]

    themes = [((0, 74, 1.5), (1.5, 72, 0.5), (2, 69, 2)), ((0, 70, 1), (1, 74, 1), (2, 77, 2)),
              ((0, 76, 1.5), (1.5, 74, 0.5), (2, 72, 1), (3, 69, 1)), ((0, 72, 3), (3, 67, 1))]
    for k in range(32):
        part = k // 8
        chord = chords[k % 8]
        t = k * bar
        for i, n in enumerate(chord[1:]):  # cordas
            m.add(t, cached(("pad", n), lambda: strings(note(n), bar * 1.2, 0.8, 1.0, 1500)), 0.14, (i - 1) * 0.6, 0.45)
        low = chord[0]
        m.add(t, cached(("sub", low), lambda: sweep(bar, note(low), note(low), 0.05, 0.3, 0.6, ((1, 1), (2, .25)))), 0.2, 0.0, 0.05)
        if part >= 1:  # baixo marcando as colcheias
            pick = cached(("bass", low), lambda: pluck(note(low + 12), beat * 0.55, 0.6))
            for b in range(8):
                m.add(t + b * beat / 2, pick, 0.20 if b % 2 == 0 else 0.12, 0.0, 0.08)
            m.add(t, cached("kick", kick), 0.42, 0.0, 0.08)
            m.add(t + 2 * beat, cached("kick", kick), 0.32, 0.0, 0.08)
            for b in range(8):
                m.add(t + b * beat / 2, cached("hat", hat), 0.07 if b % 2 else 0.035, 0.35, 0.1)
        if part >= 2:
            m.add(t + beat, cached("snare", snare), 0.16, -0.1, 0.3)
            m.add(t + 3 * beat, cached("snare", snare), 0.19, -0.1, 0.3)
        # dedilhado em arpejo
        for b in range(8):
            n = chord[1 + (0, 1, 2, 1, 0, 2, 1, 2)[b]] + 12
            tone = cached(("arp", n), lambda: pluck(note(n), 1.1, 0.5))
            gain = 0.11 if part != 2 else 0.07
            m.add(t + b * beat / 2, tone, gain, -0.5 if b % 2 else 0.5, 0.35)
            if part in (0, 3):
                m.add(t + b * beat / 2 + beat * 0.75, tone, gain * 0.35, 0.5 if b % 2 else -0.5, 0.5)
        if part >= 2:  # melodia
            for at, n, length in themes[k % 4]:
                lead = cached(("lead", n, length), lambda: sweep(length * beat + 0.15, note(n), note(n), 0.07, 0.25, 0.4, ((1, 1), (2, .3), (3, .12)), 0.005))
                m.add(t + at * beat, lead, 0.13, 0.15, 0.55)
                if part == 3:
                    m.add(t + at * beat, cached(("horn", n, length), lambda: brass(n - 12, length * beat, 1200)), 0.11, -0.35, 0.45)
        if k % 8 == 7:  # virada antes da próxima parte
            for i, at in enumerate((2.5, 3.0, 3.25, 3.5, 3.75)):
                m.add(t + at * beat, cached("tom", lambda: timpani(45, 0.5)), 0.2 + i * 0.05, -0.4 + i * 0.2, 0.3)
        if k % 8 == 0:
            m.add(t, cached("crash", lambda: noise(2.2, 8000, 2500, 0.005, 1.8)), 0.14, 0.0, 0.5)
    m.save("music", 0.72, 0.86)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    effects()
    medals()
    music()
    print("sons gerados")
