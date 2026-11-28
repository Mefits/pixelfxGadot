extends RefCounted
## Presentation-only adaptation of impact_landing_095.gd:198-233.
## No flight integrator, root travel, contact detection or gameplay writes.
const Body=preload("res://lab/body_ankle_069.gd")
const Leg=preload("res://lab/leg_constraints_082.gd")
var rig=Body.make_rig()

func bottom(p:Dictionary)->float:
    rig.evaluate(p)
    var y:float=-INF
    for side in Leg.SIDES:
        y=maxf(y,rig.point("foot_"+side).y+1.5)
        y=maxf(y,rig.point("knee_"+side).y+2.)
        y=maxf(y,rig.point("hand_"+side).y+2.5)
    return maxf(y,maxf(rig.point("hips").y+4.,maxf(rig.point("chest").y+4.,rig.point("head").y+4.)))

func terminal(entry:Dictionary)->Dictionary:
    var p:Dictionary=entry.duplicate(true)
    p.angles.hips=-90.
    p.angles.chest=0.
    p.angles.head=0.
    for side in Leg.SIDES:
        var near:bool=side=="near"
        var upper_rest:float=rad_to_deg(Vector2(rig.joints[rig.ids["elbow_"+side]].offset).angle())-90.
        var lower_rest:float=rad_to_deg(Vector2(rig.joints[rig.ids["hand_"+side]].offset).angle())-90.
        var arm_upper:float=-65. if near else -110.
        var arm_lower:float=-77. if near else -105.
        p.angles["shoulder_"+side]=arm_upper-p.angles.hips-p.angles.chest-upper_rest
        p.angles["elbow_"+side]=arm_lower-arm_upper+upper_rest-lower_rest
        p.angles["thigh_"+side]=(-77. if near else -105.)-p.angles.hips+Leg.rest(side)
        Leg.put(p,side,4. if near else 6.,22. if near else 28.)
    p.root[1]+=bottom(entry)-bottom(p)
    return p

func blend(a:Dictionary,b:Dictionary,w:float)->Dictionary:
    if w<=0.:return a.duplicate(true)
    if w>=1.:return b.duplicate(true)
    var p:Dictionary=a.duplicate(true)
    for id in p.angles:
        p.angles[id]=float(a.angles[id])+wrapf(float(b.angles[id])-float(a.angles[id]),-180.,180.)*w
    for side in Leg.SIDES:
        Leg.put(p,side,lerpf(Leg.bend(a,side),Leg.bend(b,side),w),lerpf(Leg.ankle(a,side),Leg.ankle(b,side),w))
    p.root[0]=lerpf(float(a.root[0]),float(b.root[0]),w)
    p.root[1]=lerpf(float(a.root[1]),float(b.root[1]),w)
    var floor:float=lerpf(bottom(a),bottom(b),w)
    p.root[1]+=floor-bottom(p)
    return p
