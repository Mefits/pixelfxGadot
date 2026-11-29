extends RefCounted
## Effect-local geometry from the original explosions/small-explosion.js (MIT).
## Scorch and ring dots can be recorded by Batch; rock shading deliberately uses Painter.shade.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const M=preload("res://addons/pixelfx/native/math.gd")
const WHITE: int=0xffffffff
const SOOT: int=0xff120a0d
const SOOT2: int=0xff1d1217
const OUTLINE: int=0xff22141a

static func stone(c: int) -> Dictionary:
	return {
		"light":PAL.mix(PAL.scale_color(c,1.35),WHITE,0.08),
		"body":c,
		"shade":PAL.scale_color(c,0.64),
		"dust":PAL.mix(PAL.scale_color(c,1.2),PAL.rgb(150,140,150),0.3)
	}

static func scorch(p,F: Array,t: float,rx0: float,cool: float,fade: float) -> void:
	if fade<=0.0:
		return
	var rx: float=rx0*minf(1.0,t/0.08)
	if rx<=0.0:
		return
	var heat: Array=F.duplicate()
	heat.reverse()
	for y in range(3):
		for x in range(int(floor(-rx)),int(ceil(rx))+1):
			var dx: float=(x+0.5)/rx
			var dy: float=(y+0.5)/4.0
			var d: float=sqrt(dx*dx+dy*dy)
			if d>1.0:
				continue
			var noise: float=M.rand_hash([x*31+y,3])
			var temp: float=pow(clampf(1.0-t/cool,0.0,1.0),1.4)*(1.25-d)-noise*0.35
			if temp>0.06:
				var idx: int=mini(heat.size()-1,int(floor((1.0-minf(1.0,temp))*(heat.size()-1))))
				var c: int=heat[idx]
				p.dot(x,y,c,fade)
				if posmod(x,4)==0:
					p.glow(x+0.5,y,6.0,c,0.18*temp*fade)
			else:
				var a: float=1.0 if d<0.95-noise*0.3 else 1.0-d
				p.dot(x,y,SOOT if d<0.5 else SOOT2,a*fade)

static func rock(p,b: Dictionary,st: Dictionary) -> void:
	var r: float=0.6+float(b["s"])*0.75
	var fade: float=minf(1.0,float(b["life"])/0.5)
	var lx: float=cos(float(b["a"]))*r*0.4
	var ly: float=sin(float(b["a"]))*r*0.4
	p.shade(float(b["x"])-r-1.0,float(b["y"])-r-1.0,float(b["x"])+r+1.0,float(b["y"])+r+1.0,func(x: float,y: float,out: Dictionary) -> void:
		var dx: float=x-float(b["x"])
		var dy: float=y-float(b["y"])
		var d: float=sqrt(pow(dx*1.15,2.0)+dy*dy)
		if d>r+0.9:
			return
		var lit: float=dx*lx+dy*ly
		out.c=OUTLINE if d>r else (st.light if lit< -0.4 else (st.shade if lit>0.6 else st.body))
		out.a=fade
	)
