extends RefCounted
## Original PixelFX explosions/big-explosion.js, MIT Patch/Hugo Duprez.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const BITS=preload("res://addons/pixelfx/native/bits.gd")
const LIGHTS=preload("res://addons/pixelfx/native/lights.gd")
const BLAZES=preload("res://addons/pixelfx/native/blazes.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const SIM=preload("res://addons/pixelfx/native/sim_shapes.gd")
const COMMON=preload("res://addons/pixelfx/native/explosion_shapes.gd")
const BIG=preload("res://addons/pixelfx/native/big_explosion_shapes.gd")
const WHITE: int=0xffffffff
const SIZE:=Vector2i(360,300)
const PIVOT:=Vector2i(180,262)
const DURATION: float=7.2
const FPS: int=30
const RAD: float=30.0
const EARTH: float=1.6
const META={
	"id":"explosions/big-explosion","name":"Big explosion",
	"desc":"A huge ground blast in three beats: a white dome, a rolling fireball that climbs into a mushrooming smoke column, heavy rocks, and fires left burning.",
	"tags":["explosion","fire","smoke","debris","mushroom","big","ground","one-shot"],
	"size":SIZE,"origin":PIVOT,"duration":DURATION,"loop":false,"fps":FPS,"bg":"ground",
	"options":{"palette":["#4a1712","#c9281f","#f2561d","#ff8a2a","#ffc23d","#ffe26b","#fff3a6","#ffffff"],"stone":"#4a3f69","seed":11}
}
const BLASTS=[
	{"t":0.0,"x":0.0,"y":-9.0,"rad":30.0,"power":1.45,"main":true},
	{"t":0.13,"x":-17.0,"y":-30.0,"rad":17.0,"power":0.9},
	{"t":0.25,"x":15.0,"y":-46.0,"rad":15.0,"power":0.8}
]
const X0: float=-177.0
const X1: float=177.0
const Y0: float=-259.0
const Y1: float=35.0
var colors: Array[int]=[]
var fr: Array=[]
var hr: Array=[]
var sm: Array=[]
var stone: Dictionary
var warm: int
var rng
var particles
var blazes
var rocks
var lights
var plume
var column
var flashes: Array[Dictionary]=[]
var rings: Array[Dictionary]=[]
var batch=BATCH.new()
var t: float=0
var next_blast: int=0
## Optional draw profiling; disabled in normal runtime and never feeds simulation.
var profile_enabled: bool=false
var profile_sections_us: Dictionary={}
var profile_counts: Dictionary={}
var profile_lobe_source: String="other"
var last_back_slots: int=0
var last_front_slots: int=0
var max_back_slots: int=0
var max_front_slots: int=0
var total_back_slots: int=0
var total_front_slots: int=0

func _ground(_x: float) -> float:
	return 0.0

func profile_reset() -> void:
	profile_sections_us.clear()
	profile_counts.clear()

func _profile_start() -> int:
	return Time.get_ticks_usec() if profile_enabled else 0

func _profile_end(section: String,start: int) -> void:
	if profile_enabled:
		profile_sections_us[section]=int(profile_sections_us.get(section,0))+Time.get_ticks_usec()-start

func _profile_count(name: String,amount: int=1) -> void:
	if profile_enabled and amount>0:
		profile_counts[name]=int(profile_counts.get(name,0))+amount

func _track_batch_slots(back: bool) -> void:
	if not batch.recording:
		return
	if back:
		last_back_slots+=batch.commands.size()
	else:
		last_front_slots+=batch.commands.size()

func _draw_lobe(p,x: float,y: float,r: float,fire_ramp: Array,smoke_ramp: Array,fire: float,glow: float,a: float,z: float=0,dark: int=0,style: int=0) -> void:
	if profile_enabled:
		_profile_count("lobe_draw_invocations")
		_profile_count(profile_lobe_source+"_lobe_invocations")
	if batch.recording:
		var before: int=batch.lobe_commands if profile_enabled else 0
		batch.lobe(x,y,r,fire_ramp,smoke_ramp,fire,glow,a,z,dark,style)
		if profile_enabled:
			var emitted: int=batch.lobe_commands-before
			if emitted>0:
				_profile_count("lobe_batch_commands",emitted)
			elif r<0.7 or a<=0.01:
				_profile_count("lobe_early_rejects")
			else:
				_profile_count("lobe_scalar_fallbacks")
	else:
		SIM.lobe(p,x,y,r,fire_ramp,smoke_ramp,fire,glow,a,z,dark,style)
		if profile_enabled:
			if r<0.7 or a<=0.01:
				_profile_count("lobe_early_rejects")
			else:
				_profile_count("lobe_scalar_calls")

func _init(o: Dictionary={}) -> void:
	batch=o.get("_batch",BATCH.new())
	var palette: Array=o.get("palette",META.options.palette)
	colors=PAL.fit(palette if not palette.is_empty() else META.options.palette,8)
	fr=BIG.fire_ramp(colors)
	hr=BIG.heat_ramp(fr)
	sm=PAL.fit(["#83777f","#6e6470","#575060","#3f3947","#29242f"],5)
	stone=COMMON.stone(PAL.fit([o.get("stone",META.options.stone)],1)[0])
	rng=RNG.new(int(o.get("seed",11)))
	warm=PAL.mix(colors[3],colors[6],0.45)
	particles=PS.new(1,Callable(self,"_ground"),[colors[6],colors[5],colors[3],colors[2]],rng)
	particles.capacity=4096
	blazes=BLAZES.new(particles)
	particles.on_land=Callable(self,"_on_land")
	rocks=BITS.new(Callable(self,"_ground"))
	lights=LIGHTS.new()
	plume=BIG.Plume.new(rng,{"x":0,"y":-34,"rise":118,"tau":1.25,"drift":4,"tube":[9,21],"ring":[2,19],"grow":1.0,"n":42,"size":[6,11],"swell":0.9,"spin":2.6,"spinTau":1.7,"heat":1.2,"cool":0.42,"under":0.5,"tilt":0.22,"squash":0.72,"fade":[4.4,6.4],"spread":22},Callable(self,"_draw_lobe"))
	column=BIG.Column.new(rng,{"w":5,"foot":18,"speed":85,"size":[7,11],"n":28,"sway":2.5},Callable(self,"_draw_lobe"))

func _on_land(x: float,y: float) -> void:
	blazes.add(x,y-0.25,rng.between(3.0,4.4),rng.between(0.7,1.25))

func _round(v: float) -> int:
	return int(floor(v+0.5))

func _top() -> float:
	var s: Dictionary=plume.shape()
	return s.y+s.tube*0.45

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

func _blast(b: Dictionary) -> void:
	var x: float=b.x
	var y: float=b.y
	var rad: float=b.rad
	var power: float=b.power
	var main: bool=b.get("main",false)
	if not main:
		flashes.append({"x":x,"y":y,"r":rad*1.05,"life":0.06,"max":0.06})
		rings.append({"x":x,"y":y,"r0":rad*0.45,"r1":rad*2.7,"life":0.36,"max":0.36,"thick":3.0,"c":colors[5]})
		rings.append({"x":x,"y":y,"r0":rad*0.3,"r1":rad*1.6,"life":0.24,"max":0.24,"thick":1.8,"c":colors[3]})
	lights.add(x,y-24 if main else y,72 if main else rad*3.4,warm,0.6*power,0.8)
	lights.add(x,y-12 if main else y,44 if main else rad*1.6,WHITE,0.6,0.1)
	for i in range(5):
		particles.spawn(PS.FIRE,x+rng.between(-2.5,2.5),y+rng.between(-2.5,2.5),rng.between(-20,20),rng.between(-40,-10),rng.between(0.18,0.3),0,rng.between(rad*0.4,rad*0.55))
	for i in range(_round(26*power)):
		var a: float=rng.between(-PI-0.25,0.25) if main else rng.between(0,TAU)
		var d: float=rng.between(0,rad*0.55)
		var sp: float=rng.between(40,200)*power
		particles.spawn(PS.FIRE,x+cos(a)*d,y+sin(a)*d,cos(a)*sp,sin(a)*sp*0.8-40,rng.between(0.55,1.15),0,rng.between(rad*0.22,rad*0.46),0,(PS.SMOKES|PS.BIG) if rng.chance(0.45) else 0)
	for i in range(5):
		var a: float=rng.between(-PI,0)
		var d: float=rng.between(rad*0.1,rad*0.5)
		particles.spawn(PS.SMOKE,x+cos(a)*d,y+sin(a)*d,cos(a)*30,sin(a)*20-30,rng.between(0.9,1.5),PAL.from_hex("#221d26"),rng.between(rad*0.15,rad*0.26),rng.between(0.06,0.2),PS.BIG)
	for i in range(_round(8*power)):
		var a: float=rng.between(-PI,0)
		var d: float=rng.between(0,rad*0.7)
		var sp: float=rng.between(15,90)
		particles.spawn(PS.SMOKE,x+cos(a)*d,y+sin(a)*d,cos(a)*sp,sin(a)*sp*0.6-35,rng.between(1.8,2.8),0,rng.between(rad*0.26,rad*0.4),rng.between(0.12,0.45),PS.BIG)
	for i in range(_round(80*power)):
		var a: float=rng.between(0,TAU)
		var sp: float=rng.between(170,470 if main else 380)
		particles.spawn(PS.SPARK,x,y,cos(a)*sp,sin(a)*sp-70,rng.between(0.2,0.65))
	for i in range(_round(30*power)):
		var a: float=rng.between(0,TAU)
		var sp: float=rng.between(30,150)
		particles.spawn(PS.EMBER,x+cos(a)*rad*0.4,y+sin(a)*rad*0.4,cos(a)*sp,sin(a)*sp-75,rng.between(1.4,3),colors[3])
	if not main:
		return
	for i in range(14):
		var a: float=-PI/2+rng.between(-1.3,1.3)
		var sp: float=rng.between(160,340)
		particles.spawn(PS.BRAND,x,y,cos(a)*sp,sin(a)*sp,rng.between(0.8,1.5))
	for i in range(18):
		var s: int=rng.sign()
		particles.spawn(PS.SMOKE,s*rng.between(0,RAD*0.6),-rng.between(1,6),s*rng.between(3,9)*RAD,-rng.between(2,15),rng.between(1.3,2.2),stone.dust,rng.between(8,12),rng.between(0,0.06),PS.BIG)
	for i in range(_round(EARTH*12)):
		particles.spawn(PS.SMOKE,rng.between(-0.3,0.3)*RAD,-rng.between(2,RAD*0.6),rng.between(-15,15),-rng.between(60,190)*EARTH*0.6,rng.between(1.6,2.6),stone.dust,rng.between(8,12),rng.between(0,0.15),PS.BIG)
	for i in range(_round(EARTH*RAD*4)):
		var u: float=rng.between(-1,1)
		var a: float=-PI/2+u*0.55
		var sp: float=rng.between(5,15)*RAD*(1-0.45*absf(u))
		particles.spawn(PS.GRIT,u*0.25*RAD,-1,cos(a)*sp,sin(a)*sp,rng.between(1.4,2.4),rng.pick([stone.light,stone.body,stone.body,stone.shade]),2 if rng.chance(0.45) else 1)
	for i in range(26):
		var big: bool=i<10
		var hot: bool=rng.chance(0.45)
		var sx: int=rng.sign()
		rocks.add({"kind":BITS.CHUNK,"x":rng.between(-0.4,0.4)*RAD,"y":-4,"vx":sx*rng.between(30,120 if big else 150),"vy":-rng.between(280 if big else 320,480 if big else 560),"g":1,"drag":0.3,"bounce":0.3,"life":rng.between(3.6,5),"a":rng.between(0,TAU),"va":rng.between(-14,14),"s":rng.between(2.6,3.8) if big else rng.between(1.2,2.4),"heat":rng.between(0.6,1) if hot else 0.0})

func update(dt: float) -> void:
	t+=dt
	while next_blast<BLASTS.size() and t>=BLASTS[next_blast].t:
		_blast(BLASTS[next_blast])
		next_blast+=1
	if t>0.08:
		plume.update(dt)
	var s: Dictionary=plume.shape()
	var k: float=1-M.smooth(2.2,3.1,t)
	if t>0.2 and t<3.1:
		if rng.chance(8*k*dt):
			particles.spawn(PS.SMOKE,rng.between(-10,10),-rng.between(1,6),rng.between(-8,8),-rng.between(40,80),rng.between(1.5,2.3),stone.dust,rng.between(5,8),0,PS.BIG)
		if t<1.5 and rng.chance(16*dt):
			particles.spawn(PS.FIRE,rng.between(-6,6),-rng.between(4,14),rng.between(-10,10),-rng.between(90,150),rng.between(0.5,0.8),0,rng.between(4,7.5),0,(PS.SMOKES|PS.BIG) if rng.chance(0.5) else 0)
		if t>0.45 and rng.chance(12*k*dt):
			var side: int=rng.sign()
			particles.spawn(PS.SMOKE,side*rng.between(40,120),-rng.between(1,4),-side*rng.between(10,30),-rng.between(0,5),rng.between(1.3,1.9),stone.dust,rng.between(3.5,5.5),0,PS.BIG)
	if t>0.3 and t<3 and rng.chance(10*plume.hot()*dt):
		var a: float=rng.between(0,TAU)
		particles.spawn(PS.EMBER,s.x+cos(a)*(s.ring+s.tube),s.y+sin(a)*s.tube*0.5,cos(a)*rng.between(40,90),-rng.between(10,60),rng.between(1.2,2.4),colors[3])
	if t>1.4 and t<4.6 and rng.chance(7*dt):
		particles.spawn(PS.FLAKE,s.x+rng.between(-1,1)*(s.ring+s.tube),s.y+s.tube*0.6,rng.between(-6,6),rng.between(0,10),rng.between(2,3),rng.pick([sm[1],sm[2],colors[2]]),rng.between(0.6,1.2))
	column.update(dt,_top(),1.0 if t>0.22 and t<2.5 else 0.0)
	BIG.draft(particles,dt,s.y+s.tube*0.4,9+7*minf(1,t),1-M.smooth(2.5,3.8,t))
	for a in [flashes,rings]:
		for i in range(a.size()-1,-1,-1):
			a[i].life-=dt
			if a[i].life<=0:
				a.remove_at(i)
	for b in rocks.list:
		b.pvy=b.vy
	rocks.update(dt)
	for i in range(rocks.list.size()-1,-1,-1):
		var b: Dictionary=rocks.list[i]
		if b.x<X0+4 or b.x>X1-4:
			rocks.list.remove_at(i)
			continue
		if b.heat>0:
			b.heat=maxf(0,b.heat-dt*0.3)
			if not b.rest and b.heat>0.25:
				if not b.has("pts"):
					b.pts=[]
				b.pts.append({"x":b.x,"y":b.y,"t":t})
				if rng.chance(14*dt):
					particles.spawn(PS.FIRE,b.x,b.y,b.vx*0.1,b.vy*0.1-8,rng.between(0.16,0.3),0,rng.between(1.2,2.2))
			elif b.rest and rng.chance(3*b.heat*dt):
				particles.spawn(PS.SMOKE,b.x,b.y-1,rng.between(-3,3),-rng.between(5,12),rng.between(0.8,1.4),0,rng.between(1.6,2.6))
		var landed: bool=(b.pvy>0 and b.vy<=0) or (b.rest and not b.get("dusted",false))
		if landed and b.pvy>60:
			for j in range(2+_round(b.s)):
				particles.spawn(PS.DUST,b.x+rng.between(-1.5,1.5),-0.5,rng.sign()*rng.between(10,50),-rng.between(2,20),rng.between(0.3,0.7),stone.dust,rng.between(1.3,1+b.s))
			if b.heat>0.5 and not b.get("dusted",false):
				blazes.add(b.x,-0.25,rng.between(1.2,2.2),0.45)
		if b.rest:
			b.dusted=true
		if b.has("pts"):
			while not b.pts.is_empty() and t-b.pts[0].t>0.45:
				b.pts.pop_front()
	blazes.update(dt)
	particles.update(dt)
	BIG.cull(particles,X0,Y0,X1,Y1)
	lights.update(dt)

func _band(p,back: bool) -> void:
	var k: float=t/0.6
	if k<1:
		SIM.band(p,0,0.5,132*M.easing("outCubic",k),0.16,maxf(1,6*(1-k)),1.15-k,[stone.body,stone.light,colors[3],colors[6]],func(g: float): return (sin(g)<0)==back)

func draw_back(p,_time: float=0.0) -> void:
	last_back_slots=0
	var d=batch.begin(p)
	var stamp: int=_profile_start()
	BIG.scorch(d,hr,t,52,3.4,1-M.smooth(DURATION-1.6,DURATION-0.3,t),3)
	_profile_end("back_scorch",stamp)
	stamp=_profile_start()
	_band(d,true)
	_profile_end("back_band",stamp)
	if profile_enabled:
		_profile_count("back_pass_particle_population_samples",particles.list.size())
	stamp=_profile_start()
	var back_eligible: int=BIG.draw_ps(d,particles,"back",fr,profile_enabled)
	_profile_end("back_particles",stamp)
	_profile_count("back_layer_eligible_particle_samples",back_eligible)
	_track_batch_slots(true)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("back_first_raster",stamp)
	d=batch.begin(p)
	_profile_count("column_lobe_population_samples",column.lobes.size())
	profile_lobe_source="column"
	stamp=_profile_start()
	column.draw(d,_top(),fr,sm,1-t/1.4,plume.hot())
	_profile_end("column_draw",stamp)
	_profile_count("plume_lobe_population_samples",plume.lobes.size())
	profile_lobe_source="plume"
	stamp=_profile_start()
	plume.draw(d,fr,sm)
	_profile_end("plume_draw",stamp)
	profile_lobe_source="other"
	_track_batch_slots(true)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("column_plume_raster",stamp)
	d=batch.begin(p)
	stamp=_profile_start()
	blazes.draw_back(d)
	_profile_end("back_blazes",stamp)
	_track_batch_slots(true)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("back_blazes_raster",stamp)
	max_back_slots=maxi(max_back_slots,last_back_slots)
	total_back_slots+=last_back_slots

func draw(p,_time: float=0.0) -> void:
	last_front_slots=0
	var d=batch.begin(p)
	var stamp: int=_profile_start()
	_band(d,false)
	_profile_end("front_band",stamp)
	_track_batch_slots(false)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("front_band_raster",stamp)
	stamp=_profile_start()
	if t<0.04:
		BIG.dome(p,colors,0,44,1)
		p.glow(0,-30,68,WHITE,0.6)
	elif t<0.11:
		BIG.dome(p,colors,0,38-(t-0.04)*120,1-(t-0.04)/0.07)
	_profile_end("initial_dome",stamp)
	for b in rocks.list:
		if b.has("pts") and not b.pts.is_empty():
			var trail_stamp: int=_profile_start()
			BIG.trail(p,b.pts,t,fr,sm,0.45,0.6+b.s*0.3,b.heat)
			_profile_end("rock_trails",trail_stamp)
			_profile_count("rock_trail_invocations",1)
			_profile_count("rock_trail_input_point_samples",b.pts.size())
		# Preserve the Original interleave: each rock covers its own trail,
		# then the next rock is allowed to cover both.
		stamp=_profile_start()
		BIG.rock(p,b,stone,fr)
		_profile_end("rock_shading",stamp)
		_profile_count("rock_draw_calls",1)
	d=batch.begin(p)
	if profile_enabled:
		_profile_count("front_pass_particle_population_samples",particles.list.size())
	stamp=_profile_start()
	var front_eligible: int=BIG.draw_ps(d,particles,"front",fr,profile_enabled)
	_profile_end("front_particles",stamp)
	_profile_count("front_layer_eligible_particle_samples",front_eligible)
	stamp=_profile_start()
	if t<0.24:
		SIM.flare(d,0,-14,70*pow(1-t/0.24,1.4),1-t/0.24,colors)
	_profile_end("flare",stamp)
	_track_batch_slots(false)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("front_particles_raster",stamp)
	if t<0.5:
		d=batch.begin(p)
		var annular_recorded: bool=batch.recording
		var u: float=t/0.5
		var r: float=34+80*M.easing("outCubic",u)
		var shockwave_width: float=maxf(1,3*(1-u)+0.5)
		var shockwave_color: int=colors[6] if u<0.3 else (colors[5] if u<0.6 else colors[3])
		stamp=_profile_start()
		d.annular(0,0,r,shockwave_width,shockwave_color,minf(1,(1-u)*1.6),0,0,0,1,-r,-r,r,r)
		_profile_end("shockwave_ring_record" if annular_recorded else "shockwave_ring",stamp)
		stamp=_profile_start()
		BIG.glow_dome(d,0,0,r,6,colors[4],0.35*(1-u))
		_profile_end("glow_dome_record" if annular_recorded else "glow_dome",stamp)
		_track_batch_slots(false)
		stamp=_profile_start()
		batch.finish()
		batch.flush()
		_profile_end("annular_raster",stamp)
	d=batch.begin(p)
	_profile_count("flash_candidate_samples",flashes.size())
	_profile_count("ring_candidate_samples",rings.size())
	stamp=_profile_start()
	for f in flashes:
		var k2: float=f.life/f.max
		var r: float=f.r*(0.8+0.2*k2)
		d.circle(f.x,f.y,r+1.2,colors[2])
		d.circle(f.x,f.y,r,colors[6] if k2>0.45 else colors[5])
		d.circle(f.x,f.y,r*0.6,WHITE if k2>0.45 else colors[6])
	for r in rings:
		var k2: float=r.life/r.max
		var e: float=1-pow(k2,3)
		d.ring(r.x,r.y,r.r0+(r.r1-r.r0)*e,maxf(1,r.thick*k2+0.4),r.c,minf(1,k2*1.6))
	_profile_end("flashes_rings",stamp)
	_track_batch_slots(false)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("flashes_rings_raster",stamp)
	var hot: float=plume.hot()
	var flash: float=maxf(0,1-t/0.9)
	d=batch.begin(p)
	_profile_count("elliptical_glow_invocations")
	stamp=_profile_start()
	BIG.pool(d,0,1,150,22,colors[3],0.24*hot+0.5*flash*flash)
	_profile_end("ground_pool_record",stamp)
	stamp=_profile_start()
	lights.draw(d)
	_profile_end("lights_record",stamp)
	_track_batch_slots(false)
	stamp=_profile_start()
	batch.finish()
	batch.flush()
	_profile_end("ground_pool_lights_raster",stamp)
	max_front_slots=maxi(max_front_slots,last_front_slots)
	total_front_slots+=last_front_slots
