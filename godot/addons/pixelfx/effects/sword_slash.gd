extends RefCounted
## Native algorithmic port of PixelFX melee/sword-slash.js.
## Its character act/poses remain Motion data; this resource owns only the VFX.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const SHAPES=preload("res://addons/pixelfx/native/slash_shapes.gd")
const MATH=preload("res://addons/pixelfx/native/math.gd")
const META={
	"id":"melee/sword-slash",
	"name":"Sword Slash",
	"desc":"A tilted crescent whips round in two frames, cools from white to deep blue as it trails off, glints at the tip and throws sparks.",
	"tags":["melee","slash","sword","combat","directional","one-shot"],
	"bg":"ground",
	"size":Vector2i(136,104),
	"origin":Vector2i(44,92),
	"duration":0.75,
	"fps":30,
	"loop":false,
	"actor":2,
	"options":{
		"palette":["#212f6b","#2c58aa","#3a8bd8","#62c8f4","#b8c9e8","#e8f1ff","#ffffff"],
		"sparks":["#fff3a6","#ffe26b","#ff8a2a","#f2561d"],
		"radius":42,
		"seed":2
	}
}
const SIZE: Vector2i=Vector2i(136,104)
const PIVOT: Vector2i=Vector2i(44,92)
const DURATION: float=0.75
var batch=BATCH.new()
var colors: Array[int]=[]
var rng
var particles
var t: float=0.0
var landed: bool=false
var main_slash: Dictionary={}
var echo_slash: Dictionary={}
var tip: Dictionary={}

func _ground(_x: float) -> float:
	return 0.0

func _init(options: Dictionary={}) -> void:
	batch=options.get("_batch",BATCH.new())
	colors=PAL.fit(options.get("palette",META.options.palette),7)
	var spark_ramp: Array=options.get("sparks",META.options.sparks)
	if not spark_ramp.is_empty() and spark_ramp.size()<3:
		spark_ramp=PAL.fit(spark_ramp,3)
	rng=RNG.new(int(options.get("seed",2)))
	var radius: float=float(options.get("radius",42.0))
	radius=clampf(radius,8.0,120.0) if is_finite(radius) else 42.0
	var a0: float=-2.55
	var a1: float=0.95
	var span: float=a1-a0
	main_slash={
		"cx":6.0,"cy":-26.0,"R":radius,"sy":0.6,"rot":-0.38,
		"a0":a0,"a1":a1,"W":12.0,"t0":0.0,"sweep":0.06,
		"hold":0.06,"trail":0.24,"ramp":colors
	}
	echo_slash={
		"cx":main_slash.cx,"cy":main_slash.cy,"R":radius*(33.0/42.0),
		"sy":main_slash.sy,"rot":main_slash.rot,
		"a0":a0+span*0.1,"a1":a1-span*(0.15/3.5),
		"W":radius*(4.5/42.0),"t0":0.017,"sweep":0.06,
		"hold":0.03,"trail":0.2,"ramp":colors.slice(0,6)
	}
	tip=SHAPES.tip_of(main_slash)
	particles=PS.new(1,Callable(self,"_ground"),spark_ramp,rng)

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func update(dt: float) -> void:
	t+=dt
	if not landed and t>=main_slash.sweep:
		landed=true
		var direction: float=atan2(tip.dy,tip.dx)
		for _i in range(10):
			var angle: float=direction+rng.between(-0.5,0.5)
			var speed: float=rng.between(150.0,400.0)
			particles.spawn(PS.SPARK,tip.x,tip.y,cos(angle)*speed,sin(angle)*speed,rng.between(0.12,0.35))
		for _i in range(16):
			var angle: float=main_slash.a0+(main_slash.a1-main_slash.a0)*rng.between(0.3,1.0)
			var point: Array=SHAPES.on_arc(main_slash,main_slash.R,angle)
			var ox: float=point[0]-main_slash.cx
			var oy: float=point[1]-main_slash.cy
			var length: float=MATH.hypot(ox,oy)
			if length==0.0:
				length=1.0
			var speed: float=rng.between(30.0,100.0)
			var life: float=rng.between(0.25,0.55)
			var color: int=colors[4+rng.integer(0,1)]
			particles.spawn(PS.MOTE,point[0],point[1],ox/length*speed,oy/length*speed-10.0,life,color,0.6,0.0)
	particles.update(dt)

func draw(p,_time: float=0.0) -> void:
	var d=batch.begin(p)
	SHAPES.draw_slash(d,echo_slash,t)
	SHAPES.draw_slash(d,main_slash,t)
	var glint: float=t-main_slash.sweep*0.6
	if glint>0.0 and glint<0.22:
		PS.sparkle(d,tip.x,tip.y,9.0*MATH.easing("outBack",minf(1.0,glint/0.05))*(1.0-glint/0.22),colors[5],colors[3],0.6)
	if t<0.3:
		var point: Array=SHAPES.on_arc(main_slash,main_slash.R-4.0,main_slash.a0+(main_slash.a1-main_slash.a0)*MATH.easing("outExpo",clampf(t/main_slash.sweep,0.0,1.0)))
		d.glow(point[0],point[1],40.0,colors[3],0.5*(1.0-t/0.3))
	particles.draw(d)
	batch.finish()
