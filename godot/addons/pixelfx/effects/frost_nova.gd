extends RefCounted
## Original PixelFX ice/frost-nova.js, MIT Patch/Hugo Duprez.
## Actor choreography remains host-owned; visual state is advanced by Native Runtime.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const BITS=preload("res://addons/pixelfx/native/bits.gd")
const LIGHTS=preload("res://addons/pixelfx/native/lights.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const SIM=preload("res://addons/pixelfx/native/sim_shapes.gd")
const ICE=preload("res://addons/pixelfx/native/ice_shapes.gd")
const WHITE: int=0xffffffff
const SIZE:=Vector2i(288,192)
const PIVOT:=Vector2i(144,150)
const DURATION: float=3.4
const FPS: int=30
const CHARGE: float=0.42
const SPREAD: float=0.62
const HOLD: float=1.95
const MELT: float=0.7
const CORE_Y: float=-24.0
const META={
	"id":"ice/frost-nova","name":"Frost nova",
	"desc":"Frost spirals into a spinning snowflake, then a wave blooms three rings of ice crystals round the caster; snow drifts, frost creeps, and the ice melts back into the floor.",
	"tags":["ice","nova","aoe","frost","magic","one-shot"],
	"size":SIZE,"origin":PIVOT,"duration":DURATION,"loop":false,"fps":FPS,"bg":"ground","actor":2,
	"options":{"palette":["#151a3d","#212f6b","#2c58aa","#3a8bd8","#62c8f4","#a6ecff","#dcfbff","#ffffff"],"reach":104,"seed":4}
}
const RINGS=[
	{"q":[0.15,0.24],"h":[24,32],"w":[10,13],"n":2,"kids":2},
	{"q":[0.36,0.52],"h":[13,19],"w":[7,9],"n":3,"kids":1},
	{"q":[0.62,0.9],"h":[5,10],"w":[4,6],"n":4,"kids":0}
]
var colors: Array[int]=[]
var dim: Array[int]=[]
var reach: float=104.0
var rng
var particles
var bits
var lights=LIGHTS.new()
var batch=BATCH.new()
var sites: Array[Dictionary]=[]
var t: float=0.0
var released: bool=false
var last_back_slots: int=0
var last_front_slots: int=0
var max_back_slots: int=0
var max_front_slots: int=0
var total_back_slots: int=0
var total_front_slots: int=0

func _ground(_x: float) -> float:
	return 0.0

func _init(o: Dictionary={}) -> void:
	batch=o.get("_batch",BATCH.new())
	var palette: Array=o.get("palette",META.options.palette)
	colors=PAL.fit(palette if not palette.is_empty() else META.options.palette,8)
	dim.assign([colors[0],colors[0],colors[1],colors[2],colors[3],colors[4],colors[5],colors[6]])
	reach=float(o.get("reach",104))
	# Invalid/unbounded reach would make the upstream floor and band loops unsafe.
	reach=clampf(reach,1.0,512.0) if is_finite(reach) else 104.0
	rng=RNG.new(int(o.get("seed",4)))
	particles=PS.new(1,Callable(self,"_ground"),[colors[7],colors[6],colors[5],colors[4]],rng)
	particles.haze=colors[5]
	bits=BITS.new(Callable(self,"_ground"))
	for side in [-1,1]:
		for ri in range(RINGS.size()):
			var ring: Dictionary=RINGS[ri]
			for i in range(ring.n):
				var q: float=ring.q[0]+((ring.q[1]-ring.q[0])*(i+rng.between(0.2,0.8)))/ring.n
				var h: float=rng.between(ring.h[0],ring.h[1])
				var w: float=rng.between(ring.w[0],ring.w[1])
				var parts: Array=[{"dx":0.0,"h":h,"w":w,"lean":side*h*rng.between(0.1,0.28)}]
				for k in range(ring.kids):
					var s: int=-side if k%2 else side
					var kh: float=h*rng.between(0.4,0.62)
					parts.push_front({"dx":s*rng.between(0.3,0.5)*w,"h":kh,"w":w*0.62,"lean":s*kh*rng.between(0.35,0.6)})
				sites.append({"x":side*q*reach,"d":q*reach,"h":h,"back":(i+ri+(1 if side>0 else 0))%2==1,
					"t0":_reached_at(q*reach)+rng.between(0.0,0.03),"up":false,"parts":parts,"phase":rng.next()})

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func _front(tt: float) -> float:
	return 0.0 if tt<CHARGE else reach*(1.0-pow(1.0-clampf((tt-CHARGE)/SPREAD,0.0,1.0),3.0))

func _reached_at(d: float) -> float:
	return CHARGE+SPREAD*(1.0-pow(1.0-minf(1.0,d/reach),1.0/3.0))

func _sink(tt: float) -> float:
	return M.smooth(HOLD,HOLD+MELT,tt)

func _draw_crystals(p,back: bool) -> void:
	var m: float=_sink(t)
	for site in sites:
		if not site.up or site.back!=back or m>=1.0:
			continue
		var g: float=M.easing("outBack",clampf((t-site.t0)/0.1,0.0,1.0),2.6)
		var white: bool=t<site.t0+0.03
		var sw: float=fmod((t-site.t0)*0.7+site.phase*3.0,1.6)/0.5
		for q in site.parts:
			var x: float=site.x+q.dx
			var base_y: float=-1.0 if back else 0.0
			var h: float=q.h*g*(1.0-m)
			var w: float=q.w*(1.0-m*0.3)
			var lean: float=q.lean*g*(1.0-m)
			var ramp:Array=dim if back else colors
			var glint:float=sw if sw<=1.0 else -1.0
			var opts:Dictionary={"white":white,"glint":glint}
			if p.has_method("crystal"):
				p.crystal(x,base_y,h,w,lean,ramp,opts)
			else:
				SIM.crystal(p,x,base_y,h,w,lean,ramp,opts)

func _ring(p,back: bool) -> void:
	if t<CHARGE:
		return
	var u: float=clampf((t-CHARGE)/(SPREAD+0.15),0.0,1.0)
	if u>=1.0:
		return
	SIM.band(p,0,0,_front(t)+2.0,0.16,maxf(2.0,10.0*pow(1.0-u,0.7)),1.0 if u<0.75 else (1.0-u)/0.25,colors,func(g: float): return (sin(g)<0.0)==back,t-CHARGE<0.1)
	if not back:
		for s in [-1,1]:
			p.glow(s*(_front(t)+2.0),-2,22,colors[5],0.55*(1.0-u))

func update(dt: float) -> void:
	t+=dt
	if t<CHARGE-0.06:
		if rng.chance(0.9):
			var a: float=rng.between(0.0,TAU)
			var d: float=rng.between(26.0,58.0)
			var life: float=rng.between(0.2,0.3)
			var v: float=(d*3.0)/(exp(3.0*life)-1.0)
			var x: float=cos(a)*d
			var y: float=minf(CORE_Y+sin(a)*d*0.8,-2.0)
			var length: float=M.hypot(x,y-CORE_Y)
			if length==0.0:
				length=1.0
			particles.spawn(PS.STREAK,x,y,(-x/length)*v,((CORE_Y-y)/length)*v,life,colors[6] if rng.chance(0.5) else colors[5])
		if rng.chance(0.14):
			var s: int=rng.sign()
			particles.spawn(PS.VAPOUR,s*rng.between(28.0,60.0),-rng.between(0.0,2.0),-s*rng.between(35.0,70.0),-rng.between(0.0,3.0),rng.between(0.35,0.5),colors[6],rng.between(2.0,3.0))
	if t>=CHARGE and not released:
		released=true
		lights.add(0,CORE_Y,84,colors[4],0.8,0.55)
		lights.add(0,CORE_Y,45,WHITE,0.7,0.12)
		for i in range(22):
			var a: float=rng.between(-PI,0.25)
			var speed: float=rng.between(110.0,280.0)
			bits.add({"kind":BITS.SHARD,"x":rng.between(-3.0,3.0),"y":CORE_Y,"vx":cos(a)*speed,"vy":sin(a)*speed,
				"g":0.7,"drag":0.6,"bounce":0.3,"life":rng.between(0.9,1.5),"a":rng.between(0.0,TAU),"va":rng.between(-20.0,20.0),"s":rng.between(1.5,3.5),"c":rng.pick([colors[7],colors[6],colors[5]])})
		for i in range(14):
			var a: float=rng.between(-PI,0.0)
			var speed: float=rng.between(40.0,160.0)
			particles.spawn(PS.FLAKE,0,CORE_Y,cos(a)*speed,sin(a)*speed,rng.between(1.2,1.8),WHITE if rng.chance(0.6) else colors[6],rng.between(0.5,1.6))
	var fr: float=_front(t)
	if t>CHARGE and t<CHARGE+SPREAD:
		for s in [-1,1]:
			particles.spawn(PS.VAPOUR,s*fr+rng.between(-2.0,2.0),-rng.between(0.0,5.0),s*rng.between(15.0,75.0),-rng.between(2.0,15.0),rng.between(0.6,1.0),colors[6] if rng.chance(0.7) else colors[5],rng.between(3.0,5.5)*(1.0-0.4*(fr/reach)))
			if rng.chance(0.45):
				particles.spawn(PS.FLAKE,s*fr,-2,s*rng.between(10.0,45.0),-rng.between(30.0,85.0),rng.between(1.1,1.9),WHITE if rng.chance(0.5) else colors[6],rng.between(0.5,1.2))
	for site in sites:
		if not site.up and t>=site.t0:
			site.up=true
			for i in range(2+int(floor(site.h/8.0+0.5))):
				var a: float=-PI/2.0+rng.between(-1.3,1.3)
				var speed: float=rng.between(60.0,200.0)*(0.5+site.h/40.0)
				bits.add({"kind":BITS.SHARD,"x":site.x+rng.between(-3.0,3.0),"y":0.0,"vx":cos(a)*speed,"vy":sin(a)*speed,
					"g":0.8,"drag":0.6,"bounce":0.3,"life":rng.between(0.9,1.6),"a":rng.between(0.0,TAU),"va":rng.between(-18.0,18.0),"s":rng.between(1.5,3.0),"c":rng.pick([colors[7],colors[6],colors[5]])})
			particles.spawn(PS.VAPOUR,site.x,-1,rng.between(-30.0,30.0),-rng.between(2.0,8.0),rng.between(0.5,0.9),colors[6],rng.between(2.5,4.0))
			if site.h>10.0:
				particles.spawn(PS.STAR,site.x+rng.between(-3.0,3.0),-rng.between(4.0,site.h*0.8),0,-3,rng.between(0.3,0.6),colors[6],rng.between(1.0,2.4))
	if t>CHARGE+0.2 and t<HOLD+0.2:
		if rng.chance(0.5):
			var site: Dictionary=rng.pick(sites)
			if site.up:
				particles.spawn(PS.STAR,site.x+rng.between(-3.0,3.0),-rng.between(2.0,site.h*0.9),0,-3,rng.between(0.3,0.6),colors[6] if rng.chance(0.6) else WHITE,rng.between(0.6,2.2))
		if t<HOLD-0.3 and rng.chance(0.16):
			particles.spawn(PS.FLAKE,rng.between(-1.0,1.0)*fr,-rng.between(40.0,90.0),rng.between(-5.0,5.0),rng.between(3.0,10.0),rng.between(1.1,1.5),WHITE if rng.chance(0.5) else colors[6],rng.between(0.5,1.4))
	if t>HOLD and t<HOLD+MELT:
		if rng.chance(0.5):
			var site: Dictionary=rng.pick(sites)
			bits.add({"kind":BITS.DRIP,"x":site.x+rng.between(-3.0,3.0),"y":-rng.between(3.0,site.h*0.6*(1.0-_sink(t))),"vy":10.0,"g":0.6,"life":1.0,"c":colors[5]})
		if rng.chance(0.25):
			particles.spawn(PS.VAPOUR,rng.between(-1.0,1.0)*reach*0.8,-rng.between(0.0,3.0),rng.between(-10.0,10.0),-rng.between(6.0,16.0),rng.between(0.6,1.0),colors[5],rng.between(3.0,5.0))
	particles.update(dt)
	bits.update(dt)
	lights.update(dt)

func draw_back(p,_time: float=0.0) -> void:
	var d=batch.begin(p)
	var out: float=1.0-M.smooth(HOLD+0.2,HOLD+MELT+0.6,t)
	var fr: float=_front(t)
	if out>0.0 and t>CHARGE:
		ICE.frost(d,colors,-maxf(12.0,fr+1.0),maxf(12.0,fr+1.0),reach,out,fr)
	_ring(d,true)
	_draw_crystals(d,true)
	particles.draw(d,"back")
	last_back_slots=batch.commands.size()
	max_back_slots=maxi(max_back_slots,last_back_slots)
	total_back_slots+=last_back_slots
	batch.finish()
	# The host flushes all deferred back layers before inserting the actor.

func draw(p,_time: float=0.0) -> void:
	var d=batch.begin(p)
	_ring(d,false)
	_draw_crystals(d,false)
	if t<CHARGE:
		var k: float=t/CHARGE
		var beat: float=1.0+0.25*exp(-pow(t-CHARGE*0.55,2.0)/0.002)+0.3*exp(-pow(t-CHARGE*0.85,2.0)/0.002)
		ICE.snowflake(d,colors,0,CORE_Y,(2.0+5.5*k*k)*beat,t*4.0,k)
	elif t<CHARGE+0.22:
		var a: float=(t-CHARGE)/0.22
		SIM.flare(d,0,CORE_Y,36.0*pow(1.0-a,1.5),1.0-a,colors)
		d.glow(0,CORE_Y,46,WHITE,0.6*(1.0-a))
	if t>CHARGE:
		var k: float=(1.0-M.smooth(HOLD,HOLD+MELT+0.3,t))*(0.85+0.15*sin(t*2.4))
		var fr: float=_front(t)
		for i in range(-3,4):
			d.glow((i/3.5)*fr,-4,26,colors[4],0.16*k)
	bits.draw(d)
	particles.draw(d,"front")
	lights.draw(d)
	last_front_slots=batch.commands.size()
	max_front_slots=maxi(max_front_slots,last_front_slots)
	total_front_slots+=last_front_slots
	batch.finish()
