extends RefCounted
## Native port of original src/fx/impacts/blunt-hit.js. PixelFX MIT.
## Dust and clods adapted upstream from Sprite Fusion's explosion, MIT Hugo Duprez.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const BITS=preload("res://addons/pixelfx/native/bits.gd")
const LIGHTS=preload("res://addons/pixelfx/native/lights.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const ORGANIC=preload("res://addons/pixelfx/native/organic_shapes.gd")
const WHITE: int=0xffffffff
const SIZE:=Vector2i(128,88)
const PIVOT:=Vector2i(64,72)
const DURATION: float=0.9
const FPS: int=30
const META={"name":"Blunt hit","size":SIZE,"origin":PIVOT,"duration":DURATION,
	"desc":"A heavy, soft thud: a white-hot lumpy blob cools to cream in a warm pool of light, inked wedges jab out and snap back, a squashed ring of dust puffs swells and drifts, clods drop.",
	"loop":false,"fps":FPS,"bg":"ground","tags":["impact","hit","blunt","punch","club","thump","dust","comic","one-shot"],
	"options":{"palette":["#1d1620","#4a3a3c","#7d6a66","#b09c90","#dccab4","#f6ead2","#ffffff"],
		"warm":"#ffc98a","dust":"#b7a8a6","clod":"#6e5a5a","height":22,"seed":9}}
var rng
var colors: Array
var y: float
var phase: float
var warm: int
var dust: int
var stone: Dictionary
var wedges: Array=[]
var puffs: Array=[]
var kicks: Array=[]
var lights=LIGHTS.new()
var bits=BITS.new()
var batch=BATCH.new()
var t: float=0.0

func _init(o: Dictionary={}) -> void:
	batch=o.get("_batch",BATCH.new())
	colors=PAL.fit(o.get("palette",META["options"]["palette"]),7)
	rng=RNG.new(int(o.get("seed",9)))
	y=-float(o.get("height",22))
	phase=rng.between(0,TAU)
	warm=PAL.fit([o.get("warm","#ffc98a")],1)[0]
	dust=PAL.fit([o.get("dust","#b7a8a6")],1)[0]
	stone=ORGANIC.stone(PAL.fit([o.get("clod","#6e5a5a")],1)[0])
	bits=BITS.new(func(_x: float): return 0.0)
	lights.add(0,y,48,warm,0.6,0.4)
	lights.add(0,y,16,WHITE,0.6,0.07)
	lights.add(0,-2,36,warm,0.25,0.4)
	for i in range(9):
		wedges.append({"a":float(i)/9.0*TAU+rng.between(-0.2,0.2),"len":rng.between(6,15),
			"w":rng.between(3.2,5),"r0":rng.between(13,16),"t0":rng.between(0.015,0.04),
			"out":rng.between(0.04,0.06),"back":rng.between(0.09,0.14)})
	for i in range(30):
		var a: float=float(i)/30.0*TAU+rng.between(-0.12,0.12)
		var side: float=absf(cos(a))
		var v: float=rng.between(40,140)*(0.6+0.5*side)
		puffs.append({"x":cos(a)*9,"y":y+sin(a)*6,"vx":cos(a)*v,"vy":sin(a)*v*0.5,
			"r":rng.between(2.4,6.2)*(0.75+0.35*side),"life":rng.between(0.35,0.85),
			"t0":rng.between(0.03,0.1),"lift":rng.between(4,16)})
	for i in range(5):
		puffs.append({"x":rng.between(-6,6),"y":y-rng.between(3,6),"vx":rng.between(-30,30),
			"vy":-rng.between(20,45),"r":rng.between(3.5,5.5),"life":rng.between(0.6,0.85),
			"t0":rng.between(0.05,0.1),"lift":rng.between(14,24)})
	for q in puffs:
		q["max"]=q["life"]
	for i in range(5):
		var s: int=rng.sign()
		var a: float=-PI/2+s*rng.between(0.5,1.3)
		var v: float=rng.between(70,140)
		bits.add({"kind":BITS.CHUNK,"x":s*rng.between(4,8),"y":y+rng.between(-3,3),
			"vx":cos(a)*v,"vy":sin(a)*v,"g":1.0,"drag":0.6,"bounce":0.28,
			"life":rng.between(0.65,0.85),"a":rng.between(0,TAU),"va":s*rng.between(8,16),
			"s":2 if rng.chance(0.4) else 1,"pts":ORGANIC.rock_shape(rng),"pvy":0.0})

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func update(dt: float) -> void:
	t+=dt
	for q in puffs:
		if t<float(q["t0"]):
			continue
		q["life"]-=dt
		q["vx"]-=q["vx"]*4.5*dt
		q["vy"]-=q["vy"]*4.5*dt+q["lift"]*dt
		q["x"]+=q["vx"]*dt
		q["y"]+=q["vy"]*dt
	for b in bits.list:
		b["pvy"]=b["vy"]
	bits.update(dt)
	for b in bits.list:
		if b["pvy"]>60.0 and b["vy"]<=0.0:
			for i in range(2):
				kicks.append({"x":b["x"],"y":-1.0,"vx":rng.sign()*rng.between(8,22),
					"vy":-rng.between(3,10),"r":rng.between(1.2,2),"life":0.4,"max":0.4,"t0":0.0})
			b["pvy"]=0.0
	for q in kicks:
		q["life"]-=dt
		q["vx"]-=q["vx"]*4.0*dt
		q["vy"]-=q["vy"]*4.0*dt
		q["x"]+=q["vx"]*dt
		q["y"]+=q["vy"]*dt
	lights.update(dt)

static func _wedge(tip: Array,finish: Array,n: Array,ca: float,sa: float,g: float) -> Array:
	return [[tip[0]-ca*g,tip[1]-sa*g],
		[finish[0]+n[0]*(1+g*0.45)+ca*g,finish[1]+n[1]*(1+g*0.45)+sa*g],
		[finish[0]-n[0]*(1+g*0.45)+ca*g,finish[1]-n[1]*(1+g*0.45)+sa*g]]

func draw(p,_time: float=0.0) -> void:
	# The shared organic raster uses true alpha; do not replace the two volumes
	# with dithered circles or reorder overlapping puffs.
	var soft=batch.begin(p)
	for q in puffs+kicks:
		var k: float=q["life"]/q["max"]
		if t<q["t0"] or k<=0.0:
			continue
		var r: float=q["r"]*(0.7+(1-k)*0.85)
		var a: float=pow(k,1.25)*minf(1.0,(t-q["t0"])/0.03)
		var c: int=PAL.mix(dust,warm,clampf(1.0-(t-0.03)/0.25,0,1)*0.55)
		ORGANIC.soft_disc(soft,q["x"],q["y"],r,c,0.58*a,0.75)
		ORGANIC.soft_disc(soft,q["x"]-r*0.22,q["y"]-r*0.32,r*0.58,PAL.mix(c,WHITE,0.55),0.48*a)
	batch.finish()
	batch.flush()
	for b in bits.list:
		ORGANIC.rock(p,b,stone)
	if t<0.058:
		var second: bool=t>=0.025
		ORGANIC.hot_blob(p,0,y,13.5 if second else 11.5,phase,second,colors)
	for w in wedges:
		var u: float=t-w["t0"]
		if u<0 or u>w["out"]+w["back"]:
			continue
		var s: float=M.easing("outCubic",u/w["out"]) if u<w["out"] else 1.0-M.easing("inQuad",(u-w["out"])/w["back"])
		var length: float=w["len"]*s
		if length<1.5:
			continue
		var ca: float=cos(w["a"])
		var sa: float=sin(w["a"])
		var r0: float=w["r0"]+2*s
		var hw: float=w["w"]*(0.6+0.4*s)/2.0
		var tip: Array=[ca*r0,y+sa*r0]
		var finish: Array=[ca*(r0+length),y+sa*(r0+length)]
		var n: Array=[-sa*hw,ca*hw]
		p.poly(_wedge(tip,finish,n,ca,sa,1.0),colors[1])
		p.poly(_wedge(tip,finish,n,ca,sa,0.0),WHITE if u<w["out"]+0.02 else colors[5])
	var d=batch.begin(p)
	var pop: float=exp(-t/0.06)
	if pop>0.02:
		d.glow(0,y,28,warm,0.5*pop)
	lights.draw(d)
	batch.finish()
