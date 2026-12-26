"""Alarme de invasão."""
SONG = {"tempo": 132, "key": "Dm",
    "instruments": {"brass": 61, "horn": 60, "strings": 48, "timpani": 47, "perc": {"kit": 48}},
    "sections": {"a": {"brass": [(("A3","Eb4"),.75,110),(("A3","Eb4"),.25,90),(("A3","Eb4"),1,112),(("A3","Eb4"),.75,112),(("A3","Eb4"),.25,92),(("Bb3","E4"),1.5,118)], "timpani": [("A1",1,115),("A1",1,100),("A1",1,110),("Bb1",1.5,120)], "perc": [("kick",.5),("low_tom",.5),("low_tom",.5),("low_tom",.5),("kick",.5),("mid_tom",.5),("low_tom",.5),("low_tom",.5),("crash",.5)]}},
    "form": ["a"]}
MIX = {"brass": 2, "perc": -3}
PAN = {"brass": -0.25, "horn": 0.35, "strings": 0.5, "timpani": -0.3}
REVERB = {"send": {"brass": .45, "horn": .5, "strings": .6, "timpani": .35, "perc": .25}, "size": .7}
