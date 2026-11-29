extends RefCounted
## Native analytic loop of src/fx/arcane/arcane-beam.js.
## MIT PixelFX, Patch / Hugo Duprez. Energy-beam recipe adapted upstream
## from https://www.spritefusion.com/pixel-art-vfx/energy (MIT).
## No character or hit authority is embedded here.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const MOTION=preload("res://addons/pixelfx/native/motion.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const ARC=preload("res://addons/pixelfx/native/arcane_shapes.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const WHITE: int=0xffffffff
const SIZE:=Vector2i(264,100)
const PIVOT:=Vector2i(26,84)
const DURATION: float=1.2
const FPS: int=30
const HX: float=15.0
const HY: float=-24.0
const META={"name":"Arcane beam","size":SIZE,"origin":PIVOT,"duration":DURATION,
	"loop":true,"fps":FPS,"bg":"ground","actor":2,"tags":["arcane","beam","energy","loop"],
	"options":{"palette":["#140a26","#2b1252","#481c88","#6b2cc0","#9a48ec","#c684ff","#ecc8ff","#ffffff"],"seed":10}}
var colors: Array[int]
var seed_value: int
var batch=BATCH.new()
## Default is the original authored length. Runtime adaptation may set a
## different local length; it must not be called an original parity case.
var length: float=168.0
var width: float=6.0

func _init(o: Dictionary={}) -> void:
	colors=PAL.fit(o.get("palette",META["options"]["palette"]),8)
	seed_value=int(o.get("seed",10))
	batch=o.get("_batch",BATCH.new())
	set_dimensions(float(o.get("length",168.0)),float(o.get("width",6.0)))

