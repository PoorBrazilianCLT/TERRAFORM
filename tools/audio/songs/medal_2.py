"""Medalha de prata."""
SONG = {"tempo": 112, "key": "Dm",
    "instruments": {"brass": 61, "horn": 60, "strings": 48, "timpani": 47, "perc": {"kit": 48}},
    "sections": {"a": {"brass": [(("D4","A4"),.25,96),(("D4","A4"),.25,88),(("F#4","A4"),.5,100),(("G4","B4"),1,104),(("F#4","A4","D5"),4,114)], "strings": [(None,2),(("D4","F#4","A4","D5"),4,90)], "timpani": [("D2",.5,90),("D2",.5,90),("G1",1,100),("D2",4,114)], "perc": [(None,2),("crash",4,90)]}},
    "form": ["a"]}
MIX = {"brass": 2, "perc": -3}
PAN = {"brass": -0.25, "horn": 0.35, "strings": 0.5, "timpani": -0.3}
REVERB = {"send": {"brass": .45, "horn": .5, "strings": .6, "timpani": .35, "perc": .25}, "size": .7}
