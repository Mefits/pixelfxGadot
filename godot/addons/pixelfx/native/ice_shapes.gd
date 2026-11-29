extends RefCounted
## Frost Nova floor and charge geometry, original PixelFX frost-nova.js (MIT).
## Reuse the actual core/sim.js crystal, band and flare ports in sim_shapes.gd.
const M=preload("res://addons/pixelfx/native/math.gd")
const WHITE: int=0xffffffff

static func frost(p,c: Array,x0: float,x1: float,reach: float,a: float,edge: float) -> void:
	for x in range(int(floor(x0)),int(ceil(x1))+1):
		var d: float=absf(x+0.5)
		var q: float=d/reach
		var k: float=clampf((a*1.15-q)/0.15,0.0,1.0)
		if k<=0.0:
			continue
		var h: float=M.rand_hash([x,17])
		var fresh: bool=edge>0.0 and d>edge-3.0
		var tuft: int=int(floor((1.0+M.rand_hash([x,5])*3.0)*(1.0-q*0.6)+0.5)) if h<0.45 else 0
		var depth: float=(4.0+M.rand_hash([x,11])*4.0)*(1.0-q*0.5)
		p.dot(x,0,WHITE if fresh or h<0.25 else c[6],k)
		for j in range(1,tuft+1):
			p.dot(x,-j,WHITE if j==tuft else c[5],k)
		if tuft>1 and M.rand_hash([x,9])<0.5:
			p.dot(x+(-1 if M.rand_hash([x,3])<0.5 else 1),-tuft+1,c[6],k)
		for j in range(1,int(floor(depth))+1):
			var v: float=j/depth
			var col: int=WHITE if M.rand_hash([x*31+j,7])<0.06 else (c[6] if v<0.25 else (c[5] if v<0.55 else c[4]))
			p.dot(x,j,col,k*(1.1-v)*(1.3 if fresh else 1.0))

static func snowflake(p,c: Array,x: float,y: float,length: float,spin: float,k: float) -> void:
	if length<0.8:
		return
	for i in range(6):
		var a: float=spin+(i*TAU)/6.0
		var ca: float=cos(a)
		var sa: float=sin(a)
		var d: float=0.0
		while d<=length:
			p.dot(x+ca*d,y+sa*d,WHITE if d<length*0.4 else c[6],k+0.2)
			d+=0.5
		if length>3.0:
			for s in [-1,1]:
				var bx: float=x+ca*length*0.6
				var by: float=y+sa*length*0.6
				var ba: float=a+s*0.9
				d=0.0
				while d<=length*0.35:
					p.dot(bx+cos(ba)*d,by+sin(ba)*d,c[5],k)
					d+=0.5
	p.px(x,y,WHITE)
	p.glow(x,y,10.0+length*3.0,c[5],0.35+0.5*k)
