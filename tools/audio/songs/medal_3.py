"""Medalha de ouro."""
SONG = {"tempo": 112, "key": "Dm",
    "instruments": {"brass": 61, "horn": 60, "strings": 48, "timpani": 47, "perc": {"kit": 48}},
    "sections": {"a": {"brass": [(("D4","F#4"),.25,96),(("D4","F#4"),.25,88),(("D4","F#4"),.25,96),(("F#4","A4"),.75,108),(("G4","B4"),.5,100),(("A4","C#5"),.5,106),(("F#4","B4"),.5,100),(("A4","C#5"),1,108),(("F#4","A4","D5","F#5"),5,120)], "horn": [(None,4),("A4",.5,90),("D5",.5,100),("F#5",1,108),("A5",3,112)], "strings": [(None,4),(("D4","F#4","A4","D5"),5,100)], "timpani": [("D2",.75,96),("D2",.75,100),("G1",1,100),("A1",1.5,108),("D2",5,120)], "perc": [("snare",.75),("snare",.75),("low_tom",1),("low_tom",1.5),("crash",5,108)]}},
    "form": ["a"]}
MIX = {"brass": 2, "perc": -3}
PAN = {"brass": -0.25, "horn": 0.35, "strings": 0.5, "timpani": -0.3}
REVERB = {"send": {"brass": .45, "horn": .5, "strings": .6, "timpani": .35, "perc": .25}, "size": .7}
