extends "res://lab/aura_study_002/hand.gd"
## The rendered fist is the very same center/radius used by the World.
const IMPACT_HIT:int=0xff4db8ff
const IMPACT_BLOCK:int=0xffffc864
const IMPACT_PARRY:int=0xffce70ff
var impact_events_drawn:int=0
var impact=Painter.new(Aura.WIDTH,Aura.HEIGHT)
func build_geometry(q:Dictionary,offset:Vector2,clear_impact:bool=true)->void:
    seed.clear()
    detail.clear()
    if clear_impact:impact.clear()
    growth=0.
    extension=0.
    impact_events_drawn=0
    if q.is_empty():return
    growth=float(q.g)
    if growth<.025:return
    var g:float=smoothstep(.025,1.0,growth)
    var axis:Vector2=q.axis
    var side:Vector2=axis.orthogonal()*float(q.facing)
    var wrist:Vector2=Vector2(q.wrist)+offset
    var elbow:Vector2=Vector2(q.elbow)+offset
    var center:Vector2=Vector2(q.center)+offset
    var radius:float=float(q.radius)
    var palm:Vector2=center-axis*4.8*g
    var start:Vector2=elbow.lerp(wrist,.38)
    var mid:Vector2=wrist.lerp(palm,.52)+side*.75*g
    var a:Vector2=start+side*1.45
    var b:Vector2=start-side*1.45
    var c:Vector2=mid-side*(2.1+2.1*g)
    var d:Vector2=palm-side*4.1*g
    var e:Vector2=palm+side*4.1*g
    var f:Vector2=mid+side*(2.1+2.8*g)
    seed.poly([[a.x,a.y],[b.x,b.y],[c.x,c.y],[d.x,d.y],[e.x,e.y],[f.x,f.y]],WHITE)
    var cuff:Vector2=wrist+axis*1.1*g
    seed.poly([[cuff.x+side.x*2.6*g,cuff.y+side.y*2.6*g],[cuff.x-axis.x*1.0*g+side.x*2.3*g,cuff.y-axis.y*1.0*g+side.y*2.3*g],[cuff.x-axis.x*1.0*g-side.x*2.3*g,cuff.y-axis.y*1.0*g-side.y*2.3*g],[cuff.x-side.x*2.6*g,cuff.y-side.y*2.6*g]],WHITE)
    # Rounded striking mass, separate knuckles within the declared circle.
    seed.circle(center.x,center.y,radius,WHITE)
    poly(seed,palm,axis,side,[[-2.*g,-4.*g],[3.*g,-5.*g],[5.*g,-4.5*g],[5.*g,4.5*g],[2.*g,5.*g],[-2.*g,4.*g]])
    for k in 4:
        var y:float=lerpf(-radius*.65,radius*.65,float(k)/3.)
        var knuckle:Vector2=center+axis*radius*.52+side*y
        seed.circle(knuckle.x,knuckle.y,maxf(.55,1.65*g),WHITE)
        stroke(detail,knuckle-axis*1.1*g-side*.7*g,knuckle+axis*1.25*g+side*.7*g,.55)
    var thumb_base:Vector2=center-axis*2.8*g-side*4.5*g
    var thumb_tip:Vector2=center-axis*.4*g-side*3.3*g
    seed.circle(thumb_base.x,thumb_base.y,maxf(.55,2.1*g),WHITE)
    seed.circle(thumb_tip.x,thumb_tip.y,maxf(.55,1.55*g),WHITE)
    stroke(detail,wrist-axis*1.1*g+side*2.1*g,wrist-axis*1.1*g-side*2.1*g,.65)
    stroke(detail,palm+axis*.2*g-side*2.8*g,palm+axis*2.6*g-side*.8*g,.55)
    stroke(detail,palm+axis*.2*g+side*2.8*g,palm+axis*2.6*g+side*.8*g,.55)
    tip=center+axis*radius
    extension=tip.distance_to(wrist)

## Presentation-only impact burst driven by the combat world's resolved event.
## The event point is the resolver's contact point, not an estimated hand aim.
func build_impact(events:Array,offset:Vector2,tick:int)->void:
    impact.clear()
    impact_events_drawn=0
    for event in events:
        var age:int=tick-int(event.get("tick",tick))
        if age<0 or age>6:continue
        var center:Vector2=Vector2(event.get("point",Vector2.ZERO))+offset
        if not center.is_finite():continue
        var strength:float=1.-float(age)/7.
        var radius:float=3.+float(age)*2.
        var color:int=IMPACT_HIT
        match str(event.get("result","hit")):
            "block":color=IMPACT_BLOCK
            "parry":color=IMPACT_PARRY
        for ray in 8:
            var angle:float=TAU*float(ray)/8.+float(age)*.16
            var direction:=Vector2(cos(angle),sin(angle))
            impact.beam(center.x+direction.x*1.5,center.y+direction.y*1.5,center.x+direction.x*radius,center.y+direction.y*radius,maxf(.75,1.6*strength),color)
        impact.circle(center.x,center.y,maxf(.8,2.1*strength),color)
        impact.beam(center.x-radius*.4,center.y,center.x+radius*.4,center.y,.65,color)
        impact_events_drawn+=1
