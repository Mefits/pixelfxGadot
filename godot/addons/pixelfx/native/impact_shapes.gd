extends RefCounted
## Reusable impact geometry distilled from original PixelFX impacts/_lib.js.
## These are geometric recipes, not sprites: direction, taper, breakup and dither
## remain live parameters so native effects can author new impacts from the same ideas.
## Geometry is adapted from PixelFX impacts/_lib.js and Sprite Fusion's open-source
## impact recipe (MIT, Copyright (c) 2026 Hugo Duprez). See LICENSE-PixelFX.txt.
const TAU_VALUE: float = PI * 2.0

static func spikes(rng, count: int, aim: float, length: Array=[7.0,10.0], width: Array=[1.5,2.1], forward: float=1.8, backward: float=0.6, jag: float=1.0, jitter: float=0.18) -> Array:
	var out: Array=[]
	for i in range(count):
		var angle: float=aim+float(i)/float(count)*TAU_VALUE+rng.between(-jitter,jitter)
		var facing: float=cos(angle-aim)
		var tooth: float=1.0 if i%2==0 else jag
		var span: float=rng.between(float(length[0]),float(length[1]))*(1.0+forward*pow(maxf(0.0,facing),3.0)+backward*pow(maxf(0.0,-facing),3.0))*tooth
		var half_width: float=rng.between(float(width[0]),float(width[1]))*(1.0 if i%2==0 else sqrt(jag))
		out.append({"a":angle,"len":span,"w":half_width})
	return out

static func star(p,x: float,y: float,list: Array,scale: float,thickness: float,colors: Array,alpha: float=1.0,heart: float=2.4) -> void:
	# Three nested passes produce a dark/colored rim, a brighter body and a short hot core.
	for pass_index in range(3):
		for spike in list:
			var ca: float=cos(float(spike["a"]))
			var sa: float=sin(float(spike["a"]))
			var length: float=float(spike["len"])*scale
			var d: float=0.0
			while d<=length:
				if pass_index==2 and d>length*0.55:
					break
				var taper: float=float(spike["w"])*thickness*(1.0-d/length)*minf(1.0,0.5+d/3.0)
				var half_width: float=taper+0.8 if pass_index==0 else (taper if pass_index==1 else taper*0.45)
				var color: int=int(colors[0]) if pass_index==0 else (int(colors[2]) if pass_index==1 and d<length*0.35 else (int(colors[1]) if pass_index==1 else int(colors[3])))
				var o: float=-half_width
				while o<=half_width:
					p.dot(x+ca*d-sa*o,y+sa*d+ca*o,color,alpha)
					o+=0.5
				d+=0.5
	var radius: float=heart*scale*sqrt(thickness)
	p.circle(x,y,radius+0.8,int(colors[2]),alpha)
	p.circle(x,y,radius,int(colors[3]),alpha)

static func broken_ring(p,x: float,y: float,radius: float,thickness: float,segs: Array,breakup: float,color_outer: int,color_inner: int=-1,alpha: float=1.0,scale_y: float=1.0,max_y: float=INF) -> void:
	if radius<=0.0 or alpha<=0.0 or segs.is_empty():
		return
	var full: float=TAU_VALUE/float(segs.size())
	for segment in segs:
		var span: float=full*(1.0-float(segment["gap"])*breakup)+0.02
		var ring_radius: float=radius*(1.0+float(segment["dr"])*breakup)
		var samples: int=maxi(4,int(ceil(ring_radius*span*1.8)))
		for j in range(samples+1):
			var u: float=float(j)/float(samples)
			var angle: float=float(segment["a"])+(u-0.5)*span
			var width: float=maxf(0.5,thickness*float(segment.get("w",1.0))*(1.0-breakup*pow(absf(2.0*u-1.0),1.6)))
			var ca: float=cos(angle)
			var sa: float=sin(angle)
			var o: float=-width/2.0
			while o<=width/2.0+0.01:
				if y+sa*(ring_radius+o)*scale_y<max_y:
					p.dot(x+ca*(ring_radius+o),y+sa*(ring_radius+o)*scale_y,color_outer if o>-0.26 or color_inner<0 else color_inner,alpha)
				o+=0.5
