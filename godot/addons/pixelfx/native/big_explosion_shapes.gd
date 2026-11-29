extends RefCounted
## Original explosions/_lib.js recipes, MIT Patch/Hugo Duprez.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const PS=preload("res://addons/pixelfx/native/particles.gd")
const WHITE: int=0xffffffff
const SOOT: int=0xff120a0d
const SOOT2: int=0xff1d1217
const OUTLINE: int=0xff22141a

static func fire_ramp(f: Array) -> Array:
	return [f[7],f[6],f[5],f[4],f[3],f[2],f[1],PAL.mix(f[1],f[0],0.5),f[0]]

static func heat_ramp(fr: Array) -> Array:
	return fr.slice(0,8)+[PAL.mix(fr[8],SOOT,0.3),PAL.mix(fr[8],SOOT,0.65)]

static func fire_ball(p,q: Dictionary,fr: Array) -> void:
	var k: float=q.life/q.max
	var age: float=1.0-k
	var n: int=fr.size()
	var heat: float=minf(0.999,pow(age,0.62)+fmod(q.seed,1.0)*0.1)
	var i: int=mini(n-2,int(floor(heat*(n-1))))
	var r: float=q.size*(0.55+0.45*minf(1.0,age*7.0))*(1.0-age*0.55)
	var c: int=fr[i]
	if i>=n-2:
		p.disc(q.x,q.y,r,c,minf(1.0,k*3.0)*0.85)
		return
	p.circle(q.x,q.y,r,fr[mini(n-1,i+(3 if i<=2 else 2))])
	p.circle(q.x-r*0.16,q.y-r*0.22,r*0.78,c)
	if r>1.6:
		p.circle(q.x,q.y-r*0.9,r*0.42,c)
	if i<=3 and r>1.8:
		p.circle(q.x-r*0.28,q.y-r*0.34,r*0.36,fr[maxi(0,i-1)])
	if i<6:
		p.glow(q.x,q.y,r*2.4+2.0,c,0.18*k)

static func draw_ps(p,ps,layer: String,fr: Array) -> void:
	var all: Array[Dictionary]=ps.list
	var fires: Array[Dictionary]=[]
	var rest: Array[Dictionary]=[]
	for q in all:
		if q.k==PS.FIRE:
			fires.append(q)
		else:
			rest.append(q)
	if layer!="back":
		for q in fires:
			if q.delay<=0 and (int(q.flag)&PS.BACK)==0:
				fire_ball(p,q,fr)
	ps.list=rest
	ps.draw(p,layer)
	ps.list=all
	if layer=="back":
		for q in fires:
			if q.delay<=0 and (int(q.flag)&PS.BACK)!=0:
				fire_ball(p,q,fr)

static func draft(ps,dt: float,top: float,w: float,k: float) -> void:
	if k<=0:
		return
	for q in ps.list:
		if q.delay>0 or q.k not in [PS.SMOKE,PS.DUST,PS.FIRE,PS.EMBER,PS.VAPOUR] or q.y<top:
			continue
		var dx: float=q.x
		var ax: float=absf(dx)
		var u: float=ax/w
		if u<1:
			var f: float=(1-u*u)*k
			q.vy-=170.0*f*dt
			q.vx-=dx*4.0*f*dt
		if q.y> -12.0 and ax>w*0.4 and ax<130.0:
			q.vx-=signf(dx)*130.0*k*(1.0-ax/130.0)*dt

static func cull(ps,x0: float,y0: float,x1: float,y1: float) -> void:
	for i in range(ps.list.size()-1,-1,-1):
		var q: Dictionary=ps.list[i]
		if q.x<x0 or q.x>x1 or q.y<y0 or q.y>y1:
			ps.list.remove_at(i)

