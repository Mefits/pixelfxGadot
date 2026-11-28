extends RefCounted
## Native algorithmic port of original src/fx/impacts/crit-hit.js.
## The starburst, segmented shock ring, flare, physical shards and seeded sparks
## are authored from native PixelFX primitives; no JS runtime or pre-rendered atlas.
## Star/keyframe/spark recipe adapted from Sprite Fusion's open-source impact:
## https://www.spritefusion.com/pixel-art-vfx/impact (MIT, Copyright (c) 2026 Hugo Duprez).
## PixelFX source is MIT; retain LICENSE-PixelFX.txt with this implementation.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const MATH=preload("res://addons/pixelfx/native/math.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const BITS=preload("res://addons/pixelfx/native/bits.gd")
const LIGHTS=preload("res://addons/pixelfx/native/lights.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const SHAPES=preload("res://addons/pixelfx/native/impact_shapes.gd")
const WHITE: int=0xffffffff
const TAU_VALUE: float=PI*2.0
const SIZE:=Vector2i(216,136)
const PIVOT:=Vector2i(84,106)
const DURATION: float=0.9
const META: Dictionary={
	"name":"Critical hit",
	"desc":"A directional white-hot starburst, a shock ring that breaks into drifting arcs, sparks, tumbling shards and a short lens flare.",
	"tags":["impact","hit","critical","combat","directional","one-shot"],
	"size":SIZE,
	"origin":PIVOT,
	"duration":DURATION,
	"loop":false,
	"fps":30,
	"bg":"ground",
	"options":{
		"palette":["#2a0510","#5c0a1c","#a3142a","#e0302c","#ff7a2a","#ffc23d","#fff09a","#ffffff"],
		"height":26,
		"aim":0.12,
		"seed":3
	}
}
const KEYS=[
	[0.0,1.0,1.0,1.0,[6,7,7,7]],
	[0.025,1.3,1.0,1.0,[2,5,6,7]],
	[0.058,1.05,0.72,1.0,[2,4,5,6]],
	[0.092,1.22,0.3,1.0,[1,2,3,4]],
	[0.125]
]

var colors: Array[int]=[]
var rng
var particles
var bits
var lights
var batch=BATCH.new()
var t: float=0.0
var x: float=0.0
var y: float=-26.0
var aim: float=0.12
var spike_list: Array=[]
var segments: Array=[]

func _init(options: Dictionary={}) -> void:
	batch=options.get("_batch",BATCH.new())
	colors=PAL.fit(options.get("palette",META["options"]["palette"]),8)
	rng=RNG.new(int(options.get("seed",3)))
	x=0.0
	y=-float(options.get("height",26))
	aim=float(options.get("aim",0.12))
	var floor_fn: Callable=Callable(self,"_floor")
	particles=PS.new(1,floor_fn,[colors[7],colors[6],colors[5],colors[3]],rng)
	bits=BITS.new(floor_fn)
	lights=LIGHTS.new()
	spike_list=SHAPES.spikes(rng,14,aim,[11.0,15.0],[1.8,2.5],1.4,0.6,0.5)
	# Lengthen the two longest rays without changing the original draw order.
	var first: int=-1
	var second: int=-1
	for i in range(spike_list.size()):
		if first<0 or float(spike_list[i]["len"])>float(spike_list[first]["len"]):
			second=first
			first=i
		elif second<0 or float(spike_list[i]["len"])>float(spike_list[second]["len"]):
			second=i
	if first>=0:
		spike_list[first]["len"]*=1.3
	if second>=0:
		spike_list[second]["len"]*=1.3
	for i in range(7):
		var angle: float=aim+(float(i)/7.0)*TAU_VALUE
		segments.append({
			"a":angle,
			"gap":rng.between(0.55,0.85),
			"dr":rng.between(0.08,0.4)+0.15*maxf(0.0,cos(angle-aim)),
			"w":0.7+0.5*maxf(0.0,cos(angle-aim))
		})
	lights.add(x,y,84,colors[5],0.6,0.5)
	lights.add(x,y,30,WHITE,0.7,0.1)
	lights.add(x,-4,44,colors[4],0.3,0.45)
	# Most sparks follow the blow; a smaller reverse spray sells the hit's recoil.
	for i in range(36):
		var back: bool=rng.chance(0.22)
		var angle: float=(aim+PI if back else aim)+rng.between(-1.0,1.0)*(0.6 if back else 0.8)
		var speed: float=rng.between(170.0,430.0)*(0.6 if back else 1.0)
		var life: float=rng.between(0.15,0.5)
		var delay: float=rng.between(0.0,0.04) if rng.chance(0.3) else 0.0
		particles.spawn(PS.SPARK,x,y,cos(angle)*speed,sin(angle)*speed-50.0,life,WHITE,1.0,delay)
	# Hard bright fragments use their own gravity, drag, rotation and floor bounce.
	for i in range(10):
		var angle: float=aim+rng.between(-1.0,1.0)*1.1-0.35
		var speed: float=rng.between(110.0,280.0)
		bits.add({
			"kind":BITS.SHARD,"x":x,"y":y,
			"vx":cos(angle)*speed,"vy":sin(angle)*speed-40.0,
			"g":0.8,"drag":0.7,"bounce":0.35,
			"life":rng.between(0.55,0.85),"a":rng.between(0.0,TAU_VALUE),
			"va":rng.between(-25.0,25.0),"s":rng.between(2.0,4.5),
			"c":rng.pick([colors[7],colors[6],colors[6],colors[5]])
		})
	# Embers drift away from the contact point; glints appear around the broken ring.
	for i in range(12):
		var angle: float=aim-PI/2.0+rng.between(-1.4,1.4)
		var speed: float=rng.between(35.0,110.0)
		particles.spawn(PS.MOTE,x+cos(angle)*4.0,y+sin(angle)*4.0,cos(angle)*speed,sin(angle)*speed-15.0,rng.between(0.35,0.7),rng.pick([colors[6],colors[5],colors[5]]),0.6,rng.between(0.0,0.05))
	for i in range(5):
		var angle: float=rng.between(0.0,TAU_VALUE)
		var distance: float=rng.between(14.0,34.0)
		particles.spawn(PS.STAR,x+cos(angle)*distance,y+sin(angle)*distance*0.8,0.0,-4.0,rng.between(0.22,0.38),colors[6] if rng.chance(0.5) else WHITE,rng.between(1.6,3.0),rng.between(0.08,0.32))

func _floor(_at_x: float) -> float:
	return 0.0

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func update(dt: float) -> void:
	t+=dt
	particles.update(dt)
	bits.update(dt)
	lights.update(dt)

func _flare(p,x0: float,y0: float,length: float,k: float) -> void:
	for q in [[1.0,0.0,length],[0.0,1.0,length*0.45],[0.7,0.7,length*0.16],[0.7,-0.7,length*0.16]]:
		var dx: float=float(q[0])
		var dy: float=float(q[1])
		var span: float=float(q[2])
		for side in [-1.0,1.0]:
			for d in range(1,int(floor(span))+1):
				var u: float=float(d)/span
				var alpha: float=1.0 if u<0.7 else k*(1.6-u)
				var color: int=WHITE if u<0.35 else (colors[6] if u<0.7 else colors[5])
				p.dot(x0+side*dx*d,y0+side*dy*d,color,alpha)
				if dy==0.0 and u<0.42:
					for offset in [-1.0,1.0]:
						p.dot(x0+side*d,y0+offset,colors[6] if u<0.2 else colors[5],1.0 if u<0.3 else k)
	p.glow_line(x0-length,y0,x0+length,y0,6.0,colors[6],0.5*k)
	p.glow_line(x0,y0-length*0.45,x0,y0+length*0.45,4.0,colors[6],0.3*k)

func draw(p,_time: float=0.0) -> void:
	var d=batch.begin(p)
	# The shock ring grows first, then each segment loses arc length and drifts outward.
	var u: float=clampf((t-0.03)/0.37,0.0,1.0)
	if t>=0.03 and u<1.0:
		var radius: float=10.0+30.0*MATH.easing("outCubic",u)
		var breakup: float=MATH.smooth(0.12,0.6,u)
		var thickness: float=maxf(1.0,3.6*pow(1.0-u,1.2))
		var index: int=7 if u<0.12 else (6 if u<0.3 else (5 if u<0.5 else (4 if u<0.75 else 3)))
		SHAPES.broken_ring(d,x,y,radius,thickness,segments,breakup,colors[index],colors[maxi(2,index-2)],1.0 if u<0.6 else (1.0-u)/0.4,1.0,0.0)
		if u<0.6:
			d.glow_ring(x,y,radius,6.0,colors[5],0.35*pow(1.0-u/0.6,2.0))
	bits.draw(d)
	particles.draw(d)
	# A short cross-shaped lens flare blooms as the central star collapses.
	var f: float=(t-0.04)/0.28
	if f>0.0 and f<1.0:
		_flare(d,x,y,64.0*pow(1.0-f,1.3),1.0-f)
		d.glow(x,y,56.0,colors[5],0.4*(1.0-f))
	# The hero star is held in authored key poses: white frame, overshoot, taper, break-up.
	for i in range(KEYS.size()-1):
		if t>=float(KEYS[i][0]) and t<float(KEYS[i+1][0]):
			var key: Array=KEYS[i]
			var cols: Array=[colors[int(key[4][0])],colors[int(key[4][1])],colors[int(key[4][2])],colors[int(key[4][3])]]
			SHAPES.star(d,x,y,spike_list,float(key[1]),float(key[2]),cols,float(key[3]),2.6)
	var pop: float=exp(-t/0.05)
	if pop>0.02:
		d.glow(x,y,44.0,colors[5],0.4*pop)
		d.glow(x,y,12.0,WHITE,0.6*pop)
	lights.draw(d)
	batch.finish()
