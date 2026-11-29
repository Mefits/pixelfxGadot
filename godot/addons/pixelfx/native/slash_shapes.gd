extends RefCounted
## Reusable authored slash geometry, derived from the upstream PixelFX melee helper.
## MIT source attribution is retained in the effect and LICENSE-PixelFX.txt.
const MATH=preload("res://addons/pixelfx/native/math.gd")

static func on_arc(s: Dictionary,radius: float,angle: float) -> Array:
	var lx: float=cos(angle)*radius
	var ly: float=sin(angle)*radius*s.sy
	var c: float=cos(s.rot)
	var n: float=sin(s.rot)
	return [s.cx+lx*c-ly*n,s.cy+lx*n+ly*c]

static func tip_of(s: Dictionary) -> Dictionary:
	var a: float=s.a1
	var p: Array=on_arc(s,s.R-s.W*0.3,a)
	var q: Array=on_arc(s,s.R-s.W*0.3,a+signf(s.a1-s.a0)*0.05)
	var dx: float=q[0]-p[0]
	var dy: float=q[1]-p[1]
	var length: float=MATH.hypot(dx,dy)
	if length==0.0:
		length=1.0
	return {"x":p[0],"y":p[1],"dx":dx/length,"dy":dy/length}

static func draw_crescent(p,s: Dictionary,angle_start: float,length: float,width: float,age: float) -> void:
	if absf(length)<0.02 or width<0.3:
		return
	var span: float=absf(length)
	var direction: float=signf(length)
	var ramp: Array=s.ramp
	p.crescent(s.cx,s.cy,s.R,width,angle_start,span,direction,age,s.sy,s.rot,ramp)
	var step: float=0.3
	var u: float=0.0
	while u<=span:
		var point: Array=on_arc(s,s.R-width*0.4,angle_start+direction*u)
		p.glow(point[0],point[1],5.0+width,ramp[ramp.size()-3],0.22*(1.0-age)*(u/span))
		u+=step

static func draw_slash(p,s: Dictionary,t: float) -> void:
	var u: float=t-s.t0
	if u<0.0:
		return
	var span: float=s.a1-s.a0
	var head: float=MATH.easing("outExpo",clampf(u/s.sweep,0.0,1.0))
	var tail: float=MATH.smooth(s.sweep+s.hold,s.sweep+s.hold+s.trail,u)
	var age: float=clampf(u/(s.sweep+s.hold+s.trail),0.0,1.0)
	if tail<1.0:
		draw_crescent(p,s,s.a0+span*tail,span*(head-tail),s.W*(1.0-tail*0.55),age)
	var thickness: float=0.7*(1.0-clampf((u-s.sweep-s.hold)/(s.trail+0.2),0.0,1.0))
	if tail>0.02 and thickness>0.0:
		var step: float=0.6/(absf(span)*s.R)
		var k: float=0.0
		while k<=tail:
			var point: Array=on_arc(s,s.R-0.5,s.a0+span*k)
			p.dot(point[0],point[1],s.ramp[1],thickness*(0.4+0.6*k))
			k+=step