func set_dimensions(new_length: float,new_width: float=6.0) -> void:
	if is_finite(new_length) and is_finite(new_width):
		length=clampf(new_length,20.0,512.0)
		width=clampf(new_width,1.0,24.0)

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func draw(p,t: float) -> void:
	var d=batch.begin(p)
	var c: Array=colors
	var ph: float=t/DURATION
	var ex: float=HX+length
	var lv_colors: Array=[WHITE,c[6],c[5],c[4],c[3],c[2]]
	var dist: float=0.0
	while dist<=length:
		var x: float=HX+dist
		var w: float=width*(1+0.12*sin(dist*0.35-ph*TAU*8))*minf(1.0,(dist+3)/7.0)
		var pulse: int=1 if M.fract(dist*0.025-ph*4)<0.07 else 0
		var q0: float=-w*1.3
		while q0<=w*1.3:
			var q: float=absf(q0)/w
			var y: float=HY+q0
			var lv: int=0 if q<0.2 else (1 if q<0.4 else (2 if q<0.62 else (3 if q<0.85 else (4 if q<1.0 else 5))))
			lv=maxi(0,lv-pulse)
			if not (lv==5 and ARC.bayer(x,y)>(1.3-q)/0.3):
				d.px(x,y,lv_colors[lv])
			q0+=0.5
		for s in range(3):
			var a: float=dist*0.17-ph*TAU*6+s*TAU/3.0
			var off: float=sin(a)*w*1.05
			if cos(a)>-0.15:
				d.dot(x,HY+off,WHITE if cos(a)>0.55 else c[6])
		if (int(floor(dist*2+0.5))&11)==0:
			d.glow(x,HY,w*2.2+4,c[5],0.2)
		dist+=0.5
	var fr: float=4.2+sin(ph*TAU*10)*0.6
	for i in range(4):
		var a: float=ph*TAU*2.5+i*TAU/4.0
		var l: float=7+3*sin(ph*TAU*6+i)
		d.line_profile(HX,HY,HX+cos(a)*l,HY+sin(a)*l,WHITE,c[6],0.5,0.6)
	d.circle(HX,HY,fr+1.5,c[4])
	d.circle(HX,HY,fr,c[6])
	d.circle(HX,HY,fr*0.6,WHITE)
	d.glow(HX,HY,32,c[5],0.8)
	MOTION.cycle(t,DURATION,10,seed_value*3+1,0.18,func(age: float,life: float,r,_i: int):
		var a: float=r.between(0,TAU)
		var dd: float=16*(1-age/life)+3
		d.dot(HX+cos(a)*dd,HY+sin(a)*dd,WHITE if age/life>0.6 else c[6])
	)
	var ir: float=5+sin(ph*TAU*12)*0.8
	for i in range(7):
		var a: float=PI+(i-3)*0.36
		var l: float=8+8*absf(M.loop_noise(ph,4,seed_value*7+i))
		d.line_profile(ex,HY,ex+cos(a)*l,HY+sin(a)*l,WHITE,c[5] if i%2 else c[6],0.4,0.6)
	for k in range(3):
		var q: float=M.fract(ph*3+float(k)/3.0)
		d.ring(ex,HY,3+15*M.easing("outCubic",q),maxf(1,2*(1-q)),WHITE if q<0.25 else c[5],1.1-q)
	d.circle(ex,HY,ir+1.5,c[4])
	d.circle(ex,HY,ir,c[6])
	d.circle(ex,HY,ir*0.55,WHITE)
	d.glow(ex,HY,40,c[5],0.9)
	d.glow(ex,HY,12,WHITE,0.6)
	MOTION.cycle(t,DURATION,220,seed_value*3+2,func(g): return g.between(0.18,0.5),func(age: float,life: float,r,_i: int):
		var a: float=PI*1.5+r.between(-1.7,0.45)
		var sp: float=r.between(70,260)
		var vx: float=cos(a)*sp
		var vy: float=sin(a)*sp-30
		var at: Array=MOTION.fly(ex,HY,vx,vy,age,480,2.2)
		var vel: Array=MOTION.velocity(vx,vy,age,480,2.2)
		var k: float=1-age/life
		if at[1]>-1:
			return
		var head: int=WHITE if k>0.6 else (c[6] if k>0.3 else c[5])
		var sp2: float=sqrt(vel[0]*vel[0]+vel[1]*vel[1])
		if sp2==0.0:
			sp2=1.0
		var l: float=minf(8,1+sp2*0.022)
		d.line_profile(at[0]-(vel[0]/sp2)*l,at[1]-(vel[1]/sp2)*l,at[0],at[1],c[4],head,0.5000000000000001)
		d.glow(at[0],at[1],3,head,0.45*k)
	)
	MOTION.cycle(t,DURATION,6,seed_value*3+3,0.3,func(age: float,life: float,r,_i: int):
		var k: float=sin(age/life*PI)
		PS.sparkle(d,ex+r.between(-12,4),HY+r.between(-12,12),1+2.5*k,c[6],c[5],0.4*k)
	)
	MOTION.cycle(t,DURATION,7,seed_value*3+5,func(g): return g.between(0.8,1.2),func(age: float,life: float,r,_i: int):
		var q: float=age/life
		var x: float=ex+r.between(-8,4)-q*6
		var y: float=HY-4-q*r.between(14,24)
		var rad: float=r.between(3,5)*(0.7+0.8*q)
		d.disc_profile(x,y,rad,c[4],0.28*sin(q*PI))
	)
	MOTION.cycle(t,DURATION,16,seed_value*3+4,func(g): return g.between(0.3,0.6),func(age: float,life: float,r,_i: int):
		var q: float=age/life
		var x: float=HX+r.between(10,length-10)+q*20
		var y: float=HY+r.sign()*(width+1+q*r.between(4,10))
		ARC.mote(d,x,y,40,(y-HY)*1.5,c[6] if r.chance(0.5) else c[5],0.6,1-q,0.3)
	)
	d.glow(ex,-1,30,c[5],0.25)
	d.glow(HX+length/2,-1,60,c[4],0.12)
	batch.finish()
