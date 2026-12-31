"""Seleção de planeta: "Carta estelar" (Ré menor/Fá, 66 bpm), ambiente, em laço."""
def pads(vel, *chords):
    return [(c, 8, vel) for c in chords]

def low(*roots):
    return [(r, 8, 58) for r in roots]

def harp(*chords):
    out = []
    for a, b, c, d in chords:
        out += [(a, 1, 56), (b, 1, 48), (c, 1, 52), (d, 1, 46), (c, 1, 50), (b, 1, 44), (c, 1, 48), (b, 1, 42)]
    return out

PADS = (("D3", "A3", "F4"), ("Bb2", "F3", "D4"), ("F3", "C4", "A4"), ("C3", "G3", "E4"))
ROOTS = ("D2", "Bb1", "F2", "C2")
HARP = (("D4", "F4", "A4", "E5"), ("Bb3", "D4", "F4", "A4"), ("F4", "A4", "C5", "G5"), ("C4", "E4", "G4", "D5"))
BELLS = [("A5", 6, 60), (None, 2), ("F5", 4, 54), ("D5", 4, 50), ("C6", 6, 58), (None, 2), ("G5", 4, 52), ("E5", 4, 48)]

sky = {"choir": pads(48, *PADS), "bass": low(*ROOTS), "harp": harp(*HARP)}
stars = dict(sky, bells=BELLS)

SONG = {"tempo": 66, "key": "Dm",
    "instruments": {"choir": 89, "bass": 39, "harp": 46, "bells": 98},
    "sections": {"sky": sky, "stars": stars},
    "form": ["sky", "stars"]}
MIX = {"choir": -3, "bass": -4, "bells": -5}
PAN = {"harp": -0.5, "bells": 0.55}
REVERB = {"send": {"choir": .8, "harp": .65, "bells": .8, "bass": .05}, "size": .85}
