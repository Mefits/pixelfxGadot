extends "res://addons/pixelfx/native/particles.gd"
## Test-only observer for Big Explosion particle state. It records the DUST inputs
## immediately before the production draw implementation consumes them.
var trace_frame: int=-1
var trace_variant: String=""
var trace_records: Array[Dictionary]=[]

func draw(p,layer: String="") -> void:
	if trace_frame>=0 and (layer=="" or layer=="back"):
		for i in range(list.size()):
			var q: Dictionary=list[i]
			if int(q["k"])!=DUST or float(q["delay"])>0.0:
				continue
			var k: float=float(q["life"])/float(q["max"])
			trace_records.append({
				"variant":trace_variant,
				"frame":trace_frame,
				"index":i,
				"kind":int(q["k"]),
				"x":float(q["x"]),
				"y":float(q["y"]),
				"color":int(q["col"])&0xffffffff,
				"size":float(q["size"]),
				"life":float(q["life"]),
				"max":float(q["max"]),
				"k":k,
				"dust_alpha":pow(k,1.3)*0.7,
				"delay":float(q["delay"]),
				"flag":int(q["flag"]),
				"layer":layer
			})
	super.draw(p,layer)
