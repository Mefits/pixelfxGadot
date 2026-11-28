extends RefCounted
## Shared reference raster recipes for soft volumes and faceted debris.
## PixelFX MIT (Patch / Hugo Duprez); rock/stone derived from impacts/_lib.js,
## Sprite Fusion explosion (https://www.spritefusion.com/pixel-art-vfx/explosion).
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const WHITE: int=0xffffffff

## The same quadratic radial alpha profile used by dust, vapour and smoke.
## Use the Painter's actual transformed pixel centres, not local-space stamps.
static func soft_disc(p,cx: float,cy: float,r: float,c: int,a: float,falloff: float=1.0) -> void:
	if p.has_method("disc_profile"):
		p.disc_profile(cx,cy,r,c,a,falloff)
		return
	if r<0.5:
		p.blend(cx,cy,c,a)
		return
	var bounds: Rect2i=p._bounds(cx-r,cy-r,cx+r,cy+r)
	for sy in range(bounds.position.y,bounds.end.y):
		for sx in range(bounds.position.x,bounds.end.x):
			var dx: float=p.from_x(sx+0.5,sy+0.5)-cx
			var dy: float=p.from_y(sx+0.5,sy+0.5)-cy
			var d2: float=dx*dx+dy*dy
			if d2<=r*r:
				var d: float=sqrt(d2)/r
				p.blend_px(sx,sy,c,a*(1.0-d*d*falloff))

static func stone(c: int) -> Dictionary:
	return {"light":PAL.mix(PAL.scale_color(c,1.35),WHITE,0.08),"body":c,
		"shade":PAL.scale_color(c,0.64),"dust":PAL.mix(PAL.scale_color(c,1.2),PAL.rgb(150,140,150),0.3),
		"lip":PAL.mix(PAL.scale_color(c,1.55),WHITE,0.12)}

static func rock_shape(rng,n: int=6) -> Array:
	var radii: Array=[]
	for i in range(n):
		radii.append(rng.between(0.7,1.12))
	return radii

## Shaded rotating faceted silhouette. Radius is interpolated between seeded
## vertices exactly as the original; light direction stays in effect space.
static func rock(p,b: Dictionary,st: Dictionary) -> void:
	var r: float=0.75+float(b["s"])*0.8
	var n: int=b["pts"].size()
	var fade: float=minf(1.0,float(b["life"])/0.5)
	var ca: float=cos(b["a"])
	var sa: float=sin(b["a"])
	var cx: float=b["x"]
	var cy: float=b["y"]
	var bounds: Rect2i=p._bounds(cx-r-2,cy-r-2,cx+r+2,cy+r+2)
	var outline: int=PAL.from_hex("#1a1422")
	var light_angle: float=atan2(-1.0,-1.0)
	for sy in range(bounds.position.y,bounds.end.y):
		for sx in range(bounds.position.x,bounds.end.x):
			var dx: float=p.from_x(sx+0.5,sy+0.5)-cx
			var dy: float=p.from_y(sx+0.5,sy+0.5)-cy
			var u: float=dx*ca+dy*sa
			var v: float=-dx*sa+dy*ca
			var d: float=sqrt(u*u+v*v)
			var angle: float=atan2(v,u)
			if angle<0.0:
				angle+=TAU
			var f: float=(angle/TAU)*n
			var i: int=int(floor(f))%n
			var w: float=f-floor(f)
			var edge: float=r*(float(b["pts"][i])*(1-w)+float(b["pts"][(i+1)%n])*w)
			if d>edge+0.85:
				continue
			var col: int=outline
			if d<=edge:
				var lit: float=cos(((i+0.5)/n)*TAU+float(b["a"])-light_angle)
				col=st["light"] if lit>0.55 else st["body"]
				if d>=edge*0.42:
					col=st["light"] if lit>0.35 else (st["shade"] if lit< -0.4 else st["body"])
			p.put(sx,sy,col,fade)

## Organic hot blob: polar radius modulated by two harmonics. Discrete radial
## ramps retain the original first/second flash silhouette.
static func hot_blob(p,cx: float,cy: float,radius: float,phase: float,second: bool,ramp: Array) -> void:
	var b: float=radius*1.4
	var bounds: Rect2i=p._bounds(cx-b,cy-b,cx+b,cy+b)
	for sy in range(bounds.position.y,bounds.end.y):
		for sx in range(bounds.position.x,bounds.end.x):
			var dx: float=p.from_x(sx+0.5,sy+0.5)-cx
			var dy: float=(p.from_y(sx+0.5,sy+0.5)-cy)*(1.25 if second else 1.1)
			var d: float=sqrt(dx*dx+dy*dy)
			var a: float=atan2(dy,dx)
			var ph: float=phase+(0.6 if second else 0.0)
			var ro: float=radius*(1.0+0.15*sin(5.0*a+ph)+0.08*sin(9.0*a+ph*2.3))
			if d>ro:
				continue
			var q: float=d/ro
			var col: int
			if second:
				col=WHITE if q<0.3 else (ramp[5] if q<0.72 else (ramp[4] if q<0.9 else ramp[3]))
			else:
				col=WHITE if q<0.55 else (ramp[5] if q<0.86 else ramp[4])
			p.put(sx,sy,col)
