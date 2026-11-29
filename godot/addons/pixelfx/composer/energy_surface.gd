extends RefCounted
const Pal = preload("../native/palette.gd")
const Ribbon = preload("folded_ribbon.gd")

# Every surface uses presentation-space anchors and an explicit sample time.
static func ribbon(p, a: Vector2, b: Vector2, bend: float, width: float, phase: float, twists: float, colors: PackedInt64Array) -> void:
	var delta := b-a
	var normal := delta.normalized().orthogonal()
	var knots := PackedVector2Array([a, a+delta*.32+normal*bend, a+delta*.68-normal*bend*.74, b])
	Ribbon.draw(p, knots, width, phase, twists, colors, 24)
	# A traveling crest follows the actual folded surface. Its cold wake and
	# short hot edge move at different rates along the same curved path.
	var previous := a
	for i in range(25):
		var u := i/24.
		var at := a.bezier_interpolate(knots[1],knots[2],b,u)
		var n := a.bezier_derivative(knots[1],knots[2],b,u).normalized().orthogonal()
		at+=n*width*.42*sin(PI*u)*cos(phase+TAU*twists*u)
		var crest := pow(maxf(0.,cos(TAU*u-phase)),4.)
		if i and crest>.06:
			p.line(previous.x,previous.y,at.x,at.y,Pal.mix(colors[1],colors[2],crest),.45+.55*crest)
		if crest>.86 and i%3==0:p.glow(at.x,at.y,3.5,colors[1],.23*crest)
		previous=at

static func facet(p, a: Vector2, b: Vector2, base: float, tip: float, colors: PackedInt64Array) -> void:
	var n := (b-a).normalized().orthogonal()
	var ridge := b-n*tip*.28
	p.poly([a+n*base,b+n*tip,ridge,a-n*base*.28],colors[1])
	p.poly([a-n*base*.28,ridge,b-n*tip,a-n*base],colors[0])
	p.line(a.x-n.x*base*.28,a.y-n.y*base*.28,ridge.x,ridge.y,colors[2],.82)

# Ring cross-sections carry a broad transparent interior and a faceted skin.
static func membrane(p, center: Vector2, size: float, phase: float, lobes: int, flow: float, colors: PackedInt64Array) -> void:
	var previous_outer := Vector2.ZERO
	var previous_inner := Vector2.ZERO
	for i in range(65):
		var a := TAU*i/64.
		var curl := sin(a*lobes-phase)+.38*sin(a*(lobes+2)+phase*2.)
		var radial := Vector2(cos(a),sin(a))
		var outer := center+radial*Vector2(.72,1.1)*size*(1.+flow*.14*curl)
		outer.y -= size*flow*.37*pow(maxf(0.,-sin(a)),2.)*maxf(0.,curl)
		var inner := center+radial*Vector2(.72,1.1)*size*(.69+.09*sin(a*3.+phase))
		if i:
			var facing := .5+.5*cos(a*2.-phase+curl)
			p.poly([previous_outer,outer,inner,previous_inner],Pal.mix(colors[0],colors[1],facing),.42+.39*facing)
			var heat := pow(maxf(0.,cos(a*3.-phase*2.)),6.)
			var lip := inner.lerp(outer,.61)
			if heat>.32:
				p.line(inner.x,inner.y,lip.x,lip.y,colors[2],heat*.80)
				if i%4==0:p.glow(lip.x,lip.y,4.5,colors[1],heat*.29)
			if facing>.53:p.line(previous_outer.x,previous_outer.y,outer.x,outer.y,colors[2],facing)
		previous_outer=outer
		previous_inner=inner


