"""Trilha da partida: "Colônia sob cerco" (Ré menor, 100 bpm), em laço."""
def ost(*chords):
    out = []
    for a, b, c in chords:
        out += [(a, .5, 92), (a, .5, 60), (b, .5, 72), (a, .5, 60), (c, .5, 84), (a, .5, 60), (b, .5, 72), (a, .5, 60)]
    return out

def low(*roots):
    out = []
    for r, f in roots:
        out += [(r, 1.5, 96), (r, .5, 70), (f, 1, 84), (r, 1, 80)]
    return out

def pads(vel, *chords):
    return [(c, 4, vel) for c in chords]

# acorde: (ostinato, baixo, naipe)
Dm = (("D3", "F3", "A3"), ("D2", "A2"), ("D4", "F4", "A4"))
Bb = (("Bb2", "D3", "F3"), ("Bb1", "F2"), ("D4", "F4", "Bb4"))
C = (("C3", "E3", "G3"), ("C2", "G2"), ("E4", "G4", "C5"))
A = (("A2", "C#3", "E3"), ("A1", "E2"), ("E4", "A4", "C#5"))
Gm = (("G2", "Bb2", "D3"), ("G1", "D2"), ("D4", "G4", "Bb4"))
F = (("F2", "A2", "C3"), ("F1", "C2"), ("C4", "F4", "A4"))

def part(chords, vel=64):
    return {"ostinato": ost(*[c[0] for c in chords]), "bass": low(*[c[1] for c in chords]), "strings": pads(vel, *[c[2] for c in chords])}

TOMS = [(("kick", "low_tom"), 1, 104), ("low_tom", .5, 70), ("low_tom", .5, 80), ("kick", 1, 96), ("mid_tom", .5, 74), ("low_tom", .5, 86)]
FILL = [(("kick", "low_tom"), 1, 104), ("low_tom", .5, 76), ("mid_tom", .5, 84), ("high_tom", .5, 90), ("mid_tom", .5, 94), ("low_tom", .5, 100), ("low_tom", .5, 108)]
DRUMS8 = TOMS * 3 + FILL + TOMS * 3 + FILL

THEME = [("A3", 1.5, 82), ("D4", .5, 88), ("F4", 2, 100), ("E4", 1, 90), ("D4", 1, 86), ("F4", 2, 96),
         ("G4", 1.5, 102), ("F4", .5, 94), ("E4", 1, 92), ("C4", 1, 84), ("E4", 3, 104), (None, 1),
         ("A3", 1.5, 86), ("D4", .5, 92), ("A4", 2, 108), ("G4", 1, 96), ("F4", 1, 90), ("D4", 2, 94),
         ("E4", 1, 96), ("G4", 1, 102), ("A4", 1, 108), ("C#5", 1, 104), ("D5", 3, 110), (None, 1)]
ANSWER = [("F5", 3, 80), ("E5", 1, 74), ("D5", 4, 78), ("G5", 3, 84), ("F5", 1, 78), ("E5", 4, 82),
          ("D5", 2, 80), ("F5", 2, 86), ("Bb5", 4, 90), ("A5", 3, 88), ("G5", 1, 82), ("A5", 4, 92)]

intro = part([Dm, Dm, Bb, A], 50)
intro["perc"] = TOMS * 3 + FILL
theme = part([Dm, Bb, C, A, Dm, Bb, A, Dm])
theme.update(horn=THEME, perc=DRUMS8)
answer = part([Dm, Bb, Gm, A, Dm, Gm, F, A], 68)
answer.update(oboe=ANSWER, perc=DRUMS8)
tutti = part([Dm, Bb, C, A, Dm, Bb, A, Dm], 82)
tutti.update(horn=THEME, brass=THEME, timpani=[("D2", 4, 92), ("Bb1", 4, 86), ("C2", 4, 90), ("A1", 4, 96)] * 2, perc=DRUMS8)
calm = {"strings": pads(56, Gm[2], Dm[2], Bb[2], A[2]), "bass": [("G1", 4, 70), ("D2", 4, 70), ("Bb1", 4, 74), ("A1", 4, 84)],
        "ostinato": ost(Gm[0], Dm[0], Bb[0], A[0]), "perc": [(None, 12)] + FILL}

SONG = {"tempo": 100, "key": "Dm",
    "instruments": {"horn": 60, "oboe": 68, "brass": 61, "strings": 48, "ostinato": 45, "bass": 43, "timpani": 47, "perc": {"kit": 48}},
    "sections": {"intro": intro, "theme": theme, "answer": answer, "calm": calm, "tutti": tutti},
    "form": ["intro", "theme", "answer", "calm", "tutti"]}
MIX = {"horn": 4, "oboe": 0, "brass": -3, "strings": -4, "perc": -3, "timpani": -3}
PAN = {"ostinato": -0.55, "strings": 0.55, "horn": 0.15, "oboe": -0.2, "brass": -0.45, "timpani": 0.3}
REVERB = {"send": {"horn": .5, "oboe": .55, "brass": .45, "strings": .7, "ostinato": .35, "timpani": .35, "perc": .25, "bass": .05}, "size": .7}