static func scorch(p,hr: Array,t: float,rx0: float,cool: float,fade: float,rows: int=3) -> void:
	var rx: float=rx0*minf(1.0,t/0.08)
	if fade<=0 or rx<=0:
		return
	for y in range(rows):
		for x in range(int(floor(-rx)),int(ceil(rx))+1):
			var dx: float=(x+0.5)/rx
			var dy: float=(y+0.5)/(rows+1.5)
			var d: float=sqrt(dx*dx+dy*dy)
			if d>1:
				continue
			var k: float=M.rand_hash([x*31+y,3])
			var temp: float=pow(clampf(1.0-t/cool,0,1),1.4)*(1.25-d)-k*0.35
			var crack: float=pow(clampf(1.0-t/(cool*2.0),0,1),1.2)*(1.15-d)*0.8 if k>0.88 and d<0.85 else 0.0
			var h: float=maxf(temp,crack)
			if h>0.06:
				var c: int=hr[mini(hr.size()-1,int(floor((1.0-minf(1.0,h))*(hr.size()-1))))]
				p.dot(x,y,c,fade)
				if (x&3)==0 or crack>temp:
					p.glow(x+0.5,y,6,c,0.18*h*fade)
			else:
				p.dot(x,y,SOOT if d<0.5 else SOOT2,(1.0 if d<0.95-k*0.3 else 1.0-d)*fade)

static func rock(p,b: Dictionary,st: Dictionary,fr: Array) -> void:
	var r: float=0.6+b.s*0.75
	var fade: float=minf(1.0,b.life/0.5)
	var lx: float=cos(b.a)*r*0.4
	var ly: float=sin(b.a)*r*0.4
	var heat: float=b.get("heat",0.0)
	p.shade(b.x-r-1,b.y-r-1,b.x+r+1,b.y+r+1,func(x: float,y: float,out: Dictionary) -> void:
		var dx: float=x-b.x
		var dy: float=y-b.y
		var d: float=M.hypot(dx*1.15,dy)
		if d>r+0.9:
			return
		out.a=fade
		if d>r:
			out.c=OUTLINE
			return
		var lit: float=dx*lx+dy*ly
		if heat>0.08:
			var g: float=heat*(1.1-d/(r+0.5))+(heat*0.45 if lit>0.3 else 0.0)
			if g>0.5:
				out.c=fr[1 if g>1 else (2 if g>0.8 else (3 if g>0.62 else 4))]
				return
			if g>0.32:
				out.c=fr[5]
				return
		out.c=st.light if lit< -0.4 else (st.shade if lit>0.6 else st.body)
	)
	if heat>0.05:
		p.glow(b.x,b.y,r*2+3,fr[3],0.32*heat*fade)

static func trail(p,pts: Array,t: float,fr: Array,sm: Array,life: float,w: float,heat: float) -> void:
	var lx: float=NAN
	var ly: float=NAN
	for i in range(pts.size()-1,-1,-1):
		var q: Dictionary=pts[i]
		var age: float=(t-q.t)/life
		if age>=1:
			break
		if not is_nan(lx) and M.hypot(q.x-lx,q.y-ly)<1.6:
			continue
		lx=q.x
		ly=q.y
		var r: float=w*(0.7+age*2.6)
		if age<0.12*heat:
			p.circle(q.x,q.y-age*6,r*0.8,fr[3 if age<0.05 else 5])
		else:
			p.disc(q.x,q.y-age*6,r,sm[mini(sm.size()-1,1+int(floor(age*3)))],0.55*(1-age))

static func dome(p,f: Array,x: float,r: float,k: float) -> void:
	var e: float=1.4/r
	p.shade(x-r-1.5,-r-1.5,x+r+1.5,0.5,func(px: float,py: float,out: Dictionary) -> void:
		var d: float=M.hypot(px-x,py)/r
		if d<=1+e:
			out.c=f[2] if d>1 else ((f[6] if k>0.45 else f[5]) if d>0.8 else ((WHITE if k>0.45 else f[6]) if d>0.5 else (WHITE if k>0.2 else f[6])))
	)

