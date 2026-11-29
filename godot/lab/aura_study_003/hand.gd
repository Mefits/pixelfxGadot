extends "res://lab/aura_study_002/hand.gd"
## The rendered fist is the very same center/radius used by the World.
func build_geometry(q:Dictionary,offset:Vector2)->void:
    seed.clear()
    detail.clear()
    growth=0.
    extension=0.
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
    # Wrist collar and tapered forearm facets; the contact center/radius below
    # remain exactly the authoritative values returned by Fist.sample().
    var cuff:=wrist+axis*1.1*g
    seed.poly([[cuff.x+side.x*2.6*g,cuff.y+side.y*2.6*g],[cuff.x-axis.x*1.0*g+side.x*2.3*g,cuff.y-axis.y*1.0*g+side.y*2.3*g],[cuff.x-axis.x*1.0*g-side.x*2.3*g,cuff.y-axis.y*1.0*g-side.y*2.3*g],[cuff.x-side.x*2.6*g,cuff.y-side.y*2.6*g]],WHITE)
    # Rounded striking mass, separate knuckles within the declared circle.
    seed.circle(center.x,center.y,radius,WHITE)
    poly(seed,palm,axis,side,[[-2.*g,-4.*g],[3.*g,-5.*g],[5.*g,-4.5*g],[5.*g,4.5*g],[2.*g,5.*g],[-2.*g,4.*g]])
    for k in 4:
        var y:float=lerpf(-radius*.65,radius*.65,float(k)/3.)
        var knuckle:Vector2=center+axis*radius*.52+side*y
        seed.circle(knuckle.x,knuckle.y,maxf(.55,1.65*g),WHITE)
        var seam_a:Vector2=knuckle-axis*1.1*g-side*.7*g
        var seam_b:Vector2=knuckle+axis*1.25*g+side*.7*g
        stroke(detail,seam_a,seam_b,.55)
    var thumb_base:Vector2=center-axis*2.8*g-side*4.5*g
    var thumb_tip:Vector2=center-axis*.4*g-side*3.3*g
    seed.circle(thumb_base.x,thumb_base.y,maxf(.55,2.1*g),WHITE)
    seed.circle(thumb_tip.x,thumb_tip.y,maxf(.55,1.55*g),WHITE)
    stroke(detail,wrist-axis*1.1*g+side*2.1*g,wrist-axis*1.1*g-side*2.1*g,.65)
    stroke(detail,palm+axis*.2*g-side*2.8*g,palm+axis*2.6*g-side*.8*g,.55)
    stroke(detail,palm+axis*.2*g+side*2.8*g,palm+axis*2.6*g+side*.8*g,.55)
    tip=center+axis*radius
    extension=tip.distance_to(wrist)
