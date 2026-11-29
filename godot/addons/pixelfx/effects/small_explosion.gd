extends RefCounted
## Native port of original PixelFX explosions/small-explosion.js (MIT).
## Actor choreography is intentionally owned by the host, not by this visual effect.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const BITS=preload("res://addons/pixelfx/native/bits.gd")
const BLAZES=preload("res://addons/pixelfx/native/blazes.gd")
const LIGHTS=preload("res://addons/pixelfx/native/lights.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const SIM=preload("res://addons/pixelfx/native/sim_shapes.gd")
const SHAPES=preload("res://addons/pixelfx/native/explosion_shapes.gd")
const WHITE: int=0xffffffff
const WARM: int=0xff60b0ff
const SIZE:=Vector2i(300,240)
const PIVOT:=Vector2i(150,196)
const DURATION: float=5.4
const FPS: int=30
const EARTH: float=1.6
const META={
	"id":"explosions/small-explosion","name":"Explosion",
	"desc":"A ground blast: a white flash and shock rings, fire that cools into a rolling smoke column, sparks, burning brands that land and keep burning, tumbling rocks and a glowing scorch.",
	"tags":["explosion","fire","smoke","debris","impact","one-shot"],
	"size":SIZE,"origin":PIVOT,"duration":DURATION,"loop":false,"fps":FPS,"bg":"ground",
	"options":{"palette":["#4a1712","#c9281f","#f2561d","#ff8a2a","#ffc23d","#ffe26b","#fff3a6","#ffffff"],"stone":"#4a3f69","size":1.0,"seed":7}
}

var colors: Array[int]=[]
var stone: Dictionary={}
var size: float=1.0
var radius: float=18.0
var power: float=0.9
var y: float=-5.4
var rng
var particles
var blazes
var rocks
var lights
var flashes: Array[Dictionary]=[]
var rings: Array[Dictionary]=[]
var batch=BATCH.new()
var t: float=0.0

func _ground(_x: float) -> float:
	return 0.0

func _init(o: Dictionary={}) -> void:
	batch=o.get("_batch",BATCH.new())
	var palette: Array=o.get("palette",META.options.palette)
	colors=PAL.fit(palette if not palette.is_empty() else META.options.palette,8)
	size=float(o.get("size",1.0))
	size=clampf(size,0.25,2.0) if is_finite(size) else 1.0
	radius=18.0*size
	power=0.9*pow(size,0.8)
	var stone_value: Variant=o.get("stone",META.options.stone)
	stone=SHAPES.stone(PAL.from_hex(stone_value) if stone_value is String else int(stone_value))
	rng=RNG.new(int(o.get("seed",7)))
	particles=PS.new(1,Callable(self,"_ground"),[colors[6],colors[5],colors[3],colors[2]],rng)
	# The source JS particle list is unbounded; leave ample room for size=2
	# and the secondary smoke/brand spawns so the native safety cap is invisible.
	particles.capacity=2048
	blazes=BLAZES.new(particles)
	particles.on_land=Callable(self,"_on_land")
	rocks=BITS.new(Callable(self,"_ground"))
	lights=LIGHTS.new()
	y=-radius*0.3
	flashes.append({"r":radius*1.05,"life":0.06,"max":0.06})
	rings.append({"r0":radius*0.45,"r1":radius*2.7,"life":0.34,"max":0.34,"thick":3.0,"c":colors[5]})
	rings.append({"r0":radius*0.3,"r1":radius*1.6,"life":0.22,"max":0.22,"thick":1.8,"c":colors[3]})
	lights.add(0,y,radius*3.4,WARM,0.6*power,0.7)
	lights.add(0,y,radius*1.6,WHITE,0.6,0.08)
	for i in range(5):
		particles.spawn(PS.FIRE,rng.between(-2.5,2.5),y+rng.between(-2.5,2.5),rng.between(-20.0,20.0),rng.between(-40.0,-10.0),rng.between(0.18,0.3),0,rng.between(radius*0.4,radius*0.55))
	for i in range(_round(28.0*power)):
		var a: float=rng.between(0.0,TAU)
		var d: float=rng.between(0.0,radius*0.55)
		var speed: float=rng.between(40.0,210.0)*power
		var life: float=rng.between(0.55,1.15)
		var puff_size: float=rng.between(radius*0.22,radius*0.46)
		var flag: int=(PS.SMOKES|PS.BIG) if rng.chance(0.45) else 0
		particles.spawn(PS.FIRE,cos(a)*d,y+sin(a)*d,cos(a)*speed,sin(a)*speed*0.8-40.0,life,0,puff_size,0.0,flag)
	for i in range(5):
		var a: float=rng.between(0.0,TAU)
		var d: float=rng.between(radius*0.1,radius*0.5)
		particles.spawn(PS.SMOKE,cos(a)*d,y+sin(a)*d,cos(a)*30.0,sin(a)*20.0-30.0,rng.between(0.9,1.5),PAL.rgb(34,29,38),rng.between(radius*0.15,radius*0.26),rng.between(0.06,0.2),PS.BIG)
	for i in range(5):
		var x0: float=rng.between(-radius*0.25,radius*0.25)
		var vx: float=rng.between(-12.0,12.0)
		var vy: float=rng.between(-180.0,-100.0)
		var life: float=rng.between(0.8,1.3)
		var puff_size: float=rng.between(radius*0.24,radius*0.36)
		var delay: float=rng.between(0.0,0.1)
		var flag: int=(PS.SMOKES|PS.BIG) if rng.chance(0.6) else 0
		particles.spawn(PS.FIRE,x0,y,vx,vy,life,0,puff_size,delay,flag)
	for i in range(_round(10.0*power)):
		var a: float=rng.between(0.0,TAU)
		var d: float=rng.between(0.0,radius*0.7)
		var speed: float=rng.between(15.0,100.0)
		particles.spawn(PS.SMOKE,cos(a)*d,y+sin(a)*d,cos(a)*speed,sin(a)*speed*0.6-35.0,rng.between(1.8,2.8),0,rng.between(radius*0.26,radius*0.44),rng.between(0.12,0.45),PS.BIG)
	for i in range(_round(80.0*power)):
		var a: float=rng.between(0.0,TAU)
		var speed: float=rng.between(140.0,380.0)*power
		particles.spawn(PS.SPARK,0,y,cos(a)*speed,sin(a)*speed-70.0,rng.between(0.18,0.6))
	for i in range(_round(40.0*power)):
		var a: float=rng.between(0.0,TAU)
		var speed: float=rng.between(30.0,150.0)
		particles.spawn(PS.EMBER,cos(a)*radius*0.4,y+sin(a)*radius*0.4,cos(a)*speed,sin(a)*speed-75.0,rng.between(1.2,2.6),colors[3])
	# Keep the original JS loop-condition RNG calls: R.range() is evaluated
	# again on every condition check, including the final failed check.
	var brand_i: int=0
	while float(brand_i)<float(_round(rng.between(9.0,14.0)*maxf(0.0,power-0.55))):
		var a: float=-PI/2.0+rng.between(-1.35,1.35)
		var speed: float=rng.between(170.0,330.0)
		particles.spawn(PS.BRAND,0,y,cos(a)*speed,sin(a)*speed,rng.between(0.7,1.3))
		brand_i+=1
	for i in range(_round(radius*0.5)):
		var s: int=rng.sign()
		var x0: float=s*rng.between(0.0,radius*0.6)
		var y0: float=-rng.between(1.0,5.0+radius*0.04)
		var vx: float=s*rng.between(3.0,9.5)*radius
		var vy: float=-rng.between(2.0,15.0)
		particles.spawn(PS.SMOKE,x0,y0,vx,vy,rng.between(1.1,2.0),stone.dust,rng.between(4.0,7.0)+radius/6.0,rng.between(0.0,0.06),PS.BIG)
	var rock_count: float=26.0*minf(1.5,size)
	var rock_i: int=0
	while float(rock_i)<rock_count:
		rocks.add({"kind":BITS.CHUNK,"x":rng.between(-0.4,0.4)*radius,"y":-3.0,"vx":rng.between(-9.0,9.0)*radius*0.25,
			"vy":-rng.between(7.0,16.0)*radius*0.9,"g":1.0,"drag":0.4,"bounce":0.3,"life":rng.between(1.8,2.6),
			"a":rng.between(0.0,TAU),"va":rng.between(-16.0,16.0),"s":rng.integer(1,3)})
		rock_i+=1
	for i in range(_round(EARTH*radius*4.0)):
		var u: float=rng.between(-1.0,1.0)
		var a: float=-PI/2.0+u*0.5
		var speed: float=rng.between(5.0,15.0)*radius*(1.0-0.45*absf(u))
		var life: float=rng.between(1.2,2.2)
		var col: int=rng.pick([stone.light,stone.body,stone.body,stone.shade])
		var grit_size: int=2 if rng.chance(0.45) else 1
		particles.spawn(PS.GRIT,u*0.25*radius,-1.0,cos(a)*speed,sin(a)*speed,life,col,grit_size)
	for i in range(_round(EARTH*12.0)):
		var x0: float=rng.between(-0.3,0.3)*radius
		var y0: float=-rng.between(2.0,radius*0.6)
		var vx: float=rng.between(-15.0,15.0)
		var vy: float=-rng.between(60.0,190.0)*EARTH*0.6
		var life: float=rng.between(1.6,2.6)
		var puff_size: float=rng.between(5.0,9.0)*sqrt(size)+radius/7.0
		particles.spawn(PS.SMOKE,x0,y0,vx,vy,life,stone.dust,puff_size,rng.between(0.0,0.15),PS.BIG)

func _round(v: float) -> int:
	return int(floor(v+0.5))

func _on_land(x: float,y0: float) -> void:
	blazes.add(x,y0-0.25,rng.between(0.9,1.5),rng.between(0.55,0.85))

func _keep_far(g: float) -> bool:
	return sin(g)<0.0

func _keep_near(g: float) -> bool:
	return sin(g)>=0.0

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func update(dt: float) -> void:
	t+=dt
	for i in range(flashes.size()-1,-1,-1):
		flashes[i]["life"]-=dt
		if flashes[i]["life"]<=0.0:
			flashes.remove_at(i)
	for i in range(rings.size()-1,-1,-1):
		rings[i]["life"]-=dt
		if rings[i]["life"]<=0.0:
			rings.remove_at(i)
	rocks.update(dt)
	for b in rocks.list:
		if bool(b.get("rest",false)) and not bool(b.get("dusted",false)):
			b["dusted"]=true
			for i in range(3):
				particles.spawn(PS.DUST,float(b["x"])+rng.between(-1.5,1.5),-0.5,rng.sign()*rng.between(10.0,55.0)*0.6,
					-rng.between(2.0,22.0),rng.between(0.3,0.65),stone.dust,rng.between(1.3,2.8))
	blazes.update(dt)
	particles.update(dt)
	lights.update(dt)

func draw_back(p,_time: float=0.0) -> void:
	var d=batch.begin(p)
	var fade: float=1.0-M.smooth(DURATION-1.2,DURATION-0.2,t)
	SHAPES.scorch(d,colors,t,22.0*size,1.2+radius/14.0,fade)
	particles.draw(d,"back")
	blazes.draw_back(d)
	var k: float=t/0.5
	if k<1.0:
		SIM.band(d,0,0.5,80.0*size*M.easing("outCubic",k),0.16,maxf(1.0,(2.0+radius/9.0)*(1.0-k)),1.15-k,
			[stone.body,stone.light,colors[3],colors[6]],Callable(self,"_keep_far"))
	batch.finish()
	# The host flushes all deferred back layers before inserting the actor.

func draw(p,_time: float=0.0) -> void:
	var k: float=t/0.5
	var d=batch.begin(p)
	if k<1.0:
		SIM.band(d,0,0.5,80.0*size*M.easing("outCubic",k),0.16,maxf(1.0,(2.0+radius/9.0)*(1.0-k)),1.15-k,
			[stone.body,stone.light,colors[3],colors[6]],Callable(self,"_keep_near"))
	batch.finish()
	# Rock shading is a direct Painter callback; finish the band before entering it.
	batch.flush()
	for b in rocks.list:
		SHAPES.rock(p,b,stone)
	var front=batch.begin(p)
	particles.draw(front,"front")
	for f in flashes:
		var k2: float=float(f["life"])/float(f["max"])
		var r: float=float(f["r"])*(0.8+0.2*k2)
		front.circle(0,y,r+1.2,colors[2])
		front.circle(0,y,r,colors[6] if k2>0.45 else colors[5])
		front.circle(0,y,r*0.6,WHITE if k2>0.45 else colors[6])
	for q in rings:
		var k2: float=float(q["life"])/float(q["max"])
		var e: float=1.0-pow(k2,3.0)
		front.ring(0,y,float(q["r0"])+(float(q["r1"])-float(q["r0"]))*e,maxf(1.0,float(q["thick"])*k2+0.4),int(q["c"]),minf(1.0,k2*1.6))
	lights.draw(front)
	batch.finish()