static func glow_dome(p,x: float,y: float,r: float,w: float,c: int,k: float) -> void:
	if k<=0.004 or w<1:
		return
	p.shade(x-r-w,y-r-w,x+r+w,y+0.5,func(px: float,py: float,out: Dictionary) -> void:
		var d: float=absf(M.hypot(px-x,py-y)-r)/w
		if d<1:
			out.l=c
			out.k=(1-d)*(1-d)*k
	)

static func pool(p,x: float,y: float,rx: float,ry: float,c: int,k: float) -> void:
	if k<=0.004 or rx<1 or ry<0.5:
		return
	p.shade(x-rx,y-ry,x+rx,y+ry,func(px: float,py: float,out: Dictionary) -> void:
		var dx: float=(px-x)/rx
		var dy: float=(py-y)/ry
		var d: float=dx*dx+dy*dy
		if d<1:
			var f: float=1-sqrt(d)
			out.l=c
			out.k=f*f*k
	)

static func lobe(p,x: float,y: float,r: float,fr: Array,sm: Array,fire: float,glow: float,a: float,z: float=0,dark: int=0,style: int=0) -> void:
	if r<0.7 or a<=0.01:
		return
	var n: int=fr.size()
	var m: int=sm.size()
	var back: int=1 if z< -0.35 else 0
	var rim: float=1-minf(0.35,1.6/r)
	var seam: float=1-minf(0.3,1.3/r)
	var soft: float=0.55+0.4*(1-minf(1,a))
	var D: Callable=func(i: int): return sm[mini(m-1,i+back+dark)]
	var pixel: Callable=func(lx: float,ly: float,sx: int,sy: int) -> void:
		var dx: float=(lx-x)/r
		var dy: float=(ly-y)/r
		var d2: float=dx*dx+dy*dy
		if d2>1:
			return
		var d: float=sqrt(d2)
		var nz: float=sqrt(1-d2)
		var sky: float=-0.5*dx-0.66*dy+0.56*nz
		var v: float=fire*(1.32-0.78*d)+0.14*sky*fire
		var c: int=0
		var k: float=0
		var solid: bool=false
		if v>0.44:
			var i: int=mini(n-3,maxi(0,int(floor((1.3-v)*(n-1)*0.78))))
			if d>seam:
				i=mini(6,maxi(4,i+2))
			elif d>seam-0.22:
				i=mini(n-3,i+1)
			c=fr[i]
			k=0.05*fire
			solid=true
		elif style!=0:
			var lam: float=-0.42*dx-0.78*dy+0.46*nz
			if lam>0.66 and d>0.4:
				c=D.call(0)
			elif lam>0.16:
				c=D.call(1)
			elif lam> -0.3:
				c=D.call(2)
			else:
				c=D.call(4 if lam< -0.64 else 3)
				var g: float=glow*(0.6+0.4*dy)
				if g>0.55:
					c=fr[5 if g>0.8 else 6]
					k=0.08*g
				elif g>0.34:
					c=PAL.mix(c,fr[6],0.6)
				elif g>0.16:
					c=PAL.mix(c,fr[7],0.45)
		else:
			var g: float=glow*(0.82*dy+0.3*nz)
			if g>0.45:
				c=fr[4 if g>0.66 else 5]
				k=0.1*glow
			elif g>0.3:
				c=fr[6]
			elif g>0.2:
				c=fr[7]
			else:
				var s: float=sky*0.5+0.5
				c=D.call(0 if s>0.8 else (1 if s>0.62 else (2 if s>0.42 else (3 if s>0.22 else 4))))
		p.blend_px(sx,sy,c,a if solid or d<=rim else a*soft)
		if k>0:
			p.add(sx,sy,c,k)
	if p.sn!=0 or p.cs!=1:
		p.each(x-r,y-r,x+r,y+r,pixel)
		return
	var ax: float=p.tx+(x-r)*p.mirror
	var bx: float=p.tx+(x+r)*p.mirror
	var sx0: int=maxi(p.ox,int(floor(minf(ax,bx))))
	var sx1: int=mini(p.ox+p.width-1,int(ceil(maxf(ax,bx))))
	var sy0: int=maxi(p.oy,int(floor(p.ty+y-r)))
	var sy1: int=mini(p.oy+p.height-1,int(ceil(p.ty+y+r)))
	for sy in range(sy0,sy1+1):
		var ly: float=sy+0.5-p.ty
		var q: float=(ly-y)/r
		if q*q>=1:
			continue
		var hw: float=r*sqrt(1-q*q)
		var cx: float=p.tx+x*p.mirror
		for sx in range(maxi(sx0,int(floor(cx-hw-0.5))),mini(sx1,int(ceil(cx+hw)))+1):
			pixel.call((sx+0.5-p.tx)*p.mirror,ly,sx,sy)

