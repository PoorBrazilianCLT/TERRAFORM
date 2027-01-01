## Barra de orbes já enviados à nave, com as metas marcadas. Quem informa o total é o painel.
class_name OrbBar
extends SciFiProgressBar

var goals := PackedInt32Array([100, 200, 300]):
	set(value):
		goals = value
		var marks: Array[float] = []
		for goal in goals:
			marks.append(float(goal) / maxf(goals[goals.size() - 1], 1.0))
		milestones = marks
		animate_to(float(sent) / maxf(goals[goals.size() - 1], 1.0))
var sent := 0:
	set(value):
		sent = value
		animate_to(float(sent) / maxf(goals[goals.size() - 1], 1.0))
