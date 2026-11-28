extends RefCounted
## Shared local-space dither and analytic mote drawing from arcane/_lib.js.
## MIT PixelFX (Patch, Hugo Duprez); adapted upstream from Sprite Fusion energy.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const BAYER=[0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]

static func bayer(x: float,y: float) -> float:
	return (float(BAYER[((int(floor(y))&3)<<2)|(int(floor(x))&3)])+0.5)/16.0

static func tone(ramp: Array,intensity: float,x: float,y: float,lo: float=0.06,sharp: float=0.0) -> int:
	var b: float=bayer(x,y)
	if lo>0.0 and intensity<lo and b>intensity/lo:
		return 0
	var n: int=ramp.size()-1
	var f: float=clampf(intensity,0,1)*n
	var i: int=int(floor(f))
	var q: float=clampf((f-i-0.5)/(1-sharp)+0.5,0,1) if sharp>0 and sharp<1 else f-i
	if q>b:
		i=mini(n,i+1)
	return int(ramp[i])

static func mote(p,x: float,y: float,vx: float,vy: float,c: int,size: float=1.0,k: float=1.0,glow: float=0.4) -> void:
	var sp: float=sqrt(vx*vx+vy*vy)
	if sp==0:
		sp=1.0
	var ux: float=vx/sp
	var uy: float=vy/sp
	var length: float=minf(16,0.5+sp*0.026)*size
	var a: float=k/0.35 if k<0.35 else 1.0
	if length>1.2:
		p.line(x-ux*length,y-uy*length,x-ux*length*0.35,y-uy*length*0.35,PAL.scale_color(c,0.55),a)
	p.line(x-ux*length*0.4,y-uy*length*0.4,x,y,c,a)
	if glow>0.0:
		p.glow(x,y,2.5+size,c,glow*k)