class Plume:
	var o: Dictionary
	var t: float=0
	var roll: float=0
	var lobes: Array[Dictionary]=[]
	var draw_lobe: Callable
	func _init(rng,options: Dictionary,lobe_draw: Callable):
		draw_lobe=lobe_draw
		assert(draw_lobe.is_valid())
		o={"x":0.0,"y":-20.0,"rise":100.0,"tau":1.2,"drift":4.0,"tube":[8,20],"ring":[1,18],"grow":0.9,"n":40,"size":[5,10],"swell":0.5,"spin":2.4,"spinTau":1.6,"heat":1.15,"cool":0.45,"under":0.5,"tilt":0.2,"squash":0.7,"fade":[4,6],"glow":1.0,"spread":10.0,"style":0,"inner":false,"hollow":false}
		o.merge(options,true)
		for i in range(o.n):
			lobes.append({"th":TAU*fmod(i*0.618034+rng.between(-0.08,0.08),1.0),"ph":TAU*(i+rng.between(-0.35,0.35))/o.n,"j":rng.between(-0.55,0.12),"s":rng.between(o.size[0],o.size[1]),"h":rng.between(-0.22,0.08),"dx":rng.between(-1,1),"dy":rng.between(-1,0.4),"f":rng.between(-0.9,0.5),"gv":rng.between(0.55,1.15)})
	func shape() -> Dictionary:
		var u: float=maxf(0,t)
		var g: float=1-exp(-u/o.grow)
		return {"x":o.x,"y":o.y-o.rise*(1-exp(-u/o.tau))-o.drift*u,"tube":o.tube[0]+(o.tube[1]-o.tube[0])*g,"ring":o.ring[0]+(o.ring[1]-o.ring[0])*g,"g":g}
	func hot() -> float:
		return clampf(o.heat-o.cool*t+0.3,0,1)
	func update(dt: float) -> void:
		t+=dt
		roll+=o.spin*(0.12+0.88*exp(-t/o.spinTau))*dt
	func draw(p,fr: Array,sm: Array) -> void:
		if t>=o.fade[1]+0.5:
			return
		var s: Dictionary=shape()
		var base: float=o.heat-o.cool*t
		var span: float=s.ring+s.tube
		if span==0:
			span=1
		var age: float=clampf(t/o.fade[1],0,1)
		var list: Array[Dictionary]=[]
		for q in lobes:
			var fade: float=1-M.smooth(o.fade[0]+q.f,o.fade[1]+q.f*0.5,t)
			var loose: float=pow(M.smooth(o.fade[0]-1.8+q.f,o.fade[1],t),1.5)*o.spread
			if fade<=0:
				continue
			var th: float=q.th-roll
			var rt: float=s.tube*(1+q.j)
			var rho: float=s.ring+rt*cos(th)
			var up: float=sin(th)
			var x: float=rho*cos(q.ph)
			var z: float=rho*sin(q.ph)
			var heat: float=base+q.h-0.18*maxf(0,cos(th))*clampf(t*2,0,1)+o.under*maxf(0,-up)*clampf(base+0.6,0,1)
			var r: float=q.s*(0.5+0.5*s.g)*(1+o.swell*clampf(1-heat,0,1))*(1+0.35*(1-fade))
			list.append({"x":s.x+x+q.dx*loose,"y":s.y-rt*up*o.squash+z*o.tilt+q.dy*loose,"z":z/span,"up":up,"heat":heat,"q":q,"fade":fade,"r":r,"d":M.hypot(x,z)/span,"c":1-minf(1,absf(x)/span),"index":list.size()})
		list.sort_custom(func(a: Dictionary,b: Dictionary): return a.z<b.z if a.z!=b.z else a.index<b.index)
		var ember: float=clampf((base+1)/1.1,0,1)
		for e in list:
			var fire: float=clampf((e.heat-0.2)/0.75,0,1)
			var glow: float=clampf((base+0.45)/0.85,0,1)*o.glow*(0.4+0.35*maxf(0,-e.up)+0.4*e.c)*e.q.gv
			if o.inner:
				glow=ember*clampf((0.3+1.15*ember-e.d)/0.45,0,1)*(0.45+0.55*maxf(0,-e.up))*e.q.gv*o.glow
			draw_lobe.call(p,e.x,e.y,e.r,fr,sm,fire,glow,e.fade*(0.82+0.18*fire),e.z,(1 if age>0.72 else 0)+(1 if o.hollow and e.up< -0.35 else 0),o.style)
			if fire>0.25:
				p.glow(e.x,e.y,e.r*1.25+2,fr[2],0.07*fire)
		if hot()>0:
			p.glow(s.x,s.y,span*1.8+14,fr[3],0.32*hot()*o.glow)
		if o.inner and ember>0.05:
			p.glow(s.x,s.y+s.tube*0.3,span*(0.5+0.7*ember)+8,fr[4],0.22*ember*ember)