static func draw(p, l: Dictionary, origin: Vector2, target: Vector2, motion: Vector2, u: float, size: float, color: int, seed_value: int, contact: Dictionary) -> void:
	var colors := PackedInt64Array([Pal.mix(color,Pal.from_hex("#19132d"),.7),color,Pal.mix(color,Pal.from_hex("#fff5d6"),.77)])
	var phase := TAU*u*maxi(1,roundi(l.speed/32.))+float(seed_value%64)*.098
	var axis := Vector2.from_angle(deg_to_rad(l.angle))
	var radius := maxf(.1,size)
	var side := axis.orthogonal()
	var middle := Vector2(contact.get("center",origin.lerp(target,.5)))
	match l.type:
		"membrane":
			membrane(p,origin-motion.limit_length(7.),radius,phase,clampi(l.count,2,12),l.spread/180.,colors)
		"orbit_fold":
			for i in range(3):
				var a := phase+TAU*i/3.
				var c := origin+Vector2(sin(a)*radius*.17,cos(a)*radius*.62)
				ribbon(p,c+Vector2(-radius*.85,5),c+Vector2(radius*.85,-8),radius*.78*sin(a),radius*.14,phase+i,.75,colors)
		"flow_fold","front_fold":
			var goal := target
			var width := radius
			if l.type=="front_fold":
				goal=origin.lerp(origin.lerp(target,.5),smoothstep(.02,.34,u))
				goal+=side*sin(phase)*float(contact.get("force",0.))*4.
				width*=.65+float(contact.get("force",0.))*.8
			var count := clampi(l.count,1,6)
			for i in range(count):
				var k := float(i)/maxi(count-1,1)-.5
				var tip := goal+side*k*width*(2.+sin(phase+i))
				ribbon(p,origin,tip,width*(2.*sin(phase+i)+k*3.),width*(.68 if i==0 else .36),phase+i,1.25,colors)
		"crystal_blade":
			var growth := smoothstep(.03,.34,u)
			var swing := smoothstep(.48,.68,u)
			var direction := axis.rotated(-1.35+swing*2.45)
			var across := direction.orthogonal()
			var grip := origin+direction*7.
			var edge := grip+direction*radius*growth
			var split := grip.lerp(edge,.70)
			var displace := smoothstep(.78,1.,u)*radius
			var flash := exp(-pow((u-.60)/.055,2.))
			if flash>.025:p.glow(edge.x,edge.y,4.+flash*8.,colors[2],flash*.82)
			facet(p,origin-direction*5.,grip,2.,2.,colors)
			facet(p,grip-across*9.*growth,grip+across*9.*growth,1.,2.,colors)
			facet(p,grip,split+across*displace*.2,2.,radius*.15*growth,colors)
			facet(p,split+across*displace*.45,edge+direction*displace*.5,radius*.15*growth,.2,colors)
			for i in range(1,6):
				var vein := grip.lerp(split,(i+.4)/6.)+across*displace*.2
				var scale0 := growth*(2.+i*.6)
				facet(p,vein-direction*scale0,vein+across*scale0,1.,.25,colors)
			if swing>0. and swing<1.:
				var old := grip+axis.rotated(-1.35+maxf(0.,swing-.36)*2.45)*radius
				ribbon(p,old,edge,radius*.22,radius*.14,phase,.48,colors)
		"spirit_hand":
			var reach := smoothstep(.48,.64,u)-.35*smoothstep(.75,.98,u)
			var material := smoothstep(0.,.22,u)
			var direction := axis.rotated(-.55*sin(PI*smoothstep(.29,.52,u)))
			var normal := direction.orthogonal()
			var palm := origin+direction*radius*(.4+.7*reach)*material
			var wrist := palm-direction*radius*.33
			var elbow := origin.lerp(wrist,.48)+normal*radius*(.18+.23*sin(PI*u))*(1.-reach)
			facet(p,origin,elbow,radius*.105,radius*.15,colors)
			facet(p,elbow,wrist,radius*.16,radius*.095,colors)
			facet(p,wrist,palm,radius*.13,radius*.22,colors)
			var curl := smoothstep(.26,.49,u)
			for i in range(5):
				var lane := (i-1.5)/3.
				var root := palm+normal*lane*radius*.60
				var bone := direction.rotated((lane*1.36 if i<4 else 1.63)*(1.-.6*curl))
				var length := radius*(.32-.034*absf(i-1.))*material
				var joint := root+bone*length
				var tip := joint+bone.rotated(-1.99*curl)*length*.83
				facet(p,root,joint,radius*.052,radius*.045,colors)
				facet(p,joint,tip,radius*.045,radius*.019,colors)
				p.circle(joint.x,joint.y,maxf(.85,radius*.031),colors[2],.84)
		"lens_core":
			var opening := smoothstep(.02,.34,u)*(1.-smoothstep(.7,.98,u))
			var r := radius*opening
			p.ellipse(origin.x,origin.y,r*.54,r,colors[0],.96)
			membrane(p,origin,r,phase,5,.57,colors)
			ribbon(p,origin-side*r*.67,origin+side*r*.67,r*.48,r*.13,phase,1.4,colors)
		"pressure_debris":
			var release := smoothstep(.61,.95,u) if contact.get("paired",false) else 0.
			var force := float(contact.get("force",0.))
			for i in range(11):
				var a := i*2.39996
				var drift := Vector2(cos(a),sin(a))
				var cloud := middle+drift*radius*(.13+.12*sin(phase+i)+force*.48+release*.85)
				cloud.y-=radius*(.31+.22*sin(i*2.+u*3.))
				var scale0 := radius*(.09+.055*(1.+cos(i+phase)))*(1.-.65*release)
				p.disc(cloud.x,cloud.y,scale0,colors[0],.47)
				p.disc(cloud.x-1.,cloud.y-scale0*.28,scale0*.65,colors[1],.24)
			for i in range(clampi(l.count,2,48)):
				var a := i*2.39996
				var radial := Vector2.from_angle(a)
				var pos := middle+radial*radius*(.17+.07*sin(i+phase)+force*.48+release*(.8+.38*sin(i*3.)))
				pos.y-=release*release*radius*.38
				facet(p,pos,pos+radial*(2.+release*4.),1.6,.2,colors)
			if release>0. and release<1.:
				p.ring(middle.x,middle.y,radius*(.4+release),1.8,colors[2],1.-release)
