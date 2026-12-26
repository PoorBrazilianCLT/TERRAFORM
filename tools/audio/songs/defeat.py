"""Derrota."""
SONG = {"tempo": 76, "key": "Dm",
    "instruments": {"brass": 61, "horn": 60, "strings": 48, "timpani": 47, "perc": {"kit": 48}},
    "sections": {"a": {"horn": [("A3",1,96),("F3",1,90),("D3",4,80)], "strings": [(("D3","F3","A3"),1,70),(("Bb2","D3","F3"),1,70),(("A2","D3","F3"),4,66)], "timpani": [("D2",1,90),("Bb1",1,86),("D2",4,104)]}},
    "form": ["a"]}
MIX = {"brass": 2, "perc": -3}
PAN = {"brass": -0.25, "horn": 0.35, "strings": 0.5, "timpani": -0.3}
REVERB = {"send": {"brass": .45, "horn": .5, "strings": .6, "timpani": .35, "perc": .25}, "size": .7}