class Column:
	var rng
	var o: Dictionary
	var t: float=0
	var acc: float=0
	var lobes: Array[Dictionary]=[]
	var draw_lobe: Callable
	func _init(r,options: Dictionary,lobe_draw: Callable):
		rng=r
		draw_lobe=lobe_draw
		assert(draw_lobe.is_valid())
		o={"w":7.0,"foot":16.0,"speed":70.0,"size":[5,8],"n":18,"sway":2.5,"style":0}
		o.merge(options,true)
	func update(dt: float,top: float,feed: float) -> void:
		var length: float=maxf(10,-top)
		t+=dt
		if feed>0:
			acc+=dt*feed*o.n*(o.speed/length)
			while acc>1:
				lobes.append({"y":-1.0,"x":rng.between(-1,1),"s":rng.between(o.size[0],o.size[1]),"ph":rng.between(0,TAU),"a":0.0,"v":rng.between(0.8,1.2)})
				acc-=1
		for i in range(lobes.size()-1,-1,-1):
			var b: Dictionary=lobes[i]
			var u: float=clampf(-b.y/length,0,1)
			b.y-=o.speed*b.v*(0.45+0.55*minf(1,-b.y/24))*dt
			b.a=minf(1,b.a+dt*4)
			if b.y<top:
				lobes.remove_at(i)
			elif feed<=0:
				b.a-=dt*(2-u)
				if b.a<=0:
					lobes.remove_at(i)
	func draw(p,top: float,fr: Array,sm: Array,fire: float,glow: float) -> void:
		var length: float=maxf(10,-top)
		var list: Array[Dictionary]=lobes.duplicate()
		list.sort_custom(func(a: Dictionary,b: Dictionary): return a.y<b.y)
		for b in list:
			var u: float=clampf(-b.y/length,0,1)
			var foot: float=pow(1-u,4)
			var w: float=o.w+o.foot*foot
			var x: float=b.x*w*0.45+sin(t*1.7+b.ph+u*3)*o.sway*u
			var r: float=b.s*(0.75+0.5*foot+0.35*u)*minf(1,b.a*1.5)
			var end: float=1-M.smooth(0.85,1,u)
			draw_lobe.call(p,x,b.y-r*0.3*foot,r,fr,sm,clampf(fire*(1.1-u*0.9),0,1),glow*M.smooth(0.55,1,u),minf(1,b.a)*end*0.9,0,0 if u>0.5 else 1,o.style)
